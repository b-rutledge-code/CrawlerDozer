-- Driver OnTick: blade-dig push (size-scaled knock), dirt scrape under Dig scoop,
-- and Ground/Dig blade smash on the blade strip.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local bladePos = Vector3f.new()
local forward = Vector3f.new()
local warnedMissingBlade = false
local pushLocal = nil
local scrapeMs = 0
local SCRAPE_INTERVAL_MS = 200
-- Hit_Tree_Shudder lasts ~45–60 ticks; refresh before it dies.
-- RenderEffectType is not Lua-exposed; WeaponHitEffects is the client entry point.
local SHAKE_REFRESH_MS = 900
-- Trunk contact: the blade attachment square only.
local PROBE_FORWARD = 0
local PROBE_SIDE = 0
local SCRAPE_SIDE = 1
-- Candidate squares only; smash still requires bladeNearFenceEdge on authority.
local FENCE_CANDIDATE_REACH = 1.0

local function playPushSound(vehicle, soundName)
	if CrawlerDozer.Sound and CrawlerDozer.Sound.playWorld then
		return CrawlerDozer.Sound.playWorld(vehicle, soundName, 1.0)
	end
	return nil
end

local function stopPushSound(vehicle, handle)
	if handle and CrawlerDozer.Sound and CrawlerDozer.Sound.stopHandle then
		CrawlerDozer.Sound.stopHandle(vehicle, handle)
	end
end

local function tickPushAudio(vehicle, now, held, holdMs)
	if not pushLocal or not vehicle then
		return
	end
	local shakeMs = CrawlerDozer.SOUND_TREE_SHAKE_MS or 2200
	local creakMs = CrawlerDozer.SOUND_TREE_CREAK_MS or 1500
	local snapFrac = CrawlerDozer.SOUND_WOOD_SNAP_FRAC or 0.75
	if not pushLocal.lastShakeSoundMs or (now - pushLocal.lastShakeSoundMs) >= shakeMs then
		pushLocal.lastShakeSoundMs = now
		playPushSound(vehicle, CrawlerDozer.SOUND_TREE_SHAKE)
	end
	if not pushLocal.lastCreakSoundMs or (now - pushLocal.lastCreakSoundMs) >= creakMs then
		pushLocal.lastCreakSoundMs = now
		playPushSound(vehicle, CrawlerDozer.SOUND_TREE_CREAK)
	end
	if not pushLocal.snapPlayed and holdMs > 0 and held >= holdMs * snapFrac then
		pushLocal.snapPlayed = true
		playPushSound(vehicle, CrawlerDozer.SOUND_WOOD_SNAP)
	end
end

local function shakeTree(tree, now, force)
	if not tree or not tree.WeaponHitEffects then
		return
	end
	local player = getPlayer()
	if not player then
		return
	end
	if not force and pushLocal and pushLocal.lastShakeMs and (now - pushLocal.lastShakeMs) < SHAKE_REFRESH_MS then
		return
	end
	tree:WeaponHitEffects(player, nil)
	if pushLocal then
		pushLocal.lastShakeMs = now
	end
end

local function sendAuth(command, args)
	local player = getPlayer()
	if not player then
		return
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, command, args)
		return
	end
	if not CrawlerDozer.Server then
		return
	end
	if command == "pushTree" then
		CrawlerDozer.Server.pushTree(player, args)
	elseif command == "knockTree" then
		CrawlerDozer.Server.knockTree(player, args)
	elseif command == "cancelPush" then
		CrawlerDozer.Server.cancelPush(player, args)
	elseif command == "scrapeDirt" then
		CrawlerDozer.Server.scrapeDirt(player, args)
	elseif command == "smashBlade" then
		CrawlerDozer.Server.smashBlade(player, args)
	end
end

local function getBladeWorld(vehicle)
	local pos = vehicle:getAttachmentWorldPos("blade", bladePos)
	if not pos then
		if not warnedMissingBlade then
			warnedMissingBlade = true
			if CrawlerDozer.Server and CrawlerDozer.Server.warnMissingBlade then
				CrawlerDozer.Server.warnMissingBlade()
			else
				print("[CrawlerDozer] vehicle script has no attachment blade")
			end
		end
		return nil
	end
	return pos
end

local function getForwardIso(vehicle)
	vehicle:getForwardVector(forward)
	return forward:x(), forward:z()
end

