--[[
	CrawlerDozer - Vehicle Zone Distribution

	Adds Base.CrawlerDozer to forestry / work vehicle spawn zones.
	OnGameBoot so VehicleZoneDistribution exists when we modify it.

	Spawn Rates:
	- McCoy Logging: 25%
	- Trades: 12% (construction / site clear)
	- Ranger: 10% (fire roads / woods ops)
	- Carpenter: 8%
	- Farm: 6%
	- Junkyard: 4%
]]

local VEHICLE_NAME = "Base.CrawlerDozer"

local function initVehicleZoneDistribution()
	if not VehicleZoneDistribution then
		return
	end

	local function addToZone(zoneName, spawnChance)
		VehicleZoneDistribution[zoneName] = VehicleZoneDistribution[zoneName] or {}
		VehicleZoneDistribution[zoneName].vehicles = VehicleZoneDistribution[zoneName].vehicles or {}
		VehicleZoneDistribution[zoneName].vehicles[VEHICLE_NAME] = {index = -1, spawnChance = spawnChance}
	end

	addToZone("mccoy", 25)
	addToZone("trades", 12)
	addToZone("ranger", 10)
	addToZone("carpenter", 8)
	addToZone("farm", 6)
	addToZone("junkyard", 4)
end

Events.OnGameBoot.Add(initVehicleZoneDistribution)
