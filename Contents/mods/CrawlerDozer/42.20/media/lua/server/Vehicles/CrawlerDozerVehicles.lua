-- Open-cab doors: same part/item as a car door so E can enter, but never locked.
CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Create = CrawlerDozer.Create or {}
CrawlerDozer.Init = CrawlerDozer.Init or {}
CrawlerDozer.InstallComplete = CrawlerDozer.InstallComplete or {}

function CrawlerDozer.Create.Door(vehicle, part)
	VehicleUtils.createPartInventoryItem(part)
	local door = part:getDoor()
	if door then
		door:setOpen(true)
		door:setLocked(false)
		door:setLockBroken(false)
	end
end

function CrawlerDozer.Init.Door(vehicle, part)
	Vehicles.Init.Door(vehicle, part)
	local door = part:getDoor()
	if door then
		door:setOpen(true)
		door:setLocked(false)
		door:setLockBroken(false)
	end
end

function CrawlerDozer.Init.Track(vehicle, part)
	part:setModelVisible("Default", true)
end

function CrawlerDozer.Init.Tire(vehicle, part)
	Vehicles.Init.Tire(vehicle, part)
	part:setModelVisible("InflatedTirePlusWheel", false)
end

function CrawlerDozer.InstallComplete.Tire(vehicle, part)
	Vehicles.InstallComplete.Tire(vehicle, part)
	part:setModelVisible("InflatedTirePlusWheel", false)
end

