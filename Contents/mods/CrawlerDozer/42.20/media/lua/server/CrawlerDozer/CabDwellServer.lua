-- Authority: breach exposes DoorFrontLeft item; clear restores it.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/CabDwell"
require "CrawlerDozer/ServerUtil"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

local function vehicleOrNil(id)
	return getVehicleById(id)
end

function CrawlerDozer.Server.dwellBreach(player, args)
	local vehicle = vehicleOrNil(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	CrawlerDozer.exposeCabDoor(vehicle)
end

function CrawlerDozer.Server.dwellClear(player, args)
	local vehicle = vehicleOrNil(args.vehicle)
	if not vehicle or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	-- Driver clear, or anyone leaving / empty-seat guard after exit.
	if CrawlerDozer.Server.playerIsDriver(player, vehicle) or vehicle:getCharacter(0) == nil then
		CrawlerDozer.restoreCabDoor(vehicle)
	end
end

function CrawlerDozer.Server.dwellPressure(player, args)
	local vehicle = vehicleOrNil(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	CrawlerDozer.topUpCabDoor(vehicle)
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnClientCommand.Remove(CrawlerDozer.Server.onDwellCommand)

function CrawlerDozer.Server.onDwellCommand(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "dwellBreach" then
		CrawlerDozer.Server.dwellBreach(player, args)
	elseif command == "dwellClear" then
		CrawlerDozer.Server.dwellClear(player, args)
	elseif command == "dwellPressure" then
		CrawlerDozer.Server.dwellPressure(player, args)
	end
end

Events.OnClientCommand.Add(CrawlerDozer.Server.onDwellCommand)
