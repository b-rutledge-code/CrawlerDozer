-- Custom dozer audio: zoom × Vehicle Engine Volume gain, cell-wide loops, blade hydraulics,
-- and surface grit under the track rumble (hard/gravel/soft/wet from floor material).
-- Pitch/volume are quantized and refreshed on a slow timer — PZ logs every setPitch call.
-- Ownership is by local playSoundImpl handle: stop that handle, never drop state without stopping first.
-- Stops resolve the vehicle via getVehicleById(id) (cached userdata can go stale for listeners).
-- Handles stay in the table until stop succeeds or the handle is already not playing on a live emitter.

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

local function handlePlaying(emitter, handle)
	return handle
		and handle ~= 0
		and emitter
		and emitter.isPlaying
		and emitter:isPlaying(handle)
		and true
		or false
end

local function stopHandle(vehicle, handle)
	if not handle or handle == 0 then
		return false
	end
	local emitter = emitterOf(vehicle)
	if not emitter then
		return false
	end
	-- Vanilla EngineSound stops with stopSound on a playSoundImpl handle.
	emitter:stopSound(handle)
	return not handlePlaying(emitter, handle)
end

function Sound.stopHandle(vehicle, handle)
	stopHandle(vehicle, handle)
end

-- Prefer live net lookup; cached st.vehicle can be stale on listener clients.
local function resolveVehicle(id, st, hint)
	if getVehicleById and id ~= nil then
		local v = getVehicleById(id)
		if v then
			if st then
				st.vehicle = v
			end
			return v
		end
	end
	if hint then
		return hint
	end
	if st and st.vehicle then
		return st.vehicle
	end
	return nil
end

-- Stop one owned loop by handle. Clears the table slot only after a successful stop
-- (or the handle is already not playing on a live emitter). Returns true if the slot is clear.
local function stopKey(st, key, hintVehicle)
	local handle = st[key]
	if not handle or handle == 0 then
		st[key] = nil
		st[key .. "Vol"] = nil
		st[key .. "Pitch"] = nil
		return true
	end
	local id = st.id
	local vehicle = resolveVehicle(id, st, hintVehicle)
	local emitter = emitterOf(vehicle)
	if not vehicle or not emitter then
		return false
	end
	if not handlePlaying(emitter, handle) then
		st[key] = nil
		st[key .. "Vol"] = nil
		st[key .. "Pitch"] = nil
		return true
	end
	if not stopHandle(vehicle, handle) then
		return false
	end
	st[key] = nil
	st[key .. "Vol"] = nil
	st[key .. "Pitch"] = nil
	return true
end

local function stopAll(st, hintVehicle)
	if not st then
		return true
	end
	local ok = true
	ok = stopKey(st, "engine", hintVehicle) and ok
	ok = stopKey(st, "track", hintVehicle) and ok
	ok = stopKey(st, "surface", hintVehicle) and ok
	ok = stopKey(st, "scrape", hintVehicle) and ok
	ok = stopKey(st, "winch", hintVehicle) and ok
	ok = stopKey(st, "blade", hintVehicle) and ok
	if ok then
		st.bladeRaise = nil
		st.surfaceName = nil
		st.surfaceBucket = nil
		st.surfacePending = nil
		st.surfacePendingSince = nil
	end
	return ok
end

local function playNew(vehicle, st, key, soundName, scale, pitch)
	local emitter = emitterOf(vehicle)
	if not emitter then
		return
	end
	-- Replace: only start another after the previous handle is actually cleared.
	if st[key] then
		if not stopKey(st, key, vehicle) then
			return
		end
	end
	-- Local-only start (vanilla EngineSound). playSound relays in MP and leaves unowned copies.
	local handle = vehicle:playSoundImpl(soundName, nil)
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
	local handle = st[key]
	if not handlePlaying(emitter, handle) then
		playNew(vehicle, st, key, soundName, scale, pitch)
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

function Sound.play(vehicle, soundName, scale, pitch)
	local emitter = emitterOf(vehicle)
	if not emitter or not soundName then
		return nil
	end
	local handle = emitter:playSound(soundName)
	local gain = Sound.getGain() * (scale or 1)
	if handle and handle ~= 0 then
		if emitter.setVolume then
			emitter:setVolume(handle, gain)
		end
		if pitch and emitter.setPitch then
			emitter:setPitch(handle, pitch)
		end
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
	local id = CrawlerDozer.vehicleId(vehicle)
	local st = ensureState(id)
	st.id = id
	st.vehicle = vehicle
	if not moving then
		stopKey(st, "blade", vehicle)
		st.bladeRaise = nil
		return
	end
	local wantRaise = raising and true or false
	local name = wantRaise and CrawlerDozer.SOUND_BLADE_RAISE or CrawlerDozer.SOUND_BLADE_LOWER
	if st.bladeRaise == wantRaise and handlePlaying(emitterOf(vehicle), st.blade) then
		return
	end
	if not stopKey(st, "blade", vehicle) then
		return
	end
	-- Stored blade loop: same local-only ownership as playNew.
	playNew(vehicle, st, "blade", name, CrawlerDozer.SOUND_BLADE_VOL, nil)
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
		stopKey(st, "engine", vehicle)
		return
	end
	local t = engineRpmNorm(vehicle)
	local pitch = lerp(CrawlerDozer.SOUND_ENGINE_PITCH_IDLE, CrawlerDozer.SOUND_ENGINE_PITCH_PEAK, t)
	local volScale = lerp(CrawlerDozer.SOUND_ENGINE_VOL_IDLE, CrawlerDozer.SOUND_ENGINE_VOL_PEAK, t)
	ensureLoop(vehicle, st, "engine", CrawlerDozer.SOUND_ENGINE_LOOP, volScale, pitch)
