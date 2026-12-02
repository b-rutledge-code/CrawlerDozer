-- Combine client dozer addImpulse contributions into one call per tick.
-- BaseVehicle.addImpulse keeps a single slot; a second larger impulse in the same
-- tick clears enable and drops the first (BladeDrag / SteerAssist / winch hold).

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local providers = {}
local impulse = Vector3f.new()
local relPos = Vector3f.new()

function CrawlerDozer.registerDozerImpulseProvider(id, fn)
	if not id or type(fn) ~= "function" then
		return
	end
	providers[id] = fn
end

function CrawlerDozer.clearDozerImpulseProvider(id)
	if id then
		providers[id] = nil
	end
end

local function flush(vehicle)
	if not vehicle then
		return
	end
	-- MP: only the physics owner applies. SP/debug often reports isLocalPhysicSim=false
	-- even for the local driver; fall through when that driver is the local player.
	if vehicle.isLocalPhysicSim and not vehicle:isLocalPhysicSim() then
		local driver = vehicle.getDriver and vehicle:getDriver() or nil
		if not driver or not driver.isLocalPlayer or not driver:isLocalPlayer() then
			return
		end
	end
	local Fx, Fz, Ty = 0, 0, 0
	local any = false
	for _, fn in pairs(providers) do
		local fx, fz, rx, rz = fn(vehicle)
		if fx and fz then
			rx = rx or 0
			rz = rz or 0
			Fx = Fx + fx
			Fz = Fz + fz
			Ty = Ty + (rz * fx - rx * fz)
			any = true
		end
	end
	if not any then
		return
	end
	local f2 = Fx * Fx + Fz * Fz
	local rx, rz = 0, 0
	if f2 > 1e-6 then
		rx = -Fz * Ty / f2
		rz = Fx * Ty / f2
	end
	if math.abs(Fx) < 0.01 and math.abs(Fz) < 0.01 then
		return
	end
	if vehicle.setPhysicsActive then
		vehicle:setPhysicsActive(true)
	end
	impulse:set(Fx, 0, Fz)
	relPos:set(rx, 0, rz)
	vehicle:addImpulse(impulse, relPos)
end

local function onTick()
	local player = getSpecificPlayer(0)
	if not player then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end
	flush(vehicle)
end

CrawlerDozer._dozerImpulseOnTick = onTick

if CrawlerDozer._dozerImpulseBound then
	Events.OnTick.Remove(CrawlerDozer._dozerImpulseOnTick)
end
CrawlerDozer._dozerImpulseBound = true
Events.OnTick.Add(onTick)

-- Re-add at the end of the OnTick list so providers that set per-tick state
-- (winch hold) run first. Call from WinchControl after it registers its tick.
function CrawlerDozer.rebindDozerImpulseLate()
	if not CrawlerDozer._dozerImpulseOnTick then
		return
	end
	Events.OnTick.Remove(CrawlerDozer._dozerImpulseOnTick)
	Events.OnTick.Add(CrawlerDozer._dozerImpulseOnTick)
end
