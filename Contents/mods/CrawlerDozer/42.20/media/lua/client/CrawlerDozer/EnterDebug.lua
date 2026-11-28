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
		physicsActive = v.isPhysicsActive and v:isPhysicsActive() or nil,
		keyboardControlled = v.isKeyboardControlled and v:isKeyboardControlled() or nil,
		joypad = v.getJoypad and v:getJoypad() or nil,
		engineSpeed = v.getEngineSpeed and v:getEngineSpeed() or nil,
		enginePower = v.getEnginePower and v:getEnginePower() or nil,
		transmission = v.getTransmissionNumber and v:getTransmissionNumber() or nil,
		transmissionLetter = v.getTransmissionNumberLetter and v:getTransmissionNumberLetter() or nil,
		gasPedal = v.isGasPedalPressed and v:isGasPedalPressed() or nil,
		brakePedal = v.isBrakePedalPressed and v:isBrakePedalPressed() or nil,
		blockMovement = player.isBlockMovement and player:isBlockMovement() or nil,
		operational = v.isOperational and v:isOperational() or nil,
		driveable = v.isDriveable and v:isDriveable() or nil,
		engineWorking = v.isEngineWorking and v:isEngineWorking() or nil,
		keyForward = GameKeyboard and GameKeyboard.isKeyDown("Forward") or nil,
		keyBackward = GameKeyboard and GameKeyboard.isKeyDown("Backward") or nil,
		mass = v.getMass and v:getMass() or nil,
		fudgedMass = v.getFudgedMass and v:getFudgedMass() or nil,
		wheels = (function()
			local out = {}
			if not v.getWheelInfo then
				return out
			end
			for i = 0, 3 do
				local w = v:getWheelInfo(i)
				if w then
					out[#out + 1] = {
						i = i,
						suspensionLength = w.suspensionLength,
						rotation = w.rotation,
						steering = w.steering,
					}
				end
			end
			return out
		end)(),
		tracks = {
			partInfo("TrackLeft"),
			partInfo("TrackRight"),
		},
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