end

local function scrapeWanted(vehicle)
	return vehicle:isEngineRunning()
		and CrawlerDozer.bladeFullyDig(vehicle)
		and CrawlerDozer.forwardKmh(vehicle) >= CrawlerDozer.SCRAPE_MIN_SPEED
		and not CrawlerDozer.pushSlipping(vehicle)
end

local function commitSurfaceBucket(st, bucket, nowMs)
	local holdMs = CrawlerDozer.SOUND_SURFACE_HOLD_MS or 200
	if not st.surfaceBucket then
		st.surfaceBucket = bucket
		st.surfacePending = bucket
		st.surfacePendingSince = nowMs
		return bucket
	end
	if st.surfacePending ~= bucket then
		st.surfacePending = bucket
		st.surfacePendingSince = nowMs
	end
	if st.surfacePending ~= st.surfaceBucket
		and (nowMs - (st.surfacePendingSince or nowMs)) >= holdMs
	then
		st.surfaceBucket = st.surfacePending
	end
	return st.surfaceBucket
end

local function updateTracks(vehicle, st)
	local leftKmh, rightKmh = CrawlerDozer.trackRatesKmh(vehicle)
	local rate = math.max(math.abs(leftKmh or 0), math.abs(rightKmh or 0))
	local startKmh = CrawlerDozer.SOUND_TRACK_START_KMH
	local stopKmh = CrawlerDozer.SOUND_TRACK_STOP_KMH
	if st.track then
		if rate < stopKmh then
			stopKey(st, "track", vehicle)
			stopKey(st, "surface", vehicle)
			if not st.track and not st.surface then
				st.surfaceName = nil
				st.surfaceBucket = nil
				st.surfacePending = nil
				st.surfacePendingSince = nil
			end
			return
		end
	elseif rate < startKmh then
		stopKey(st, "surface", vehicle)
		if not st.surface then
			st.surfaceName = nil
			st.surfaceBucket = nil
			st.surfacePending = nil
			st.surfacePendingSince = nil
		end
		return
	end
	local maxSpeed = CrawlerDozer.MAX_SPEED_KMH or 7
	local tPitch = clamp01((rate - startKmh) / math.max(0.01, maxSpeed - startKmh))
	local pitch = lerp(CrawlerDozer.SOUND_TRACK_PITCH_MIN, CrawlerDozer.SOUND_TRACK_PITCH_MAX, tPitch)
	local fullVolKmh = CrawlerDozer.SOUND_TRACK_VOL_FULL_KMH
	local tVol = clamp01((rate - startKmh) / math.max(0.01, fullVolKmh - startKmh))
	local volScale = lerp(CrawlerDozer.SOUND_TRACK_VOL_MIN, CrawlerDozer.SOUND_TRACK_VOL_MAX, tVol)
	ensureLoop(vehicle, st, "track", CrawlerDozer.SOUND_TRACK_LOOP, volScale, pitch)

	local nowMs = getTimestampMs()
	local bucket = commitSurfaceBucket(st, CrawlerDozer.surfaceBucket(vehicle), nowMs)
	local surfaceName = CrawlerDozer.surfaceSoundName(bucket)
	if st.surfaceName and st.surfaceName ~= surfaceName then
		if stopKey(st, "surface", vehicle) then
			st.surfaceName = nil
		end
	end
	local bucketVol = 1.0
	local bucketVols = CrawlerDozer.SOUND_SURFACE_BUCKET_VOL
	if bucketVols and bucket and bucketVols[bucket] then
		bucketVol = bucketVols[bucket]
	end
	local surfaceVol = (CrawlerDozer.SOUND_SURFACE_VOL or 0.55) * bucketVol * volScale
	if scrapeWanted(vehicle) then
		surfaceVol = 0
	end
	ensureLoop(vehicle, st, "surface", surfaceName, surfaceVol, pitch)
	st.surfaceName = surfaceName
end

local function updateScrape(vehicle, st)
	local wanted = scrapeWanted(vehicle)
	if not wanted then
		stopKey(st, "scrape", vehicle)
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
		stopKey(st, "winch", vehicle)
		return
	end
	ensureLoop(vehicle, st, "winch", CrawlerDozer.SOUND_WINCH_LOOP, CrawlerDozer.SOUND_WINCH_VOL, nil)
end

local function updateDozer(vehicle)
	local id = CrawlerDozer.vehicleId(vehicle)
	local st = ensureState(id)
	st.id = id
	st.vehicle = vehicle
	updateEngine(vehicle, st)
	updateTracks(vehicle, st)
	updateScrape(vehicle, st)
	updateWinch(vehicle, st)
	if st.blade and not handlePlaying(emitterOf(vehicle), st.blade) then
		st.blade = nil
		st.bladeVol = nil
		st.bladeRaise = nil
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
	local dozers = CrawlerDozer.getCellDozers(cell)
	local seen = {}
	for i = 1, #dozers do
		local vehicle = dozers[i]
		local id = CrawlerDozer.vehicleId(vehicle)
		seen[id] = true
		updateDozer(vehicle)
	end
	for id, st in pairs(stateById) do
		if not seen[id] then
			st.id = st.id or id
			-- Listener/cell-leave: keep the row until every handle actually stops.
			if stopAll(st, nil) then
				stateById[id] = nil
			end
		end
	end
end

-- Drop any prior handler (including stacked reloads).
if CrawlerDozer._soundOnTick then
	Events.OnTick.Remove(CrawlerDozer._soundOnTick)
end
CrawlerDozer._soundOnTick = onTick
Events.OnTick.Add(onTick)