-- One rocking kick: up under a front corner and down under the opposite rear corner
-- (side 1 = front right, -1 = front left). The pair is a pure couple, so the hull
-- rocks in place and the Bullet speed reading (|linear velocity|) stays at the crawl.
-- Goes through impulsesFromHitObjects, which sums with the plant-hit drag.
function CrawlerDozer.pushShudderKick(vehicle, side, kick)
	local fx, fy = getForwardIso(vehicle)
	local len = math.sqrt(fx * fx + fy * fy)
	if len < 0.001 then
		return
	end
	fx, fy = fx / len, fy / len
	local rx, ry = -fy, fx
	local nose = CrawlerDozer.PUSH_SHUDDER_NOSE
	local off = CrawlerDozer.PUSH_SHUDDER_SIDE * side
	local dx = fx * nose + rx * off
	local dy = fy * nose + ry * off
	local cx, cy, cz = vehicle:getX(), vehicle:getY(), vehicle:getZ()
	local strength = vehicle:getFudgedMass() * kick
	vehicle:applyImpulseGeneric(cx + dx, cy + dy, cz, 0, 0, 1, strength)
	vehicle:applyImpulseGeneric(cx - dx, cy - dy, cz, 0, 0, -1, strength)
end

-- Belts slip and the hull bucks while the blade is loaded against the trunk.
local function strainAgainstTrunk(vehicle, now)
	CrawlerDozer.markPushSlip(vehicle, now)
	if now < (pushLocal.nextShudderMs or 0) then
		return
	end
	pushLocal.nextShudderMs = now + CrawlerDozer.PUSH_SHUDDER_MS
		+ ZombRand(CrawlerDozer.PUSH_SHUDDER_JITTER_MS + 1)
	pushLocal.shudderSide = -(pushLocal.shudderSide or 1)
	CrawlerDozer.pushShudderKick(vehicle, pushLocal.shudderSide, CrawlerDozer.PUSH_SHUDDER_KICK)
end

local function bladeSquares(vehicle, cell, z)
	local pos = getBladeWorld(vehicle)
	if not pos or not cell then
		return nil
	end
	local fx, fy = getForwardIso(vehicle)
	local len = math.sqrt(fx * fx + fy * fy)
	if len < 0.001 then
		fx, fy = 0, 1
		len = 1
	end
	fx, fy = fx / len, fy / len
	local rx, ry = -fy, fx
	local squares = {}
	local seen = {}
	local function add(wx, wy)
		local key = wx .. "," .. wy
		if seen[key] then
			return
		end
		seen[key] = true
		local sq = cell:getGridSquare(wx, wy, z)
		if sq then
			table.insert(squares, sq)
		end
	end
	for forwardSteps = 0, PROBE_FORWARD do
		local bx = pos:x() + fx * forwardSteps
		local by = pos:y() + fy * forwardSteps
		for side = -PROBE_SIDE, PROBE_SIDE do
			add(math.floor(bx + rx * side), math.floor(by + ry * side))
		end
	end
	return squares
end

local function treeOnSquare(sq)
	if not sq then
		return nil
	end
	if sq.getTree then
		local tree = sq:getTree()
		if tree then
			return tree
		end
	end
	local objs = sq:getObjects()
	for o = 0, objs:size() - 1 do
		local obj = objs:get(o)
		if instanceof(obj, "IsoTree") then
			return obj
		end
	end
	return nil
end

local function squareAt(cell, x, y, z)
	return cell and cell:getGridSquare(x, y, z) or nil
end

-- Closest IsoTree to the blade among probe squares (for a new push only).
local function findClosestTree(squares, blade)
	if not squares or not blade then
		return nil, nil
	end
	local bestTree, bestSq, bestD
	for i = 1, #squares do
		local sq = squares[i]
		local tree = treeOnSquare(sq)
		if tree then
			local dx = (sq:getX() + 0.5) - blade:x()
			local dy = (sq:getY() + 0.5) - blade:y()
			local d = dx * dx + dy * dy
			if not bestD or d < bestD then
				bestD, bestTree, bestSq = d, tree, sq
			end
		end
	end
	return bestTree, bestSq
end

local function clearPush(vehicle)
	if pushLocal then
		local cell = getCell()
		local lockedSq = squareAt(cell, pushLocal.x, pushLocal.y, pushLocal.z)
		local lockedTree = treeOnSquare(lockedSq)
		if lockedTree and lockedTree.setHighlighted then
			lockedTree:setHighlighted(false)
		end
		stopPushSound(vehicle, pushLocal.shakeHandle)
		stopPushSound(vehicle, pushLocal.creakHandle)
		local vehicleId = pushLocal.vehicleId
		if not vehicleId and vehicle then
			vehicleId = vehicle:getId()
		end
		if vehicleId then
			CrawlerDozer.clearPushSlip(vehicleId)
			sendAuth("cancelPush", { vehicle = vehicleId })
		end
	end
	pushLocal = nil
end

