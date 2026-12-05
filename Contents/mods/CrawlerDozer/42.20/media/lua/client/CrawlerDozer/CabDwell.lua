-- Driver dwell meter: upright zeds at cab while slow → pressure FX → breach expose.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/CabDwell"

CrawlerDozer = CrawlerDozer or {}

local meter = 0
local breached = false
local quietMs = 0
local lastThumpMs = 0
local lastClimbMs = 0
local lastPressureSyncMs = 0
local lastUpdateMs = 0
local trackedVehicleId = nil

local function sendAuth(command, args)
	local player = getPlayer()
	if not player then
		return
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, command, args)
		return
	end
	local fn = CrawlerDozer.Server and CrawlerDozer.Server[command]
	if fn then
		fn(player, args)
	end
end

local function resetLocal()
	meter = 0
	breached = false
	quietMs = 0
	lastThumpMs = 0
	lastClimbMs = 0
	lastPressureSyncMs = 0
	trackedVehicleId = nil
end

local function scanCabZombies(vehicle, player)
	local zombies = CrawlerDozer.getNearbyZombies(vehicle)
	if not zombies then
		return 0, 0
	end
	local upright = 0
	local attacking = 0
	for i = 1, #zombies do
		local obj = zombies[i]
		if CrawlerDozer.isUprightZombie(obj) then
			if CrawlerDozer.inDwellCab(vehicle, obj) then
				upright = upright + 1
			end
			-- AttackVehicleState: targeting the driver and adjacent to the hull.
			if obj:getTarget() == player and obj:isAttacking() and vehicle:isCharacterAdjacentTo(obj) then
				attacking = attacking + 1
			end
		end
	end
	return upright, attacking
end

local function playWorld(name, vehicle, volume)
	local sm = getSoundManager()
	if not sm or not vehicle then
		return
	end
	sm:PlayWorldSoundImpl(name, false, vehicle:getX(), vehicle:getY(), vehicle:getZ(), 0, 20, volume or 1.0, false)
end

local function pressureFx(vehicle, now, uprightCount, attackingCount)
	if uprightCount < 1 and not breached then
		return
	end
	if meter <= 0 and not breached then
		return
	end
	local fill = meter
	if fill < 0 then
		fill = 0
	elseif fill > 1 then
		fill = 1
	end
	-- Forced bangs only when a pack is on the hull (2+ in AttackVehicle).
	if attackingCount >= 2 then
		local interval = CrawlerDozer.DWELL_THUMP_INTERVAL_MAX
			- (CrawlerDozer.DWELL_THUMP_INTERVAL_MAX - CrawlerDozer.DWELL_THUMP_INTERVAL_MIN) * fill
		local vol = 0.35 + 0.65 * fill
		if now - lastThumpMs >= interval then
			lastThumpMs = now
			playWorld(CrawlerDozer.DWELL_THUMP_SOUND, vehicle, vol)
		end
	end

	local mul = CrawlerDozer.dwellFillMul(uprightCount)
	local msLeft = 0
	if mul > 0 and fill < 1 then
		msLeft = (1 - fill) * CrawlerDozer.DWELL_WARN_MS / mul
	end
	local imminent = fill >= CrawlerDozer.DWELL_IMMINENT_FRAC
		or (mul > 0 and fill < 1 and msLeft <= CrawlerDozer.DWELL_IMMINENT_MS)
	if imminent and not breached and uprightCount > 0 then
		if now - lastClimbMs >= CrawlerDozer.DWELL_CLIMB_INTERVAL_MS then
			lastClimbMs = now
			playWorld(CrawlerDozer.DWELL_CLIMB_SOUND, vehicle, 1.0)
		end
	end
end

local function spikeBreachPanic(player)
	if not player then
		return
	end
	player:getBodyDamage():IncreasePanic(CrawlerDozer.DWELL_BREACH_PANIC)
	-- Force the next HeartBeat tick so volume jumps with the new panic immediately.
	player:setHeartDelay(0)
end

local function clearBreachPanic(player)
	if not player then
		return
	end
	local stats = player:getStats()
	if stats:get(CharacterStat.PANIC) > 0 then
		stats:set(CharacterStat.PANIC, 0)
	end
end

local function setBreached(vehicle, value)
	if value == breached then
		return
	end
	breached = value
	local args = { vehicle = vehicle:getId() }
	if value then
		spikeBreachPanic(getPlayer())
		sendAuth("dwellBreach", args)
	else
		clearBreachPanic(getPlayer())
		sendAuth("dwellClear", args)
	end
