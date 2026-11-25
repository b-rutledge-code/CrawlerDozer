-- Open ROPS: skip enter/exit blocked checks and skip door open/close.
require "Vehicles/ISUI/ISVehicleMenu"

local function isDozer(vehicle)
	return vehicle and vehicle:getScript() and vehicle:getScript():getName() == "CrawlerDozer"
end

local function enterOpenCab(playerObj, vehicle, seat)
	-- Already in the seat area when E/useable fires; pathfind fails around this chassis.
	ISTimedActionQueue.clear(playerObj)
	ISTimedActionQueue.add(ISEnterVehicle:new(playerObj, vehicle, seat))
end

local vanillaProcessEnter = ISVehicleMenu.processEnter
function ISVehicleMenu.processEnter(playerObj, vehicle, seat)
	if isDozer(vehicle) then
		if not vehicle:isSeatInstalled(seat) then
			HaloTextHelper.addBadText(playerObj, getText("IGUI_PlayerText_VehicleSeatRemoved"))
		else
			enterOpenCab(playerObj, vehicle, seat)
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
