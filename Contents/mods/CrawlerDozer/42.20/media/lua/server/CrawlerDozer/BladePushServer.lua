-- Authority: plow remote-owned living zombies and IsoDeadBody corpses in the blade strip.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

local function playerIsDriver(player, vehicle)
	return player and vehicle and CrawlerDozer.isDozer(vehicle) and vehicle:getDriver() == player
end

local function zombieOnSquare(sq, id, x, y)
	if not sq then
		return nil
	end
	local moving = sq:getMovingObjects()
	local best, bestD
	for i = 0, moving:size() - 1 do
		local obj = moving:get(i)
		if instanceof(obj, "IsoZombie") then
			if id ~= nil and obj:getOnlineID() == id then
				return obj
			end
			local dx = obj:getX() - x
			local dy = obj:getY() - y
			local d = dx * dx + dy * dy
			if not bestD or d < bestD then
				best, bestD = obj, d
			end
		end
	end
	if best and bestD < 0.36 then
		return best
	end
	return nil
end

local function bodyOnSquare(sq, x, y)
	if not sq then
		return nil
	end
	local statics = sq:getStaticMovingObjects()
	local best, bestD
	for i = 0, statics:size() - 1 do
		local obj = statics:get(i)
		if instanceof(obj, "IsoDeadBody") then
			local dx = obj:getX() - x
			local dy = obj:getY() - y
			local d = dx * dx + dy * dy
			if not bestD or d < bestD then
				best, bestD = obj, d
			end
		end
	end
	if best and bestD < 0.36 then
		return best
	end
	return nil
end

function CrawlerDozer.Server.pushBlade(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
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
			local zed = zombieOnSquare(sq, rec.id, rec.x, rec.y)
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
			local body = bodyOnSquare(sq, rec.x, rec.y)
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
