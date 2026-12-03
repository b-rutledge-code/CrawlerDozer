-- Driver OnTick: plow living zombies (local) and corpses (authority) in the Ground/Dig blade strip.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local lastRemoteMs = 0

local function zombieIsLocal(zed)
	if not zed then
		return false
	end
	if zed.isLocal then
		return zed:isLocal()
	end
	return true
end

local function sendAuth(args)
	local player = getPlayer()
	if not player then
		return
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "pushBlade", args)
		return
	end
	if CrawlerDozer.Server and CrawlerDozer.Server.pushBlade then
		CrawlerDozer.Server.pushBlade(player, args)
	end
end

local function pushOneZombie(vehicle, zed)
	if not CrawlerDozer.isBladePlowZombie(zed) then
		return false
	end
	local zx, zy, zz = zed:getX(), zed:getY(), zed:getZ()
	if not CrawlerDozer.inBladePlowZone(vehicle, zx, zy, zz) then
		return false
	end
	local curSq = zed:getCurrentSquare() or zed:getSquare()
	local nx, ny = CrawlerDozer.computeBladePushTarget(vehicle, zx, zy, zz, curSq)
	if not nx then
		return false
	end
	return CrawlerDozer.applyBladePush(zed, nx, ny)
end

local function collectCorpsesInZone(vehicle)
	local cell = getCell()
	if not cell then
		return nil
	end
	local z = math.floor(vehicle:getZ())
	local cx = math.floor(vehicle:getX())
	local cy = math.floor(vehicle:getY())
	local scan = CrawlerDozer.PROX_SCAN
	local bodies = {}
	local seen = {}
	for dx = -scan, scan do
		for dy = -scan, scan do
			local sq = cell:getGridSquare(cx + dx, cy + dy, z)
			if sq then
				local statics = sq:getStaticMovingObjects()
				for i = 0, statics:size() - 1 do
					local obj = statics:get(i)
					if instanceof(obj, "IsoDeadBody") then
						local ox, oy, oz = obj:getX(), obj:getY(), obj:getZ()
						if CrawlerDozer.inBladePlowZone(vehicle, ox, oy, oz) then
							local key = string.format("%.2f,%.2f,%.2f", ox, oy, oz)
							if not seen[key] then
								seen[key] = true
								table.insert(bodies, { x = ox, y = oy, z = oz })
							end
						end
					end
				end
			end
		end
	end
	return bodies
end

function CrawlerDozer.onBladePushTick()
	local player = getSpecificPlayer(0)
	if not player then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end

	local livingWanted = CrawlerDozer.bladePlowWanted(vehicle)
	local corpseWanted = CrawlerDozer.bladeCorpsePlowWanted(vehicle)
	if not livingWanted and not corpseWanted then
		return
	end

	local remote = nil
	if livingWanted then
		local zombies = CrawlerDozer.getNearbyZombies(vehicle)
		if zombies then
			for i = 1, #zombies do
				local zed = zombies[i]
				if CrawlerDozer.isBladePlowZombie(zed)
					and CrawlerDozer.inBladePlowZone(vehicle, zed:getX(), zed:getY(), zed:getZ())
				then
					if zombieIsLocal(zed) then
						pushOneZombie(vehicle, zed)
					else
						local id = zed:getOnlineID()
						if id ~= nil and id ~= -1 then
							remote = remote or {}
							table.insert(remote, {
								id = id,
								x = zed:getX(),
								y = zed:getY(),
								z = zed:getZ(),
							})
						end
					end
				end
			end
		end
	end

	local bodies = nil
	if corpseWanted then
		bodies = collectCorpsesInZone(vehicle)
		if bodies and #bodies == 0 then
			bodies = nil
		end
	end

	local needAuth = (remote and #remote > 0) or (bodies ~= nil)
	if not needAuth then
		return
	end

	local now = getTimestampMs()
	-- SP (not isClient): apply every tick. MP: throttle corpse + remote zombie authority.
	if isClient() and (now - lastRemoteMs) < CrawlerDozer.BLADE_PLOW_REMOTE_MS then
		return
	end
	lastRemoteMs = now
	sendAuth({
		vehicle = vehicle:getId(),
		zombies = remote,
		bodies = bodies,
	})
end

if CrawlerDozer._bladePushOnTick then
	Events.OnTick.Remove(CrawlerDozer._bladePushOnTick)
end
CrawlerDozer._bladePushOnTick = CrawlerDozer.onBladePushTick
Events.OnTick.Add(CrawlerDozer.onBladePushTick)
