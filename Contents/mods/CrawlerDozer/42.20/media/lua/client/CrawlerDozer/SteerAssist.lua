-- Low-speed yaw assist for tracked-style turns under PZ’s wheeled controller.
-- Client local-phys only; force goes through DozerImpulse (one addImpulse per tick).

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/DozerImpulse"

CrawlerDozer = CrawlerDozer or {}

local forward = Vector3f.new()

CrawlerDozer.registerDozerImpulseProvider("steerAssist", function(vehicle)
	if not vehicle:isEngineRunning() then
		return nil
	end
	local steer = vehicle:getCurrentSteering()
	if not steer or math.abs(steer) < CrawlerDozer.YAW_STEER_MIN then
		return nil
	end

	local speed = CrawlerDozer.forwardKmh(vehicle) or 0
	local absSpeed = math.abs(speed)
	local fade = 1.0 - (absSpeed / CrawlerDozer.MAX_SPEED_KMH)
	if fade < 0 then
		fade = 0
	elseif fade > 1 then
		fade = 1
	end
	if fade <= 0.01 then
		return nil
	end

	local gas = vehicle.isGasPedalPressed and vehicle:isGasPedalPressed()
	local gasMul = gas and CrawlerDozer.YAW_GAS_MUL or CrawlerDozer.YAW_IDLE_MUL
	local mass = vehicle.getFudgedMass and vehicle:getFudgedMass() or vehicle:getMass()
	local strength = mass * CrawlerDozer.YAW_ASSIST * math.abs(steer) * fade * gasMul
	if strength < 0.01 then
		return nil
	end

	vehicle:getForwardVector(forward)
	local fx, fz = forward:x(), forward:z()
	local len = math.sqrt(fx * fx + fz * fz)
	if len < 0.001 then
		return nil
	end
	fx, fz = fx / len, fz / len
	-- Positive steer = left turn → leftward force at the nose.
	local sign = steer > 0 and 1 or -1
	local lx, lz = -fz * sign, fx * sign
	local nose = CrawlerDozer.YAW_NOSE_M
	return lx * strength, lz * strength, fx * nose, fz * nose
end)

if CrawlerDozer._steerAssistBound and CrawlerDozer._steerAssistOnTick then
	Events.OnTick.Remove(CrawlerDozer._steerAssistOnTick)
	CrawlerDozer._steerAssistBound = nil
	CrawlerDozer._steerAssistOnTick = nil
end
