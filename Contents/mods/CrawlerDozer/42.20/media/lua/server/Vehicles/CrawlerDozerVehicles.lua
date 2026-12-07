-- Open-cab doors: installed + unlocked for enter, kept closed so VehicleDoorAlarm does not chime.
-- GasTank: vanilla burn with elapsedMinutes scaled by FUEL_CONSUMPTION_MUL.
-- DoorFrontLeft item is also the dwell-meter breach gate — Init always restores it.
-- PassengerCompartment: open OROPS — cabin delta forced to 0 (world air; no Heater part).
require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/CabDwell"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Create = CrawlerDozer.Create or {}
CrawlerDozer.Init = CrawlerDozer.Init or {}
CrawlerDozer.Update = CrawlerDozer.Update or {}
CrawlerDozer.InstallComplete = CrawlerDozer.InstallComplete or {}

-- Replaces Vehicles.Update.GasTank on this vehicle. Same formula; thirstier clock.
function CrawlerDozer.Update.GasTank(vehicle, part, elapsedMinutes)
	Vehicles.Update.GasTank(vehicle, part, elapsedMinutes * CrawlerDozer.FUEL_CONSUMPTION_MUL)
end

function CrawlerDozer.Update.PassengerCompartment(vehicle, part, elapsedMinutes)
	local pcData = part:getModData()
	pcData.temperature = 0.0
	pcData.windowtemperature = 0.0
end

local function setupOpenCabDoor(part)
	local door = part:getDoor()
	if door then
		door:setOpen(false)
		door:setLocked(false)
		door:setLockBroken(false)
	end
end

function CrawlerDozer.Create.Door(vehicle, part)
	VehicleUtils.createPartInventoryItem(part)
	setupOpenCabDoor(part)
end

function CrawlerDozer.Init.Door(vehicle, part)
	Vehicles.Init.Door(vehicle, part)
	setupOpenCabDoor(part)
	if part:getId() == CrawlerDozer.DWELL_DOOR then
		CrawlerDozer.restoreCabDoor(vehicle)
	end
end

function CrawlerDozer.Init.Track(vehicle, part)
	part:setModelVisible("Default", true)
end

function CrawlerDozer.Init.Sprocket(vehicle, part)
	part:setModelVisible("Default", true)
end

function CrawlerDozer.Init.Blade(vehicle, part)
	local active = CrawlerDozer.bladeModelForHeight(CrawlerDozer.bladeHeight(vehicle))
	for _, modelId in ipairs(CrawlerDozer.BLADE_ALL_MODELS) do
		part:setModelVisible(modelId, modelId == active)
	end
end

function CrawlerDozer.Init.Tire(vehicle, part)
	Vehicles.Init.Tire(vehicle, part)
	part:setModelVisible("InflatedTirePlusWheel", false)
end

function CrawlerDozer.InstallComplete.Tire(vehicle, part)
	Vehicles.InstallComplete.Tire(vehicle, part)
	part:setModelVisible("InflatedTirePlusWheel", false)
end

