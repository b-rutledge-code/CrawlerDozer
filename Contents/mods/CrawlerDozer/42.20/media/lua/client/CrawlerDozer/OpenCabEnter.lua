-- Open ROPS: left-side entry only, skip enter/exit blocked checks and door open/close.
-- Skip Bob_SatChairIn / Bob_SatChairOut so the operator snaps between the left step and
-- seated idle (matching vanilla's invisible-passenger feel with showPassenger = true).
require "Vehicles/ISUI/ISVehicleMenu"
require "Vehicles/TimedActions/ISEnterVehicle"
require "Vehicles/TimedActions/ISExitVehicle"
require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local function isDozer(vehicle)
	return vehicle and vehicle:getScript() and vehicle:getScript():getName() == "CrawlerDozer"
end

local function stopLoopIfPlaying(vehicle, soundName)
	local emitter = vehicle.getEmitter and vehicle:getEmitter() or nil
	if not emitter then
		emitter = vehicle.getVehicleSoundEmitter and vehicle:getVehicleSoundEmitter() or nil
	end
	if not emitter or not emitter.isPlaying or not emitter.stopSoundByName then
		return false
	end
	if emitter:isPlaying(soundName) then
		emitter:stopSoundByName(soundName)
		return true
	end
	return false
end

-- Invisible cabin doors (+ hood) stay closed so vanilla VehicleDoorAlarm never chimes.
-- Also force-stop the looped FMOD instances — setOpen(false) alone can leave a stuck ding.
function CrawlerDozer.ensureDoorsClosed(vehicle)
	if not isDozer(vehicle) then
		return false
	end
	local closedAny = false
	for _, id in ipairs({ "DoorFrontLeft", "EngineDoor" }) do
		local part = vehicle:getPartById(id)
		local door = part and part:getDoor()
		if door and door:isOpen() then
			door:setOpen(false)
			closedAny = true
		end
	end
	local stoppedDoor = stopLoopIfPlaying(vehicle, "VehicleDoorAlarm")
	local stoppedBack = stopLoopIfPlaying(vehicle, "VehicleBackUpBeeper")
	return closedAny or stoppedDoor or stoppedBack
end

-- B42 ModelSlotRenderData anchors seated characters at passenger.z (clamped to floor 0 by
-- BaseVehicle.getPassengerPositionWorldPos), losing chassis + seat height in the FBO depth buffer.
-- Restoring the driver's z to their live local elevation (still < floor + 1) fixes front occlusion.
local WORLD_Z_PER_MODEL_Y = 1.0 / 2.44949
local _depthVec = Vector3f.new()

local function syncDriverDepthZ(vehicle)
	local driver = vehicle:getDriver()
	if not driver then
		return
	end
	local localPos = vehicle:getPassengerLocalPos(0, _depthVec)
	local localY = localPos and localPos:y() or 0.60
	local floorZ = math.floor(vehicle:getZ())
	local zFix = vehicle:getDebugZ() + localY * WORLD_Z_PER_MODEL_Y
	if zFix < floorZ then
		zFix = floorZ
	elseif zFix > floorZ + 0.95 then
		zFix = floorZ + 0.95
	end
	driver:setZ(zFix)
end

local _clampTick = 0
local function clampOpenCabDoors()
	local player = getPlayer()
	local vehicle = player and player:getVehicle() or nil
	if vehicle and isDozer(vehicle) then
		CrawlerDozer.ensureDoorsClosed(vehicle)
		syncDriverDepthZ(vehicle)
	end
	-- Every ~2s, also silence abandoned dozers in the cell (door-ajar chime is range-based).
	_clampTick = _clampTick + 1
	if _clampTick % 120 ~= 0 then
		return
	end
	local cell = getCell()
	local vehicles = cell and cell:getVehicles()
	if not vehicles then
		return
	end
	local function consider(veh)
		if veh and veh ~= vehicle then
			CrawlerDozer.ensureDoorsClosed(veh)
		end
	end
	if vehicles.iterator then
		local it = vehicles:iterator()
		while it:hasNext() do
			consider(it:next())
		end
	elseif vehicles.size and vehicles.get then
		for i = 0, vehicles:size() - 1 do
			consider(vehicles:get(i))
		end
	end
end

-- Rebind every reload so a stale _doorClampBound cannot leave us without a handler.
if CrawlerDozer._doorClampFn and Events.OnTick.Remove then
	Events.OnTick.Remove(CrawlerDozer._doorClampFn)
end
CrawlerDozer._doorClampFn = clampOpenCabDoors
CrawlerDozer._doorClampBound = true
Events.OnTick.Add(clampOpenCabDoors)

local function enterOpenCab(playerObj, vehicle, _seat)
	local seat = 0
	ISTimedActionQueue.clear(playerObj)
	-- Skip pathfind when already standing on the left step; walk around to the left side otherwise.
	if not vehicle:isInArea(CrawlerDozer.DWELL_AREA, playerObj) then
		ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, vehicle, CrawlerDozer.DWELL_AREA))
	end
	ISTimedActionQueue.add(ISEnterVehicle:new(playerObj, vehicle, seat))
end

local function clearEnterFlags(character)
	character:ClearVariable("EnterAnimationFinished")
	character:ClearVariable("bEnteringVehicle")
end

local function clearExitFlags(character)
	character:ClearVariable("ExitAnimationFinished")
	character:ClearVariable("bExitingVehicle")
end

-- Restore any prior climb-arc wrappers so hot-reload does not leave stale stop/perform hooks.
if CrawlerDozer._vanillaEnterStop then
	ISEnterVehicle.stop = CrawlerDozer._vanillaEnterStop
	CrawlerDozer._vanillaEnterStop = nil
