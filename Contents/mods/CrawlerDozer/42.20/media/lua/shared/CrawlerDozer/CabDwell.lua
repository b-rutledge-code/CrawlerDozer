-- Shared cab-door expose / restore for the dwell meter breach path.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local function setupClosedUnlocked(part)
	local door = part and part:getDoor()
	if door then
		door:setOpen(false)
		door:setLocked(false)
		door:setLockBroken(false)
	end
end

function CrawlerDozer.restoreCabDoor(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local part = vehicle:getPartById(CrawlerDozer.DWELL_DOOR)
	if not part then
		return
	end
	setupClosedUnlocked(part)
	if not part:getInventoryItem() then
		VehicleUtils.createPartInventoryItem(part)
	end
	if part:getCondition() < 100 then
		part:setCondition(100)
	end
	if part:getInventoryItem() then
		part:doInventoryItemStats(part:getInventoryItem(), 0)
	end
	vehicle:transmitPartItem(part)
	vehicle:transmitPartCondition(part)
end

function CrawlerDozer.exposeCabDoor(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local part = vehicle:getPartById(CrawlerDozer.DWELL_DOOR)
	if not part then
		return
	end
	setupClosedUnlocked(part)
	if part:getInventoryItem() then
		part:setInventoryItem(nil)
		vehicle:transmitPartItem(part)
	end
end

function CrawlerDozer.topUpCabDoor(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local part = vehicle:getPartById(CrawlerDozer.DWELL_DOOR)
	if not part or not part:getInventoryItem() then
		return
	end
	setupClosedUnlocked(part)
	if part:getCondition() < 100 then
		part:setCondition(100)
		part:doInventoryItemStats(part:getInventoryItem(), 0)
		vehicle:transmitPartCondition(part)
		vehicle:transmitPartItem(part)
	end
end
