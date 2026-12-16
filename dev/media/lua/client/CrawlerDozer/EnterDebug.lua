-- Debug hooks: CrawlerDozer.enter_debug / CrawlerDozer.force_enter
local function findDozer(player)
	local cell = getCell()
	if not cell then
		return nil
	end
	local best, bestD
	local hooked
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
		local w = CrawlerDozer.winchMod and CrawlerDozer.winchMod(v) or nil
		if w and w.state == CrawlerDozer.WINCH_STATE_HOOKED and w.targetAnchor then
			hooked = v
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
	return hooked or best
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
		seat0 = seatBits(0),
		driving = player:getVehicle() ~= nil,
		inVehicle = player:getVehicle() and player:getVehicle():getScript():getName() or "nil",
		engineRunning = v:isEngineRunning(),
		speed = v:getCurrentSpeedKmHour(),
		steering = v.getCurrentSteering and v:getCurrentSteering() or nil,
		steerNorm = CrawlerDozer.steeringNorm and CrawlerDozer.steeringNorm(v) or nil,
		scriptSteeringClamp = (function()
			local script = v.getScript and v:getScript()
			if not script or not script.getSteeringClamp then
				return nil
			end
			local maxSpd = script.maxSpeed or 7
			return {
				atRest = script:getSteeringClamp(0),
				atMax = script:getSteeringClamp(maxSpd),
				maxSpeed = maxSpd,
			}
		end)(),
		trackRates = (function()
			if not CrawlerDozer.trackRatesKmh then
				return nil
			end
			local left, right = CrawlerDozer.trackRatesKmh(v)
			return { left = left, right = right }
		end)(),
		roadMaterial = CrawlerDozer.roadMaterial and CrawlerDozer.roadMaterial(v) or nil,
		surfaceBucket = CrawlerDozer.surfaceBucket and CrawlerDozer.surfaceBucket(v) or nil,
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
	local v = player:getVehicle()
	if v and (not v:getScript() or v:getScript():getName() ~= "CrawlerDozer") then
		v = nil
	end
	if not v then
		v = findDozer(player)
	end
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
			for _, partId in ipairs({ "TrackLeft", "TrackRight", "SprocketLeft", "SprocketRight" }) do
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
	local stopped = nil
	if payload and payload.stopEngine then
		if v.shutOff then
			v:shutOff()
		end
		stopped = { keys = v:isKeysInIgnition(), running = v:isEngineRunning() }
	end
	local soundDiag = nil
	if payload and payload.soundDiag then
		local emitter = v.getEmitter and v:getEmitter() or nil
		local name = CrawlerDozer.SOUND_ENGINE_LOOP
		soundDiag = {
			engineRunning = v:isEngineRunning(),
			hasEmitter = emitter ~= nil,
			engineLoopPlaying = emitter and emitter.isPlaying and emitter:isPlaying(name) or false,
			engineLoopName = name,
		}
	end
	local setSteering = nil
	if payload and payload.setSteering ~= nil and v.setCurrentSteering then
		local s = tonumber(payload.setSteering) or 0
		v:setCurrentSteering(s)
		setSteering = v:getCurrentSteering()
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
	out.stopped = stopped
	out.soundDiag = soundDiag
	out.setSteering = setSteering
	out.nudged = nudged
	out.cruise = cruise
	out.consoleClosed = consoleClosed
	out.winch = (function()
		local w = CrawlerDozer.winchMod and CrawlerDozer.winchMod(v) or nil
		if not w then
			return { missing = true }
		end
		local fair = CrawlerDozer.winchFairleadWorld and CrawlerDozer.winchFairleadWorld(v) or nil
		local trailer = v:getAttachmentWorldPos("trailer", Vector3f.new())
		local fairAtt = v:getAttachmentWorldPos("winchfairlead", Vector3f.new())
		local target = w.targetVehicleId and getVehicleById(w.targetVehicleId) or nil
		local hitch = nil
		if target and w.targetAttachment and target.getAttachmentWorldPos then
			hitch = target:getAttachmentWorldPos(w.targetAttachment, Vector3f.new())
		end
		local dist = nil
		if fair and hitch then
			dist = CrawlerDozer.winchDistXY(fair:x(), fair:y(), hitch:x(), hitch:y())
		end
		local script = v:getScript()
		local attNames = {}
		if script and script.getAttachmentCount then
			for i = 0, script:getAttachmentCount() - 1 do
				local a = script:getAttachment(i)
				if a and a.getId then
					attNames[#attNames + 1] = a:getId()
				end
			end
		end
		local anchor = w.targetAnchor
		local anchorDist = nil
		if fair and anchor then
			anchorDist = CrawlerDozer.winchDistXY(fair:x(), fair:y(), anchor.x + 0.5, anchor.y + 0.5)
		end
		return {
			state = w.state,
			reeling = w.reeling == true,
			carrierId = w.carrierId,
			targetVehicleId = w.targetVehicleId,
			targetAttachment = w.targetAttachment,
			targetAnchor = anchor,
			engineCut = w.engineCut,
			cableLength = w.cableLength,
			dist = dist or anchorDist,
			fair = fair and { x = fair:x(), y = fair:y(), z = fair:z() } or nil,
			fairAtt = fairAtt and { x = fairAtt:x(), y = fairAtt:y(), z = fairAtt:z() } or nil,
			trailerAtt = trailer and { x = trailer:x(), y = trailer:y(), z = trailer:z() } or nil,
			targetOk = target ~= nil or anchor ~= nil,
			targetPhys = target and target.isPhysicsActive and target:isPhysicsActive() or nil,
			targetStatic = target and target.isStatic or nil,
			engine = v:isEngineRunning(),
			isDriver = v:isDriver(player),
			localPhys = v.isLocalPhysicSim and v:isLocalPhysicSim() or nil,
			physActive = v.isPhysicsActive and v:isPhysicsActive() or nil,
			attachments = attNames,
		}
	end)()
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

local function runDumpErrors(_payload)
	local count = 0
	if getLuaDebuggerErrorCount then
		count = getLuaDebuggerErrorCount() or 0
	end
	local lines = {}
	if getLuaDebuggerErrors then
		local errors = getLuaDebuggerErrors()
		if errors and errors.size then
			for i = 0, errors:size() - 1 do
				lines[#lines + 1] = tostring(errors:get(i))
			end
		end
	end
	for i = 1, #lines do
		print("[CrawlerDozer] LUA_ERR " .. i .. ": " .. lines[i])
	end
	print("[CrawlerDozer] LUA_ERR count=" .. tostring(count))
	return { ok = true, count = count, errors = lines }
end

local function runToggleBlade(payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no_player" }
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return { ok = false, error = "not_driving_dozer" }
	end
	local height
	if payload and payload.bladeHeight ~= nil then
		height = CrawlerDozer.normalizeBladeHeight(payload.bladeHeight)
	else
		local dir = payload and payload.dir
		local cur = CrawlerDozer.bladeHeight(vehicle)
		if dir == "raise" then
			height = CrawlerDozer.raisedBladeHeight(cur)
		else
			-- Default Lower one step (MCP staging / carousel).
			height = CrawlerDozer.loweredBladeHeight(cur)
		end
	end
	if not height then
		return {
			ok = true,
			noop = true,
			bladeHeight = CrawlerDozer.bladeHeight(vehicle),
			dir = payload and payload.dir or "lower",
		}
	end
	CrawlerDozer.setBladeHeight(vehicle, height)
	if payload and payload.angle ~= nil and CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.setAngle then
		CrawlerDozer.BladeAnim.setAngle(vehicle, tonumber(payload.angle) or 0)
	elseif CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.setTarget then
		local instant = payload and payload.instant == true
		CrawlerDozer.BladeAnim.setTarget(vehicle, height, instant)
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "setBlade", {
			vehicle = vehicle:getId(),
			bladeHeight = height,
		})
	elseif isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
	local angle = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle(vehicle) or nil
	local activeModelId = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getActiveModelId(vehicle) or CrawlerDozer.BLADE_MODEL
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	local model = part and part:getScriptPart() and part:getScriptPart():getModelById(activeModelId)
	local ox, oy, oz, rx, ry, rz
	if model then
		local off = model:getOffset()
		local rot = model:getRotate()
		ox, oy, oz = off:x(), off:y(), off:z()
		rx, ry, rz = rot:x(), rot:y(), rot:z()
	end
	print(string.format(
		"[CrawlerDozer] toggle_blade height=%s angle=%s model=%s fullyDig=%s off=%.3f,%.3f,%.3f rot=%.1f,%.1f,%.1f",
		tostring(height), tostring(angle), tostring(activeModelId), tostring(CrawlerDozer.bladeFullyDig(vehicle)),
		ox or -1, oy or -1, oz or -1, rx or -1, ry or -1, rz or -1
	))
	return {
		ok = true,
		bladeHeight = height,
		angle = angle,
		activeModel = activeModelId,
		fullyDig = CrawlerDozer.bladeFullyDig(vehicle),
		offset = { x = ox, y = oy, z = oz },
		rotate = { x = rx, y = ry, z = rz },
		hasPart = part ~= nil,
		hasModel = model ~= nil,
	}
end

-- Vehicle Editor: Passengers → FrontLeft → inside (dummy char visible).
local function runShowDriverSeat(_payload)
	if not isDebugEnabled or not isDebugEnabled() then
		return { ok = false, error = "debug not enabled" }
	end
	if type(showVehicleEditor) ~= "function" or type(EditVehicleState_InitUI) ~= "function" then
		return { ok = false, error = "vehicle editor unavailable" }
	end
	local scriptName = "Base.CrawlerDozer"
	local player = getPlayer()
	if player and player:getVehicle() then
		local v = player:getVehicle()
		if v:getScript() and v:getScript():getName() == "CrawlerDozer" then
			scriptName = v:getScript():getFullName()
		end
	end
	local prevInit = EditVehicleState_InitUI
	function EditVehicleState_InitUI()
		prevInit()
		local UI = EditVehicleState_UI
		if not UI or not UI.editUI or not UI.editUI.passenger then
			return
		end
		-- Passengers mode: EditPassenger:toUI selects FrontLeft + inside (shows dummy).
		local combo = UI.editCombo
		if combo then
			combo.selected = 5 -- chassis, area, attachment, part, passengers
		end
		UI:setEditUI(UI.editUI.passenger)
	end
	showVehicleEditor(scriptName)
	return { ok = true, script = scriptName, note = "MCP bridge pauses until you exit Vehicle Editor" }
end

-- Poster / screenshot outfit: jeans + lumberjack + high-vis + hard hat.
local function runDressPosterDriver(_payload)
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local inv = player:getInventory()
	local worn = {}
	local function wearType(fullType, textureChoice)
		local it = inv:AddItem(fullType)
		if not it then
			return false
		end
		if textureChoice ~= nil and it.getVisual and it:getVisual() and it:getVisual().setTextureChoice then
			it:getVisual():setTextureChoice(textureChoice)
			if it.synchWithVisual then
				it:synchWithVisual()
			end
		end
		local loc = it:getBodyLocation()
		player:setWornItem(loc, it)
		worn[#worn + 1] = { item = fullType, loc = tostring(loc) }
		return true
	end
	-- Clear t-shirt / shirt so lumberjack is the visible torso layer.
	local wornItems = player:getWornItems()
	if wornItems then
		for i = wornItems:size() - 1, 0, -1 do
			local entry = wornItems:get(i)
			local it = entry and (entry.getItem and entry:getItem() or entry)
			if it and it.getFullType then
				local ft = it:getFullType() or ""
				if ft:find("Tshirt", 1, true) or ft:find("Shirt_", 1, true) then
					player:setWornItem(it:getBodyLocation(), nil)
				end
			end
		end
	end
	wearType("Base.Trousers_Denim")
	wearType("Base.Shirt_Lumberjack", 3) -- red plaid (IconsForTexture index)
	wearType("Base.Vest_HighViz")
	wearType("Base.Hat_HardHat", 0) -- yellow hard hat
	if player.resetModelNextFrame then
		player:resetModelNextFrame()
	elseif player.resetModel then
		player:resetModel()
	end
	return { ok = true, worn = worn }
end

-- Clear trees/bushes on a square so the corridor reads as a cut through woods.
local function clearCorridorVegetation(sq)
	if not sq then
		return 0
	end
	local objs = sq:getObjects()
	if not objs then
		return 0
	end
	local remove = {}
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if obj then
			if instanceof(obj, "IsoTree") then
				remove[#remove + 1] = obj
			elseif obj.isBush and obj:isBush() then
				remove[#remove + 1] = obj
			end
		end
	end
	for i = 1, #remove do
		sq:transmitRemoveItemFromSquare(remove[i])
	end
	return #remove
end

-- Remove IsoTree in a radius (kills proximity-cutaway ghosts over the dozer).
-- payload: { x, y, z, radius, xlOnly, aheadOnly }
-- xlOnly: sprite name contains "XL" (vehicle FOV cutaway).
-- aheadOnly: only squares with x >= cx (east of center) — keep side forest.
local function runPosterClearTrees(payload)
	payload = payload or {}
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	local z = tonumber(payload.z) or 0
	local cx = math.floor(tonumber(payload.x) or player:getX())
	local cy = math.floor(tonumber(payload.y) or player:getY())
	local radius = math.floor(tonumber(payload.radius) or 2)
	local xlOnly = payload.xlOnly == true
	local aheadOnly = payload.aheadOnly == true
	local cleared = 0
	for x = cx - radius, cx + radius do
		if not aheadOnly or x >= cx then
			for y = cy - radius, cy + radius do
				local sq = cell:getGridSquare(x, y, z)
				if sq then
					if xlOnly then
						local objs = sq:getObjects()
						if objs then
							local remove = {}
							for i = 0, objs:size() - 1 do
								local obj = objs:get(i)
								if obj and instanceof(obj, "IsoTree") then
									local spr = obj:getSprite()
									local name = spr and spr:getName() or nil
									if name and string.find(name, "XL", 1, true) then
										remove[#remove + 1] = obj
									end
								end
							end
							for i = 1, #remove do
								sq:transmitRemoveItemFromSquare(remove[i])
								cleared = cleared + 1
							end
						end
					else
						cleared = cleared + clearCorridorVegetation(sq)
					end
				end
			end
		end
	end
	return {
		ok = true,
		x = cx,
		y = cy,
		z = z,
		radius = radius,
		xlOnly = xlOnly,
		aheadOnly = aheadOnly,
		cleared = cleared,
	}
end

-- Place a non-XL IsoTree for poster staging (trunk ahead of blade; canopy over dozer).
-- payload: { x, y, z, sprite } — defaults to JUMBO holly (not XL — stays opaque in vehicle FOV).
-- Omit x/y to place 1 tile ahead of the nearest dozer blade attachment.
local function runPosterPlaceTree(payload)
	payload = payload or {}
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	local z = tonumber(payload.z) or 0
	local x = payload.x ~= nil and math.floor(tonumber(payload.x)) or nil
	local y = payload.y ~= nil and math.floor(tonumber(payload.y)) or nil
	local bladeInfo = nil
	if x == nil or y == nil then
		local vehicle = player:getVehicle()
		if not vehicle or not string.find(tostring(vehicle:getScriptName() or ""), "CrawlerDozer", 1, true) then
			local best, bestD
			local vehicles = getCell():getVehicles()
			if vehicles then
				for i = 0, vehicles:size() - 1 do
					local v = vehicles:get(i)
					if v and string.find(tostring(v:getScriptName() or ""), "CrawlerDozer", 1, true) then
						local dx = v:getX() - player:getX()
						local dy = v:getY() - player:getY()
						local d = dx * dx + dy * dy
						if not bestD or d < bestD then
							best, bestD = v, d
						end
					end
				end
			end
			vehicle = best
		end
		if not vehicle then
			return { ok = false, error = "no dozer for blade place" }
		end
		local bladePos = vehicle:getAttachmentWorldPos("blade", Vector3f.new())
		if not bladePos then
			return { ok = false, error = "no blade attachment" }
		end
		local fx, fy = 1, 0
		local forward = vehicle:getForwardVector(Vector3f.new())
		if forward then
			fx, fy = forward:x(), forward:z()
			local len = math.sqrt(fx * fx + fy * fy)
			if len > 0.001 then
				fx, fy = fx / len, fy / len
			end
		end
		-- Trunk just past blade tip so the JUMBO canopy hangs back over the hull.
		x = math.floor(bladePos:x() + fx * 1.1)
		y = math.floor(bladePos:y() + fy * 1.1)
		bladeInfo = {
			bx = bladePos:x(),
			by = bladePos:y(),
			fx = fx,
			fy = fy,
			vx = vehicle:getX(),
			vy = vehicle:getY(),
		}
	end
	local sprite = payload.sprite or "e_americanlindenJUMBO_1_0"
	local spr = getSprite(sprite)
	local sq = cell:getGridSquare(x, y, z)
	if not sq then
		return { ok = false, error = "no square", x = x, y = y, z = z }
	end
	-- Clear any existing tree on the square first.
	clearCorridorVegetation(sq)
	local tree = spr and IsoTree.new(sq, spr) or IsoTree.new(sq, sprite)
	if not tree then
		return { ok = false, error = "IsoTree.new failed", sprite = sprite }
	end
	sq:AddTileObject(tree)
	-- NatureTrees / ErosionObj (deciduous): base is always *_0 (noSeasonBase), foliage is a
	-- seasonal child sprite *_2..*_5 attached via IsoSprite:newInstance — NOT the cutaway
	-- treetop *_6 (that sheet is looked up by IsoTreeJumbo when transparent).
	local childName = payload.child
	local attached = 0
	local attachHow = nil
	local base, idx = string.match(sprite, "^(.-_)(%d+)$")
	local isJumboXl = string.find(sprite, "JUMBOXL", 1, true) or string.find(sprite, "JUMBOXXL", 1, true)
	if not childName and base and idx == "0" and isJumboXl then
		-- Match autumn-leaning display seasons used by nearby worldgen trees (child keys 3/4 → _4/_5).
		childName = base .. "4"
	end
	if childName and childName ~= "" then
		local childSpr = getSprite(childName)
		if childSpr then
			-- ErosionObj.setStageObject: attachedAnimSprite.clear() then add(sprite.newInstance()).
			-- Prefer public addAttachedAnimSprite (wraps IsoSpriteInstance.get / newInstance).
			local list = tree:getAttachedAnimSprite()
			if list ~= nil then
				list:clear()
			end
			tree:addAttachedAnimSprite(childSpr)
			attachHow = "addAttachedAnimSprite"
			attached = tree:getAttachedAnimSpriteCount()
		end
	end
	-- Do not assign private Java fields (fadeAlpha/cutawayAlpha/renderFlag) — Lua tableSet throws.
	return {
		ok = true,
		x = x,
		y = y,
		z = z,
		sprite = sprite,
		child = childName,
		attached = attached,
		attachHow = attachHow,
		size = tree.getSize and tree:getSize() or nil,
		blade = bladeInfo,
		hasSprite = spr ~= nil,
	}
end

-- Spawn IsoDeadBody corpses on / just ahead of the blade strip for corpse-plow GIFs.
-- Uses vanilla createRandomDeadBody (Kill leaves dead IsoZombies, not IsoDeadBody).
local function runPosterSpawnCorpses(payload)
	payload = payload or {}
	local player = getPlayer()
	local cell = getCell()
	if not player or not cell then
		return { ok = false, error = "no player/cell" }
	end
	local vehicle = player:getVehicle()
	if not vehicle or not string.find(tostring(vehicle:getScriptName() or ""), "CrawlerDozer", 1, true) then
		return { ok = false, error = "not in dozer" }
	end
	local bladePos = vehicle:getAttachmentWorldPos("blade", Vector3f.new())
	if not bladePos then
		return { ok = false, error = "no blade attachment" }
	end
	local fx, fy = 1, 0
	local forward = vehicle:getForwardVector(Vector3f.new())
	if forward then
		fx, fy = forward:x(), forward:z()
		local len = math.sqrt(fx * fx + fy * fy)
		if len > 0.001 then
			fx, fy = fx / len, fy / len
		end
	end
	local lx, ly = -fy, fx
	local count = math.max(1, math.min(20, math.floor(tonumber(payload.count) or 8)))
	local blood = math.max(0, math.min(20, math.floor(tonumber(payload.blood) or 8)))
	local z = math.floor(tonumber(payload.z) or 0)
	local ahead0 = tonumber(payload.ahead) or 2.8
	local placed = {}
	for i = 1, count do
		-- Spread a strip ahead of the blade (default ~2.8–4.0 so the dozer can get rolling first).
		local ahead = ahead0 + ((i - 1) % 4) * 0.4
		local side = (((i - 1) % 5) - 2) * 0.45
		local wx = bladePos:x() + fx * ahead + lx * side
		local wy = bladePos:y() + fy * ahead + ly * side
		local sq = cell:getGridSquare(math.floor(wx), math.floor(wy), z)
		if sq and createRandomDeadBody then
			local body = createRandomDeadBody(sq, blood)
			if body then
				if body.setX and body.setY then
					body:setX(wx)
					body:setY(wy)
				end
				placed[#placed + 1] = { x = wx, y = wy }
			end
		end
	end
	return {
		ok = true,
		count = #placed,
		blade = { x = bladePos:x(), y = bladePos:y(), fx = fx, fy = fy },
		bodies = placed,
	}
end

-- Probe IsoTree on a square: sprite + attached child names (compare to worldgen trees).
local function runPosterTreeProbe(payload)
	payload = payload or {}
	local cell = getCell()
	local player = getPlayer()
	if not cell or not player then
		return { ok = false, error = "no cell/player" }
	end
	local x = math.floor(tonumber(payload.x) or player:getX())
	local y = math.floor(tonumber(payload.y) or player:getY())
	local z = math.floor(tonumber(payload.z) or 0)
	local radius = math.floor(tonumber(payload.radius) or 0)
	local trees = {}
	for tx = x - radius, x + radius do
		for ty = y - radius, y + radius do
			local sq = cell:getGridSquare(tx, ty, z)
			local objs = sq and sq:getObjects()
			if objs then
				for i = 0, objs:size() - 1 do
					local obj = objs:get(i)
					if obj and instanceof(obj, "IsoTree") then
						local spr = obj:getSprite()
						local attached = {}
						local list = obj:getAttachedAnimSprite()
						if list then
							for j = 0, list:size() - 1 do
								local inst = list:get(j)
								local ps = inst and (inst.getParentSprite and inst:getParentSprite() or inst.parentSprite)
								attached[#attached + 1] = ps and ps:getName() or tostring(inst)
							end
						end
						trees[#trees + 1] = {
							x = tx,
							y = ty,
							sprite = spr and spr:getName() or nil,
							size = obj.getSize and obj:getSize() or nil,
							attached = attached,
							name = obj.getName and obj:getName() or nil,
						}
					end
				end
			end
		end
	end
	return { ok = true, x = x, y = y, z = z, trees = trees }
end

-- Restore natural grass floor on squares (undo dirt past the blade).
-- payload: { x, y, z, length, width, dx, dy, sprite }
local function runPosterRestoreFloor(payload)
	payload = payload or {}
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	local z = tonumber(payload.z) or 0
	local sx = tonumber(payload.x) or math.floor(player:getX())
	local sy = tonumber(payload.y) or math.floor(player:getY())
	local length = math.floor(tonumber(payload.length) or 1)
	local width = math.floor(tonumber(payload.width) or 3)
	local dx = tonumber(payload.dx) or 1
	local dy = tonumber(payload.dy) or 0
	if dx ~= 0 then
		dx = dx > 0 and 1 or -1
	end
	if dy ~= 0 then
		dy = dy > 0 and 1 or -1
	end
	local spriteName = payload.sprite or "blends_natural_01_21"
	local spr = getSprite(spriteName)
	if not spr then
		return { ok = false, error = "no sprite", sprite = spriteName }
	end
	local halfLo = -math.floor((width - 1) / 2)
	local halfHi = math.ceil((width - 1) / 2)
	local restored = 0
	for i = 0, length - 1 do
		local cx = sx + i * dx
		local cy = sy + i * dy
		for w = halfLo, halfHi do
			local ox = cx + w * (-dy)
			local oy = cy + w * dx
			local sq = cell:getGridSquare(ox, oy, z)
			local floor = sq and sq:getFloor()
			if floor then
				floor:setSprite(spr)
				local md = floor:getModData()
				if md then
					md.pouredFloor = nil
				end
				sq:RecalcProperties()
				sq:DirtySlice()
				restored = restored + 1
			end
		end
	end
	return {
		ok = true,
		start = { x = sx, y = sy, z = z },
		length = length,
		width = width,
		sprite = spriteName,
		restored = restored,
	}
end

-- Poster staging: scrape a diagonal dirt corridor through woods (clears trees on-path).
-- payload: { x, y, z, length, width, dx, dy } — start at player if x/y omitted.
local function runPosterScrape(payload)
	payload = payload or {}
	local player = getPlayer()
	if not player then
		return { ok = false, error = "no player" }
	end
	if not CrawlerDozer.Server or not CrawlerDozer.Server.scrapeSquare then
		return { ok = false, error = "scrapeSquare unavailable" }
	end
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	local z = tonumber(payload.z) or 0
	local sx = tonumber(payload.x) or math.floor(player:getX())
	local sy = tonumber(payload.y) or math.floor(player:getY())
	local length = math.floor(tonumber(payload.length) or 28)
	local width = math.floor(tonumber(payload.width) or 3)
	local dx = tonumber(payload.dx) or 1
	local dy = tonumber(payload.dy) or 1
	if dx ~= 0 then
		dx = dx > 0 and 1 or -1
	end
	if dy ~= 0 then
		dy = dy > 0 and 1 or -1
	end
	local scraped = 0
	local cleared = 0
	local keepTrees = payload.keepTrees == true
	-- Exact tile count: width=2 → 2 tiles (not floor(w/2) which made 3).
	local halfLo = -math.floor((width - 1) / 2)
	local halfHi = math.ceil((width - 1) / 2)
	for i = 0, length - 1 do
		local cx = sx + i * dx
		local cy = sy + i * dy
		for w = halfLo, halfHi do
			-- Perpendicular offset for corridor width.
			local ox = cx + w * (-dy)
			local oy = cy + w * dx
			local sq = cell:getGridSquare(ox, oy, z)
			if sq then
				if not keepTrees then
					cleared = cleared + clearCorridorVegetation(sq)
				end
				CrawlerDozer.Server.scrapeSquare(sq)
				scraped = scraped + 1
			end
		end
	end
	return {
		ok = true,
		start = { x = sx, y = sy, z = z },
		finish = { x = sx + (length - 1) * dx, y = sy + (length - 1) * dy, z = z },
		length = length,
		width = width,
		scraped = scraped,
		cleared = cleared,
	}
end

-- Road Builder lineup staging: gravel road -> loaded dump truck -> worker ->
-- scraped dirt -> dozer. Vehicles are spawned first through PzDevMcp so they
-- receive fresh keys and full fuel tanks.
local function runLineupStage(payload)
	payload = payload or {}
	local player = getPlayer()
	local cell = getCell()
	if not player or not cell then
		return { ok = false, error = "no player/cell" }
	end
	if not CrawlerDozer.Server or not CrawlerDozer.Server.scrapeSquare then
		return { ok = false, error = "scrapeSquare unavailable" }
	end

	local cx = math.floor(tonumber(payload.cx or payload.x) or player:getX())
	local cy = math.floor(tonumber(payload.cy or payload.y) or player:getY())
	local z = math.floor(tonumber(payload.z) or player:getZ())
	local DumpTruck = require("DumpTruck/DumpTruckGravel")
	local DumpTruckOverlays = require("DumpTruck/DumpTruckOverlays")
	local gravel = {
		bag = "Base.Gravelbag",
		sprite = "blends_street_01_55",
		floorType = "gravel",
	}

	local dumpTruck, dozer
	local vehicles = cell:getVehicles()
	if vehicles then
		local function consider(vehicle)
			local script = vehicle and vehicle:getScript() or nil
			local scriptName = script and tostring(script:getName() or "") or ""
			if scriptName == "DumpTruck" then
				dumpTruck = vehicle
			elseif scriptName == "CrawlerDozer" then
				dozer = vehicle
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
	end

	-- Clear only the road and sightline; preserve the woods framing both sides.
	local cleared = 0
	for x = cx - 16, cx + 7 do
		for y = cy - 1, cy + 1 do
			local sq = cell:getGridSquare(x, y, z)
			if sq then
				cleared = cleared + clearCorridorVegetation(sq)
			end
		end
	end
	for x = cx - 16, cx + 12 do
		for y = cy - 2, cy + 8 do
			local sq = cell:getGridSquare(x, y, z)
			if sq then
				cleared = cleared + clearCorridorVegetation(sq)
			end
		end
	end
	if payload.prepareOnly == true then
		return {
			ok = true,
			action = "lineup_prepare",
			center = { x = cx, y = cy, z = z },
			cleared = cleared,
		}
	end
	if not dumpTruck or not dozer then
		return {
			ok = false,
			error = "spawn Base.DumpTruck and Base.CrawlerDozer before lineup_stage",
			hasDumpTruck = dumpTruck ~= nil,
			hasDozer = dozer ~= nil,
			cleared = cleared,
		}
	end

	-- Match the preset-site drive prep: remove natural floor/grass objects and
	-- removable/cuttable attached sprites before gravel replaces the ground.
	local function spriteHasMowFlag(sprite)
		if not sprite then
			return false
		end
		local props = sprite:getProperties()
		return props and (props:has(IsoFlagType.canBeRemoved) or props:has(IsoFlagType.canBeCut)) or false
	end
	local function isMowClutter(name)
		return name and (
			string.sub(name, 1, 16) == "blends_natural_"
			or string.sub(name, 1, 14) == "d_floorleaves_"
			or string.sub(name, 1, 9) == "d_plants_"
			or string.sub(name, 1, 11) == "e_newgrass_"
			or string.sub(name, 1, 19) == "vegetation_foliage_"
		)
	end
	local function mowSquare(sq)
		local removed = 0
		local objs = sq and sq:getObjects() or nil
		if not objs then
			return removed
		end
		for i = objs:size() - 1, 0, -1 do
			local obj = objs:get(i)
			local attached = obj:getAttachedAnimSprite()
			if attached then
				for a = attached:size() - 1, 0, -1 do
					local parent = attached:get(a):getParentSprite()
					local name = parent and parent:getName() or nil
					if spriteHasMowFlag(parent) or isMowClutter(name) then
						obj:RemoveAttachedAnim(a)
						removed = removed + 1
					end
				end
			end
			local sprite = obj:getSprite()
			local name = sprite and sprite:getName() or nil
			if spriteHasMowFlag(sprite) or isMowClutter(name) then
				if sq.transmitRemoveItemFromSquare then
					sq:transmitRemoveItemFromSquare(obj)
				else
					sq:RemoveTileObject(obj)
				end
				removed = removed + 1
			end
		end
		return removed
	end
	local function restoreNatural(sq)
		local floor = sq and sq:getFloor() or nil
		local sprite = getSprite("blends_natural_01_21")
		if not floor or not sprite then
			return false
		end
		floor:RemoveAttachedAnims()
		floor:setSprite(sprite)
		local md = floor:getModData()
		if md then
			md.pouredFloor = nil
			md.shovelled = nil
		end
		sq:RecalcProperties()
		sq:DirtySlice()
		return true
	end

	-- Keep untouched ground beyond the dozer blade. The former gravel section
	-- under/forward of the dump truck is scraped to dirt below.
	local restored = 0
	for y = cy - 1, cy + 1 do
		if restoreNatural(cell:getGridSquare(cx + 7, y, z)) then
			restored = restored + 1
		end
	end

	local gravelTiles = 0
	local mowed = 0
	local columns = {}
	local bandSet = {}
	for x = cx - 16, cx - 7 do
		local column = {}
		for y = cy - 1, cy + 1 do
			local sq = cell:getGridSquare(x, y, z)
			if sq then
				mowed = mowed + mowSquare(sq)
				DumpTruck.placeRoadFloorOnSquare(gravel, sq)
				gravelTiles = gravelTiles + 1
				column[#column + 1] = sq
				bandSet[x .. "," .. y .. "," .. z] = true
			end
		end
		columns[#columns + 1] = column
	end
	for i = 1, #columns do
		if #columns[i] >= 2 then
			DumpTruckOverlays.smoothRoad(columns[i], bandSet)
		end
	end

	local dirtTiles = 0
	local dirtColumns = {}
	local dirtBandSet = {}
	for x = cx - 6, cx + 6 do
		local column = {}
		for y = cy - 1, cy + 1 do
			local sq = cell:getGridSquare(x, y, z)
			if sq then
				CrawlerDozer.Server.scrapeSquare(sq)
				dirtTiles = dirtTiles + 1
				column[#column + 1] = sq
				dirtBandSet[x .. "," .. y .. "," .. z] = true
			end
		end
		dirtColumns[#dirtColumns + 1] = column
	end
	for i = 1, #dirtColumns do
		if #dirtColumns[i] >= 2 then
			DumpTruckOverlays.smoothRoad(dirtColumns[i], dirtBandSet)
		end
	end

	local bedPart = dumpTruck:getPartById("TruckBed")
	local bed = bedPart and bedPart:getItemContainer() or nil
	local gravelBags = 0
	if bed then
		bed:removeAllItems()
		local maxBags = math.floor((tonumber(bed:getCapacity()) or 0) / 2.0)
		for _ = 1, maxBags do
			if bed:AddItem("Base.Gravelbag") then
				gravelBags = gravelBags + 1
			end
		end
		if DumpTruck_part and DumpTruck_part.SetBedRaised then
			DumpTruck_part.SetBedRaised(dumpTruck, false, true)
		end
		if DumpTruck_part and DumpTruck_part.Update and DumpTruck_part.Update.TruckBedDumpTruck then
			DumpTruck_part.Update.TruckBedDumpTruck(dumpTruck, bedPart)
		end
	end

	CrawlerDozer.setBladeHeight(dozer, CrawlerDozer.BLADE_HEIGHT_GROUND)
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.setTarget then
		CrawlerDozer.BladeAnim.setTarget(dozer, CrawlerDozer.BLADE_HEIGHT_GROUND, true)
	end

	local dressed = runDressPosterDriver({})
	local inv = player:getInventory()
	local boots = inv:AddItem("Base.Shoes_WorkBoots")
	if boots then
		player:setWornItem(boots:getBodyLocation(), boots)
	end
	local shovel = inv:AddItem("Base.Shovel")
	if shovel then
		player:setPrimaryHandItem(shovel)
		player:setSecondaryHandItem(nil)
	end
	player:setX(cx)
	player:setY(cy + 0.6)
	player:setZ(z)
	player:setDir(IsoDirections.SE)
	if player.resetModelNextFrame then
		player:resetModelNextFrame()
	end

	return {
		ok = true,
		center = { x = cx, y = cy, z = z },
		cleared = cleared,
		restored = restored,
		mowed = mowed,
		gravelTiles = gravelTiles,
		smoothedColumns = #columns,
		dirtTiles = dirtTiles,
		smoothedDirtColumns = #dirtColumns,
		gravelBags = gravelBags,
		dumpTruck = dumpTruck:getId(),
		dozer = dozer:getId(),
		bladeHeight = CrawlerDozer.bladeHeight(dozer),
		dressed = dressed and dressed.ok == true,
		boots = boots ~= nil,
		shovel = shovel ~= nil,
	}
end

-- Standalone (own local scope) — winch_anchor_test is near Kahlua's 200-local limit.
local function runRestoreScreens(payload)
	local cell = getCell()
	if not cell then
		return { ok = false, error = "no cell" }
	end
	payload = payload or {}
	local x1 = math.floor(tonumber(payload.x1) or 13586)
	local y1 = math.floor(tonumber(payload.y1) or 1531)
	local x2 = math.floor(tonumber(payload.x2) or 13598)
	local y2 = math.floor(tonumber(payload.y2) or 1531)
	local z = math.floor(tonumber(payload.z) or 0)
	local spriteName = payload.sprite or "location_shop_mall_01_19"
	local placed, skipped = {}, {}
	local xmin, xmax = math.min(x1, x2), math.max(x1, x2)
	local ymin, ymax = math.min(y1, y2), math.max(y1, y2)
	for x = xmin, xmax do
		for y = ymin, ymax do
			local sq = cell:getGridSquare(x, y, z)
			if sq then
				local hasWindow = false
				local hasScreen = CrawlerDozer.winchSecurityScreenOnSquare
					and CrawlerDozer.winchSecurityScreenOnSquare(sq) ~= nil
				local objs = sq:getObjects()
				if objs then
					for i = 0, objs:size() - 1 do
						local o = objs:get(i)
						if instanceof(o, "IsoWindow") then
							hasWindow = true
							if o.isSmashed and o:isSmashed() and o.setSmashed then
								o:setSmashed(false)
							end
						end
					end
				end
				if hasScreen then
					skipped[#skipped + 1] = { x = x, y = y, z = z, reason = "has_screen" }
				elseif not hasWindow then
					skipped[#skipped + 1] = { x = x, y = y, z = z, reason = "no_window" }
				else
					local obj = IsoObject.getNew(sq, spriteName, nil, false)
					if not obj then
						skipped[#skipped + 1] = { x = x, y = y, z = z, reason = "getNew_failed" }
					else
						sq:AddTileObject(obj)
						if sq.transmitAddObjectToSquare then
							sq:transmitAddObjectToSquare(obj, -1)
						end
						local okScreen = CrawlerDozer.winchIsSecurityScreen
							and CrawlerDozer.winchIsSecurityScreen(obj)
						placed[#placed + 1] = {
							x = x,
							y = y,
							z = z,
							sprite = spriteName,
							isScreen = okScreen == true,
						}
					end
				end
			end
		end
	end
	return {
		ok = true,
		action = "restore_screens",
		sprite = spriteName,
		placed = placed,
		skipped = skipped,
		count = #placed,
	}
end

local function registerHooks()
	if PzDevMcpHooks and PzDevMcpHooks.register then
		PzDevMcpHooks.register("CrawlerDozer.enter_debug", runDebug)
		PzDevMcpHooks.register("CrawlerDozer.force_enter", runForce)
		PzDevMcpHooks.register("CrawlerDozer.force_exit", runExit)
		PzDevMcpHooks.register("CrawlerDozer.purge", runPurge)
		PzDevMcpHooks.register("CrawlerDozer.dump_errors", runDumpErrors)
		PzDevMcpHooks.register("CrawlerDozer.toggle_blade", runToggleBlade)
		PzDevMcpHooks.register("CrawlerDozer.lift_probe", function(_payload)
			local player = getPlayer()
			local vehicle = player and player:getVehicle() or nil
			if not CrawlerDozer.isDozer(vehicle) then
				vehicle = findDozer(player)
			end
			if not CrawlerDozer.BladeLift or not CrawlerDozer.BladeLift.probe then
				return { ok = false, error = "BladeLift.probe missing" }
			end
			return CrawlerDozer.BladeLift.probe(vehicle)
		end)
		PzDevMcpHooks.register("CrawlerDozer.lift_force", function(_payload)
			local player = getPlayer()
			local vehicle = player and player:getVehicle() or nil
			if not CrawlerDozer.isDozer(vehicle) then
				return { ok = false, error = "not_in_dozer" }
			end
			if not CrawlerDozer.BladeLift or not CrawlerDozer.BladeLift.forceOnce then
				return { ok = false, error = "BladeLift.forceOnce missing" }
			end
			return CrawlerDozer.BladeLift.forceOnce(vehicle)
		end)
		PzDevMcpHooks.register("CrawlerDozer.dress_poster_driver", runDressPosterDriver)
		PzDevMcpHooks.register("CrawlerDozer.lineup_stage", runLineupStage)
		PzDevMcpHooks.register("CrawlerDozer.poster_scrape", runPosterScrape)
		PzDevMcpHooks.register("CrawlerDozer.poster_clear_trees", runPosterClearTrees)
		PzDevMcpHooks.register("CrawlerDozer.poster_place_tree", runPosterPlaceTree)
		PzDevMcpHooks.register("CrawlerDozer.poster_spawn_corpses", runPosterSpawnCorpses)
		PzDevMcpHooks.register("CrawlerDozer.poster_tree_probe", runPosterTreeProbe)
		PzDevMcpHooks.register("CrawlerDozer.poster_restore_floor", runPosterRestoreFloor)
		PzDevMcpHooks.register("CrawlerDozer.poster_tree_opaque", function(payload)
			payload = payload or {}
			local on = payload.on ~= false
			local dbg = DebugOptions and DebugOptions.instance
			if not dbg then
				return { ok = false, error = "DebugOptions.instance missing" }
			end
			local results = {}
			-- ForceFullAlpha keeps fadeAlpha from dropping; Cutaway off kills stencil ghosts.
			local names = {
				"Terrain.RenderTiles.ForceFullAlpha",
				"Terrain.RenderTiles.Cutaway",
			}
			for _, name in ipairs(names) do
				local value = on
				if name:find("Cutaway", 1, true) then
					value = not on -- opaque mode → cutaway false
				end
				local opt = dbg.getOptionByName and dbg:getOptionByName(name)
				if opt and opt.setValue then
					opt:setValue(value)
					results[name] = opt:getValue()
				elseif dbg.setBoolean then
					dbg:setBoolean(name, value)
					results[name] = dbg.getBoolean and dbg:getBoolean(name)
				else
					results[name] = "unavailable"
				end
			end
			-- Only DebugOptions here. Do not poke private IsoTree fields from Lua
			-- (fadeAlpha/cutawayAlpha/renderFlag tableSet throws "attempted index of non-table").
			results.radius = math.floor(tonumber(payload.radius) or 0)
			return { ok = true, options = results }
		end)
		PzDevMcpHooks.register("CrawlerDozer.drag_probe", function(_payload)
			local player = getPlayer()
			local vehicle = player and player:getVehicle() or nil
			if not CrawlerDozer.isDozer(vehicle) then
				return { ok = false, error = "not_in_dozer" }
			end
			local localPhys = nil
			if vehicle.isLocalPhysicSim then
				localPhys = vehicle:isLocalPhysicSim() and true or false
			end
			local providerOk = CrawlerDozer.registerDozerImpulseProvider ~= nil
			local crawlKmh = CrawlerDozer.BLADE_CRAWL_KMH
			if crawlKmh < 0.1 then
				crawlKmh = 0.1
			end
			local crawlTiles = crawlKmh / 3.6
			local fwd = Vector3f.new()
			local vel = Vector3f.new()
			vehicle:getForwardVector(fwd)
			vehicle:getLinearVelocity(vel)
			local fx, fz = fwd:x(), fwd:z()
			local flen = math.sqrt(fx * fx + fz * fz)
			local vAlong = 0
			if flen >= 0.001 then
				fx, fz = fx / flen, fz / flen
				vAlong = vel:x() * fx + vel:z() * fz
			end
			local w = CrawlerDozer.winchMod(vehicle)
			local winchBypass = w
				and w.state == CrawlerDozer.WINCH_STATE_HOOKED
				and w.targetAnchor
				and w.reeling
			local engine = vehicle:isEngineRunning()
			local dig = CrawlerDozer.bladeDig(vehicle)
			local speedAlong = math.abs(vAlong)
			local strength = 0
			local active = false
			if engine and dig and not winchBypass and speedAlong > crawlTiles then
				local err = speedAlong - crawlTiles
				local mass = vehicle.getFudgedMass and vehicle:getFudgedMass() or vehicle:getMass()
				strength = err * mass * CrawlerDozer.BLADE_DRAG_GAIN
				local cap = mass * CrawlerDozer.BLADE_DRAG_MAX
				if strength > cap then
					strength = cap
				end
				active = strength >= 0.01
			end
			return {
				ok = true,
				bladeHeight = CrawlerDozer.bladeHeight(vehicle),
				bladeDig = dig,
				speedKmh = CrawlerDozer.forwardKmh(vehicle),
				engine = engine,
				localPhys = localPhys,
				driverIsLocal = player and player.isLocalPlayer and player:isLocalPlayer() or nil,
				crawlKmh = CrawlerDozer.BLADE_CRAWL_KMH,
				dragGain = CrawlerDozer.BLADE_DRAG_GAIN,
				dragMax = CrawlerDozer.BLADE_DRAG_MAX,
				impulseBound = CrawlerDozer._dozerImpulseBound == true,
				providerRegister = providerOk,
				dbg = {
					active = active,
					speedKmh = CrawlerDozer.forwardKmh(vehicle) or 0,
					vAlong = vAlong,
					crawlTiles = crawlTiles,
					strength = strength,
					localPhys = localPhys,
					winchBypass = winchBypass and true or false,
				},
			}
		end)
		PzDevMcpHooks.register("CrawlerDozer.fx_test", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			payload = payload or {}
			local x = math.floor(tonumber(payload.x) or player:getX())
			local y = math.floor(tonumber(payload.y) or player:getY())
			local z = math.floor(tonumber(payload.z) or player:getZ())
			if payload.screen == true then
				if not CrawlerDozer.Fx or not CrawlerDozer.Fx.startScreenRip then
					return { ok = false, error = "startScreenRip missing" }
				end
				local sprite = payload.sprite or "location_shop_mall_01_19"
				local toX = math.floor(tonumber(payload.toX) or (x))
				local toY = math.floor(tonumber(payload.toY) or (y - 1))
				local toZ = math.floor(tonumber(payload.toZ) or z)
				local spr = getSprite(sprite)
				local tex = spr and spr:getTextureForCurrentFrame(IsoDirections.N) or nil
				local meta = {
					hasSprite = spr ~= nil,
					hasTex = tex ~= nil,
					w = tex and tex:getWidth() or nil,
					h = tex and tex:getHeight() or nil,
					ox = tex and tex:getOffsetX() or nil,
					oy = tex and tex:getOffsetY() or nil,
					flyMs = CrawlerDozer.WINCH_SCREEN_FLY_MS,
				}
				CrawlerDozer.Fx.startScreenRip(sprite, x, y, z, toX, toY, toZ)
				return {
					ok = true,
					kind = "screen",
					sprite = sprite,
					from = { x = x, y = y, z = z },
					to = { x = toX, y = toY, z = toZ },
					meta = meta,
				}
			end
			if not CrawlerDozer.Fx or not CrawlerDozer.Fx.start then
				return { ok = false, error = "fx missing" }
			end
			CrawlerDozer.Fx.start("e_americanlindenJUMBO_1_0", x, y, z, 1, 0)
			return { ok = true, kind = "tree", x = x, y = y, z = z }
		end)
		-- Push-shudder calibration. {kick=, count=, ticks=} fires `count` alternating
		-- corner kicks on the nearest dozer and records peak hull deflection;
		-- {read=true} returns the last recording.
		PzDevMcpHooks.register("CrawlerDozer.shudder_probe", function(payload)
			payload = payload or {}
			if payload.read then
				return { ok = true, probe = CrawlerDozer._shudderProbe }
			end
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local vehicle = player:getVehicle() or findDozer(player)
			if not CrawlerDozer.isDozer(vehicle) then
				return { ok = false, error = "no_dozer" }
			end
			if not CrawlerDozer.pushShudderKick then
				return { ok = false, error = "pushShudderKick missing" }
			end
			if CrawlerDozer._shudderProbeTick then
				Events.OnTick.Remove(CrawlerDozer._shudderProbeTick)
			end
			-- Session-only overrides of the kick point (tiles forward / sideways).
			if tonumber(payload.nose) then
				CrawlerDozer.PUSH_SHUDDER_NOSE = tonumber(payload.nose)
			end
			if tonumber(payload.side) then
				CrawlerDozer.PUSH_SHUDDER_SIDE = tonumber(payload.side)
			end
			local kick = tonumber(payload.kick) or CrawlerDozer.PUSH_SHUDDER_KICK
			local count = tonumber(payload.count) or 1
			local ticks = tonumber(payload.ticks) or 90
			local function wrap(d)
				while d > 180 do
					d = d - 360
				end
				while d < -180 do
					d = d + 360
				end
				return d
			end
			local base = {
				x = vehicle:getX(), y = vehicle:getY(), z = vehicle:getZ(),
				ax = vehicle:getAngleX(), ay = vehicle:getAngleY(), az = vehicle:getAngleZ(),
			}
			local probe = {
				done = false, kick = kick, count = count, ticks = 0, kicks = 0,
				base = base, speedKmh = CrawlerDozer.forwardKmh(vehicle),
				driver = vehicle:getDriver() ~= nil,
				zMax = 0, zMin = 0, xyMax = 0, axMax = 0, ayMax = 0, azMax = 0, kmhMax = 0, kmhMin = 0,
			}
			CrawlerDozer._shudderProbe = probe
			local side = 1
			local nextKickMs = 0
			local function tick()
				local now = getTimestampMs()
				if probe.kicks < count and now >= nextKickMs then
					side = -side
					CrawlerDozer.pushShudderKick(vehicle, side, kick)
					probe.kicks = probe.kicks + 1
					nextKickMs = now + CrawlerDozer.PUSH_SHUDDER_MS
				end
				local dz = vehicle:getZ() - base.z
				if dz > probe.zMax then
					probe.zMax = dz
				end
				if dz < probe.zMin then
					probe.zMin = dz
				end
				local dx, dy = vehicle:getX() - base.x, vehicle:getY() - base.y
				probe.xyMax = math.max(probe.xyMax, math.sqrt(dx * dx + dy * dy))
				probe.axMax = math.max(probe.axMax, math.abs(wrap(vehicle:getAngleX() - base.ax)))
				probe.ayMax = math.max(probe.ayMax, math.abs(wrap(vehicle:getAngleY() - base.ay)))
				probe.azMax = math.max(probe.azMax, math.abs(wrap(vehicle:getAngleZ() - base.az)))
				local kmh = CrawlerDozer.forwardKmh(vehicle)
				probe.kmhMax = math.max(probe.kmhMax, kmh)
				probe.kmhMin = math.min(probe.kmhMin, kmh)
				probe.ticks = probe.ticks + 1
				if probe.ticks >= ticks then
					probe.done = true
					probe.endDz = dz
					probe.endXy = math.sqrt(dx * dx + dy * dy)
					Events.OnTick.Remove(tick)
					CrawlerDozer._shudderProbeTick = nil
				end
			end
			CrawlerDozer._shudderProbeTick = tick
			Events.OnTick.Add(tick)
			return { ok = true, kick = kick, count = count, ticks = ticks }
		end)
		PzDevMcpHooks.register("CrawlerDozer.show_driver_seat", runShowDriverSeat)
		PzDevMcpHooks.register("CrawlerDozer.reload_vehicles", function(_payload)
			reloadVehicles()
			return { ok = true }
		end)
		PzDevMcpHooks.register("CrawlerDozer.probe_show_passenger", function(_payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local v = player:getVehicle() or findDozer(player)
			if not v then
				return { ok = false, error = "no dozer" }
			end
			return {
				ok = true,
				script = v:getScript() and v:getScript():getFullName() or nil,
				show0 = v:showPassenger(0),
				seat = v:getSeat(player),
				displayModel = getCore():isDisplayPlayerModel(),
				driving = player:getVehicle() ~= nil,
			}
		end)
		PzDevMcpHooks.register("CrawlerDozer.dwell_probe", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local v = player:getVehicle()
			if not CrawlerDozer.isDozer(v) then
				return { ok = false, error = "not in dozer" }
			end
			if payload and payload.expose == true and CrawlerDozer.exposeCabDoor then
				CrawlerDozer.exposeCabDoor(v)
			elseif payload and payload.restore == true and CrawlerDozer.restoreCabDoor then
				CrawlerDozer.restoreCabDoor(v)
			end
			local part = v:getPartById(CrawlerDozer.DWELL_DOOR or "DoorFrontLeft")
			local door = part and part:getDoor() or nil
			local area = v:getScript() and v:getScript():getAreaById(CrawlerDozer.DWELL_AREA or "SeatFrontLeft") or nil
			local cell = getCell()
			local uprightIn = 0
			local attackingAdj = 0
			local attackingIn = 0
			local samples = {}
			if cell then
				local z = math.floor(v:getZ())
				local cx = math.floor(v:getX())
				local cy = math.floor(v:getY())
				local scan = CrawlerDozer.DWELL_SCAN or 3
				local seen = {}
				for dx = -scan, scan do
					for dy = -scan, scan do
						local sq = cell:getGridSquare(cx + dx, cy + dy, z)
						if sq then
							local moving = sq:getMovingObjects()
							for i = 0, moving:size() - 1 do
								local obj = moving:get(i)
								if CrawlerDozer.isUprightZombie and CrawlerDozer.isUprightZombie(obj) and not seen[obj] then
									seen[obj] = true
									local inCab = v:isInArea(CrawlerDozer.DWELL_AREA or "SeatFrontLeft", obj)
									local adj = v:isCharacterAdjacentTo(obj)
									local targeting = obj:getTarget() == player
									local attacking = obj:isAttacking()
									if inCab then
										uprightIn = uprightIn + 1
									end
									if targeting and attacking and adj then
										attackingAdj = attackingAdj + 1
										if inCab then
											attackingIn = attackingIn + 1
										end
									end
									if adj or inCab then
										local lp = v:getLocalPos(obj:getX(), obj:getY(), obj:getZ(), Vector3f.new())
										table.insert(samples, {
											inCab = inCab,
											adj = adj,
											targeting = targeting,
											attacking = attacking,
											state = obj.getCurrentStateName and obj:getCurrentStateName() or nil,
											x = obj:getX(),
											y = obj:getY(),
											lx = lp and lp:x() or nil,
											ly = lp and lp:y() or nil,
											lz = lp and lp:z() or nil,
										})
									end
								end
							end
						end
					end
				end
			end
			local bd = player:getBodyDamage()
			if payload and payload.ungod == true and player.setGodMod then
				player:setGodMod(false)
			end
			if payload and payload.spikePanic == true then
				player:getBodyDamage():IncreasePanic(CrawlerDozer.DWELL_BREACH_PANIC)
				player:setHeartDelay(0)
			end
			local panicBefore = player:getStats():get(CharacterStat.PANIC)
			local panicAfterClear = nil
			if payload and payload.clearPanic == true then
				player:getStats():reset(CharacterStat.PANIC)
				player:getStats():set(CharacterStat.PANIC, 0)
				panicAfterClear = player:getStats():get(CharacterStat.PANIC)
			end
			return {
				ok = true,
				speed = v:getCurrentSpeedKmHour(),
				bladeHeight = CrawlerDozer.bladeHeight(v),
				clearWanted = CrawlerDozer.dwellClearWanted and CrawlerDozer.dwellClearWanted(v) or nil,
				doorItem = part and part:getInventoryItem() ~= nil,
				doorOpen = door and door:isOpen() or nil,
				doorCond = part and part:getCondition() or nil,
				areaX = area and area.x or nil,
				areaY = area and area.y or nil,
				areaW = area and area.w or nil,
				areaH = area and area.h or nil,
				health = bd and bd:getOverallBodyHealth() or player:getHealth(),
				scratched = bd and bd:getNumPartsScratched() or nil,
				bitten = bd and bd:getNumPartsBitten() or nil,
				injured = bd and bd:HasInjury() or nil,
				god = player:isGodMod() and true or false,
				panic = player:getStats():get(CharacterStat.PANIC),
				panicBefore = panicBefore,
				panicAfterClear = panicAfterClear,
				visibleZombies = player:getStats().getNumVisibleZombies and player:getStats():getNumVisibleZombies() or nil,
				betaEffect = player.getBetaEffect and player:getBetaEffect() or nil,
				uprightInCab = uprightIn,
				attackingAdjacent = attackingAdj,
				attackingInCab = attackingIn,
				samples = samples,
			}
		end)
		PzDevMcpHooks.register("CrawlerDozer.crush_probe", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local v = player:getVehicle()
			if not CrawlerDozer.isDozer(v) then
				return { ok = false, error = "not in dozer" }
			end
			local cell = getCell()
			if not cell then
				return { ok = false, error = "no cell" }
			end
			local z = math.floor(v:getZ())
			local cx = math.floor(v:getX())
			local cy = math.floor(v:getY())
			local scan = CrawlerDozer.CRUSH_SCAN_NOSE or 3
			local acted = 0
			if payload and (payload.killToCorpse or payload.makeProne) then
				for dx = -scan, scan do
					for dy = -scan, scan do
						local sq = cell:getGridSquare(cx + dx, cy + dy, z)
						if sq then
							local moving = sq:getMovingObjects()
							for i = moving:size() - 1, 0, -1 do
								local obj = moving:get(i)
								if instanceof(obj, "IsoZombie") and obj:isAlive() then
									if payload.killToCorpse then
										obj:Kill(player)
										acted = acted + 1
									elseif payload.makeProne then
										if obj.setOnFloor then
											obj:setOnFloor(true)
										end
										if obj.setCrawler then
											obj:setCrawler(true)
										end
										if obj.setKnockedDown then
											obj:setKnockedDown(true)
										end
										acted = acted + 1
									end
								end
							end
						end
					end
				end
			end
			local bodies = {}
			local zombies = {}
			local staticCount = 0
			local movingCount = 0
			for dx = -scan, scan do
				for dy = -scan, scan do
					local sq = cell:getGridSquare(cx + dx, cy + dy, z)
					if sq then
						local statics = sq:getStaticMovingObjects()
						staticCount = staticCount + statics:size()
						for i = 0, statics:size() - 1 do
							local obj = statics:get(i)
							if instanceof(obj, "IsoDeadBody") then
								local ox, oy, oz = obj:getX(), obj:getY(), obj:getZ()
								table.insert(bodies, {
									x = ox,
									y = oy,
									under = CrawlerDozer.inCrushFootprint(v, ox, oy, oz),
									nose = CrawlerDozer.inNoseStrip(v, ox, oy, oz),
									corpseSize = obj:getModData() and obj:getModData().corpseSize or nil,
								})
							end
						end
						local moving = sq:getMovingObjects()
						movingCount = movingCount + moving:size()
						for i = 0, moving:size() - 1 do
							local obj = moving:get(i)
							if instanceof(obj, "IsoZombie") then
								local ox, oy, oz = obj:getX(), obj:getY(), obj:getZ()
								table.insert(zombies, {
									x = ox,
									y = oy,
									alive = obj:isAlive(),
									prone = obj:isProne(),
									grounded = CrawlerDozer.isGroundedZombie(obj),
									ragdoll = obj:isRagdoll() or obj:isRagdollSimulationActive(),
									crushTarget = CrawlerDozer.isCrushZombieTarget(obj),
									under = CrawlerDozer.inCrushFootprint(v, ox, oy, oz),
									nose = CrawlerDozer.inNoseStrip(v, ox, oy, oz),
								})
							end
						end
					end
				end
			end
			local blade = v:getAttachmentWorldPos("blade", Vector3f.new())
			return {
				ok = true,
				bladeHeight = CrawlerDozer.bladeHeight(v),
				bladeUp = CrawlerDozer.bladeUp(v),
				crushWanted = CrawlerDozer.crushWanted(v),
				speed = v:getCurrentSpeedKmHour(),
				engine = v:isEngineRunning(),
				gas = v:isGasPedalPressed(),
				noseDepth = CrawlerDozer.CRUSH_NOSE_DEPTH,
				vx = v:getX(),
				vy = v:getY(),
				bladeX = blade and blade:x() or nil,
				bladeY = blade and blade:y() or nil,
				acted = acted,
				staticCount = staticCount,
				movingCount = movingCount,
				bodyCount = #bodies,
				zombieCount = #zombies,
				bodies = bodies,
				zombies = zombies,
			}
		end)
		-- On-foot hook eligibility (why Hook Winch missing on a nearby car).
		PzDevMcpHooks.register("CrawlerDozer.winch_hook_diag", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local carrying = CrawlerDozer.findCarryingDozer(player)
			local interact = ISVehicleMenu and ISVehicleMenu.getVehicleToInteractWith and ISVehicleMenu.getVehicleToInteractWith(player) or nil
			local near = player.getNearVehicle and player:getNearVehicle() or nil
			local useable = player.getUseableVehicle and player:getUseableVehicle() or nil
			local target = nil
			if payload and payload.vehicleId then
				target = getVehicleById(tonumber(payload.vehicleId))
			end
			target = target or near or useable or interact
			local out = {
				ok = true,
				pid = CrawlerDozer.playerWinchId(player),
				carryingId = carrying and carrying:getId() or nil,
				carryingState = carrying and CrawlerDozer.winchState(carrying) or nil,
				carrierId = carrying and CrawlerDozer.winchMod(carrying) and CrawlerDozer.winchMod(carrying).carrierId or nil,
				interact = interact and interact:getScriptName() or nil,
				near = near and near:getScriptName() or nil,
				useable = useable and useable:getScriptName() or nil,
				targetScript = target and target:getScriptName() or nil,
				targetId = target and target:getId() or nil,
			}
			if not carrying then
				out.error = "no carrying dozer"
				return out
			end
			if not target or target == carrying then
				out.error = "no target vehicle"
				return out
			end
			local fair = CrawlerDozer.winchFairleadWorld(carrying)
			local attach, hitchDist = CrawlerDozer.winchBestHitch(target, player:getX(), player:getY())
			local hitch = attach and target:getAttachmentWorldPos(attach, Vector3f.new()) or nil
			local hx = hitch and hitch:x() or target:getX()
			local hy = hitch and hitch:y() or target:getY()
			local cableDist = fair and CrawlerDozer.winchCableDist(carrying, fair, hx, hy) or nil
			local straight = fair and CrawlerDozer.winchDistXY(fair:x(), fair:y(), hx, hy) or nil
			local hull = player:DistToProper(target)
			local path, pathLen, side = nil, nil, nil
			local fLoc, eLoc = nil, nil
			if fair and carrying.getLocalPos then
				local fl = carrying:getLocalPos(fair:x(), fair:y(), 0, Vector3f.new())
				local el = carrying:getLocalPos(hx, hy, 0, Vector3f.new())
				fLoc = fl and { x = fl:x(), y = fl:y(), z = fl:z() } or nil
				eLoc = el and { x = el:x(), y = el:y(), z = el:z() } or nil
				path, pathLen, side = CrawlerDozer.winchCablePath(carrying, fair, hx, hy, fair:z())
			end
			local pts = {}
			if path then
				for i = 1, #path do
					pts[#pts + 1] = { x = path[i].x, y = path[i].y, lx = path[i].lx, lz = path[i].lz }
				end
			end
			out.attach = attach
			out.hitchDist = hitchDist
			out.hullDist = hull
			out.cableDist = cableDist
			out.straightDist = straight
			out.pathLen = pathLen
			out.wrapSide = side
			out.fairLocal = fLoc
			out.endLocal = eLoc
			out.pathPts = pts
			out.hookDistLimit = CrawlerDozer.WINCH_HOOK_DIST
			out.maxDistLimit = CrawlerDozer.WINCH_MAX_DIST
			out.hitchOk = attach ~= nil and hitchDist <= CrawlerDozer.WINCH_HOOK_DIST
			out.cableOk = cableDist ~= nil and cableDist <= CrawlerDozer.WINCH_MAX_DIST
			out.wouldShowHook = out.hitchOk and out.cableOk
			out.hitch = hitch and { x = hx, y = hy } or nil
			if payload and payload.doHook and out.wouldShowHook and CrawlerDozer.Server and CrawlerDozer.Server.hookWinch then
				CrawlerDozer.Server.hookWinch(player, { vehicle = carrying:getId(), target = target:getId() })
				local w = CrawlerDozer.winchMod(carrying)
				out.hookedState = w and w.state or nil
				out.hookedTarget = w and w.targetVehicleId or nil
				out.hookedLen = w and w.cableLength or nil
			end
			return out
		end)
		-- Hook nearest other vehicle + start reel (winch pull rewrite verify).
		PzDevMcpHooks.register("CrawlerDozer.winch_test", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local dozer = player:getVehicle()
			if not CrawlerDozer.isDozer(dozer) or dozer:getDriver() ~= player then
				return { ok = false, error = "not driving dozer" }
			end
			if not dozer:isEngineRunning() then
				dozer:tryStartEngine(true)
			end
			local action = payload and payload.action or "hook_reel"
			local w = CrawlerDozer.winchMod(dozer)
			if action == "status" then
				local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
				local fair = CrawlerDozer.winchFairleadWorld(dozer)
				local dist = nil
				if target and fair and w.targetAttachment then
					local hitch = target:getAttachmentWorldPos(w.targetAttachment, Vector3f.new())
					if hitch then
						dist = CrawlerDozer.winchDistXY(fair:x(), fair:y(), hitch:x(), hitch:y())
					end
				end
				return {
					ok = true,
					state = w.state,
					reeling = w.reeling == true,
					cableLength = w.cableLength,
					targetVehicleId = w.targetVehicleId,
					dist = dist,
					brake = target and target.getBrakingForce and target:getBrakingForce() or nil,
					targetScript = target and target:getScriptName() or nil,
				}
			end
			if action == "unhook" then
				-- Debug: Server.unhookWinch refuses while seated; clear locally for poster takes.
				CrawlerDozer.clearWinchState(dozer)
				if dozer.transmitModData then
					dozer:transmitModData()
				end
				return { ok = true, unhooked = true, state = CrawlerDozer.winchState(dozer) }
			end
			if action == "reel" then
				if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
					return { ok = false, error = "not hooked" }
				end
				if not dozer:isEngineRunning() then
					dozer:tryStartEngine(true)
				end
				w.reeling = true
				return { ok = true, reeling = true, cableLength = w.cableLength, targetVehicleId = w.targetVehicleId }
			end
			local cell = player:getCell()
			local vehicles = cell and cell:getVehicles()
			local best, bestDist = nil, 999
			if vehicles then
				local it = vehicles:iterator()
				while it:hasNext() do
					local other = it:next()
					if other ~= dozer then
						local d = CrawlerDozer.winchDistXY(dozer:getX(), dozer:getY(), other:getX(), other:getY())
						if d < bestDist and d <= CrawlerDozer.WINCH_MAX_DIST then
							best, bestDist = other, d
						end
					end
				end
			end
			if not best then
				return { ok = false, error = "no target in range" }
			end
			local attach = CrawlerDozer.winchBestHitch(best, dozer:getX(), dozer:getY())
			if not attach then
				attach = "trailer"
			end
			local fair = CrawlerDozer.winchFairleadWorld(dozer)
			local hitch = best:getAttachmentWorldPos(attach, Vector3f.new())
			local cableDist = bestDist
			if fair and hitch then
				cableDist = CrawlerDozer.winchDistXY(fair:x(), fair:y(), hitch:x(), hitch:y())
			end
			w.state = CrawlerDozer.WINCH_STATE_HOOKED
			w.carrierId = nil
			w.targetVehicleId = best:getId()
			w.targetAttachment = attach
			w.targetAnchor = nil
			w.cableLength = math.max(CrawlerDozer.WINCH_MIN_DIST, cableDist)
			-- Board settle clears leftover reeling and keeps cableLength; pass action=reel to start haul.
			w.reeling = action == "reel"
			return {
				ok = true,
				hooked = true,
				reeling = w.reeling == true,
				targetId = best:getId(),
				targetScript = best:getScriptName(),
				attach = attach,
				dist = cableDist,
				brakeBefore = best.getBrakingForce and best:getBrakingForce() or nil,
			}
		end)
		-- World-anchor self-recovery verify: hook nearest size-4+ tree or ore boulder while carrying.
		PzDevMcpHooks.register("CrawlerDozer.restore_screens", runRestoreScreens)
		PzDevMcpHooks.register("CrawlerDozer.winch_anchor_test", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local action = payload and payload.action or "hook"
			local dozer = CrawlerDozer.findCarryingDozer(player)
			if not dozer then
				dozer = player:getVehicle()
				if not CrawlerDozer.isDozer(dozer) then
					local cell = player:getCell()
					local vehicles = cell and cell:getVehicles()
					if vehicles then
						local it = vehicles:iterator()
						while it:hasNext() do
							local v = it:next()
							if CrawlerDozer.isDozer(v) then
								dozer = v
								break
							end
						end
					end
				end
			end
			if not dozer then
				return { ok = false, error = "no dozer" }
			end
			local w = CrawlerDozer.winchMod(dozer)
			if action == "status" then
				local loaded, kind, obj, tx, ty, tz = CrawlerDozer.winchAnchor(w)
				local fair = CrawlerDozer.winchFairleadWorld(dozer)
				local dist, clearance = nil, nil
				if fair and tx and ty then
					dist = CrawlerDozer.winchDistXY(fair:x(), fair:y(), tx, ty)
					clearance = CrawlerDozer.winchHullClearance and CrawlerDozer.winchHullClearance(dozer, tx, ty) or nil
				end
				return {
					ok = true,
					state = w.state,
					reeling = w.reeling == true,
					targetAnchor = w.targetAnchor,
					engineCut = w.engineCut,
					cableLength = w.cableLength,
					anchor = { loaded = loaded, kind = kind, tx = tx, ty = ty, tz = tz, hasObj = obj ~= nil },
					selfReel = {
						dist = dist,
						clearance = clearance,
						cableLength = w.cableLength,
						reeling = w.reeling == true,
						brake = dozer.getBrakingForce and dozer:getBrakingForce() or nil,
						localPhys = dozer.isLocalPhysicSim and dozer:isLocalPhysicSim() or nil,
					},
					helpers = {
						findNearest = CrawlerDozer.findNearestWinchAnchor ~= nil,
						hullClearance = CrawlerDozer.winchHullClearance ~= nil,
					},
				}
			end

			if action == "reel" then
				if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
					return { ok = false, error = "not world-anchored" }
				end
				if player:getVehicle() ~= dozer then
					return { ok = false, error = "board dozer first" }
				end
				if not dozer:isEngineRunning() then
					dozer:tryStartEngine(true)
				end
				w.reeling = true
				if CrawlerDozer.Server and CrawlerDozer.Server.setWinchReel then
					CrawlerDozer.Server.setWinchReel(player, { vehicle = dozer:getId(), reeling = true })
				end
				return { ok = true, reeling = true, targetAnchor = w.targetAnchor, cableLength = w.cableLength }
			end
			if action == "unhook" then
				if CrawlerDozer.Server and CrawlerDozer.Server.unhookWinch then
					CrawlerDozer.Server.unhookWinch(player, { vehicle = dozer:getId() })
				end
				return { ok = true, state = CrawlerDozer.winchState(dozer) }
			end
			if action == "restore_screens" then
				return runRestoreScreens(payload)
			end
			if action == "screen_probe" or action == "smash_screen" or action == "hook_screen" or action == "rip_screen" then
				local screen, glassSmashed = nil, nil
				local sq = nil
				-- Prefer the already-hooked screen so rip_screen does not retarget.
				if action == "rip_screen" and w.targetAnchor and w.state == CrawlerDozer.WINCH_STATE_HOOKED then
					local cell = getCell()
					local a = w.targetAnchor
					sq = cell and cell:getGridSquare(a.x, a.y, a.z) or nil
					screen = sq and CrawlerDozer.winchSecurityScreenOnSquare and CrawlerDozer.winchSecurityScreenOnSquare(sq) or nil
					glassSmashed = sq and CrawlerDozer.winchScreenGlassSmashed and CrawlerDozer.winchScreenGlassSmashed(sq) or nil
				end
				if not screen and CrawlerDozer.findNearestWinchScreen then
					screen, glassSmashed = CrawlerDozer.findNearestWinchScreen(dozer, player)
					sq = screen and screen.getSquare and screen:getSquare() or nil
				end
				local window = sq and CrawlerDozer.winchScreenWindow and CrawlerDozer.winchScreenWindow(sq) or nil
				local probe = {
					ok = true,
					action = action,
					hasHelpers = CrawlerDozer.winchSecurityScreenOnSquare ~= nil,
					found = screen ~= nil,
					glassSmashed = glassSmashed,
					window = window and {
						class = tostring(window),
						smashed = window.isSmashed and window:isSmashed() or nil,
						destroyed = window.isDestroyed and window:isDestroyed() or nil,
					} or nil,
					square = sq and { x = sq:getX(), y = sq:getY(), z = sq:getZ() } or nil,
					state = w.state,
				}
				if action == "screen_probe" then
					local kind, obj, reason = CrawlerDozer.findNearestWinchAnchor(dozer, player)
					probe.nearestAnchor = { kind = kind, hasObj = obj ~= nil, reason = reason }
					return probe
				end
				if not screen or not sq then
					probe.ok = false
					probe.error = "no screen"
					return probe
				end
				local ax, ay, az = sq:getX(), sq:getY(), sq:getZ()
				if action == "rip_screen" then
					if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
						if w.state == CrawlerDozer.WINCH_STATE_STOWED then
							w.state = CrawlerDozer.WINCH_STATE_CARRYING
							w.carrierId = CrawlerDozer.playerWinchId(player)
							w.targetVehicleId = nil
							w.targetAttachment = nil
							w.targetAnchor = nil
							w.reeling = false
						end
						if not player:getVehicle() then
							player:setX(ax + 0.5)
							player:setY(ay + 0.5)
							player:setZ(az)
							w.state = CrawlerDozer.WINCH_STATE_CARRYING
							w.carrierId = CrawlerDozer.playerWinchId(player)
							if CrawlerDozer.Server and CrawlerDozer.Server.hookWinchAnchor then
								CrawlerDozer.Server.hookWinchAnchor(player, {
									vehicle = dozer:getId(),
									x = ax,
									y = ay,
									z = az,
								})
							end
						end
						w = CrawlerDozer.winchMod(dozer)
					end
					if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
						probe.ok = false
						probe.error = "not hooked"
						probe.state = w.state
						return probe
					end
					local a = w.targetAnchor
					ax, ay, az = a.x, a.y, a.z
					sq = getCell():getGridSquare(ax, ay, az) or sq
					if player:getVehicle() ~= dozer then
						if ISVehicleMenu and ISVehicleMenu.onEnterAux then
							ISVehicleMenu.onEnterAux(player, dozer, 0)
						end
					end
					if player:getVehicle() ~= dozer and payload and payload.force == true then
						-- MCP force: seat the driver without the enter TimedAction.
						if dozer.enter and player.setVehicle then
							dozer:enter(player, 0)
						end
					end
					local ripped = false
					if player:getVehicle() == dozer and CrawlerDozer.Server and CrawlerDozer.Server.ripWinchScreen then
						CrawlerDozer.Server.ripWinchScreen(player, {
							vehicle = dozer:getId(),
							x = ax,
							y = ay,
							z = az,
						})
						ripped = true
						probe.forcedRip = payload and payload.force == true
					end
					if not ripped then
						probe.ok = false
						probe.error = "board dozer first"
						probe.state = w.state
						probe.targetAnchor = w.targetAnchor
						return probe
					end
					local still = CrawlerDozer.winchSecurityScreenOnSquare(sq)
					probe.screenGone = still == nil
					probe.state = CrawlerDozer.winchState(dozer)
					probe.ok = still == nil
					probe.driving = player:getVehicle() == dozer
					probe.hasFx = CrawlerDozer.Fx ~= nil and CrawlerDozer.Fx.startScreenRip ~= nil
					return probe
				end
				if w.state == CrawlerDozer.WINCH_STATE_STOWED then
					w.state = CrawlerDozer.WINCH_STATE_CARRYING
					w.carrierId = CrawlerDozer.playerWinchId(player)
					w.targetVehicleId = nil
					w.targetAttachment = nil
					w.targetAnchor = nil
					w.reeling = false
				end
				if not player:getVehicle() then
					player:setX(ax + 0.5)
					player:setY(ay + 0.5)
					player:setZ(az)
				end
				w.state = CrawlerDozer.WINCH_STATE_CARRYING
				w.carrierId = CrawlerDozer.playerWinchId(player)
				if action == "smash_screen" then
					if CrawlerDozer.Server and CrawlerDozer.Server.smashWinchScreenGlass then
						CrawlerDozer.Server.smashWinchScreenGlass(player, {
							vehicle = dozer:getId(),
							x = ax,
							y = ay,
							z = az,
						})
					end
					probe.glassSmashedAfter = CrawlerDozer.winchScreenGlassSmashed(sq)
					probe.ok = probe.glassSmashedAfter == true
					return probe
				end
				if action == "hook_screen" then
					if CrawlerDozer.Server and CrawlerDozer.Server.hookWinchAnchor then
						CrawlerDozer.Server.hookWinchAnchor(player, {
							vehicle = dozer:getId(),
							x = ax,
							y = ay,
							z = az,
						})
					end
					w = CrawlerDozer.winchMod(dozer)
					probe.state = w.state
					probe.targetAnchor = w.targetAnchor
					probe.ok = w.state == CrawlerDozer.WINCH_STATE_HOOKED and w.targetAnchor ~= nil
					probe.glassGate = CrawlerDozer.winchScreenGlassSmashed(sq)
					return probe
				end
			end
			if action == "place_truck_bay" then
				-- Place a closed 3-tile north industry truck bay for rip verification.
				local cell = getCell()
				local px = math.floor((payload and tonumber(payload.x)) or player:getX())
				local py = math.floor((payload and tonumber(payload.y)) or (player:getY() - 2))
				local pz = math.floor((payload and tonumber(payload.z)) or player:getZ())
				local north = true
				if payload and payload.north == false then
					north = false
				end
				local sprites = north
						and { "industry_trucks_01_35", "industry_trucks_01_36", "industry_trucks_01_37" }
					or { "industry_trucks_01_32", "industry_trucks_01_33", "industry_trucks_01_34" }
				local placed = {}
				for i = 1, #sprites do
					local x = north and (px + i - 1) or px
					local y = north and py or (py + i - 1)
					local sq = cell and cell:getGridSquare(x, y, pz) or nil
					if not sq then
						return { ok = false, error = "no square", x = x, y = y, z = pz }
					end
					local door = IsoDoor.new(cell, sq, sprites[i], north)
					sq:AddSpecialObject(door)
					placed[#placed + 1] = {
						x = x,
						y = y,
						z = pz,
						sprite = sprites[i],
						garageIndex = IsoDoor.getGarageDoorIndex(door),
						isGarage = CrawlerDozer.winchIsGarageDoor and CrawlerDozer.winchIsGarageDoor(door) or nil,
					}
				end
				return { ok = true, action = "place_truck_bay", north = north, placed = placed }
			end
			if action == "industry_scan" then
				local searchR = (payload and tonumber(payload.radius)) or 80
				local cell = player:getCell()
				local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
				local hits = {}
				for x = math.floor(px - searchR), math.ceil(px + searchR) do
					for y = math.floor(py - searchR), math.ceil(py + searchR) do
						local sq = cell and cell:getGridSquare(x, y, pz) or nil
						local objs = sq and sq.getSpecialObjects and sq:getSpecialObjects() or nil
						if objs then
							for i = 0, objs:size() - 1 do
								local obj = objs:get(i)
								local spr = obj and obj.getSprite and obj:getSprite() or nil
								local name = spr and spr.getName and spr:getName() or nil
								if name and string.find(name, "industry_trucks", 1, true) then
									local idx = IsoDoor.getGarageDoorIndex and IsoDoor.getGarageDoorIndex(obj) or -1
									hits[#hits + 1] = {
										x = x,
										y = y,
										z = pz,
										sprite = name,
										garageIndex = idx,
										open = obj.IsOpen and obj:IsOpen() or nil,
										north = obj.getNorth and obj:getNorth() or nil,
									}
								end
							end
						end
					end
				end
				return { ok = true, action = "industry_scan", count = #hits, hits = hits }
			end
			if action == "garage_probe" or action == "garage_scan" or action == "hook_garage" or action == "rip_garage" then
				local searchR = (payload and tonumber(payload.radius)) or 60
				local garage, inRange = nil, nil
				local scanned = {}
				local seen = {}
				do
					local cell = player:getCell()
					local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
					local bestD
					for x = math.floor(px - searchR), math.ceil(px + searchR) do
						for y = math.floor(py - searchR), math.ceil(py + searchR) do
							local sq = cell and cell:getGridSquare(x, y, pz) or nil
							local door = sq and CrawlerDozer.winchGarageDoorOnSquare and CrawlerDozer.winchGarageDoorOnSquare(sq) or nil
							if door then
								local center, ax, ay = CrawlerDozer.winchGarageDoorCenter(door)
								center = center or door
								local csq = center.getSquare and center:getSquare() or sq
								local north = CrawlerDozer.winchGarageDoorNorth(center)
								local key = csq:getX() .. "," .. csq:getY() .. "," .. tostring(north)
								if not seen[key] then
									seen[key] = true
									local segs = CrawlerDozer.winchGarageDoorObjects(center) or {}
									local spr = center.getSprite and center:getSprite()
									local sprName = spr and spr.getName and spr:getName() or nil
									scanned[#scanned + 1] = {
										x = csq:getX(),
										y = csq:getY(),
										z = csq:getZ(),
										north = north,
										segments = #segs,
										sprite = sprName,
										ax = ax,
										ay = ay,
										dist = CrawlerDozer.winchDistXY(px, py, ax or (csq:getX() + 0.5), ay or (csq:getY() + 0.5)),
									}
									local d = scanned[#scanned].dist
									if not bestD or d < bestD then
										garage, bestD = center, d
										inRange = CrawlerDozer.winchGarageInCableRange and CrawlerDozer.winchGarageInCableRange(dozer, garage) or false
									end
								end
							end
						end
					end
				end
				table.sort(scanned, function(a, b)
					return (a.dist or 9999) < (b.dist or 9999)
				end)
				if payload and payload.x ~= nil and payload.y ~= nil then
					local tx = math.floor(tonumber(payload.x) or 0)
					local ty = math.floor(tonumber(payload.y) or 0)
					local tz = math.floor(tonumber(payload.z) or player:getZ())
					local tsq = getCell() and getCell():getGridSquare(tx, ty, tz) or nil
					local wantNorth = payload.north
					local picked = tsq and CrawlerDozer.winchGarageDoorOnSquare(tsq, wantNorth) or nil
					if picked then
						garage = picked
						inRange = CrawlerDozer.winchGarageInCableRange and CrawlerDozer.winchGarageInCableRange(dozer, garage) or false
					end
				end
				local center, ax, ay = nil, nil, nil
				if garage and CrawlerDozer.winchGarageDoorCenter then
					center, ax, ay = CrawlerDozer.winchGarageDoorCenter(garage)
					garage = center or garage
				end
				local sq = garage and garage.getSquare and garage:getSquare() or nil
				local segs = garage and CrawlerDozer.winchGarageDoorObjects and CrawlerDozer.winchGarageDoorObjects(garage) or {}
				local probe = {
					ok = true,
					action = action,
					found = garage ~= nil,
					inRange = inRange,
					north = garage and CrawlerDozer.winchGarageDoorNorth and CrawlerDozer.winchGarageDoorNorth(garage) or nil,
					segments = #segs,
					hook = ax and { x = ax, y = ay, z = (sq and sq:getZ() or 0) + (CrawlerDozer.WINCH_GARAGE_Z_OFFSET or 0.05) } or nil,
					square = sq and { x = sq:getX(), y = sq:getY(), z = sq:getZ() } or nil,
					state = w.state,
					doors = scanned,
					doorCount = #scanned,
				}
				if action == "garage_probe" or action == "garage_scan" then
					return probe
				end
				if not garage or not sq then
					probe.ok = false
					probe.error = "no garage door"
					return probe
				end
				if w.state == CrawlerDozer.WINCH_STATE_STOWED then
					w.state = CrawlerDozer.WINCH_STATE_CARRYING
					w.carrierId = CrawlerDozer.playerWinchId(player)
					w.targetVehicleId = nil
					w.targetAttachment = nil
					w.targetAnchor = nil
					w.reeling = false
				end
				local pull = CrawlerDozer.winchGarageDoorPullSideSquare and CrawlerDozer.winchGarageDoorPullSideSquare(garage, dozer:getX(), dozer:getY()) or nil
				-- Hook must be on foot; exit and stand on the pull-side tile.
				if player:getVehicle() then
					player:setVehicle(nil)
				end
				if pull then
					player:setX(pull:getX() + 0.5)
					player:setY(pull:getY() + 0.5)
					player:setZ(pull:getZ())
				else
					player:setX(ax or (sq:getX() + 0.5))
					player:setY(ay or (sq:getY() + 0.5))
					player:setZ(sq:getZ())
				end
				w.state = CrawlerDozer.WINCH_STATE_CARRYING
				w.carrierId = CrawlerDozer.playerWinchId(player)
				local hx, hy, hz = sq:getX(), sq:getY(), sq:getZ()
				local north = CrawlerDozer.winchGarageDoorNorth(garage)
				local function doHook()
					if CrawlerDozer.Server and CrawlerDozer.Server.hookWinchAnchor then
						CrawlerDozer.Server.hookWinchAnchor(player, {
							vehicle = dozer:getId(),
							x = hx,
							y = hy,
							z = hz,
							north = north,
						})
					end
					return CrawlerDozer.winchMod(dozer)
				end
				if action == "hook_garage" then
					if payload and payload.force == true then
						-- Dev force: plant dozer on pull side and set hooked state (range/board flaky in MCP).
						local pull = CrawlerDozer.winchGarageDoorPullSideSquare(garage, dozer:getX(), dozer:getY())
						local px = (pull and pull:getX() + 0.5) or (ax or (sq:getX() + 0.5))
						local py = (pull and pull:getY() + 0.5) or (ay or (sq:getY() + 0.5))
						local pz = (pull and pull:getZ()) or sq:getZ()
						if dozer.setX then
							dozer:setX(px + 4)
							dozer:setY(py)
							dozer:setZ(pz)
						end
						player:setX(px)
						player:setY(py)
						player:setZ(pz)
						local fair = CrawlerDozer.winchFairleadWorld(dozer, Vector3f.new())
						local cableDist = fair and CrawlerDozer.winchCableDist(dozer, fair, ax, ay) or 8
						if cableDist > CrawlerDozer.WINCH_MAX_DIST then
							cableDist = CrawlerDozer.WINCH_MAX_DIST - 0.5
						end
						if cableDist < CrawlerDozer.WINCH_TREE_MIN_CABLE then
							cableDist = CrawlerDozer.WINCH_TREE_MIN_CABLE
						end
						w.state = CrawlerDozer.WINCH_STATE_HOOKED
						w.carrierId = nil
						w.targetVehicleId = nil
						w.targetAttachment = nil
						w.targetAnchor = {
							x = hx,
							y = hy,
							z = hz,
							north = north,
							ax = ax,
							ay = ay,
						}
						w.cableLength = cableDist
						w.reeling = false
						probe.forcedHook = true
					else
						w = doHook()
					end
					w = CrawlerDozer.winchMod(dozer)
					probe.state = w.state
					probe.targetAnchor = w.targetAnchor
					probe.ok = w.state == CrawlerDozer.WINCH_STATE_HOOKED and w.targetAnchor ~= nil
					return probe
				end
				if action == "rip_garage" then
					if (w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor) and payload and payload.force == true then
						-- Force-hook then rip in one shot (avoids losing the dozer between calls).
						local pull = CrawlerDozer.winchGarageDoorPullSideSquare(garage, dozer:getX(), dozer:getY())
						local px = (pull and pull:getX() + 0.5) or (ax or (sq:getX() + 0.5))
						local py = (pull and pull:getY() + 0.5) or (ay or (sq:getY() + 0.5))
						local pz = (pull and pull:getZ()) or sq:getZ()
						if dozer.setX then
							dozer:setX(px + 4)
							dozer:setY(py)
							dozer:setZ(pz)
						end
						player:setX(px)
						player:setY(py)
						player:setZ(pz)
						local fair = CrawlerDozer.winchFairleadWorld(dozer, Vector3f.new())
						local cableDist = fair and CrawlerDozer.winchCableDist(dozer, fair, ax, ay) or 8
						if cableDist > CrawlerDozer.WINCH_MAX_DIST then
							cableDist = CrawlerDozer.WINCH_MAX_DIST - 0.5
						end
						if cableDist < CrawlerDozer.WINCH_TREE_MIN_CABLE then
							cableDist = CrawlerDozer.WINCH_TREE_MIN_CABLE
						end
						w.state = CrawlerDozer.WINCH_STATE_HOOKED
						w.carrierId = nil
						w.targetVehicleId = nil
						w.targetAttachment = nil
						w.targetAnchor = {
							x = hx,
							y = hy,
							z = hz,
							north = north,
							ax = ax,
							ay = ay,
						}
						w.cableLength = cableDist
						w.reeling = false
						probe.forcedHook = true
					elseif w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
						w = doHook()
					end
					if w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
						probe.ok = false
						probe.error = "not hooked"
						probe.state = w.state
						return probe
					end
					local a = w.targetAnchor
					local ripped = false
					if payload and payload.force == true then
						-- Dev force: same authority body as ripWinchGarageDoor (boarding is flaky in MCP).
						local doorSq = (getCell() and getCell():getGridSquare(a.x, a.y, a.z)) or sq
						local door = CrawlerDozer.winchGarageDoorOnSquare(doorSq, a.north)
						local segs = door and CrawlerDozer.winchGarageDoorObjects(door) or nil
						if door and segs and #segs > 0 then
							local vx, vy = dozer:getX(), dozer:getY()
							for i = 1, #segs do
								local segment = segs[i]
								local scrapSq = CrawlerDozer.winchGarageDoorPullSideSquare(segment, vx, vy)
								if CrawlerDozer.dropGarageDoorSegmentScrap then
									CrawlerDozer.dropGarageDoorSegmentScrap(segment, scrapSq or segment:getSquare(), player)
								end
							end
							local soundProps = ISMoveableSpriteProps.new(door:getSprite())
							soundProps.object = door
							soundProps:transmitPlaySound(player, "GarageDoorBreak")
							addSound(
								player,
								math.floor(a.ax or (a.x + 0.5)),
								math.floor(a.ay or (a.y + 0.5)),
								a.z,
								CrawlerDozer.WINCH_GARAGE_BREAK_NOISE_RADIUS,
								100
							)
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
							CrawlerDozer.clearWinchState(dozer)
							ripped = true
							probe.forcedRip = true
							probe.segmentCount = #toRemove
						end
					else
						if player:getVehicle() ~= dozer and ISVehicleMenu and ISVehicleMenu.onEnterAux then
							ISVehicleMenu.onEnterAux(player, dozer, 0)
						end
						if player:getVehicle() == dozer and CrawlerDozer.Server and CrawlerDozer.Server.ripWinchGarageDoor then
							CrawlerDozer.Server.ripWinchGarageDoor(player, {
								vehicle = dozer:getId(),
								x = a.x,
								y = a.y,
								z = a.z,
							})
							ripped = true
						end
					end
					if not ripped then
						probe.ok = false
						probe.error = "board dozer first"
						probe.state = w.state
						probe.targetAnchor = w.targetAnchor
						return probe
					end
					local stillSq = (getCell() and getCell():getGridSquare(a.x, a.y, a.z)) or sq
					local still = CrawlerDozer.winchGarageDoorOnSquare(stillSq, a.north)
					probe.doorGone = still == nil
					probe.state = CrawlerDozer.winchState(dozer)
					probe.ok = still == nil
					probe.driving = player:getVehicle() == dozer
					probe.targetAnchor = a
					return probe
				end
			end
			-- Default: ensure carrying, find nearest anchor, hook.
			if w.state == CrawlerDozer.WINCH_STATE_STOWED then
				w.state = CrawlerDozer.WINCH_STATE_CARRYING
				w.carrierId = CrawlerDozer.playerWinchId(player)
				w.targetVehicleId = nil
				w.targetAttachment = nil
				w.targetAnchor = nil
				w.reeling = false
			end
			local want = payload and payload.kind or nil
			local kind, obj, reason = CrawlerDozer.findNearestWinchAnchor(dozer, player)
			if want == "boulder" or want == "tree" or want == "screen" or want == "garage" then
				kind, obj, reason = nil, nil, nil
				local cell = player:getCell()
				local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
				local dx0 = dozer:getX()
				local dy0 = dozer:getY()
				local forceFind = payload and payload.force == true
				local bestD
				for x = math.floor(px - 20), math.ceil(px + 20) do
					for y = math.floor(py - 20), math.ceil(py + 20) do
						local sq = cell and cell:getGridSquare(x, y, pz) or nil
						local k, o = CrawlerDozer.winchAnchorOnSquare(sq)
						if k == want and o then
							local ok = forceFind or CrawlerDozer.winchAnchorable(dozer, k, o)
							if ok then
								-- Prefer anchors near the dozer fairlead, not the player.
								local d = CrawlerDozer.winchDistXY(dx0, dy0, x + 0.5, y + 0.5)
								if not bestD or d < bestD then
									kind, obj, bestD = k, o, d
								end
							end
						end
					end
				end
				if not kind then
					reason = "range"
				end
			end
			if not kind or not obj then
				return { ok = false, error = "no anchor", reason = reason }
			end
			local sq = obj:getSquare()
			local ax, ay, az = sq:getX(), sq:getY(), sq:getZ()
			-- Stand next to the anchor so the normal server distance check can pass.
			if not player:getVehicle() then
				player:setX(ax + 0.5)
				player:setY(ay + 0.5)
				player:setZ(az)
			end
			w.state = CrawlerDozer.WINCH_STATE_CARRYING
			w.carrierId = CrawlerDozer.playerWinchId(player)
			if CrawlerDozer.Server and CrawlerDozer.Server.hookWinchAnchor then
				CrawlerDozer.Server.hookWinchAnchor(player, {
					vehicle = dozer:getId(),
					x = ax,
					y = ay,
					z = az,
				})
			end
			w = CrawlerDozer.winchMod(dozer)
			-- Dev force: apply hooked state even if cable/range checks still fail.
			if (payload and payload.force) and (w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor) then
				local fair = CrawlerDozer.winchFairleadWorld(dozer, Vector3f.new())
				local cableDist = fair and CrawlerDozer.winchCableDist(dozer, fair, ax + 0.5, ay + 0.5) or CrawlerDozer.WINCH_TREE_MIN_CABLE
				if cableDist < CrawlerDozer.WINCH_TREE_MIN_CABLE then
					cableDist = CrawlerDozer.WINCH_TREE_MIN_CABLE
				end
				if cableDist > CrawlerDozer.WINCH_MAX_DIST then
					cableDist = CrawlerDozer.WINCH_MAX_DIST
				end
				w.state = CrawlerDozer.WINCH_STATE_HOOKED
				w.carrierId = nil
				w.targetVehicleId = nil
				w.targetAttachment = nil
				w.targetAnchor = { x = ax, y = ay, z = az }
				w.cableLength = cableDist
				w.reeling = false
				if dozer.transmitModData then
					dozer:transmitModData()
				end
			end
			w = CrawlerDozer.winchMod(dozer)
			return {
				ok = w.state == CrawlerDozer.WINCH_STATE_HOOKED and w.targetAnchor ~= nil,
				kind = kind,
				size = kind == "tree" and obj.getSize and obj:getSize() or nil,
				anchor = { x = ax, y = ay, z = az },
				targetAnchor = w.targetAnchor,
				cableLength = w.cableLength,
				state = w.state,
				forced = payload and payload.force == true or nil,
			}
		end)
		PzDevMcpHooks.register("CrawlerDozer.scrape_probe", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local cell = getCell()
			if not cell then
				return { ok = false, error = "no cell" }
			end
			local x = payload and payload.x or math.floor(player:getX())
			local y = payload and payload.y or math.floor(player:getY())
			local z = payload and payload.z or math.floor(player:getZ())
			local radius = payload and payload.radius or 0
			local scraped = {}
			for dx = -radius, radius do
				for dy = -radius, radius do
					local sq = cell:getGridSquare(x + dx, y + dy, z)
					if sq and CrawlerDozer.Server and CrawlerDozer.Server.scrapeSquare then
						local before = {}
						local objs = sq:getObjects()
						for i = 0, objs:size() - 1 do
							local obj = objs:get(i)
							local spr = obj and obj:getSprite()
							local name = spr and spr:getName() or nil
							if name and (name:find("^boulders_") or name:find("^crafting_ore_")) then
								local props = obj:getProperties()
								local custom = props and props:has("CustomName") and props:get("CustomName") or nil
								before[#before + 1] = { sprite = name, custom = custom, ores = obj.isOres and obj:isOres() or false }
							end
						end
						CrawlerDozer.Server.scrapeSquare(sq)
						if #before > 0 then
							scraped[#scraped + 1] = { x = x + dx, y = y + dy, z = z, before = before }
						end
					end
				end
			end
			return { ok = true, x = x, y = y, z = z, radius = radius, scraped = scraped }
		end)
		-- Live dump of BaseVehicle.models + BladeAnim pose (double-blade diagnosis).
		-- payload.forceHide=true: hide every Blade ModelInfo except BladeAnim's active model
		-- using the exact scriptModel refs from vehicle.models (catches stale PoseUp).
		PzDevMcpHooks.register("CrawlerDozer.blade_models", function(payload)
			local player = getPlayer()
			if not player then
				return { ok = false, error = "no player" }
			end
			local v = player:getVehicle()
			if not CrawlerDozer.isDozer(v) then
				v = findDozer(player)
			end
			if not v then
				return { ok = false, error = "no dozer" }
			end

			local function fieldByName(obj, name)
				if not obj or not getNumClassFields or not getClassField or not getClassFieldVal then
					return nil, "no_reflection"
				end
				local n = getNumClassFields(obj)
				for i = 0, n - 1 do
					local f = getClassField(obj, i)
					if f and f.getName and f:getName() == name then
						return getClassFieldVal(obj, f), nil
					end
				end
				return nil, "missing:" .. tostring(name)
			end

			local function scriptModelSnap(scriptModel)
				if not scriptModel then
					return nil
				end
				local off = scriptModel.getOffset and scriptModel:getOffset() or nil
				local rot = scriptModel.getRotate and scriptModel:getRotate() or nil
				return {
					id = scriptModel.getId and scriptModel:getId() or tostring(scriptModel.id),
					file = scriptModel.file and tostring(scriptModel.file) or nil,
					offset = off and { x = off:x(), y = off:y(), z = off:z() } or nil,
					rotate = rot and { x = rot:x(), y = rot:y(), z = rot:z() } or nil,
					scale = scriptModel.scale,
				}
			end

			local modelsOut = {}
			local models, modelsErr = fieldByName(v, "models")
			local modelsDirect = v.models
			local forceHide = payload and payload.forceHide == true
			local hideTried = {}
			local activeWanted = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getActiveModelId and CrawlerDozer.BladeAnim.getActiveModelId(v)
				or (CrawlerDozer.bladeModelForHeight and CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(v)))
				or "Default"
			local bladePart = v:getPartById(CrawlerDozer.BLADE_PART or "Blade")
			if forceHide and models and models.size and bladePart then
				local bladePartId = CrawlerDozer.BLADE_PART or "Blade"
				for i = models:size() - 1, 0, -1 do
					local info = models:get(i)
					local part = fieldByName(info, "part")
					local partId = part and part.getId and part:getId() or nil
					local scriptModel = fieldByName(info, "scriptModel")
					local id = scriptModel and scriptModel.getId and scriptModel:getId() or nil
					local sameObj = part == bladePart
					if partId == bladePartId and id and id ~= activeWanted then
						models:remove(info)
						hideTried[#hideTried + 1] = {
							id = id,
							ok = true,
							via = "models:remove(info)",
							partId = partId,
							sameObj = sameObj,
						}
					elseif partId == bladePartId then
						hideTried[#hideTried + 1] = {
							id = id,
							ok = false,
							via = "kept",
							partId = partId,
							sameObj = sameObj,
							activeWanted = activeWanted,
						}
					end
				end
				if ModelManager and ModelManager.instance then
					ModelManager.instance:Remove(v)
					ModelManager.instance:addVehicle(v)
				end
				if activeWanted then
					bladePart:setModelVisible(activeWanted, true)
				end
				models, modelsErr = fieldByName(v, "models")
			end
			if models and models.size then
				for i = 0, models:size() - 1 do
					local info = models:get(i)
					local part = info and fieldByName(info, "part") or nil
					if part == nil and info and info.part then
						part = info.part
					end
					local scriptModel = info and fieldByName(info, "scriptModel") or nil
					if scriptModel == nil and info and info.scriptModel then
						scriptModel = info.scriptModel
					end
					local wheelIndex = info and fieldByName(info, "wheelIndex") or nil
					if wheelIndex == nil and info and info.wheelIndex ~= nil then
						wheelIndex = info.wheelIndex
					end
					modelsOut[#modelsOut + 1] = {
						i = i,
						partId = part and part.getId and part:getId() or tostring(part),
						wheelIndex = wheelIndex,
						scriptModel = scriptModelSnap(scriptModel),
					}
				end
			end

			bladePart = bladePart or v:getPartById(CrawlerDozer.BLADE_PART or "Blade")
			local scriptPart = bladePart and bladePart:getScriptPart() or nil
			local scriptModels = {}
			if scriptPart and scriptPart.models and scriptPart.models.size then
				for i = 0, scriptPart.models:size() - 1 do
					scriptModels[#scriptModels + 1] = scriptModelSnap(scriptPart.models:get(i))
				end
			elseif scriptPart then
				for _, modelId in ipairs(CrawlerDozer.BLADE_ALL_MODELS or {}) do
					local m = scriptPart:getModelById(modelId)
					if m then
						scriptModels[#scriptModels + 1] = scriptModelSnap(m)
					end
				end
			end

			local subOut = {}
			local sprite = v.getSprite and v:getSprite() or nil
			local modelSlot, slotErr = nil, "no_sprite"
			if sprite then
				modelSlot, slotErr = fieldByName(sprite, "modelSlot")
			end
			if modelSlot then
				local sub = fieldByName(modelSlot, "sub")
				if sub and sub.size then
					for i = 0, sub:size() - 1 do
						local inst = sub:get(i)
						local modelInfo = inst and fieldByName(inst, "modelInfo") or nil
						local sm = modelInfo and fieldByName(modelInfo, "scriptModel") or nil
						local part = modelInfo and fieldByName(modelInfo, "part") or nil
						subOut[#subOut + 1] = {
							i = i,
							class = inst and tostring(inst) or nil,
							partId = part and part.getId and part:getId() or nil,
							scriptModel = scriptModelSnap(sm),
						}
					end
				end
			end

			local nearby = {}
			local cell = player:getCell() or getCell()
			if cell and cell:getVehicles() then
				local vs = cell:getVehicles()
				local it = vs:iterator()
				while it:hasNext() do
					local other = it:next()
					nearby[#nearby + 1] = {
						id = other.getId and other:getId() or nil,
						script = other:getScript() and other:getScript():getName() or nil,
						x = other:getX(),
						y = other:getY(),
					}
				end
			end

			local activeModel = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getActiveModelId and CrawlerDozer.BladeAnim.getActiveModelId(v) or nil
			local angle = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle and CrawlerDozer.BladeAnim.getAngle(v) or nil
			local moving = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.isMoving and CrawlerDozer.BladeAnim.isMoving(v) or nil
			local out = {
				ok = true,
				vehicleId = v.getId and v:getId() or nil,
				bladeHeight = CrawlerDozer.bladeHeight and CrawlerDozer.bladeHeight(v) or nil,
				activeModel = activeModel,
				angle = angle,
				moving = moving,
				modelsErr = modelsErr,
				modelsDirectType = type(modelsDirect),
				modelsDirectNil = modelsDirect == nil,
				forceHide = forceHide,
				hideTried = hideTried,
				modelCount = #modelsOut,
				models = modelsOut,
				scriptModelCount = #scriptModels,
				scriptModels = scriptModels,
				slotErr = slotErr,
				subCount = #subOut,
				subs = subOut,
				nearbyCount = #nearby,
				nearby = nearby,
			}
			print(string.format(
				"[CrawlerDozer] blade_models vid=%s height=%s active=%s angle=%s models=%d bladeModels=%d subs=%d",
				tostring(out.vehicleId),
				tostring(out.bladeHeight),
				tostring(out.activeModel),
				tostring(out.angle),
				out.modelCount,
				(function()
					local n = 0
					for _, e in ipairs(modelsOut) do
						if e.partId == "Blade" then n = n + 1 end
					end
					return n
				end)(),
				out.subCount
			))
			for _, e in ipairs(modelsOut) do
				if e.partId == "Blade" then
					local sm = e.scriptModel or {}
					local r = sm.rotate or {}
					local o = sm.offset or {}
					print(string.format(
						"[CrawlerDozer] blade_models VISIBLE part=Blade id=%s rot=%.1f off=%.4f,%.4f,%.4f",
						tostring(sm.id),
						tonumber(r.x) or -999,
						tonumber(o.x) or -999,
						tonumber(o.y) or -999,
						tonumber(o.z) or -999
					))
				end
			end
			return out
		end)
		print("[CrawlerDozer] enter_debug hooks registered (incl purge, toggle_blade, show_driver_seat)")
	end
end

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer._forceTrackBandById = CrawlerDozer._forceTrackBandById or {}

local function wrapTrackBands()
	local current = CrawlerDozer.trackBands
	if not current or current == CrawlerDozer._trackBandsWrapped then
		return
	end
	local natural = current
	local function wrapped(vehicle)
		local id = CrawlerDozer.vehicleId(vehicle)
		local forced = CrawlerDozer._forceTrackBandById[id]
		if forced then
			return forced, forced
		end
		return natural(vehicle)
	end
	CrawlerDozer._trackBandsWrapped = wrapped
	CrawlerDozer.trackBands = wrapped
end

local function onTrackBandTick()
	wrapTrackBands()
	local player = getSpecificPlayer(0)
	local cell = player and player:getCell() or nil
	if not cell or not CrawlerDozer.getCellDozers then
		return
	end
	local seen = {}
	local dozers = CrawlerDozer.getCellDozers(cell)
	for i = 1, #dozers do
		seen[CrawlerDozer.vehicleId(dozers[i])] = true
	end
	for id, _ in pairs(CrawlerDozer._forceTrackBandById) do
		if not seen[id] then
			CrawlerDozer._forceTrackBandById[id] = nil
		end
	end
end

Events.OnTick.Remove(CrawlerDozer._trackBandWrapTick)
CrawlerDozer._trackBandWrapTick = onTrackBandTick
Events.OnTick.Add(CrawlerDozer._trackBandWrapTick)
wrapTrackBands()

if not CrawlerDozer._enterDebugOnGameStart then
	CrawlerDozer._enterDebugOnGameStart = true
	Events.OnGameStart.Add(registerHooks)
end
registerHooks()
