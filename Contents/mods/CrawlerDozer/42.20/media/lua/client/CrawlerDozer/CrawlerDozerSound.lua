-- Custom dozer audio: zoom × Vehicle Engine Volume gain, cell-wide loops, blade hydraulics.
-- Pitch/volume are quantized and refreshed on a slow timer — PZ logs every setPitch call.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Sound = CrawlerDozer.Sound or {}

local Sound = CrawlerDozer.Sound

-- vehicleId -> { engine=, track=, scrape=, winch=, blade=, bladeRaise=, *Vol=, *Pitch= }
local stateById = {}

-- PZ General-logs every setPitch; keep calls rare.
local PARAM_MS = 150
local PITCH_STEP = 0.05
local VOL_STEP = 0.05

local function vehicleId(vehicle)
	if vehicle and vehicle.getId then
		return vehicle:getId()
	end
	return tostring(vehicle)
end

local function emitterOf(vehicle)
	if not vehicle then
		return nil
	end
	if vehicle.getEmitter then
		return vehicle:getEmitter()
	end
	return nil
end

local function clamp01(t)
	if t < 0 then
		return 0
	elseif t > 1 then
		return 1
	end
	return t
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function quantize(v, step)
	if not v then
		return nil
	end
	return math.floor(v / step + 0.5) * step
end

function Sound.getGain()
	local zoomFactor = 1
	local player = getPlayer()
	if player then
		local core = getCore()
		local minZoom = core:getMinZoom()
		local maxZoom = core:getMaxZoom()
		local zoom = core:getZoom(player:getPlayerNum())
		local range = maxZoom - minZoom
		local t = 0
		if range > 0 then
			t = clamp01((zoom - minZoom) / range)
		end
		zoomFactor = 1 - 0.421 * t + 0.111 * t * t
	end
	return zoomFactor * (getCore():getOptionVehicleEngineVolume() / 10)
end

local function ensureState(id)
	local st = stateById[id]
	if not st then
		st = {}
		stateById[id] = st
	end
	return st
end

local function stopHandle(vehicle, handle)
	if not handle or handle == 0 then
		return
	end
	local emitter = emitterOf(vehicle)
	if not emitter then
		return
	end
	if emitter.stopOrTriggerSound then
		emitter:stopOrTriggerSound(handle)
	elseif emitter.stopSound then
		emitter:stopSound(handle)
	end
end

function Sound.stopHandle(vehicle, handle)
	stopHandle(vehicle, handle)
end

local function stopNamed(vehicle, st, key)
	if st[key] then
		stopHandle(vehicle, st[key])
		st[key] = nil
	end
	st[key .. "Vol"] = nil
	st[key .. "Pitch"] = nil
end

local function soundPlaying(emitter, soundName, handle)
	if not emitter then
		return false
	end
	-- Prefer name check (DumpTruck pattern); handle as fallback.
	if soundName and emitter.isPlaying and emitter:isPlaying(soundName) then
		return true
	end
	if handle and handle ~= 0 and emitter.isPlaying and emitter:isPlaying(handle) then
		return true
	end
	return false
end

local function playNew(vehicle, st, key, soundName, scale, pitch)
	local emitter = emitterOf(vehicle)
	if not emitter then
		return
	end
	-- Kill any orphaned instance of this loop before starting another.
	if soundName and emitter.stopSoundByName then
		emitter:stopSoundByName(soundName)
	end
	local handle = emitter:playSound(soundName)
	st[key] = handle
	local gain = quantize(Sound.getGain() * (scale or 1), VOL_STEP)
	if handle and handle ~= 0 then
		if emitter.setVolume then
			emitter:setVolume(handle, gain)
		end
		st[key .. "Vol"] = gain
		if pitch and emitter.setPitch then
			local qPitch = quantize(pitch, PITCH_STEP)
			emitter:setPitch(handle, qPitch)
			st[key .. "Pitch"] = qPitch
		else
			st[key .. "Pitch"] = nil
		end
	end
end

-- Start once; refresh quantized pitch/volume only when the band changes.
local function ensureLoop(vehicle, st, key, soundName, scale, pitch)
	local emitter = emitterOf(vehicle)
	if not emitter then
		return
	end
	if not soundPlaying(emitter, soundName, st[key]) then
		playNew(vehicle, st, key, soundName, scale, pitch)
		return
	end
	local handle = st[key]
	if not handle or handle == 0 then
		-- Name says playing but we lost the handle; leave it alone until stop.
		return
	end
	local gain = quantize(Sound.getGain() * (scale or 1), VOL_STEP)
	if gain ~= st[key .. "Vol"] then
		if emitter.setVolume then
			emitter:setVolume(handle, gain)
		end
		st[key .. "Vol"] = gain
	end
	if pitch then
		local qPitch = quantize(pitch, PITCH_STEP)
		if qPitch ~= st[key .. "Pitch"] then
			if emitter.setPitch then
				emitter:setPitch(handle, qPitch)
			end
			st[key .. "Pitch"] = qPitch
		end
	end
end

function Sound.play(vehicle, soundName, scale)
	local emitter = emitterOf(vehicle)
	if not emitter or not soundName then
		return nil
	end
	local handle = emitter:playSound(soundName)
	local gain = Sound.getGain() * (scale or 1)
	if handle and handle ~= 0 and emitter.setVolume then
		emitter:setVolume(handle, gain)
	end
	return handle, gain
end

function Sound.playWorld(vehicle, soundName, scale)
	return Sound.play(vehicle, soundName, scale or 1)
end

