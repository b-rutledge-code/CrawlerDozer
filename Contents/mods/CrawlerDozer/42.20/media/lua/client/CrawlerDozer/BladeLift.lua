-- Under-blade unstick + soft tip jack while the tip is against an unoccupied car.
-- Called from BladeAnim (existing dozer tick). No Events.OnTick.
-- Tip under chassis: horizontal sep (Bullet nests hulls) + up jack on raise.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.BladeLift = CrawlerDozer.BladeLift or {}

local forward = Vector3f.new()
local velScratch = Vector3f.new()
local authTargetId = nil
local lastCoupleMs = 0

local function grantLocalPhys(target)
	if not target or target:getDriver() then
		return
	end
	local player = getSpecificPlayer(0)
	if player and target.authorizationChanged then
		target:authorizationChanged(player)
	end
	if target.setPhysicsActive then
		target:setPhysicsActive(true)
	end
end

local function releaseLocalPhys(target)
	if not target or target:getDriver() then
		return
	end
	if target.authorizationChanged then
		target:authorizationChanged(nil)
	end
end

local function releaseAuth()
	if not authTargetId then
		return
	end
	local target = getVehicleById(authTargetId)
	if target then
		releaseLocalPhys(target)
	end
	CrawlerDozer.sendClientAuth("bladeLiftRelease", { target = authTargetId })
	authTargetId = nil
end

local function ensureAuth(dozer, target)
	local tid = target:getId()
	-- Always take local phys on the client first so applyImpulseGeneric is not discarded.
	grantLocalPhys(target)
	if authTargetId == tid then
		return
	end
	if authTargetId then
		local prev = getVehicleById(authTargetId)
		if prev then
			releaseLocalPhys(prev)
		end
		CrawlerDozer.sendClientAuth("bladeLiftRelease", { target = authTargetId })
	end
	authTargetId = tid
	CrawlerDozer.sendClientAuth("bladeLiftGrant", {
		vehicle = dozer:getId(),
		target = tid,
	})
end

local function raiseFrac(angle)
	local span = CrawlerDozer.BLADE_ANGLE_GROUND - CrawlerDozer.BLADE_ANGLE_UP
	if not angle or span < 0.001 then
		return 0
	end
	local t = (CrawlerDozer.BLADE_ANGLE_GROUND - angle) / span
	if t < 0 then
		return 0
	end
	if t > 1 then
		return 1
	end
	return t
end

-- Tip against chassis/bumper (incl. dump-truck rear). Height allows tip rise mid-raise.
local function tipUnderVehicle(target, tipX, tipY, tipZ)
	if not target or tipX == nil then
		return false
	end
	local against = CrawlerDozer.tipAgainstVehicle and CrawlerDozer.tipAgainstVehicle(target, tipX, tipY, tipZ)
	if not against then
		if not CrawlerDozer.inCrushFootprint(target, tipX, tipY, tipZ) then
			return false
		end
	end
	local rise = CrawlerDozer.BLADE_LIFT_TIP_RISE_M or 0.9
	local maxZ = target:getZ() + (CrawlerDozer.BLADE_LIFT_UNDER_Z or 0.7) + rise
	return tipZ <= maxZ
end

