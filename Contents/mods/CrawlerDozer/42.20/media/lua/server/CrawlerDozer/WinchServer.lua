-- Authority for Cat 54 recovery winch state on Base.CrawlerDozer.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/ServerUtil"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

local function transmit(vehicle)
	if isServer() and vehicle and vehicle.transmitModData then
		vehicle:transmitModData()
	end
end

local function playerNearFairlead(player, vehicle, maxDist)
	return CrawlerDozer.winchDistToPlayer(vehicle, player) <= (maxDist or CrawlerDozer.WINCH_GRAB_DIST)
end

local function playerNearAnchor(player, anchor)
	if not player or not anchor then
		return false
	end
	local ax = anchor.ax or (anchor.x + 0.5)
	local ay = anchor.ay or (anchor.y + 0.5)
	return CrawlerDozer.winchDistXY(player:getX(), player:getY(), ax, ay)
		<= CrawlerDozer.WINCH_HOOK_DIST
end

local function playerNearTargetVehicle(player, target)
	if not player or not target then
		return false
	end
	return CrawlerDozer.winchDistXY(player:getX(), player:getY(), target:getX(), target:getY())
		<= CrawlerDozer.WINCH_HOOK_DIST
end

-- Grant the dozer driver local physics authority on an unoccupied winch target so
-- client Bullet impulses simulate and sync in MP. Restore server auth when done.
local function grantTargetAuth(player, target)
	if not player or not target or target:getDriver() then
		return
	end
	if target.authorizationChanged then
		target:authorizationChanged(player)
	end
end

local function releaseTargetAuth(target)
	if not target or target:getDriver() then
		return
	end
	if target.authorizationChanged then
		target:authorizationChanged(nil)
	end
end

