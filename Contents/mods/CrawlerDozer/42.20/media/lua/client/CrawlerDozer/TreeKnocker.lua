-- Driver OnTick: blade-down push (size-scaled knock) and dirt scrape under the scoop.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local bladePos = Vector3f.new()
local forward = Vector3f.new()
local warnedMissingBlade = false
local pushLocal = nil
local scrapeMs = 0
local SCRAPE_INTERVAL_MS = 200
-- Trunk contact: the blade attachment square only.
local PROBE_FORWARD = 0
local PROBE_SIDE = 0
local SCRAPE_SIDE = 1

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
	elseif command == "scrapeDirt" then
		CrawlerDozer.Server.scrapeDirt(player, args)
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

local function clearPush()
	if pushLocal then
		local cell = getCell()
		local lockedSq = squareAt(cell, pushLocal.x, pushLocal.y, pushLocal.z)
		local lockedTree = treeOnSquare(lockedSq)
		if lockedTree and lockedTree.setHighlighted then
			lockedTree:setHighlighted(false)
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

local function onTick()
	local player = getPlayer()
	if not player then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		clearPush()
		return
	end
	if not CrawlerDozer.bladeDown(vehicle) then
		clearPush()
		return
	end

	local cell = getCell()
	local z = math.floor(vehicle:getZ())
	local squares = bladeSquares(vehicle, cell, z)
	if not squares then
		clearPush()
		return
	end

	local speed = CrawlerDozer.forwardKmh(vehicle)
	local now = getTimestampMs()
	local fx, fy = getForwardIso(vehicle)
	local blade = getBladeWorld(vehicle)

	if speed >= CrawlerDozer.SCRAPE_MIN_SPEED and (now - scrapeMs) >= SCRAPE_INTERVAL_MS then
		scrapeMs = now
		local scrapeSquares = {}
		local seen = {}
		if blade then
			local sfx, sfy = fx, fy
			local slen = math.sqrt(sfx * sfx + sfy * sfy)
			if slen < 0.001 then
				sfx, sfy = 0, 1
				slen = 1
			end
			sfx, sfy = sfx / slen, sfy / slen
			local srx, sry = -sfy, sfx
			local function addScrape(wx, wy)
				local key = wx .. "," .. wy
				if seen[key] then
					return
				end
				seen[key] = true
				local sq = cell:getGridSquare(wx, wy, z)
				if sq then
					table.insert(scrapeSquares, { x = sq:getX(), y = sq:getY(), z = sq:getZ() })
				end
			end
			addScrape(math.floor(blade:x()), math.floor(blade:y()))
			for side = -SCRAPE_SIDE, SCRAPE_SIDE do
				if side ~= 0 then
					addScrape(math.floor(blade:x() + srx * side), math.floor(blade:y() + sry * side))
				end
			end
			sendAuth("scrapeDirt", { vehicle = vehicle:getId(), squares = scrapeSquares })
		end
	end

	-- New pushes: crawl or jammed at 0 against the trunk. Locked pushes ignore bounce spikes.
	if not pushLocal then
		if speed > CrawlerDozer.KNOCK_SPEED_MAX or speed < -0.3 then
			return
		end
	end

	local gas = vehicle:isGasPedalPressed()

	-- Locked push: hold for size-scaled ms unless blade up / left seat / tree gone.
	if pushLocal then
		local lockedSq = squareAt(cell, pushLocal.x, pushLocal.y, pushLocal.z)
		local lockedTree = treeOnSquare(lockedSq)
		if lockedTree then
			pushLocal.lastSeenMs = now
			keepTreeOpaque(lockedTree)
			if gas then
				vehicle:applyImpulseFromHitPlant(lockedTree, CrawlerDozer.PUSH_IMPULSE)
			end
		elseif (now - (pushLocal.lastSeenMs or pushLocal.startMs)) > 750 then
			-- Tree gone long enough → knock succeeded (or something else removed it).
			clearPush()
			return
		end

		local args = pushArgs(vehicle, fx, fy)
		sendAuth("pushTree", args)
		local held = now - pushLocal.startMs
		if held >= pushLocal.holdMs then
			if not pushLocal.knockLogged then
				pushLocal.knockLogged = true
				print(string.format(
					"[CrawlerDozer] knock tree=%d,%d,%d held=%.0fms need=%.0fms",
					pushLocal.x, pushLocal.y, pushLocal.z, held, pushLocal.holdMs
				))
			end
			sendAuth("knockTree", args)
		end
		return
	end

	if not gas then
		return
	end
	-- Jam start: 0 km/h still locks when gas is held and the blade sits on a trunk.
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
		x = treeSq:getX(),
		y = treeSq:getY(),
		z = treeSq:getZ(),
		startMs = now,
		lastOkMs = now,
		holdMs = holdMs,
		size = size,
	}
	print(string.format(
		"[CrawlerDozer] push start tree=%d,%d,%d speed=%.2f size=%d hold=%.0fms",
		pushLocal.x, pushLocal.y, pushLocal.z, speed, size, holdMs
	))
	keepTreeOpaque(tree)
	vehicle:applyImpulseFromHitPlant(tree, CrawlerDozer.PUSH_IMPULSE)
	sendAuth("pushTree", pushArgs(vehicle, fx, fy))
end

if not CrawlerDozer._treeKnockerBound then
	CrawlerDozer._treeKnockerBound = true
	Events.OnTick.Add(onTick)
	-- Re-assert opaque each render tick; engine sets renderFlag during draw.
	Events.OnRenderTick.Add(opaqueLockedTree)
	Events.OnServerCommand.Add(function(module, command, args)
		if module ~= CrawlerDozer.MODULE or command ~= "treeFell" or not args then
			return
		end
		if CrawlerDozer.Fx then
			CrawlerDozer.Fx.start(args.sprite, args.x, args.y, args.z, args.dirX, args.dirY)
		end
	end)
end