local function applyPitchCouple(dozer, target, tipX, tipY, tipZ, angle)
	if not target or not target.applyImpulseGeneric then
		return false
	end

	local frac = raiseFrac(angle)
	local minDot = CrawlerDozer.BLADE_LIFT_TIP_DOT_MIN or 0.94
	-- Soft tip tracks blade raise (~upright at Ground → ~20° at Up).
	local desiredDot = 1 - frac * (1 - minDot)
	local dot = 1
	if target.getUpVectorDot then
		dot = target:getUpVectorDot()
	end

	target:getLinearVelocity(velScratch)
	local vUp = velScratch:y()
	local mass = target.getFudgedMass and target:getFudgedMass() or target:getMass()
	local under = tipUnderVehicle(target, tipX, tipY, tipZ)
	local upLua
	local downLua = 0

	-- Already tipped enough for this blade height, or vertical speed is wild (launch/bounce).
	local vUpMax = CrawlerDozer.BLADE_LIFT_VUP_MAX or 0.22
	local vUpFall = CrawlerDozer.BLADE_LIFT_VUP_FALL or -0.04
	if frac > 0.02 and dot <= desiredDot then
		return false, 0, 0, vUp, 0, mass, under, dot, desiredDot
	end
	if vUp > vUpMax or vUp < vUpFall then
		return false, 0, 0, vUp, 0, mass, under, dot, desiredDot
	end
	if not under and dot < minDot then
		return false, 0, 0, vUp, 0, mass, false, dot, desiredDot
	end

	local desired = CrawlerDozer.BLADE_LIFT_DESIRED_UP
	local err = desired - vUp
	local capMul = under and (CrawlerDozer.BLADE_LIFT_CAP_UNDER or 0.65) or CrawlerDozer.BLADE_LIFT_CAP
	if err > 0 then
		local strength = err * mass * CrawlerDozer.BLADE_LIFT_GAIN
		local cap = mass * capMul
		if strength > cap then
			strength = cap
		end
		upLua = strength
	else
		upLua = mass * CrawlerDozer.BLADE_LIFT_PITCH_ONLY
	end
	if upLua < 0.01 then
		return false
	end
	-- Near-equal couple tips the near end; pure up launches the rear into the air.
	downLua = upLua * CrawlerDozer.BLADE_LIFT_DOWN_FRAC

	dozer:getForwardVector(forward)
	local fx, fy = forward:x(), forward:z()
	local len = math.sqrt(fx * fx + fy * fy)
	if len > 0.001 then
		fx, fy = fx / len, fy / len
	else
		fx, fy = 0, 1
	end

	-- Far side of the car (past COM away from the blade).
	local back = CrawlerDozer.BLADE_LIFT_DOWN_BACK
	local bx = target:getX() + fx * back
	local by = target:getY() + fy * back
	local bz = target:getZ()
	local upZ = tipZ or dozer:getZ()

	target:applyImpulseGeneric(tipX, tipY, upZ, 0, 0, 1, upLua)
	target:applyImpulseGeneric(bx, by, bz, 0, 0, -1, downLua)
	return true, upLua, downLua, vUp, err, mass, under, dot, desiredDot
end

-- Push hulls apart in XY so nested blade/truck collision does not glue them.
local function applySeparation(dozer, target)
	if not dozer or not target or not target.applyImpulseGeneric then
		return false
	end
	local dx = target:getX() - dozer:getX()
	local dy = target:getY() - dozer:getY()
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.05 then
		dozer:getForwardVector(forward)
		dx, dy = forward:x(), forward:z()
		len = math.sqrt(dx * dx + dy * dy)
		if len < 0.001 then
			return false
		end
	end
	dx, dy = dx / len, dy / len
	local tMass = target.getFudgedMass and target:getFudgedMass() or target:getMass()
	local dMass = dozer.getFudgedMass and dozer:getFudgedMass() or dozer:getMass()
	local sepT = tMass * (CrawlerDozer.BLADE_LIFT_SEP or 0.28)
	local sepD = dMass * (CrawlerDozer.BLADE_LIFT_SEP_DOZER or 0.18)
	local tz = target:getZ()
	local dz = dozer:getZ()
	target:applyImpulseGeneric(target:getX(), target:getY(), tz, dx, dy, 0, sepT)
	if dozer.applyImpulseGeneric then
		dozer:applyImpulseGeneric(dozer:getX(), dozer:getY(), dz, -dx, -dy, 0, sepD)
	end
	return true, sepT, sepD
end

