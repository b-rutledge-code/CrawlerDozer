-- Speed-banded track clips for every CrawlerDozer near the local player.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer._skipTrackAnim = false
-- Per-vehicle debug band override (never global — each dozer keeps its own Track_Run state).
CrawlerDozer._forceTrackBandById = CrawlerDozer._forceTrackBandById or {}

local PARTS = { "TrackLeft", "TrackRight" }
local REASSERT_MS = 3000
local stateById = {}

local function bandForSpeed(kmh)
	local a = math.abs(kmh)
	if a < 0.3 then
		return "Static"
	end
	local tier
	if a < 1.5 then
		tier = "1"
	elseif a < 3 then
		tier = "2"
	elseif a < 4.5 then
		tier = "3"
	elseif a < 6 then
		tier = "4"
	else
		tier = "5"
	end
	if kmh < 0 then
		return "Rev" .. tier
	end
	return "Fwd" .. tier
end

local function vehicleId(vehicle)
	if vehicle.getId then
		return vehicle:getId()
	end
	return tostring(vehicle)
end

local function playBand(vehicle, band)
	for i = 1, #PARTS do
		local part = vehicle:getPartById(PARTS[i])
		if part then
			part:setModelVisible("Default", true)
			vehicle:playPartAnim(part, band)
		end
	end
end

local function updateDozer(vehicle, now)
	local id = vehicleId(vehicle)
	local st = stateById[id]
	if not st then
		st = { band = nil, lastPlay = 0 }
		stateById[id] = st
	end
	local forced = CrawlerDozer._forceTrackBandById[id]
	local band = forced or bandForSpeed(CrawlerDozer.forwardKmh(vehicle))
	if band ~= st.band or (now - st.lastPlay) >= REASSERT_MS then
		playBand(vehicle, band)
		st.band = band
		st.lastPlay = now
	end
end

local function onTick()
	-- TEMP: skip while diagnosing skinned bind-pose orientation.
	if CrawlerDozer._skipTrackAnim then
		return
	end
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
	local now = getTimestampMs()
	local seen = {}
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) then
			local id = vehicleId(vehicle)
			seen[id] = true
			updateDozer(vehicle, now)
		end
	end
	for id, _ in pairs(stateById) do
		if not seen[id] then
			stateById[id] = nil
		end
	end
	for id, _ in pairs(CrawlerDozer._forceTrackBandById) do
		if not seen[id] then
			CrawlerDozer._forceTrackBandById[id] = nil
		end
	end
end

if not CrawlerDozer._trackAnimBound then
	CrawlerDozer._trackAnimBound = true
	Events.OnTick.Add(onTick)
end
