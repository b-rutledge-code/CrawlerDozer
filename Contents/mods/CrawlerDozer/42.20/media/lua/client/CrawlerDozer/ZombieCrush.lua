-- Driver OnPlayerUpdate: prone / ragdoll zombies and corpses under the chassis.
-- Blade up: same crush in the nose strip so tracks can roll over softened corpses.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local lastSendMs = 0

local function sendAuth(args)
	local player = getPlayer()
	if not player then
		return
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "crushZombies", args)
		return
	end
	if CrawlerDozer.Server and CrawlerDozer.Server.crushZombies then
		CrawlerDozer.Server.crushZombies(player, args)
	end
end

local function collectTargets(vehicle)
	local cell = getCell()
	if not cell then
		return nil, nil
	end
	local z = math.floor(vehicle:getZ())
	local cx = math.floor(vehicle:getX())
	local cy = math.floor(vehicle:getY())
	local bladeUp = CrawlerDozer.bladeUp(vehicle)
	local scan = bladeUp and CrawlerDozer.CRUSH_SCAN_NOSE or CrawlerDozer.CRUSH_SCAN
	local zombies = {}
	local bodies = {}
	local seenZ = {}
	local seenB = {}

	local nearby = CrawlerDozer.getNearbyZombies(vehicle)
	if nearby then
		for i = 1, #nearby do
			local obj = nearby[i]
			if CrawlerDozer.isCrushZombieTarget(obj)
				and CrawlerDozer.inCrushOrNose(vehicle, obj:getX(), obj:getY(), obj:getZ())
			then
				local id = obj:getOnlineID()
				if not seenZ[id] then
					seenZ[id] = true
					table.insert(zombies, {
						id = id,
						x = obj:getX(),
						y = obj:getY(),
						z = obj:getZ(),
					})
				end
			end
		end
	end

	-- Corpses stay on a dedicated static scan (not in the shared zombie cache).
	for dx = -scan, scan do
		for dy = -scan, scan do
			local sq = cell:getGridSquare(cx + dx, cy + dy, z)
			if sq then
				local statics = sq:getStaticMovingObjects()
				for i = 0, statics:size() - 1 do
					local obj = statics:get(i)
					if instanceof(obj, "IsoDeadBody") then
						local ox = obj:getX()
						local oy = obj:getY()
						local oz = obj:getZ()
						if CrawlerDozer.inCrushOrNose(vehicle, ox, oy, oz) then
							local key = string.format("%.2f,%.2f,%.2f", ox, oy, oz)
							if not seenB[key] then
								seenB[key] = true
								table.insert(bodies, { x = ox, y = oy, z = oz })
							end
						end
					end
				end
			end
		end
	end
	return zombies, bodies
end

function CrawlerDozer.onCrushPlayerUpdate(player)
	if not player or player ~= getPlayer() then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end
	if not CrawlerDozer.crushWanted(vehicle) then
		return
	end
	local now = getTimestampMs()
	if now - lastSendMs < CrawlerDozer.CRUSH_INTERVAL_MS then
		return
	end
	local zombies, bodies = collectTargets(vehicle)
	if (not zombies or #zombies == 0) and (not bodies or #bodies == 0) then
		return
	end
	lastSendMs = now
	sendAuth({
		vehicle = vehicle:getId(),
		zombies = zombies,
		bodies = bodies,
	})
end

Events.OnPlayerUpdate.Remove(CrawlerDozer.onCrushPlayerUpdate)
Events.OnPlayerUpdate.Add(CrawlerDozer.onCrushPlayerUpdate)