end
if CrawlerDozer._vanillaExitStop then
	ISExitVehicle.stop = CrawlerDozer._vanillaExitStop
	CrawlerDozer._vanillaExitStop = nil
end
if CrawlerDozer._vanillaExitPerform then
	ISExitVehicle.perform = CrawlerDozer._vanillaExitPerform
	CrawlerDozer._vanillaExitPerform = nil
end

CrawlerDozer._vanillaEnterStart = CrawlerDozer._vanillaEnterStart or ISEnterVehicle.start
function ISEnterVehicle:start()
	CrawlerDozer._vanillaEnterStart(self)
	if not isDozer(self.vehicle) then
		return
	end
	if self.vehicle:getCharacter(self.seat) ~= self.character then
		return
	end
	self.vehicle:setCharacterPosition(self.character, self.seat, "inside")
	syncDriverDepthZ(self.vehicle)
	clearEnterFlags(self.character)
	self:forceComplete()
end

CrawlerDozer._vanillaEnterUpdate = CrawlerDozer._vanillaEnterUpdate or ISEnterVehicle.update
function ISEnterVehicle:update()
	if isDozer(self.vehicle) then
		clearEnterFlags(self.character)
		self:forceComplete()
		return
	end
	CrawlerDozer._vanillaEnterUpdate(self)
end

CrawlerDozer._vanillaEnterPerform = CrawlerDozer._vanillaEnterPerform or ISEnterVehicle.perform
function ISEnterVehicle:perform()
	CrawlerDozer._vanillaEnterPerform(self)
	if isDozer(self.vehicle) then
		syncDriverDepthZ(self.vehicle)
	end
end

CrawlerDozer._vanillaExitStart = CrawlerDozer._vanillaExitStart or ISExitVehicle.start
function ISExitVehicle:start()
	CrawlerDozer._vanillaExitStart(self)
	local vehicle = self.character:getVehicle()
	if not isDozer(vehicle) then
		return
	end
	clearExitFlags(self.character)
	self:forceComplete()
end

CrawlerDozer._vanillaExitUpdate = CrawlerDozer._vanillaExitUpdate or ISExitVehicle.update
function ISExitVehicle:update()
	local vehicle = self.character:getVehicle()
	if isDozer(vehicle) then
		clearExitFlags(self.character)
		self:forceComplete()
		return
	end
	CrawlerDozer._vanillaExitUpdate(self)
end

CrawlerDozer._vanillaProcessEnter = CrawlerDozer._vanillaProcessEnter or ISVehicleMenu.processEnter
function ISVehicleMenu.processEnter(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		if not vehicle:isSeatInstalled(0) then
			HaloTextHelper.addBadText(playerObj, getText("IGUI_PlayerText_VehicleSeatRemoved"))
		else
			enterOpenCab(playerObj, vehicle, 0)
		end
		return
	end
	return CrawlerDozer._vanillaProcessEnter(playerObj, vehicle, seat)
end

CrawlerDozer._vanillaProcessEnter2 = CrawlerDozer._vanillaProcessEnter2 or ISVehicleMenu.processEnter2
function ISVehicleMenu.processEnter2(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		return ISVehicleMenu.processEnter(playerObj, vehicle, seat)
	end
	return CrawlerDozer._vanillaProcessEnter2(playerObj, vehicle, seat)
end

CrawlerDozer._vanillaOnEnterAux = CrawlerDozer._vanillaOnEnterAux or ISVehicleMenu.onEnterAux
function ISVehicleMenu.onEnterAux(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		enterOpenCab(playerObj, vehicle, seat)
		return
	end
	return CrawlerDozer._vanillaOnEnterAux(playerObj, vehicle, seat)
end

CrawlerDozer._vanillaOnExit = CrawlerDozer._vanillaOnExit or ISVehicleMenu.onExit
function ISVehicleMenu.onExit(playerObj, seatFrom)
	local vehicle = playerObj:getVehicle()
	if not isDozer(vehicle) then
		return CrawlerDozer._vanillaOnExit(playerObj, seatFrom)
	end
	local radialMenu = getPlayerRadialMenu(playerObj:getPlayerNum())
	if radialMenu:isReallyVisible() then
		radialMenu:undisplay()
	end
	vehicle:updateHasExtendOffsetForExit(playerObj)
	if playerObj:isBlockMovement() then
		return
	end
	if vehicle:isDriver(playerObj) then
		if math.abs(vehicle:getCurrentSpeedKmHour()) > 0.8 then
			ISTimedActionQueue.add(ISStopVehicle:new(playerObj))
		end
	elseif not vehicle:isStopped() then
		HaloTextHelper.addBadText(playerObj, getText("IGUI_PlayerText_CanNotExitFromMovingCar"))
		vehicle:updateHasExtendOffsetForExitEnd(playerObj)
		return
	end
	seatFrom = seatFrom or vehicle:getSeat(playerObj)
	ISTimedActionQueue.add(ISExitVehicle:new(playerObj))
end

CrawlerDozer._vanillaOnExitAux = CrawlerDozer._vanillaOnExitAux or ISVehicleMenu.onExitAux
function ISVehicleMenu.onExitAux(playerObj, seat)
	local vehicle = playerObj:getVehicle()
	if not isDozer(vehicle) then
		return CrawlerDozer._vanillaOnExitAux(playerObj, seat)
	end
	ISTimedActionQueue.add(ISExitVehicle:new(playerObj))
end