-- angle / targetAngle from BladeAnim pose. Raising = targetAngle < angle.
function CrawlerDozer.BladeLift.tick(dozer, angle, targetAngle)
	if not dozer or angle == nil then
		releaseAuth()
		return
	end

	local speed = math.abs(CrawlerDozer.forwardKmh(dozer))
	if speed > CrawlerDozer.BLADE_LIFT_MAX_KMH then
		releaseAuth()
		return
	end

	local target = CrawlerDozer.findBladeLiftTarget(dozer)
	if not target then
		releaseAuth()
		return
	end

	local tipX, tipY, tipZ = CrawlerDozer.bladeLiftTipWorld(dozer, angle)
	if not tipX then
		releaseAuth()
		return
	end

	local against = CrawlerDozer.tipAgainstVehicle and CrawlerDozer.tipAgainstVehicle(target, tipX, tipY, tipZ)
	local under = tipUnderVehicle(target, tipX, tipY, tipZ)
	local raising = targetAngle ~= nil and targetAngle < angle
	-- Nothing to do unless nested under/against or actively raising into the face.
	if not under and not against and not raising then
		releaseAuth()
		return
	end

	local now = getTimestampMs()
	local interval = CrawlerDozer.BLADE_LIFT_MS or 33
	if now - lastCoupleMs < interval then
		return
	end

	ensureAuth(dozer, target)
	lastCoupleMs = now

	-- Unstick only while nested and not raising — sep + tip couple together pops the rear.
	if (under or against) and not raising then
		applySeparation(dozer, target)
	end

	if raising then
		applyPitchCouple(dozer, target, tipX, tipY, tipZ, angle)
	end
end

function CrawlerDozer.BladeLift.clear()
	releaseAuth()
	lastCoupleMs = 0
end

function CrawlerDozer.BladeLift.probe(dozer)
	if not dozer then
		return { ok = false, error = "no_dozer" }
	end
	local angle = 0
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle then
		angle = CrawlerDozer.BladeAnim.getAngle(dozer) or 0
	end
	local targetAng = CrawlerDozer.bladeAngleForHeight(CrawlerDozer.bladeHeight(dozer))
	local raising = targetAng < angle
	local target = CrawlerDozer.findBladeLiftTarget(dozer)
	local tipX, tipY, tipZ = CrawlerDozer.bladeLiftTipWorld(dozer, angle)
	local loc = nil
	local localPhys = nil
	local under = nil
	local dot = nil
	if target then
		local p = dozer:getLocalPos(target:getX(), target:getY(), target:getZ(), Vector3f.new())
		loc = { x = p:x(), z = p:z() }
		if target.isLocalPhysicSim then
			localPhys = target:isLocalPhysicSim() and true or false
		end
		if tipX then
			under = tipUnderVehicle(target, tipX, tipY, tipZ)
		end
		if target.getUpVectorDot then
			dot = target:getUpVectorDot()
		end
	end
	return {
		ok = true,
		bladeHeight = CrawlerDozer.bladeHeight(dozer),
		angle = angle,
		targetAngle = targetAng,
		raising = raising,
		speed = CrawlerDozer.forwardKmh(dozer),
		isClient = isClient and isClient() or nil,
		isServer = isServer and isServer() or nil,
		hasLift = CrawlerDozer.BladeLift.tick ~= nil,
		targetId = target and target:getId() or nil,
		targetScript = target and target:getScript() and target:getScript():getName() or nil,
		targetLocalPhys = localPhys,
		localPos = loc,
		tip = tipX and { x = tipX, y = tipY, z = tipZ } or nil,
		under = under,
		upDot = dot,
		cap = CrawlerDozer.BLADE_LIFT_CAP,
		capUnder = CrawlerDozer.BLADE_LIFT_CAP_UNDER,
		gain = CrawlerDozer.BLADE_LIFT_GAIN,
		authTargetId = authTargetId,
	}
end

-- One-shot force apply for debug (raises nothing; just punches the couple once).
function CrawlerDozer.BladeLift.forceOnce(dozer)
	local target = CrawlerDozer.findBladeLiftTarget(dozer)
	if not dozer or not target then
		return { ok = false, error = "no_target" }
	end
	local angle = CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle(dozer) or 0
	local tipX, tipY, tipZ = CrawlerDozer.bladeLiftTipWorld(dozer, angle)
	ensureAuth(dozer, target)
	local ok, upLua, downLua, vUp, err, mass, under, dot, desiredDot =
		applyPitchCouple(dozer, target, tipX, tipY, tipZ, angle)
	local localPhys = target.isLocalPhysicSim and target:isLocalPhysicSim() or nil
	return {
		ok = ok and true or false,
		targetId = target:getId(),
		up = upLua,
		down = downLua,
		vUp = vUp,
		err = err,
		mass = mass,
		under = under,
		upDot = dot,
		wantDot = desiredDot,
		localPhys = localPhys,
		tip = { x = tipX, y = tipY, z = tipZ },
	}
end
