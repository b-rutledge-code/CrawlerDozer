-- Authority: wait for ragdolls to fall, then settle and kill under the hull
-- (and nose strip when blade up); soften corpses so wheels can roll over them.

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

local function softenCorpse(body)
	local data = body:getModData()
	data.corpseSize = CrawlerDozer.CRUSH_CORPSE_SIZE
end

function CrawlerDozer.Server.crushZombies(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
		return
	end
	if not CrawlerDozer.crushWanted(vehicle) then
		return
	end
	local cell = getCell()
	if not cell then
		return
	end
	if args.zombies then
		for i = 1, #args.zombies do
			local rec = args.zombies[i]
			local sq = cell:getGridSquare(math.floor(rec.x), math.floor(rec.y), math.floor(rec.z))
			local zed = zombieOnSquare(sq, rec.id, rec.x, rec.y)
			if CrawlerDozer.isCrushZombieTarget(zed)
				and CrawlerDozer.inCrushOrNose(vehicle, zed:getX(), zed:getY(), zed:getZ())
				and CrawlerDozer.crushReadyToFinish(zed)
			then
				local zx, zy, zz = zed:getX(), zed:getY(), zed:getZ()
				CrawlerDozer.settleRagdoll(zed)
				if zed:isAlive() then
					zed:Kill(player)
				else
					zed:die()
				end
				CrawlerDozer.playCrushSquish(zx, zy, zz)
			end
		end
	end
	if args.bodies then
		for i = 1, #args.bodies do
			local rec = args.bodies[i]
			local sq = cell:getGridSquare(math.floor(rec.x), math.floor(rec.y), math.floor(rec.z))
			local body = bodyOnSquare(sq, rec.x, rec.y)
			if body and CrawlerDozer.inCrushOrNose(vehicle, body:getX(), body:getY(), body:getZ()) then
				softenCorpse(body)
			end
		end
	end
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnClientCommand.Remove(CrawlerDozer.Server.onCrushCommand)

function CrawlerDozer.Server.onCrushCommand(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "crushZombies" then
		CrawlerDozer.Server.crushZombies(player, args)
	end
end

Events.OnClientCommand.Add(CrawlerDozer.Server.onCrushCommand)
