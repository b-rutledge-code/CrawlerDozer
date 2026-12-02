-- Authority for Cat 54 recovery winch state on Base.CrawlerDozer.

require "CrawlerDozer/CrawlerDozerConfig"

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

local function playerIsDriver(player, vehicle)
	return player and vehicle and CrawlerDozer.isDozer(vehicle) and vehicle:getDriver() == player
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
	if w.carrierId ~= CrawlerDozer.playerWinchId(player) and not playerIsDriver(player, vehicle) then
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
	w.cableLength = cableDist
	w.reeling = false
	grantTargetAuth(player, target)
	transmit(vehicle)
end

function CrawlerDozer.Server.setWinchReel(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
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
	if not playerIsDriver(player, vehicle) then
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
	if len < CrawlerDozer.WINCH_MIN_DIST then
		len = CrawlerDozer.WINCH_MIN_DIST
	elseif len > CrawlerDozer.WINCH_MAX_DIST then
		len = CrawlerDozer.WINCH_MAX_DIST
	end
	local current = tonumber(w.cableLength)
	if current and len > current then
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
	if not playerIsDriver(player, vehicle) then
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
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	releaseTargetAuth(target)
end

function CrawlerDozer.Server.unhookWinch(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	local ok = playerIsDriver(player, vehicle) or playerNearFairlead(player, vehicle)
	if not ok then
		return
	end
	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	releaseTargetAuth(target)
	CrawlerDozer.clearWinchState(vehicle)
	transmit(vehicle)
end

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
	elseif command == "setWinchReel" then
		CrawlerDozer.Server.setWinchReel(player, args)
	elseif command == "updateCableLength" then
		CrawlerDozer.Server.updateCableLength(player, args)
	elseif command == "claimWinchAuth" then
		CrawlerDozer.Server.claimWinchAuth(player, args)
	elseif command == "releaseWinchAuth" then
		CrawlerDozer.Server.releaseWinchAuth(player, args)
	elseif command == "unhookWinch" then
		CrawlerDozer.Server.unhookWinch(player, args)
	end
end

Events.OnClientCommand.Remove(CrawlerDozer.Server.onWinchCommand)
Events.OnClientCommand.Add(CrawlerDozer.Server.onWinchCommand)
