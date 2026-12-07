-- Authority: plow remote-owned living zombies and IsoDeadBody corpses in the blade strip.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/ServerUtil"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

function CrawlerDozer.Server.pushBlade(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local cell = getCell()
	if not cell then
		return
	end

	if args.zombies and CrawlerDozer.bladePlowWanted(vehicle) then
		for i = 1, #args.zombies do
			local rec = args.zombies[i]
			local sq = cell:getGridSquare(math.floor(rec.x), math.floor(rec.y), math.floor(rec.z))
			local zed = CrawlerDozer.Server.zombieOnSquare(sq, rec.id, rec.x, rec.y)
			if CrawlerDozer.isBladePlowZombie(zed)
				and CrawlerDozer.inBladePlowZone(vehicle, zed:getX(), zed:getY(), zed:getZ())
			then
				local curSq = zed:getCurrentSquare() or zed:getSquare()
				local nx, ny = CrawlerDozer.computeBladePushTarget(
					vehicle, zed:getX(), zed:getY(), zed:getZ(), curSq
				)
				if nx then
					CrawlerDozer.applyBladePush(zed, nx, ny)
				end
			end
		end
	end

	if args.bodies and CrawlerDozer.bladeCorpsePlowWanted(vehicle) then
		for i = 1, #args.bodies do
			local rec = args.bodies[i]
			local sq = cell:getGridSquare(math.floor(rec.x), math.floor(rec.y), math.floor(rec.z))
			local body = CrawlerDozer.Server.bodyOnSquare(sq, rec.x, rec.y)
			if body and CrawlerDozer.inBladePlowZone(vehicle, body:getX(), body:getY(), body:getZ()) then
				local curSq = body:getSquare()
				local nx, ny = CrawlerDozer.computeBladeCorpsePushTarget(
					vehicle, body:getX(), body:getY(), body:getZ(), curSq
				)
				if nx then
					CrawlerDozer.applyBladeCorpsePush(body, nx, ny)
				end
			end
		end
	end
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnClientCommand.Remove(CrawlerDozer.Server.onBladePushCommand)

function CrawlerDozer.Server.onBladePushCommand(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "pushBlade" then
		CrawlerDozer.Server.pushBlade(player, args)
	end
end

Events.OnClientCommand.Add(CrawlerDozer.Server.onBladePushCommand)
