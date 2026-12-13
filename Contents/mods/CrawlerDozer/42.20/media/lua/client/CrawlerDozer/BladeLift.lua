-- Pitch couple while the blade tip rises into an unoccupied car.
-- Called from BladeAnim.updateDozer (existing raise step). No Events.OnTick.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.BladeLift = CrawlerDozer.BladeLift or {}

local forward = Vector3f.new()
local velScratch = Vector3f.new()
local authTargetId = nil
local lastApplyMs = 0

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

local function applyPitchCouple(dozer, target, tipX, tipY, tipZ)
	if not target or not target.applyImpulseGeneric then
		return false
	end

	target:getLinearVelocity(velScratch)
	local vUp = velScratch:y()
	local mass = target.getFudgedMass and target:getFudgedMass() or target:getMass()
	local desired = CrawlerDozer.BLADE_LIFT_DESIRED_UP
	local err = desired - vUp
	local upLua

	if err > 0 then
		local strength = err * mass * CrawlerDozer.BLADE_LIFT_GAIN
		local cap = mass * CrawlerDozer.BLADE_LIFT_CAP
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

	local downLua = upLua
	if err > 0 then
		downLua = upLua * CrawlerDozer.BLADE_LIFT_DOWN_FRAC
	end

	dozer:getForwardVector(forward)
	local fx, fy = forward:x(), forward:z()
	local len = math.sqrt(fx * fx + fy * fy)
	if len > 0.001 then
		fx, fy = fx / len, fy / len
	else
		fx, fy = 0, 1
	end

	local back = CrawlerDozer.BLADE_LIFT_DOWN_BACK
	local bx = target:getX() - fx * back
	local by = target:getY() - fy * back
	local bz = target:getZ()
	local cz = dozer:getZ()

	target:applyImpulseGeneric(tipX, tipY, cz, 0, 0, 1, upLua)
	target:applyImpulseGeneric(bx, by, bz, 0, 0, -1, downLua)
	return true, upLua, downLua, vUp, err, mass
end

function CrawlerDozer.BladeLift.tick(dozer, angle)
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

	ensureAuth(dozer, target)
	local ok, upLua, downLua, vUp, err, mass = applyPitchCouple(dozer, target, tipX, tipY, tipZ)
	if ok then
		local now = getTimestampMs()
		if now - lastApplyMs > 400 then
			lastApplyMs = now
			print(string.format(
				"[CrawlerDozer] bladeLift target=%s mass=%.0f up=%.2f down=%.2f vUp=%.3f err=%.3f angle=%.1f",
				tostring(target:getId()), mass, upLua, downLua, vUp, err, angle
			))
		end
	end
end

function CrawlerDozer.BladeLift.clear()
	releaseAuth()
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
	if target then
		local p = dozer:getLocalPos(target:getX(), target:getY(), target:getZ(), Vector3f.new())
		loc = { x = p:x(), z = p:z() }
		if target.isLocalPhysicSim then
			localPhys = target:isLocalPhysicSim() and true or false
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
		cap = CrawlerDozer.BLADE_LIFT_CAP,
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
	local ok, upLua, downLua, vUp, err, mass = applyPitchCouple(dozer, target, tipX, tipY, tipZ)
	local localPhys = target.isLocalPhysicSim and target:isLocalPhysicSim() or nil
	return {
		ok = ok and true or false,
		targetId = target:getId(),
		up = upLua,
		down = downLua,
		vUp = vUp,
		err = err,
		mass = mass,
		localPhys = localPhys,
		tip = { x = tipX, y = tipY, z = tipZ },
	}
end
