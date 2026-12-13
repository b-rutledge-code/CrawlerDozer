-- Smooth blade raise/lower via per-dozer pooled script models (DumpTruckBed sticky slots).
-- Target comes from modData.bladeHeight; scrape/push wait for bladeFullyDig.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/BladeLift"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.BladeAnim = CrawlerDozer.BladeAnim or {}

local poseById = {}
local slotOwner = {}
local VIS_SYNC_MS = 1500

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

local function modelIdForSlot(slotId)
	return CrawlerDozer.BLADE_POOL_MODELS[slotId]
end

local function writeModelAngle(scriptPart, modelId, angle)
	local model = scriptPart:getModelById(modelId)
	if not model then
		return
	end
	local oy, oz = hingeOffset(angle)
	model:getOffset():set(0, oy, oz)
	model:getRotate():set(angle, 0, 0)
end

-- ModelInfo.part / .scriptModel are public Java fields but not Lua-indexable
-- ("attempted index: part of non-table"). Read them via debug reflection only —
-- getNumClassFields throws IllegalStateException when Core.debug is false, and
-- pcall still dumps ERROR spam to console.txt every sync.
local function classField(obj, name)
	if not obj or not isDebugEnabled or not isDebugEnabled() then
		return nil
	end
	if not getNumClassFields or not getClassField or not getClassFieldVal then
		return nil
	end
	local ok, n = pcall(getNumClassFields, obj)
	if not ok or not n then
		return nil
	end
	for i = 0, n - 1 do
		local okF, f = pcall(getClassField, obj, i)
		if okF and f and f.getName and f:getName() == name then
			local okV, val = pcall(getClassFieldVal, obj, f)
			if okV then
				return val
			end
			return nil
		end
	end
	return nil
end

-- Hide every Blade ModelInfo whose scriptModel id is not activeModel.
-- After a script reload, part:setModelVisible(id, false) only matches *current*
-- part/scriptModel object identity and leaves stale PoseUp/Default/PoseDig drawing.
-- Match by part id string (stale ModelInfo.part != live getPartById), then
-- ArrayList:remove(info) + ModelManager rebuild.
local function syncAllVisibility(vehicle, part, activeModel)
	if not vehicle or not part or not activeModel then
		return
	end
	local bladePartId = CrawlerDozer.BLADE_PART
	local models = classField(vehicle, "models") or vehicle.models
	local stripped = false
	if models and models.size then
		for i = models:size() - 1, 0, -1 do
			local info = models:get(i)
			local infoPart = classField(info, "part")
			local infoPartId = infoPart and infoPart.getId and infoPart:getId() or nil
			local sm = classField(info, "scriptModel")
			if infoPartId == bladePartId and sm then
				local id = sm.getId and sm:getId() or nil
				if id and id ~= activeModel then
					models:remove(info)
					stripped = true
				end
			end
		end
	end
	if stripped and ModelManager and ModelManager.instance then
		ModelManager.instance:Remove(vehicle)
		ModelManager.instance:addVehicle(vehicle)
	end
	for _, modelId in ipairs(CrawlerDozer.BLADE_ALL_MODELS) do
		part:setModelVisible(modelId, modelId == activeModel)
	end
end

local function markVisibilitySynced(pose, part, activeModel)
	pose.lastSyncedModel = activeModel
	pose.lastSyncedPart = part
	pose.lastSyncMs = getTimestampMs()
end

local function syncVisibilityIfNeeded(vehicle, pose, part)
	if not part or not pose.activeModel then
		return
	end
	local now = getTimestampMs()
	local due = not pose.lastSyncMs or (now - pose.lastSyncMs) >= VIS_SYNC_MS
	if pose.lastSyncedModel == pose.activeModel
		and pose.lastSyncedPart == part
		and not due
	then
		return
	end
	syncAllVisibility(vehicle, part, pose.activeModel)
	markVisibilitySynced(pose, part, pose.activeModel)
end