-- IsoTree.render skips proximity cutaway while highlighted. Zero-tint highlight =
-- solid tree, no yellow. (Lua cannot assign Java fields like renderFlag/fadeAlpha.)
local function keepTreeOpaque(tree)
	if not tree or not tree.setHighlighted then
		return
	end
	if tree.setHighlightColor then
		tree:setHighlightColor(1, 1, 1, 0)
	end
	tree:setHighlighted(true, false)
	if tree.setAlphaAndTarget then
		tree:setAlphaAndTarget(1)
	end
end

local function opaqueLockedTree()
	if not pushLocal then
		return
	end
	local cell = getCell()
	local lockedSq = squareAt(cell, pushLocal.x, pushLocal.y, pushLocal.z)
	keepTreeOpaque(treeOnSquare(lockedSq))
end

local function pushArgs(vehicle, fx, fy)
	return {
		vehicle = vehicle:getId(),
		x = pushLocal.x,
		y = pushLocal.y,
		z = pushLocal.z,
		dirX = fx,
		dirY = fy,
	}
end

local function gearNumber(vehicle)
	if vehicle and vehicle.getTransmissionNumber then
		return vehicle:getTransmissionNumber() or 0
	end
	return 0
end

local function bladeStripSquares(vehicle, cell, z, blade, fx, fy, forwardReach)
	if not blade or not cell then
		return nil
	end
	local sfx, sfy = fx, fy
	local slen = math.sqrt(sfx * sfx + sfy * sfy)
	if slen < 0.001 then
		sfx, sfy = 0, 1
		slen = 1
	end
	sfx, sfy = sfx / slen, sfy / slen
	local srx, sry = -sfy, sfx
	local strip = {}
	local seen = {}
	local function addStrip(wx, wy)
		local key = wx .. "," .. wy
		if seen[key] then
			return
		end
		seen[key] = true
		local sq = cell:getGridSquare(wx, wy, z)
		if sq then
			table.insert(strip, { x = sq:getX(), y = sq:getY(), z = sq:getZ() })
		end
	end
	local function addAt(bx, by)
		addStrip(math.floor(bx), math.floor(by))
		for side = -SCRAPE_SIDE, SCRAPE_SIDE do
			if side ~= 0 then
				addStrip(math.floor(bx + srx * side), math.floor(by + sry * side))
			end
		end
	end
	addAt(blade:x(), blade:y())
	forwardReach = forwardReach or 0
	if forwardReach > 0.001 then
		addAt(blade:x() + sfx * forwardReach, blade:y() + sfy * forwardReach)
	end
	return strip
end