local function restoreModernParts(v)
	local map = {
		TireFrontLeft = "Base.ModernTire2",
		TireFrontRight = "Base.ModernTire2",
		TireRearLeft = "Base.ModernTire2",
		TireRearRight = "Base.ModernTire2",
		BrakeFrontLeft = "Base.ModernBrake2",
		BrakeFrontRight = "Base.ModernBrake2",
		BrakeRearLeft = "Base.ModernBrake2",
		BrakeRearRight = "Base.ModernBrake2",
		SuspensionFrontLeft = "Base.ModernSuspension2",
		SuspensionFrontRight = "Base.ModernSuspension2",
		SuspensionRearLeft = "Base.ModernSuspension2",
		SuspensionRearRight = "Base.ModernSuspension2",
	}
	local changed = {}
	for partId, itemType in pairs(map) do
		local part = v:getPartById(partId)
		if part then
			local item = instanceItem(itemType)
			if item then
				item:setCondition(100)
				part:setInventoryItem(item)
				if part.getContainerCapacity and part:getContainerCapacity() > 0 then
					part:setContainerContentAmount(part:getContainerCapacity())
				end
				if part.getWheelIndex and part:getWheelIndex() >= 0 and v.setTireRemoved then
					v:setTireRemoved(part:getWheelIndex(), false)
				end
				changed[#changed + 1] = partId
			end
		end
	end
	return changed
end

local function runDebug(payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local v = findDozer(player)
	if not v then
		return { ok = false, error = "no CrawlerDozer nearby" }
	end
	local restored = nil
	if payload and payload.restoreModern then
		restored = restoreModernParts(v)
	end
	local gaveKey = nil
	if payload and payload.giveKey then
		local key = v:createVehicleKey()
		if key then
			player:getInventory():AddItem(key)
			gaveKey = key:getKeyId()
		else
			gaveKey = false
		end
	end
	local hidTires = nil
	if payload and payload.hideTireModels then
		hidTires = {}
		for _, partId in ipairs({
			"TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight",
		}) do
			local part = v:getPartById(partId)
			if part then
				part:setModelVisible("InflatedTirePlusWheel", false)
				hidTires[#hidTires + 1] = partId
			end
		end
	end
	local forcedBand = nil
	local forceVid = nil
	if v.getId then
		forceVid = v:getId()
	end
	CrawlerDozer._forceTrackBandById = CrawlerDozer._forceTrackBandById or {}
	-- Drop legacy global override if anything still sets it.
	CrawlerDozer._forceTrackBand = nil
	if payload and payload.forceBandClearAll then
		CrawlerDozer._forceTrackBandById = {}
		forcedBand = "cleared_all"
	elseif payload and payload.forceBand ~= nil and forceVid ~= nil then
		if payload.forceBand == false or payload.forceBand == "" then
			CrawlerDozer._forceTrackBandById[forceVid] = nil
			forcedBand = "cleared"
		elseif type(payload.forceBand) == "string" then
			forcedBand = payload.forceBand
			CrawlerDozer._forceTrackBandById[forceVid] = forcedBand
			for _, partId in ipairs({ "TrackLeft", "TrackRight" }) do
				local part = v:getPartById(partId)
				if part then
					part:setModelVisible("Default", true)
					print("[CrawlerDozer] forceBand " .. forcedBand .. " vid=" .. tostring(forceVid) .. " part=" .. partId)
					v:playPartAnim(part, forcedBand)
				end
			end
		end
	end
	-- Live-mutate VehicleScript.Model.rotate (non-wheel Y/Z are negated at render).
	-- Readback proves set landed; respawn after mutate to see new instances pick it up.
	local trackRotate = nil
	if payload and payload.trackRotate ~= nil then
		local rx = tonumber(payload.trackRotate.x) or 0
		local ry = tonumber(payload.trackRotate.y) or 0
		local rz = tonumber(payload.trackRotate.z) or 0
		trackRotate = { x = rx, y = ry, z = rz, parts = {} }
		for _, partId in ipairs({ "TrackLeft", "TrackRight" }) do
			local part = v:getPartById(partId)
			local sp = part and part:getScriptPart()
			local model = sp and sp:getModelById("Default")
			if not model and sp and sp:getModelCount() > 0 then
				model = sp:getModel(0)
			end
			local entry = { part = partId, model = model ~= nil, set = false }
			if model and model:getRotate() then
				model:getRotate():set(rx, ry, rz)
				local r = model:getRotate()
				entry.set = true
				entry.readback = { x = r:x(), y = r:y(), z = r:z() }
				part:setModelVisible("Default", true)
				v:playPartAnim(part, "Static")
			end
			trackRotate.parts[#trackRotate.parts + 1] = entry
		end
	end
	local consoleClosed = nil
	if payload and (payload.closeConsole or payload.wakePhysics or payload.nudge or payload.startEngine) then
		-- Command Console steals WASD; hide it so drive keys reach the vehicle.
		local cons = nil
		if UIManager and UIManager.getDebugConsole then
			cons = UIManager.getDebugConsole()
		end
		if not cons and UIManager then
			cons = UIManager.debugConsole
		end
		if not cons and UIDebugConsole then
			cons = UIDebugConsole.instance
		end
		if cons and cons.setVisible then
			cons:setVisible(false)
			consoleClosed = true
		end
	end
	local physics = nil
	if payload and payload.wakePhysics then
		if v.setPhysicsActive then
			v:setPhysicsActive(true)
		end
		physics = { woke = true, phys = v:isPhysicsActive() }
	end
	local started = nil
	if payload and payload.startEngine then
		v:setKeysInIgnition(true)
		if v.tryStartEngine then
			v:tryStartEngine(true)
		end
		started = { keys = v:isKeysInIgnition(), running = v:isEngineRunning() }
	end
	local cruise = nil
	if payload and payload.cruise ~= nil then
		local spd = tonumber(payload.cruise)
		if not spd or spd <= 0 then
			v:setRegulator(false)
			v:setRegulatorSpeed(0)
			cruise = { on = false }
		else
			if v.setPhysicsActive then
				v:setPhysicsActive(true)
			end
			v:setRegulatorSpeed(spd)
			v:setRegulator(true)
			if v.changeTransmission and TransmissionNumber then
				v:changeTransmission(TransmissionNumber.Speed1)
			end
			cruise = { on = true, speed = spd, letter = v:getTransmissionNumberLetter() }
		end
	end
	local nudged = nil
	if payload and payload.nudge then
		local force = tonumber(payload.nudge) or 2.0
		local fwd = Vector3f.new()
		v:getForwardVector(fwd)
		if v.setPhysicsActive then
			v:setPhysicsActive(true)
		end
		local speedBefore = v:getCurrentSpeedKmHour()
		local physBefore = v:isPhysicsActive()
		-- Same path as land-mine / jump impulses.
		v:applyImpulseGeneric(v:getX(), v:getY(), v:getZ(), fwd:x(), 0, fwd:z(), force)
		nudged = {
			force = force,
			fx = fwd:x(),
			fz = fwd:z(),
			speedBefore = speedBefore,
			physBefore = physBefore,
			physAfter = v:isPhysicsActive(),
		}
	end
	local out = diagnose(player, v)
	out.restored = restored
	out.forcedBand = forcedBand
	out.forceVid = forceVid
	out.gaveKey = gaveKey
	out.hidTires = hidTires
	out.trackRotate = trackRotate
	out.physics = physics
	out.started = started
	out.nudged = nudged
	out.cruise = cruise
	out.consoleClosed = consoleClosed
	if nudged then
		out.speedAfter = v:getCurrentSpeedKmHour()
	end
	return out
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
	-- Always driver seat for debug enter.
	local seat = 0
	if payload and payload.seat ~= nil then
		seat = tonumber(payload.seat) or 0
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