function Sound.onBladeMove(vehicle, moving, raising)
	if not vehicle then
		return
	end
	local st = ensureState(vehicleId(vehicle))
	if not moving then
		stopNamed(vehicle, st, "blade")
		st.bladeRaise = nil
		return
	end
	local wantRaise = raising and true or false
	local name = wantRaise and CrawlerDozer.SOUND_BLADE_RAISE or CrawlerDozer.SOUND_BLADE_LOWER
	local emitter = emitterOf(vehicle)
	if st.blade and st.bladeRaise == wantRaise and soundPlaying(emitter, name, st.blade) then
		return
	end
	stopNamed(vehicle, st, "blade")
	local handle, gain = Sound.play(vehicle, name, CrawlerDozer.SOUND_BLADE_VOL)
	st.blade = handle
	st.bladeVol = gain
	st.bladeRaise = wantRaise
end

local function engineRpmNorm(vehicle)
	local rpm = 0
	if vehicle.getEngineSpeed then
		rpm = vehicle:getEngineSpeed() or 0
	end
	return clamp01(rpm / (CrawlerDozer.SOUND_ENGINE_RPM_MAX or 7000))
end

local function updateEngine(vehicle, st)
	if not vehicle:isEngineRunning() then
		stopNamed(vehicle, st, "engine")
		return
	end
	local t = engineRpmNorm(vehicle)
	local pitch = lerp(CrawlerDozer.SOUND_ENGINE_PITCH_IDLE, CrawlerDozer.SOUND_ENGINE_PITCH_PEAK, t)
	local volScale = lerp(CrawlerDozer.SOUND_ENGINE_VOL_IDLE, CrawlerDozer.SOUND_ENGINE_VOL_PEAK, t)
	ensureLoop(vehicle, st, "engine", CrawlerDozer.SOUND_ENGINE_LOOP, volScale, pitch)
end

local function updateTracks(vehicle, st)
	local leftKmh, rightKmh = CrawlerDozer.trackRatesKmh(vehicle)
	local rate = math.max(math.abs(leftKmh or 0), math.abs(rightKmh or 0))
	local startKmh = CrawlerDozer.SOUND_TRACK_START_KMH
	local stopKmh = CrawlerDozer.SOUND_TRACK_STOP_KMH
	if st.track then
		if rate < stopKmh then
			stopNamed(vehicle, st, "track")
			return
		end
	elseif rate < startKmh then
		return
	end
	local maxSpeed = CrawlerDozer.MAX_SPEED_KMH or 7
	local tPitch = clamp01((rate - startKmh) / math.max(0.01, maxSpeed - startKmh))
	local pitch = lerp(CrawlerDozer.SOUND_TRACK_PITCH_MIN, CrawlerDozer.SOUND_TRACK_PITCH_MAX, tPitch)
	local fullVolKmh = CrawlerDozer.SOUND_TRACK_VOL_FULL_KMH
	local tVol = clamp01((rate - startKmh) / math.max(0.01, fullVolKmh - startKmh))
	local volScale = lerp(CrawlerDozer.SOUND_TRACK_VOL_MIN, CrawlerDozer.SOUND_TRACK_VOL_MAX, tVol)
	ensureLoop(vehicle, st, "track", CrawlerDozer.SOUND_TRACK_LOOP, volScale, pitch)
end

local function updateScrape(vehicle, st)
	local wanted = vehicle:isEngineRunning()
		and CrawlerDozer.bladeFullyDig(vehicle)
		and CrawlerDozer.forwardKmh(vehicle) >= CrawlerDozer.SCRAPE_MIN_SPEED
		and not CrawlerDozer.pushSlipping(vehicle)
	if not wanted then
		stopNamed(vehicle, st, "scrape")
		return
	end
	ensureLoop(vehicle, st, "scrape", CrawlerDozer.SOUND_DIRT_SCRAPE, CrawlerDozer.SOUND_SCRAPE_VOL, nil)
end

local function updateWinch(vehicle, st)
	local wanted = false
	if vehicle:isEngineRunning() then
		local w = CrawlerDozer.winchMod(vehicle)
		wanted = w
			and w.state == CrawlerDozer.WINCH_STATE_HOOKED
			and w.reeling == true
	end
	if not wanted then
		stopNamed(vehicle, st, "winch")
		return
	end
	ensureLoop(vehicle, st, "winch", CrawlerDozer.SOUND_WINCH_LOOP, CrawlerDozer.SOUND_WINCH_VOL, nil)
end

local function updateDozer(vehicle)
	local st = ensureState(vehicleId(vehicle))
	updateEngine(vehicle, st)
	updateTracks(vehicle, st)
	updateScrape(vehicle, st)
	updateWinch(vehicle, st)
	if st.blade then
		local name = st.bladeRaise and CrawlerDozer.SOUND_BLADE_RAISE or CrawlerDozer.SOUND_BLADE_LOWER
		if not soundPlaying(emitterOf(vehicle), name, st.blade) then
			st.blade = nil
			st.bladeVol = nil
			st.bladeRaise = nil
		end
	end
end

local lastParamMs = 0

local function onTick()
	if isServer() and not isClient() then
		return
	end
	local now = getTimestampMs()
	if now - lastParamMs < PARAM_MS then
		return
	end
	lastParamMs = now

	local player = getSpecificPlayer(0)
	if not player then
		return
	end
	local cell = player:getCell()
	if not cell then
		return
	end
	local vehicles = cell:getVehicles()
	if not vehicles then
		return
	end
	local seen = {}
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) then
			local id = vehicleId(vehicle)
			seen[id] = true
			updateDozer(vehicle)
		end
	end
	for id, _ in pairs(stateById) do
		if not seen[id] then
			stateById[id] = nil
		end
	end
end

-- Drop any prior handler (including stacked reloads).
if CrawlerDozer._soundOnTick then
	Events.OnTick.Remove(CrawlerDozer._soundOnTick)
end
CrawlerDozer._soundOnTick = onTick
Events.OnTick.Add(onTick)