local function onTick()
	local player = getPlayer()
	if not player then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		clearPush(vehicle)
		return
	end

	local cell = getCell()
	local z = math.floor(vehicle:getZ())
	local speed = CrawlerDozer.forwardKmh(vehicle)
	local now = getTimestampMs()
	local fx, fy = getForwardIso(vehicle)
	local blade = getBladeWorld(vehicle)
	local plowReady = CrawlerDozer.bladePlowReady(vehicle)
	local fullyDig = CrawlerDozer.bladeFullyDig(vehicle)

	-- Blade smash (Ground/Dig) and dirt scrape (Dig): shared blade ± 1 strip cadence.
	-- Smash also fires when jammed at 0 with forward gas (same as tree push contact).
	local smashMoving = speed >= CrawlerDozer.SCRAPE_MIN_SPEED
		or (speed >= 0 and CrawlerDozer.forwardPushing(vehicle))
	local scrapeMoving = speed >= CrawlerDozer.SCRAPE_MIN_SPEED
	if blade and (now - scrapeMs) >= SCRAPE_INTERVAL_MS then
		local wantSmash = plowReady and smashMoving
		-- A locked trunk push holds the hull in place; scraping resumes once it rolls again.
		local wantScrape = fullyDig and scrapeMoving and not pushLocal
		if wantSmash or wantScrape then
			scrapeMs = now
			if wantSmash then
				local smashStrip = bladeStripSquares(vehicle, cell, z, blade, fx, fy, FENCE_CANDIDATE_REACH)
				if smashStrip then
					sendAuth("smashBlade", {
						vehicle = vehicle:getId(),
						squares = smashStrip,
						bladeX = blade:x(),
						bladeY = blade:y(),
					})
				end
			end
			if wantScrape then
				local scrapeStrip = bladeStripSquares(vehicle, cell, z, blade, fx, fy, 0)
				if scrapeStrip then
					sendAuth("scrapeDirt", { vehicle = vehicle:getId(), squares = scrapeStrip })
				end
			end
		end
	end

	if not fullyDig then
		clearPush(vehicle)
		return
	end

	local squares = bladeSquares(vehicle, cell, z)
	if not squares then
		clearPush(vehicle)
		return
	end

	-- New pushes: crawl or jammed at 0 against the trunk.
	if not pushLocal then
		if speed > CrawlerDozer.KNOCK_SPEED_MAX or speed < CrawlerDozer.PUSH_REVERSE_KMH then
			return
		end
	end

	local pushing = CrawlerDozer.forwardPushing(vehicle)

	-- Locked push: hold for size-scaled ms while still pushing forward on the trunk.
	if pushLocal then
		if not vehicle:isEngineRunning()
			or gearNumber(vehicle) < 0
			or speed < CrawlerDozer.PUSH_REVERSE_KMH
			or speed > CrawlerDozer.KNOCK_SPEED_MAX
			or not blade
			or not CrawlerDozer.bladeNearTrunk(blade, pushLocal.x, pushLocal.y, CrawlerDozer.PUSH_CONTACT_HALF)
		then
			clearPush(vehicle)
			return
		end

		if pushing then
			pushLocal.lastGasMs = now
		elseif (now - (pushLocal.lastGasMs or pushLocal.startMs)) > CrawlerDozer.PUSH_GAS_GRACE_MS then
			clearPush(vehicle)
			return
		end


		local lockedSq = squareAt(cell, pushLocal.x, pushLocal.y, pushLocal.z)
		local lockedTree = treeOnSquare(lockedSq)
		if lockedTree then
			pushLocal.lastSeenMs = now
			keepTreeOpaque(lockedTree)
			if pushing then
				shakeTree(lockedTree, now, false)
				vehicle:applyImpulseFromHitPlant(lockedTree, CrawlerDozer.PUSH_IMPULSE)
				strainAgainstTrunk(vehicle, now)
			end
		elseif (now - (pushLocal.lastSeenMs or pushLocal.startMs)) > 750 then
			-- Tree gone long enough → knock succeeded (or something else removed it).
			clearPush(vehicle)
			return
		end

		if not pushing then
			return
		end

		local args = pushArgs(vehicle, fx, fy)
		sendAuth("pushTree", args)
		local held = now - pushLocal.startMs
		if pushing then
			tickPushAudio(vehicle, now, held, pushLocal.holdMs)
		end
		if held >= pushLocal.holdMs then
			if not pushLocal.finalSnapPlayed then
				pushLocal.finalSnapPlayed = true
				playPushSound(vehicle, CrawlerDozer.SOUND_WOOD_SNAP)
			end
			sendAuth("knockTree", args)
		end
		return
	end


	if not pushing then
		return
	end
	-- Jam start: 0 km/h still locks when forward gas is held and the blade sits on a trunk.
	if speed < 0 then
		return
	end

	local tree, treeSq = findClosestTree(squares, blade)
	if not tree or not treeSq then
		return
	end

	local size = tree.getSize and tree:getSize() or 4
	local holdMs = CrawlerDozer.pushMsForSize(size)
	pushLocal = {
		vehicleId = vehicle:getId(),
		x = treeSq:getX(),
		y = treeSq:getY(),
		z = treeSq:getZ(),
		startMs = now,
		lastGasMs = now,
		holdMs = holdMs,
		size = size,
		snapPlayed = false,
		finalSnapPlayed = false,
		lastShakeSoundMs = 0,
		lastCreakSoundMs = 0,
	}
	keepTreeOpaque(tree)
	shakeTree(tree, now, true)
	vehicle:applyImpulseFromHitPlant(tree, CrawlerDozer.PUSH_IMPULSE)
	strainAgainstTrunk(vehicle, now)
	sendAuth("pushTree", pushArgs(vehicle, fx, fy))
end

local function onServerCmd(module, command, args)
	if module ~= CrawlerDozer.MODULE or command ~= "treeFell" or not args then
		return
	end
	if CrawlerDozer.Fx then
		CrawlerDozer.Fx.start(args.sprite, args.x, args.y, args.z, args.dirX, args.dirY, args.foliage)
	end
end

if CrawlerDozer._treeKnockerBound then
	if CrawlerDozer._treeKnockerOnTick then
		Events.OnTick.Remove(CrawlerDozer._treeKnockerOnTick)
	end
	if CrawlerDozer._treeKnockerOpaque then
		Events.OnRenderTick.Remove(CrawlerDozer._treeKnockerOpaque)
	end
	if CrawlerDozer._treeKnockerServerCmd then
		Events.OnServerCommand.Remove(CrawlerDozer._treeKnockerServerCmd)
	end
end
CrawlerDozer._treeKnockerOnTick = onTick
CrawlerDozer._treeKnockerOpaque = opaqueLockedTree
CrawlerDozer._treeKnockerServerCmd = onServerCmd
CrawlerDozer._treeKnockerBound = true
Events.OnTick.Add(onTick)
-- Re-assert opaque each render tick; engine sets renderFlag during draw.
Events.OnRenderTick.Add(opaqueLockedTree)
Events.OnServerCommand.Add(onServerCmd)
