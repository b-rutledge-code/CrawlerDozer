-- Smooth blade raise/lower via script model offset/rotate (DumpTruck bed pattern).
-- Target comes from modData.bladeHeight; scrape/push wait for bladeFullyDig.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.BladeAnim = CrawlerDozer.BladeAnim or {}

local poseById = {}

local function vehicleId(vehicle)
	if vehicle.getId then
		return vehicle:getId()
	end
	return tostring(vehicle)
end

local function onDedicatedServer()
	return isServer() and not isClient()
end

local function hingeOffset(angle)
	local theta = math.rad(angle)
	local cosine = math.cos(theta)
	local sine = math.sin(theta)
	local hy = CrawlerDozer.BLADE_HINGE_Y
	local hz = CrawlerDozer.BLADE_HINGE_Z
	local rotatedY = hy * cosine - hz * sine
	local rotatedZ = hy * sine + hz * cosine
	return hy - rotatedY, hz - rotatedZ
end

local function writeAngle(vehicle, angle)
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	if not part then
		return
	end
	local scriptPart = part:getScriptPart()
	if not scriptPart then
		return
	end
	local model = scriptPart:getModelById(CrawlerDozer.BLADE_MODEL)
	if not model then
		return
	end
	local oy, oz = hingeOffset(angle)
	model:getOffset():set(0, oy, oz)
	model:getRotate():set(angle, 0, 0)
	part:setModelVisible(CrawlerDozer.BLADE_MODEL, true)
end

local function targetAngle(vehicle)
	return CrawlerDozer.bladeAngleForHeight(CrawlerDozer.bladeHeight(vehicle))
end

local function travelRate()
	local span = math.abs(CrawlerDozer.BLADE_ANGLE_DIG - CrawlerDozer.BLADE_ANGLE_UP)
	return span / CrawlerDozer.BLADE_TRAVEL_SECONDS
end

local function poseFor(vehicle)
	local id = vehicleId(vehicle)
	local pose = poseById[id]
	if not pose then
		local target = targetAngle(vehicle)
		pose = { angle = target, target = target }
		poseById[id] = pose
		writeAngle(vehicle, pose.angle)
	end
	return pose
end

function CrawlerDozer.BladeAnim.getAngle(vehicle)
	if not vehicle then
		return 0
	end
	local pose = poseById[vehicleId(vehicle)]
	if pose then
		return pose.angle
	end
	return targetAngle(vehicle)
end

function CrawlerDozer.BladeAnim.setTarget(vehicle, height, instant)
	if onDedicatedServer() or not vehicle then
		return
	end
	local pose = poseFor(vehicle)
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height)
	if not nextHeight then
		if height == true then
			nextHeight = CrawlerDozer.BLADE_HEIGHT_DIG
		elseif height == false then
			nextHeight = CrawlerDozer.BLADE_HEIGHT_UP
		else
			nextHeight = CrawlerDozer.bladeHeight(vehicle)
		end
	end
	pose.target = CrawlerDozer.bladeAngleForHeight(nextHeight)
	if instant then
		pose.angle = pose.target
		writeAngle(vehicle, pose.angle)
	end
end

function CrawlerDozer.BladeAnim.setAngle(vehicle, angle)
	if onDedicatedServer() or not vehicle then
		return
	end
	local pose = poseFor(vehicle)
	pose.angle = angle
	pose.target = angle
	writeAngle(vehicle, pose.angle)
end

local function updateDozer(vehicle, dt)
	local pose = poseFor(vehicle)
	pose.target = targetAngle(vehicle)
	if pose.angle ~= pose.target and dt > 0 then
		local rate = travelRate()
		if pose.target < pose.angle then
			pose.angle = math.max(pose.target, pose.angle - rate * dt)
		else
			pose.angle = math.min(pose.target, pose.angle + rate * dt)
		end
	end
	writeAngle(vehicle, pose.angle)
end

local function onTick()
	if onDedicatedServer() then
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
	local dt = 1 / 60
	if GameTime and GameTime.getInstance then
		local gt = GameTime:getInstance()
		if gt and gt.getRealworldSecondsSinceLastUpdate then
			dt = gt:getRealworldSecondsSinceLastUpdate()
		end
	end
	local seen = {}
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) then
			local id = vehicleId(vehicle)
			seen[id] = true
			updateDozer(vehicle, dt)
		end
	end
	for id, _ in pairs(poseById) do
		if not seen[id] then
			poseById[id] = nil
		end
	end
end

if not CrawlerDozer._bladeAnimBound then
	CrawlerDozer._bladeAnimBound = true
	Events.OnTick.Add(onTick)
end
