-- Open ROPS: left-side entry only, skip enter/exit blocked checks and door open/close.
require "Vehicles/ISUI/ISVehicleMenu"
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

local _clampTick = 0
local function clampOpenCabDoors()
	local player = getPlayer()
	local vehicle = player and player:getVehicle() or nil
	if vehicle then
		CrawlerDozer.ensureDoorsClosed(vehicle)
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

local vanillaProcessEnter = ISVehicleMenu.processEnter
function ISVehicleMenu.processEnter(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		if not vehicle:isSeatInstalled(0) then
			HaloTextHelper.addBadText(playerObj, getText("IGUI_PlayerText_VehicleSeatRemoved"))
		else
			enterOpenCab(playerObj, vehicle, 0)
		end
		return
	end
	return vanillaProcessEnter(playerObj, vehicle, seat)
end

local vanillaProcessEnter2 = ISVehicleMenu.processEnter2
function ISVehicleMenu.processEnter2(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		return ISVehicleMenu.processEnter(playerObj, vehicle, seat)
	end
	return vanillaProcessEnter2(playerObj, vehicle, seat)
end

local vanillaOnEnterAux = ISVehicleMenu.onEnterAux
function ISVehicleMenu.onEnterAux(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		enterOpenCab(playerObj, vehicle, seat)
		return
	end
	return vanillaOnEnterAux(playerObj, vehicle, seat)
end

local vanillaOnExit = ISVehicleMenu.onExit
function ISVehicleMenu.onExit(playerObj, seatFrom)
	local vehicle = playerObj:getVehicle()
	if not isDozer(vehicle) then
		return vanillaOnExit(playerObj, seatFrom)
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

local vanillaOnExitAux = ISVehicleMenu.onExitAux
function ISVehicleMenu.onExitAux(playerObj, seat)
	local vehicle = playerObj:getVehicle()
	if not isDozer(vehicle) then
		return vanillaOnExitAux(playerObj, seat)
	end
	ISTimedActionQueue.add(ISExitVehicle:new(playerObj))
end
