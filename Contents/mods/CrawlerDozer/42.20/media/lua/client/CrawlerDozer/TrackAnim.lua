-- Speed-banded track clips for every CrawlerDozer near the local player.
-- Left/right bands follow differential track rates (speed ± steering).

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local LEFT_PARTS = { "TrackLeft", "SprocketLeft" }
local RIGHT_PARTS = { "TrackRight", "SprocketRight" }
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

function CrawlerDozer.trackBands(vehicle)
	local leftKmh, rightKmh = CrawlerDozer.trackRatesKmh(vehicle)
	return bandForSpeed(leftKmh), bandForSpeed(rightKmh)
end

local function playSide(vehicle, parts, band)
	for i = 1, #parts do
		local part = vehicle:getPartById(parts[i])
		if part then
			part:setModelVisible("Default", true)
			vehicle:playPartAnim(part, band)
		end
	end
end

local function updateDozer(vehicle, now)
	local id = CrawlerDozer.vehicleId(vehicle)
	local st = stateById[id]
	if not st then
		st = { left = nil, right = nil, lastPlay = 0 }
		stateById[id] = st
	end
	local leftBand, rightBand = CrawlerDozer.trackBands(vehicle)
	local due = (now - st.lastPlay) >= REASSERT_MS
	if leftBand ~= st.left or due then
		playSide(vehicle, LEFT_PARTS, leftBand)
		st.left = leftBand
		st.lastPlay = now
	end
	if rightBand ~= st.right or due then
		playSide(vehicle, RIGHT_PARTS, rightBand)
		st.right = rightBand
		st.lastPlay = now
	end
end

local function onTick()
	local player = getSpecificPlayer(0)
	if not player then
		return
	end
	local cell = player:getCell()
	if not cell then
		return
	end
	local dozers = CrawlerDozer.getCellDozers(cell)
	local now = getTimestampMs()
	local seen = {}
	for i = 1, #dozers do
		local vehicle = dozers[i]
		local id = CrawlerDozer.vehicleId(vehicle)
		seen[id] = true
		updateDozer(vehicle, now)
	end
	for id, _ in pairs(stateById) do
		if not seen[id] then
			stateById[id] = nil
		end
	end
end

if not CrawlerDozer._trackAnimBound then
	CrawlerDozer._trackAnimBound = true
	Events.OnTick.Add(onTick)
end
