-- Dig stance: closed-loop crawl clamp (winch-style velocity error → impulse).
-- Driver client phys only; force goes through DozerImpulse (one addImpulse per tick).

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/DozerImpulse"

CrawlerDozer = CrawlerDozer or {}

local forward = Vector3f.new()
local velocity = Vector3f.new()

-- Last provider sample for MCP / debug probes.
CrawlerDozer._bladeDragDebug = CrawlerDozer._bladeDragDebug or {
	active = false,
	speedKmh = 0,
	vAlong = 0,
	crawlTiles = 0,
	strength = 0,
	localPhys = nil,
}

CrawlerDozer.registerDozerImpulseProvider("bladeDrag", function(vehicle)
	local dbg = CrawlerDozer._bladeDragDebug
	dbg.active = false
	dbg.strength = 0
	dbg.speedKmh = CrawlerDozer.forwardKmh(vehicle) or 0
	dbg.localPhys = vehicle.isLocalPhysicSim and vehicle:isLocalPhysicSim() or nil

	if not vehicle:isEngineRunning() then
		return nil
	end
	if not CrawlerDozer.bladeDig(vehicle) then
		return nil
	end

	local crawlKmh = CrawlerDozer.BLADE_CRAWL_KMH
	if crawlKmh < 0.1 then
		crawlKmh = 0.1
	end
	local crawlTiles = crawlKmh / 3.6
	dbg.crawlTiles = crawlTiles

	vehicle:getForwardVector(forward)
	local fx, fz = forward:x(), forward:z()
	local len = math.sqrt(fx * fx + fz * fz)
	if len < 0.001 then
		return nil
	end
	fx, fz = fx / len, fz / len

	vehicle:getLinearVelocity(velocity)
	local vAlong = velocity:x() * fx + velocity:z() * fz
	dbg.vAlong = vAlong
	local speedAlong = math.abs(vAlong)
	if speedAlong <= crawlTiles then
		return nil
	end

	local err = speedAlong - crawlTiles
	local mass = vehicle.getFudgedMass and vehicle:getFudgedMass() or vehicle:getMass()
	local strength = err * mass * CrawlerDozer.BLADE_DRAG_GAIN
	local cap = mass * CrawlerDozer.BLADE_DRAG_MAX
	if strength > cap then
		strength = cap
	end
	if strength < 0.01 then
		return nil
	end

	dbg.active = true
	dbg.strength = strength
	-- Oppose travel along forward (forward excess → rearward force).
	local sign = vAlong >= 0 and 1 or -1
	return -fx * strength * sign, -fz * strength * sign, 0, 0
end)

if CrawlerDozer._bladeDragBound and CrawlerDozer._bladeDragOnTick then
	Events.OnTick.Remove(CrawlerDozer._bladeDragOnTick)
	CrawlerDozer._bladeDragBound = nil
	CrawlerDozer._bladeDragOnTick = nil
end
