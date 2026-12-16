-- Custom dozer audio: zoom × Vehicle Engine Volume gain, cell-wide loops, blade hydraulics,
-- and surface grit under the track rumble (hard/gravel/soft/wet from floor material).
-- Pitch/volume are quantized and refreshed on a slow timer — PZ logs every setPitch call.
-- Stops always go by sound name (not just handle) so a wiped/orphaned state cannot leave
-- the diesel/track loops running after engine-off (MP open-server report).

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

local function stopByName(emitter, soundName)
	if not emitter or not soundName or not emitter.stopSoundByName then
		return
	end
	emitter:stopSoundByName(soundName)
end

-- Resolve the script name(s) for a tracked loop key so stop always kills by name
-- even after a lost handle / wiped state (MP open-server stuck diesel).
local function namesForKey(key)
	if key == "engine" then
		return { CrawlerDozer.SOUND_ENGINE_LOOP }
	elseif key == "track" then
		return { CrawlerDozer.SOUND_TRACK_LOOP }
	elseif key == "scrape" then
		return { CrawlerDozer.SOUND_DIRT_SCRAPE }
	elseif key == "winch" then
		return { CrawlerDozer.SOUND_WINCH_LOOP }
	elseif key == "surface" then
		return {
			CrawlerDozer.SOUND_SURFACE_HARD,
			CrawlerDozer.SOUND_SURFACE_GRAVEL,
			CrawlerDozer.SOUND_SURFACE_SOFT,
			CrawlerDozer.SOUND_SURFACE_WET,
		}
	elseif key == "blade" then
		return { CrawlerDozer.SOUND_BLADE_RAISE, CrawlerDozer.SOUND_BLADE_LOWER }
	end
	return nil
end

local function stopNamed(vehicle, st, key)
	local emitter = emitterOf(vehicle)
	if st[key] then
		stopHandle(vehicle, st[key])
		st[key] = nil
	end
	-- Always stop by name — handle-only stop leaves orphans when state was wiped
	-- or stopOrTriggerSound missed a loop instance.
	local names = namesForKey(key)
	if names then
		for i = 1, #names do
			stopByName(emitter, names[i])
		end
	end
	st[key .. "Vol"] = nil
	st[key .. "Pitch"] = nil
end

local function stopAll(vehicle, st)
	if not st then
		return
	end
	stopNamed(vehicle, st, "engine")
	stopNamed(vehicle, st, "track")
	stopNamed(vehicle, st, "surface")
	stopNamed(vehicle, st, "scrape")
	stopNamed(vehicle, st, "winch")
	stopNamed(vehicle, st, "blade")
	st.bladeRaise = nil
	st.surfaceName = nil
	st.surfaceBucket = nil
	st.surfacePending = nil
	st.surfacePendingSince = nil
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
	stopByName(emitter, soundName)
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
		-- Name is playing but we lost the handle (state wipe / MP desync) — reclaim.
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
	local st = ensureState(CrawlerDozer.vehicleId(vehicle))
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
			stopNamed(vehicle, st, "track")
			stopNamed(vehicle, st, "surface")
			st.surfaceName = nil
			st.surfaceBucket = nil
			st.surfacePending = nil
			st.surfacePendingSince = nil
			return
		end
	elseif rate < startKmh then
		stopNamed(vehicle, st, "surface")
		st.surfaceName = nil
		st.surfaceBucket = nil
		st.surfacePending = nil
		st.surfacePendingSince = nil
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
		stopNamed(vehicle, st, "surface")
		st.surfaceName = nil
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
	local st = ensureState(CrawlerDozer.vehicleId(vehicle))
	st.vehicle = vehicle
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

local function resolveVehicle(id, st)
	if st and st.vehicle then
		return st.vehicle
	end
	if getVehicleById and id ~= nil then
		return getVehicleById(id)
	end
	return nil
end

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
			-- Stop before dropping state — wiping handles alone left diesel looping.
			stopAll(resolveVehicle(id, st), st)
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
