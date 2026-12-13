-- Pitch couple while the blade tip rises into an unoccupied car.
-- Called from BladeAnim.updateDozer (existing raise step). No Events.OnTick.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.BladeLift = CrawlerDozer.BladeLift or {}

local forward = Vector3f.new()
local velScratch = Vector3f.new()
local authTargetId = nil

local function releaseAuth()
	if not authTargetId then
		return
	end
	CrawlerDozer.sendClientAuth("bladeLiftRelease", { target = authTargetId })
	authTargetId = nil
end

local function ensureAuth(dozer, target)
	local tid = target:getId()
	if authTargetId == tid then
		return
	end
	if authTargetId then
		releaseAuth()
	end
	authTargetId = tid
	CrawlerDozer.sendClientAuth("bladeLiftGrant", {
		vehicle = dozer:getId(),
		target = tid,
	})
end

local function applyPitchCouple(dozer, target, tipX, tipY, tipZ)
	if not target or not target.applyImpulseGeneric then
		return
	end
	if target.setPhysicsActive then
		target:setPhysicsActive(true)
	end

	target:getLinearVelocity(velScratch)
	local vUp = velScratch:y()
	local mass = target.getFudgedMass and target:getFudgedMass() or target:getMass()
	local desired = CrawlerDozer.BLADE_LIFT_DESIRED_UP
	local err = desired - vUp
	local scale = CrawlerDozer.BLADE_LIFT_BULLET_SCALE
	local upLua

	if err > 0 then
		local strength = err * mass * CrawlerDozer.BLADE_LIFT_GAIN
		local cap = mass * CrawlerDozer.BLADE_LIFT_CAP
		if strength > cap then
			strength = cap
		end
		upLua = strength / scale
	else
		-- At/above desired up speed: equal couple so the rest of the raise only pitches.
		upLua = (mass * CrawlerDozer.BLADE_LIFT_CAP * 0.25) / scale
	end

	if upLua < 0.01 then
		return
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

	-- dir (0,0,±1) → Bullet up/down; fromZ feeds vertical lever (see BaseVehicle.applyImpulseGeneric).
	target:applyImpulseGeneric(tipX, tipY, tipZ, 0, 0, 1, upLua)
	target:applyImpulseGeneric(bx, by, bz, 0, 0, -1, downLua)
end

-- dozer: local player's driven crawler. angle: current BladeAnim hinge degrees.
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
	applyPitchCouple(dozer, target, tipX, tipY, tipZ)
end

function CrawlerDozer.BladeLift.clear()
	releaseAuth()
end