function CrawlerDozer.Server.grabWinch(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	if player:getVehicle() then
		return
	end
	if CrawlerDozer.winchState(vehicle) ~= CrawlerDozer.WINCH_STATE_STOWED then
		return
	end
	if not playerNearFairlead(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	w.state = CrawlerDozer.WINCH_STATE_CARRYING
	w.carrierId = CrawlerDozer.playerWinchId(player)
	w.targetVehicleId = nil
	w.targetAttachment = nil
	w.targetAnchor = nil
	w.cableLength = nil
	w.reeling = false
	transmit(vehicle)
end

function CrawlerDozer.Server.dropWinch(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_CARRYING then
		return
	end
	if w.carrierId ~= CrawlerDozer.playerWinchId(player) and not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

function CrawlerDozer.Server.hookWinch(player, args)
	local vehicle = getVehicleById(args.vehicle)
	local target = getVehicleById(args.target)
	if not player or not CrawlerDozer.isDozer(vehicle) or not target or target == vehicle then
		return
	end
	if player:getVehicle() then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_CARRYING or w.carrierId ~= CrawlerDozer.playerWinchId(player) then
		return
	end
	local fair = CrawlerDozer.winchFairleadWorld(vehicle, Vector3f.new())
	if not fair then
		return
	end
	local attach, hitchDist = CrawlerDozer.winchBestHitch(target, player:getX(), player:getY())
	if not attach or hitchDist > CrawlerDozer.WINCH_HOOK_DIST then
		return
	end
	local hitchPos = target:getAttachmentWorldPos(attach, Vector3f.new())
	local hx = hitchPos and hitchPos:x() or target:getX()
	local hy = hitchPos and hitchPos:y() or target:getY()
	local cableDist = CrawlerDozer.winchCableDist(vehicle, fair, hx, hy)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return
	end
	if cableDist < CrawlerDozer.WINCH_MIN_DIST then
		cableDist = CrawlerDozer.WINCH_MIN_DIST
	end
	w.state = CrawlerDozer.WINCH_STATE_HOOKED
	w.carrierId = nil
	w.targetVehicleId = target:getId()
	w.targetAttachment = attach
	w.targetAnchor = nil
	w.cableLength = cableDist
	w.reeling = false
	grantTargetAuth(player, target)
	transmit(vehicle)
end

function CrawlerDozer.Server.hookWinchAnchor(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	if player:getVehicle() then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_CARRYING or w.carrierId ~= CrawlerDozer.playerWinchId(player) then
		return
	end
	local x = tonumber(args.x)
	local y = tonumber(args.y)
	local z = tonumber(args.z)
	if not x or not y or not z then
		return
	end
	x, y, z = math.floor(x), math.floor(y), math.floor(z)
	if z ~= math.floor(vehicle:getZ()) then
		return
	end
	local cell = getCell()
	if not cell then
		return
	end
	local sq = cell:getGridSquare(x, y, z)
	if not sq then
		return
	end
	local northArg = nil
	if args.north ~= nil then
		northArg = args.north == true
	end
	local kind, obj = CrawlerDozer.winchAnchorOnSquare(sq, northArg)
	if not kind or not obj then
		return
	end
	local ok = CrawlerDozer.winchAnchorable(vehicle, kind, obj)
	if not ok then
		return
	end
	local hookX, hookY = x + 0.5, y + 0.5
	local anchor = { x = x, y = y, z = z }
	if kind == "garage" then
		local center, ax, ay = CrawlerDozer.winchGarageDoorCenter(obj)
		if not center or ax == nil or ay == nil then
			return
		end
		local csq = center:getSquare()
		if not csq then
			return
		end
		anchor.x = csq:getX()
		anchor.y = csq:getY()
		anchor.z = csq:getZ()
		anchor.north = CrawlerDozer.winchGarageDoorNorth(center)
		anchor.ax = ax
		anchor.ay = ay
		hookX, hookY = ax, ay
		obj = center
	end
	if CrawlerDozer.winchDistXY(player:getX(), player:getY(), hookX, hookY) > CrawlerDozer.WINCH_HOOK_DIST then
		return
	end
	local fair = CrawlerDozer.winchFairleadWorld(vehicle, Vector3f.new())
	if not fair then
		return
	end
	local cableDist = CrawlerDozer.winchCableDist(vehicle, fair, hookX, hookY)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return
	end
	if cableDist < CrawlerDozer.WINCH_TREE_MIN_CABLE then
		cableDist = CrawlerDozer.WINCH_TREE_MIN_CABLE
	end
	w.state = CrawlerDozer.WINCH_STATE_HOOKED
	w.carrierId = nil
	w.targetVehicleId = nil
	w.targetAttachment = nil
	w.targetAnchor = anchor
	w.cableLength = cableDist
	w.reeling = false
	transmit(vehicle)
end

function CrawlerDozer.Server.setWinchReel(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	local want = args.reeling == true
	if want and not vehicle:isEngineRunning() then
		return
	end
	w.reeling = want
	-- Keep target physics auth for the seated driver for the whole hooked tow
	-- (reel and taut drag both need client Bullet impulses in MP).
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	grantTargetAuth(player, target)
	transmit(vehicle)
end

function CrawlerDozer.Server.updateCableLength(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	local len = tonumber(args.cableLength)
	if not len then
		return
	end
	local minLen = w.targetAnchor and CrawlerDozer.WINCH_TREE_MIN_CABLE or CrawlerDozer.WINCH_MIN_DIST
	if len < minLen then
		len = minLen
	elseif len > CrawlerDozer.WINCH_MAX_DIST then
		len = CrawlerDozer.WINCH_MAX_DIST
	end
	local current = tonumber(w.cableLength)
	-- Self-recovery finish may pay out to live stretch so taut hold does not keep hauling.
	if current and len > current and args.allowPayOut ~= true then
		len = current
	end
	w.cableLength = len
	if args.reeling ~= nil then
		w.reeling = args.reeling == true and vehicle:isEngineRunning()
	end
	-- Keep target auth while the driver is seated and hooked.
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	grantTargetAuth(player, target)
	transmit(vehicle)
end

function CrawlerDozer.Server.claimWinchAuth(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	grantTargetAuth(player, target)
end

function CrawlerDozer.Server.releaseWinchAuth(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	-- Only the seated driver (or a player who just left that seat) may release.
	local driver = vehicle:getDriver()
	if driver and driver ~= player then
		return
	end
	if w.reeling then
		w.reeling = false
		transmit(vehicle)
	end
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	releaseTargetAuth(target)
end

function CrawlerDozer.Server.setWinchEngineCut(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if args.cut == nil then
		w.engineCut = nil
	else
		w.engineCut = {
			quality = args.cut.quality,
			loudnessIn = args.cut.loudnessIn,
			power = args.cut.power,
		}
	end
	transmit(vehicle)
end

function CrawlerDozer.Server.checkWinchAnchor(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
		return
	end
	local a = w.targetAnchor
	local cell = getCell()
	if not cell then
		return
	end
	local sq = cell:getGridSquare(a.x, a.y, a.z)
	if not sq then
		-- Square unloaded: leave state until it loads again.
		return
	end
	local kind = CrawlerDozer.winchAnchorOnSquare(sq, a.north)
	if kind then
		return
	end
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

local function resolveScreenSquare(args)
	local x = tonumber(args.x)
	local y = tonumber(args.y)
	local z = tonumber(args.z)
	if not x or not y or not z then
		return nil, nil, nil, nil
	end
	x, y, z = math.floor(x), math.floor(y), math.floor(z)
	local cell = getCell()
	if not cell then
		return nil, nil, nil, nil
	end
	local sq = cell:getGridSquare(x, y, z)
	if not sq then
		return nil, nil, nil, nil
	end
	return sq, x, y, z
end

local function exteriorScrapSquare(sq, player)
	if not sq then
		return nil
	end
	local cell = sq.getCell and sq:getCell() or getCell()
	if not cell or not player then
		return sq
	end
	local px, py = player:getX(), player:getY()
	local sx, sy, sz = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()
	local dx = px - sx
	local dy = py - sy
	local stepX, stepY = 0, 0
	if math.abs(dx) >= math.abs(dy) then
		stepX = dx >= 0 and 1 or -1
	else
		stepY = dy >= 0 and 1 or -1
	end
	local adj = cell:getGridSquare(sq:getX() + stepX, sq:getY() + stepY, sz)
	if adj then
		return adj
	end
	return sq
end

function CrawlerDozer.Server.smashWinchScreenGlass(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	if player:getVehicle() then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_CARRYING or w.carrierId ~= CrawlerDozer.playerWinchId(player) then
		return
	end
	local sq, x, y, z = resolveScreenSquare(args)
	if not sq then
		return
	end
	if z ~= math.floor(vehicle:getZ()) then
		return
	end
	local screen = CrawlerDozer.winchSecurityScreenOnSquare(sq)
	if not screen then
		return
	end
	if CrawlerDozer.winchDistXY(player:getX(), player:getY(), x + 0.5, y + 0.5) > CrawlerDozer.WINCH_HOOK_DIST then
		return
	end
	if not CrawlerDozer.winchScreenInCableRange(vehicle, screen) then
		return
	end
	if CrawlerDozer.winchScreenGlassSmashed(sq) then
		return
	end
	local window = CrawlerDozer.winchScreenWindow(sq)
	if not window then
		return
	end
	if window.smashWindow then
		window:smashWindow()
	end
	if window.addBrokenGlass then
		window:addBrokenGlass(player)
	end
end

function CrawlerDozer.Server.ripWinchScreen(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
		return
	end
	local a = w.targetAnchor
	local sq, x, y, z = resolveScreenSquare(args)
	if not sq then
		return
	end
	if a.x ~= x or a.y ~= y or a.z ~= z then
		return
	end
	local kind, screen = CrawlerDozer.winchAnchorOnSquare(sq)
	if kind ~= "screen" or not screen then
		CrawlerDozer.clearWinchState(vehicle)
		transmit(vehicle)
		return
	end
	local sprite = screen.getSprite and screen:getSprite() or nil
	local spriteName = sprite and sprite.getName and sprite:getName() or nil
	-- Scrap on the outdoor stand tile (toward the dozer). Fly hops toward the dozer.
	local scrapSq = CrawlerDozer.winchScreenExteriorSquare(sq, vehicle:getX(), vehicle:getY())
	if not scrapSq then
		scrapSq = exteriorScrapSquare(sq, player) or sq
	end
	local landSq = CrawlerDozer.winchScreenRipLandSquare(sq, vehicle) or scrapSq
	local fromX, fromY, fromZ = x, y, z
	local toX = landSq:getX()
	local toY = landSq:getY()
	local toZ = landSq:getZ()
	sq:transmitRemoveItemFromSquare(screen)
	CrawlerDozer.dropMetalBarsScrap(scrapSq, player)
	local sm = getSoundManager and getSoundManager() or nil
	if sm and sm.PlayWorldSoundImpl then
		sm:PlayWorldSoundImpl("BreakFurnitureMetal", false, toX, toY, toZ, 0, 20, 1.0, false)
	end
	addSound(player, toX, toY, toZ, CrawlerDozer.WINCH_SCREEN_BREAK_NOISE_RADIUS, 100)
	-- Driver-local bust-out: SP/host draws here; dedicated sends screenRipped to the driver.
	if spriteName and CrawlerDozer.Fx and CrawlerDozer.Fx.startScreenRip then
		CrawlerDozer.Fx.startScreenRip(spriteName, fromX, fromY, fromZ, toX, toY, toZ)
	end
	if isServer() and spriteName then
		sendServerCommand(player, CrawlerDozer.MODULE, "screenRipped", {
			sprite = spriteName,
			fromX = fromX,
			fromY = fromY,
			fromZ = fromZ,
			toX = toX,
			toY = toY,
			toZ = toZ,
		})
	end
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

function CrawlerDozer.Server.ripWinchGarageDoor(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
		return
	end
	local a = w.targetAnchor
	local sq, x, y, z = resolveScreenSquare(args)
	if not sq then
		return
	end
	if a.x ~= x or a.y ~= y or a.z ~= z then
		return
	end
	local door = CrawlerDozer.winchGarageDoorOnSquare(sq, a.north)
	if not door then
		CrawlerDozer.clearWinchState(vehicle)
		transmit(vehicle)
		return
	end
	local segs = CrawlerDozer.winchGarageDoorObjects(door)
	if not segs or #segs < 1 then
		CrawlerDozer.clearWinchState(vehicle)
		transmit(vehicle)
		return
	end
	local vx, vy = vehicle:getX(), vehicle:getY()
	for i = 1, #segs do
		local segment = segs[i]
		local scrapSq = CrawlerDozer.winchGarageDoorPullSideSquare(segment, vx, vy)
		CrawlerDozer.dropGarageDoorSegmentScrap(segment, scrapSq or segment:getSquare(), player)
	end
	local sx = math.floor(a.ax or (x + 0.5))
	local sy = math.floor(a.ay or (y + 0.5))
	local sm = getSoundManager and getSoundManager() or nil
	if sm and sm.PlayWorldSoundImpl then
		sm:PlayWorldSoundImpl("GarageDoorBreak", false, sx, sy, z, 0, 20, 1.0, false)
	end
	addSound(player, sx, sy, z, CrawlerDozer.WINCH_GARAGE_BREAK_NOISE_RADIUS, 100)
	-- Snapshot squares before removal; linked prev/next walks break mid-loop.
	local toRemove = {}
	for i = 1, #segs do
		toRemove[i] = segs[i]
	end
	for i = 1, #toRemove do
		local segment = toRemove[i]
		local segSq = segment.getSquare and segment:getSquare() or nil
		if segSq then
			segSq:transmitRemoveItemFromSquare(segment)
		end
	end
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

function CrawlerDozer.Server.unhookWinch(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	-- Unhook only at the hooked target (vehicle / world anchor), never from the cab or dozer rear.
	if player:getVehicle() then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	local ok = playerNearAnchor(player, w.targetAnchor) or playerNearTargetVehicle(player, target)
	if not ok then
		return
	end
	releaseTargetAuth(target)
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnClientCommand.Remove(CrawlerDozer.Server.onWinchCommand)

function CrawlerDozer.Server.onWinchCommand(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "grabWinch" then
		CrawlerDozer.Server.grabWinch(player, args)
	elseif command == "dropWinch" then
		CrawlerDozer.Server.dropWinch(player, args)
	elseif command == "hookWinch" then
		CrawlerDozer.Server.hookWinch(player, args)
	elseif command == "hookWinchAnchor" then
		CrawlerDozer.Server.hookWinchAnchor(player, args)
	elseif command == "setWinchReel" then
		CrawlerDozer.Server.setWinchReel(player, args)
	elseif command == "updateCableLength" then
		CrawlerDozer.Server.updateCableLength(player, args)
	elseif command == "claimWinchAuth" then
		CrawlerDozer.Server.claimWinchAuth(player, args)
	elseif command == "releaseWinchAuth" then
		CrawlerDozer.Server.releaseWinchAuth(player, args)
	elseif command == "setWinchEngineCut" then
		CrawlerDozer.Server.setWinchEngineCut(player, args)
	elseif command == "checkWinchAnchor" then
		CrawlerDozer.Server.checkWinchAnchor(player, args)
	elseif command == "smashWinchScreenGlass" then
		CrawlerDozer.Server.smashWinchScreenGlass(player, args)
	elseif command == "ripWinchScreen" then
		CrawlerDozer.Server.ripWinchScreen(player, args)
	elseif command == "ripWinchGarageDoor" then
		CrawlerDozer.Server.ripWinchGarageDoor(player, args)
	elseif command == "unhookWinch" then
		CrawlerDozer.Server.unhookWinch(player, args)
	end
end

Events.OnClientCommand.Add(CrawlerDozer.Server.onWinchCommand)