local function targetAngle(vehicle)
	return CrawlerDozer.bladeAngleForHeight(CrawlerDozer.bladeHeight(vehicle))
end

local function travelRate()
	local span = math.abs(CrawlerDozer.BLADE_ANGLE_DIG - CrawlerDozer.BLADE_ANGLE_UP)
	return span / CrawlerDozer.BLADE_TRAVEL_SECONDS
end

local function clearSlotOwner(slotId, id)
	if slotId and slotOwner[slotId] == id then
		slotOwner[slotId] = nil
	end
end

local function releaseSlot(vehicle, pose)
	if not pose.slotId then
		return
	end
	local id = CrawlerDozer.vehicleId(vehicle)
	clearSlotOwner(pose.slotId, id)
	pose.slotId = nil
	local restModel = CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(vehicle))
	pose.activeModel = restModel
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	if part then
		syncAllVisibility(vehicle, part, restModel)
		markVisibilitySynced(pose, part, restModel)
	end
end

local function reclaimIdleSlot(exceptId)
	for id, pose in pairs(poseById) do
		if id ~= exceptId and pose.slotId and pose.angle == pose.target and pose.vehicle then
			local slotId = pose.slotId
			releaseSlot(pose.vehicle, pose)
			return slotId
		end
	end
	return nil
end

local function acquireSlot(id)
	for i = 1, CrawlerDozer.BLADE_POOL_SIZE do
		if not slotOwner[i] then
			slotOwner[i] = id
			return i
		end
	end
	local reclaimed = reclaimIdleSlot(id)
	if reclaimed then
		slotOwner[reclaimed] = id
		return reclaimed
	end
	return nil
end

local function bindLiveSlot(vehicle, pose, slotId)
	pose.slotId = slotId
	pose.activeModel = modelIdForSlot(slotId)
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	if not part then
		return
	end
	local scriptPart = part:getScriptPart()
	if not scriptPart then
		return
	end
	writeModelAngle(scriptPart, pose.activeModel, pose.angle)
	syncAllVisibility(vehicle, part, pose.activeModel)
	markVisibilitySynced(pose, part, pose.activeModel)
end

local function ensureLiveSlot(vehicle, pose)
	if pose.slotId then
		return pose.slotId
	end
	local id = CrawlerDozer.vehicleId(vehicle)
	local slotId = acquireSlot(id)
	if slotId then
		bindLiveSlot(vehicle, pose, slotId)
	else
		pose.activeModel = CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(vehicle))
		local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
		if part then
			syncAllVisibility(vehicle, part, pose.activeModel)
			markVisibilitySynced(pose, part, pose.activeModel)
		end
	end
	return pose.slotId
end

local function writeAngle(vehicle, angle)
	local pose = poseById[CrawlerDozer.vehicleId(vehicle)]
	if not pose or not pose.slotId or not pose.activeModel then
		return
	end
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	if not part then
		return
	end
	local scriptPart = part:getScriptPart()
	if not scriptPart then
		return
	end
	writeModelAngle(scriptPart, pose.activeModel, angle)
end


local function poseFor(vehicle)
	local id = CrawlerDozer.vehicleId(vehicle)
	local pose = poseById[id]
	if not pose then
		local target = targetAngle(vehicle)
		pose = {
			angle = target,
			target = target,
			slotId = nil,
			activeModel = nil,
			vehicle = vehicle,
		}
		poseById[id] = pose
		local slotId = acquireSlot(id)
		if slotId then
			bindLiveSlot(vehicle, pose, slotId)
		else
			pose.activeModel = CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(vehicle))
			local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
			if part then
				syncAllVisibility(vehicle, part, pose.activeModel)
				markVisibilitySynced(pose, part, pose.activeModel)
			end
		end
	else
		pose.vehicle = vehicle
	end
	return pose
end

function CrawlerDozer.BladeAnim.getAngle(vehicle)
	if not vehicle then
		return 0
	end
	local pose = poseById[CrawlerDozer.vehicleId(vehicle)]
	if pose then
		return pose.angle
	end
	return targetAngle(vehicle)
