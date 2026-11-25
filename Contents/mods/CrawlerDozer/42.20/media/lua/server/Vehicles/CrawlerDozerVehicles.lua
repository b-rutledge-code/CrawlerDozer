-- Open-cab doors: same part/item as a car door so E can enter, but never locked.
CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Create = CrawlerDozer.Create or {}
CrawlerDozer.Init = CrawlerDozer.Init or {}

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

