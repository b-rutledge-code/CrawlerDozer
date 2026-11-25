-- Debug hooks: CrawlerDozer.enter_debug / CrawlerDozer.force_enter
local function findDozer(player)
	local cell = getCell()
	if not cell then
		return nil
	end
	local best, bestD
	local px, py = player:getX(), player:getY()
	local vehicles = cell:getVehicles()
	if not vehicles then
		return nil
	end
	local function consider(v)
		if not v or not v:getScript() then
			return
		end
		if v:getScript():getName() ~= "CrawlerDozer" then
			return
		end
		local dx = v:getX() - px
		local dy = v:getY() - py
		local d = dx * dx + dy * dy
		if not bestD or d < bestD then
			best, bestD = v, d
		end
	end
	if vehicles.iterator then
		local it = vehicles:iterator()
		while it:hasNext() do
			consider(it:next())
		end
	elseif vehicles.size and vehicles.get then
		for i = 0, vehicles:size() - 1 do
			consider(vehicles:get(i))
		end
	end
	return best
end

local function diagnose(player, v)
	local localPos = v:getLocalPos(player:getX(), player:getY(), player:getZ(), Vector3f.new())
	local useable = v:getUseablePart(player)
	local useableAny = v:getUseablePart(player, false)

	local function seatBits(seat)
		local outside = v:getPassengerPosition(seat, "outside")
		local inside = v:getPassengerPosition(seat, "inside")
		local o, i, dist, collide
		if outside then
			o = Vector3f.new()
			v:getPassengerPositionWorldPos(outside, o)
			local dx = player:getX() - o:x()
			local dy = player:getY() - o:y()
			dist = math.sqrt(dx * dx + dy * dy)
		end
		if inside then
			i = Vector3f.new()
			v:getPassengerPositionWorldPos(inside, i)
		end
		if i and o and PolygonalMap2 then
			collide = PolygonalMap2.getInstance():lineClearCollide(i:x(), i:y(), o:x(), o:y(), 0, v, false, false)
		end
		return {
			seat = seat,
			installed = v:isSeatInstalled(seat),
			enterBlocked = v:isEnterBlocked(player, seat),
			lineCollideOutside = collide,
			distToOutside = dist,
			ox = o and o:x() or nil,
			oy = o and o:y() or nil,
			ix = i and i:x() or nil,
			iy = i and i:y() or nil,
		}
	end

	-- B42 iso camera floor while seated: camCharacterZ = vehicle physics Y / 2.44949
	-- (BaseVehicle.getDebugZ). floor(camZ) >= 1 culls ground via FBO cutaway → black world.
	local debugZ = nil
	if v.getDebugZ ~= nil then
		debugZ = v:getDebugZ()
	end
	local playerZ = player:getZ()
	local camFloor = nil
	if debugZ ~= nil then
		camFloor = math.floor(debugZ)
	end

	local function partInfo(id)
		local p = v:getPartById(id)
		if not p then
			return { id = id, missing = true }
		end
		local item = p:getInventoryItem()
		return {
			id = id,
			cond = p:getCondition(),
			item = item and item:getFullType() or "nil",
			wheelFriction = p.getWheelFriction and p:getWheelFriction() or nil,
			content = p.getContainerContentAmount and p:getContainerContentAmount() or nil,
			cap = p.getContainerCapacity and p:getContainerCapacity() or nil,
		}
	end

	return {
		ok = true,
		px = player:getX(),
		py = player:getY(),
		pz = playerZ,
		vx = v:getX(),
		vy = v:getY(),
		vz = v:getZ(),
		debugZ = debugZ,
		camFloor = camFloor,
		dir = tostring(v:getDir()),
		localX = localPos:x(),
		localY = localPos:y(),
		localZ = localPos:z(),
		useable = useable and useable:getId() or "nil",
		useableNoDir = useableAny and useableAny:getId() or "nil",
		inL = v:isInArea("SeatFrontLeft", player),
		inR = v:isInArea("SeatFrontRight", player),
		seat0 = seatBits(0),
		seat1 = seatBits(1),
		driving = player:getVehicle() ~= nil,
		inVehicle = player:getVehicle() and player:getVehicle():getScript():getName() or "nil",
		engineRunning = v:isEngineRunning(),
		speed = v:getCurrentSpeedKmHour(),
		fuelPct = v:getRemainingFuelPercentage(),
		battery = v:getBatteryCharge(),
		keysInIgnition = v:isKeysInIgnition(),
		isDriver = v:isDriver(player),
		tires = {
			partInfo("TireFrontLeft"),
			partInfo("TireFrontRight"),
			partInfo("TireRearLeft"),
			partInfo("TireRearRight"),
		},
		brakes = {
			partInfo("BrakeFrontLeft"),
			partInfo("BrakeFrontRight"),
			partInfo("BrakeRearLeft"),
			partInfo("BrakeRearRight"),
		},
		suspension = {
			partInfo("SuspensionFrontLeft"),
			partInfo("SuspensionFrontRight"),
			partInfo("SuspensionRearLeft"),
			partInfo("SuspensionRearRight"),
		},
	}
end

local function runDebug(_payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local v = findDozer(player)
	if not v then
		return { ok = false, error = "no CrawlerDozer nearby" }
	end
	return diagnose(player, v)
end

local function runForce(_payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local v = findDozer(player)
	if not v then
		return { ok = false, error = "no CrawlerDozer nearby" }
	end
	local before = diagnose(player, v)
	local seat = 0
	if before.seat1 and before.seat0 then
		local d0 = before.seat0.distToOutside or 999
		local d1 = before.seat1.distToOutside or 999
		if d1 < d0 then
			seat = 1
		end
	end
	ISVehicleMenu.onEnterAux(player, v, seat)
	return {
		ok = true,
		forcedSeat = seat,
		before = before,
	}
end

local function runExit(_payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local v = player:getVehicle()
	if not v then
		return { ok = false, error = "not in vehicle" }
	end
	ISTimedActionQueue.clear(player)
	v:exit(player)
	return { ok = true }
end

local function runPurge(_payload)
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	local targets = {}
	local vehicles = cell:getVehicles()
	if not vehicles then
		return { ok = true, removed = 0 }
	end
	local function consider(v)
		if not v or not v:getScript() then
			return
		end
		if v:getScript():getName() == "CrawlerDozer" then
			targets[#targets + 1] = v
		end
	end
	if vehicles.iterator then
		local it = vehicles:iterator()
		while it:hasNext() do
			consider(it:next())
		end
	elseif vehicles.size and vehicles.get then
		for i = 0, vehicles:size() - 1 do
			consider(vehicles:get(i))
		end
	end
	local ids = {}
	for i = 1, #targets do
		local v = targets[i]
		ids[#ids + 1] = v:getId()
		v:permanentlyRemove()
	end
	return { ok = true, removed = #ids, ids = ids }
end

local function registerHooks()
	if PzDevMcpHooks and PzDevMcpHooks.register then
		PzDevMcpHooks.register("CrawlerDozer.enter_debug", runDebug)
		PzDevMcpHooks.register("CrawlerDozer.force_enter", runForce)
		PzDevMcpHooks.register("CrawlerDozer.force_exit", runExit)
		PzDevMcpHooks.register("CrawlerDozer.purge", runPurge)
		print("[CrawlerDozer] enter_debug hooks registered (incl purge)")
	end
end

CrawlerDozer = CrawlerDozer or {}
if not CrawlerDozer._enterDebugOnGameStart then
	CrawlerDozer._enterDebugOnGameStart = true
	Events.OnGameStart.Add(registerHooks)
end
registerHooks()