end

function CrawlerDozer.BladeAnim.isMoving(vehicle)
	if not vehicle then
		return false
	end
	local pose = poseById[CrawlerDozer.vehicleId(vehicle)]
	if not pose then
		return false
	end
	return math.abs(pose.angle - pose.target) > 0.25
end

function CrawlerDozer.BladeAnim.getActiveModelId(vehicle)
	if not vehicle then
		return nil
	end
	local pose = poseById[CrawlerDozer.vehicleId(vehicle)]
	if pose and pose.activeModel then
		return pose.activeModel
	end
	return CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(vehicle))
end

function CrawlerDozer.BladeAnim.setTarget(vehicle, height, instant)
	if onDedicatedServer() or not vehicle then
		return
	end
	local pose = poseFor(vehicle)
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.bladeHeight(vehicle)
	pose.target = CrawlerDozer.bladeAngleForHeight(nextHeight)
	if pose.angle ~= pose.target or instant then
		ensureLiveSlot(vehicle, pose)
	end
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
	ensureLiveSlot(vehicle, pose)
	writeAngle(vehicle, pose.angle)
end

local function updateDozer(vehicle, dt)
	local pose = poseFor(vehicle)
	pose.target = targetAngle(vehicle)
	local moving = pose.angle ~= pose.target
	if moving then
		ensureLiveSlot(vehicle, pose)
	end
	if moving and dt > 0 then
		local rate = travelRate()
		if pose.target < pose.angle then
			pose.angle = math.max(pose.target, pose.angle - rate * dt)
		else
			pose.angle = math.min(pose.target, pose.angle + rate * dt)
		end
	end
	-- Raise = tip rises = angle decreases (more negative). Notify sound each tick.
	if CrawlerDozer.Sound and CrawlerDozer.Sound.onBladeMove then
		CrawlerDozer.Sound.onBladeMove(vehicle, moving, pose.target < pose.angle)
	end
	if moving and pose.slotId then
		writeAngle(vehicle, pose.angle)
	end
	local part = vehicle:getPartById(CrawlerDozer.BLADE_PART)
	syncVisibilityIfNeeded(vehicle, pose, part)
end

-- Tip rising into a car: pitch couple from BladeLift (no separate OnTick).
local function tickBladeLift(vehicle, pose, localPlayer)
	if not CrawlerDozer.BladeLift or not CrawlerDozer.BladeLift.tick then
		return
	end
	if not localPlayer or vehicle:getDriver() ~= localPlayer then
		return
	end
	-- Raise = tip rises = angle decreases toward a lower target.
	if pose.target < pose.angle then
		CrawlerDozer.BladeLift.tick(vehicle, pose.angle)
	elseif CrawlerDozer.BladeLift.clear then
		CrawlerDozer.BladeLift.clear()
	end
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
	local dozers = CrawlerDozer.getCellDozers(cell)
	local dt = 1 / 60
	if GameTime and GameTime.getInstance then
		local gt = GameTime:getInstance()
		if gt and gt.getRealworldSecondsSinceLastUpdate then
			dt = gt:getRealworldSecondsSinceLastUpdate()
		end
	end
	local seen = {}
	for i = 1, #dozers do
		local vehicle = dozers[i]
		local id = CrawlerDozer.vehicleId(vehicle)
		seen[id] = true
		updateDozer(vehicle, dt)
		local pose = poseById[id]
		if pose then
			tickBladeLift(vehicle, pose, player)
		end
	end
	for id, pose in pairs(poseById) do
		if not seen[id] then
			clearSlotOwner(pose.slotId, id)
			poseById[id] = nil
		end
	end
end

if CrawlerDozer._bladeAnimOnTick then
	Events.OnTick.Remove(CrawlerDozer._bladeAnimOnTick)
end
CrawlerDozer._bladeAnimOnTick = onTick
Events.OnTick.Add(onTick)