end

function CrawlerDozer.getDwellDebug()
	local player = getPlayer()
	local panic = 0
	if player then
		panic = player:getStats():get(CharacterStat.PANIC)
	end
	return {
		meter = meter,
		breached = breached,
		quietMs = quietMs,
		trackedVehicleId = trackedVehicleId,
		panic = panic,
		breachPanic = CrawlerDozer.DWELL_BREACH_PANIC,
	}
end

function CrawlerDozer.debugSpikeBreachPanic()
	spikeBreachPanic(getPlayer())
	return CrawlerDozer.getDwellDebug()
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnPlayerUpdate.Remove(CrawlerDozer.onDwellPlayerUpdate)
Events.OnEnterVehicle.Remove(CrawlerDozer.onDwellEnterVehicle)
Events.OnExitVehicle.Remove(CrawlerDozer.onDwellExitVehicle)

function CrawlerDozer.onDwellPlayerUpdate(player)
	if not player or player ~= getPlayer() then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end
	trackedVehicleId = vehicle:getId()

	local now = getTimestampMs()
	local dt = 0
	if lastUpdateMs > 0 then
		dt = now - lastUpdateMs
	end
	lastUpdateMs = now
	if dt <= 0 then
		return
	end
	if dt > 500 then
		dt = 500
	end

	local upright, attacking = scanCabZombies(vehicle, player)
	local speedOkToBuild = math.abs(CrawlerDozer.forwardKmh(vehicle)) <= CrawlerDozer.DWELL_CLEAR_KMH
	local clearing = CrawlerDozer.dwellClearWanted(vehicle)

	if clearing then
		quietMs = 0
		meter = meter - dt / CrawlerDozer.DWELL_DRAIN_MOVE_MS
		if meter < 0 then
			meter = 0
		end
		if breached then
			setBreached(vehicle, false)
		end
	elseif upright > 0 and speedOkToBuild then
		quietMs = 0
		local mul = CrawlerDozer.dwellFillMul(upright)
		meter = meter + (dt / CrawlerDozer.DWELL_WARN_MS) * mul
		if meter >= 1 then
			meter = 1
			if not breached then
				setBreached(vehicle, true)
			end
		elseif not breached and now - lastPressureSyncMs >= CrawlerDozer.DWELL_PRESSURE_SYNC_MS then
			lastPressureSyncMs = now
			sendAuth("dwellPressure", { vehicle = vehicle:getId() })
		end
	elseif upright == 0 then
		quietMs = quietMs + dt
		meter = meter - dt / CrawlerDozer.DWELL_DRAIN_QUIET_MS
		if meter < 0 then
			meter = 0
		end
		if breached and quietMs >= CrawlerDozer.DWELL_QUIET_UNBREACH_MS then
			if meter > CrawlerDozer.DWELL_QUIET_CLAMP then
				meter = CrawlerDozer.DWELL_QUIET_CLAMP
			end
			setBreached(vehicle, false)
		end
	else
		-- Moving under clear with blade down (or similar): hold meter, stay breached if already.
		quietMs = 0
	end

	-- Outside breach, hold panic at 0 so the spike cannot linger after clear/reload desync.
	if not breached then
		clearBreachPanic(player)
	end

	pressureFx(vehicle, now, upright, attacking)
end

function CrawlerDozer.onDwellEnterVehicle(character)
	if character ~= getPlayer() then
		return
	end
	local vehicle = character:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	clearBreachPanic(character)
	resetLocal()
	lastUpdateMs = 0
	sendAuth("dwellClear", { vehicle = vehicle:getId() })
end

function CrawlerDozer.onDwellExitVehicle(character)
	if character ~= getPlayer() then
		return
	end
	-- OnExitVehicle fires after vehicle:exit; character:getVehicle() is nil.
	if trackedVehicleId ~= nil then
		sendAuth("dwellClear", { vehicle = trackedVehicleId })
	end
	clearBreachPanic(character)
	resetLocal()
	lastUpdateMs = 0
end

Events.OnPlayerUpdate.Add(CrawlerDozer.onDwellPlayerUpdate)
Events.OnEnterVehicle.Add(CrawlerDozer.onDwellEnterVehicle)
Events.OnExitVehicle.Add(CrawlerDozer.onDwellExitVehicle)
