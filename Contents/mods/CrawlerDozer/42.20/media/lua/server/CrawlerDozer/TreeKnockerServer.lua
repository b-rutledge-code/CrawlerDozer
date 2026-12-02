-- Authority for blade state, size-scaled tree push, tree removal, delayed logs, and dirt scrape.
-- Single player calls these directly. A multiplayer client sends the same commands.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/TreeKnockLoot"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

-- vehicleId -> { x, y, z, startMs, lastMs, holdMs }
local pushes = {}
local pendingLoot = {}
local missingBlade = false

-- Vanilla hand-pickup ground-cover stone CustomNames.
local SMALL_STONE_NAMES = {
	Stone = true,
	Stone2 = true,
	Stones = true,
	FlatStone = true,
	StoneTwigs = true,
	LargeStone = true,
	LargeStoneTwigs = true,
	Limestone = true,
	["4Stones"] = true,
}

local function playerIsDriver(player, vehicle)
	return player and vehicle and CrawlerDozer.isDozer(vehicle) and vehicle:getDriver() == player
end

function CrawlerDozer.Server.setBlade(player, vehicleId, heightOrDown)
	local vehicle = getVehicleById(vehicleId)
	if not playerIsDriver(player, vehicle) then
		return
	end
	local height = CrawlerDozer.normalizeBladeHeight(heightOrDown)
	if not height then
		if heightOrDown == true then
			height = CrawlerDozer.BLADE_HEIGHT_DIG
		else
			height = CrawlerDozer.BLADE_HEIGHT_UP
		end
	end
	CrawlerDozer.setBladeHeight(vehicle, height)
	if isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
	if height ~= CrawlerDozer.BLADE_HEIGHT_DIG then
		pushes[vehicleId] = nil
	end
end

local function findTree(sq)
	if not sq then
		return nil
	end
	if sq.getTree then
		local tree = sq:getTree()
		if tree then
			return tree
		end
	end
	local objs = sq:getObjects()
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if instanceof(obj, "IsoTree") then
			return obj
		end
	end
	return nil
end

local bladeScratch = Vector3f.new()

local function gearNumber(vehicle)
	if vehicle and vehicle.getTransmissionNumber then
		return vehicle:getTransmissionNumber() or 0
	end
	return 0
end

-- Active push stays valid while dig blade, forward gear band, and blade stay near the trunk.
local function pushStillValid(vehicle, args)
	if not vehicle or not args then
		return false
	end
	if not CrawlerDozer.bladeDig(vehicle) or not vehicle:isEngineRunning() then
		return false
	end
	if gearNumber(vehicle) < 0 then
		return false
	end
	local speed = CrawlerDozer.forwardKmh(vehicle)
	if speed < CrawlerDozer.PUSH_REVERSE_KMH or speed > CrawlerDozer.KNOCK_SPEED_MAX then
		return false
	end
	local blade = vehicle:getAttachmentWorldPos("blade", bladeScratch)
	if not blade then
		return false
	end
	return CrawlerDozer.bladeNearTrunk(blade, args.x, args.y, CrawlerDozer.PUSH_CONTACT_SERVER_HALF)
end

function CrawlerDozer.Server.cancelPush(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
		return
	end
	pushes[args.vehicle] = nil
end

-- Driver reports continued contact. The clock starts on the first packet of a contact
-- and resets when the tree changes or the reports gap out.
function CrawlerDozer.Server.pushTree(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
		return
	end
	if not pushStillValid(vehicle, args) then
		pushes[args.vehicle] = nil
		return
	end
	local speed = CrawlerDozer.forwardKmh(vehicle)
	local prev = pushes[args.vehicle]
	-- New contact only while crawling; active pushes keep ticking through bounce spikes.
	if not prev and (speed < CrawlerDozer.PUSH_REVERSE_KMH or speed > CrawlerDozer.KNOCK_SPEED_MAX) then
		return
	end
	local now = getTimestampMs()
	local same = prev
		and prev.x == args.x and prev.y == args.y and prev.z == args.z
		and (now - prev.lastMs) <= CrawlerDozer.PUSH_GAP_MS
	if same then
		prev.lastMs = now
		return
	end

	local cell = getCell()
	local sq = cell and cell:getGridSquare(args.x, args.y, args.z) or nil
	local tree = findTree(sq)
	local size = tree and tree.getSize and tree:getSize() or 4
	pushes[args.vehicle] = {
		x = args.x,
		y = args.y,
		z = args.z,
		startMs = now,
		lastMs = now,
		holdMs = CrawlerDozer.pushMsForSize(size),
	}
end

local function tellDriver(player, spriteName, x, y, z, dirX, dirY)
	-- Local authority (SP / listen host) draws here; dedicated sends to the driver.
	if CrawlerDozer.Fx then
		CrawlerDozer.Fx.start(spriteName, x, y, z, dirX, dirY)
	end
	if isServer() then
		sendServerCommand(player, CrawlerDozer.MODULE, "treeFell", {
			sprite = spriteName,
			x = x,
			y = y,
			z = z,
			dirX = dirX,
			dirY = dirY,
		})
	end
end

function CrawlerDozer.Server.knockTree(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
		return
	end
	if not pushStillValid(vehicle, args) then
		pushes[args.vehicle] = nil
		return
	end
	local push = pushes[args.vehicle]
	local now = getTimestampMs()
	if not push or push.x ~= args.x or push.y ~= args.y or push.z ~= args.z then
		return
	end
	local need = push.holdMs or CrawlerDozer.pushMsForSize(4)
	if (now - push.startMs) < need then
		return
	end
	if (now - push.lastMs) > CrawlerDozer.PUSH_GAP_MS then
		pushes[args.vehicle] = nil
		return
	end

	local cell = getCell()
	if not cell then
		return
	end
	local sq = cell:getGridSquare(args.x, args.y, args.z)
	local tree = findTree(sq)
	if not tree then
		pushes[args.vehicle] = nil
		return
	end

	local sprite = tree:getSprite()
	local spriteName = sprite and sprite:getName() or nil
	local yield = tree:getLogYield()
	sq:transmitRemoveItemFromSquare(tree)
	pushes[args.vehicle] = nil

	table.insert(pendingLoot, {
		due = now + CrawlerDozer.FALL_MS,
		x = args.x,
		y = args.y,
		z = args.z,
		sprite = spriteName,
		yield = yield,
	})
	tellDriver(player, spriteName, args.x, args.y, args.z, args.dirX or 0, args.dirY or 1)
end

local function squareAlreadyDirt(sq)
	local floor = sq:getFloor()
	if not floor or not floor:getSprite() then
		return false
	end
	return floor:getSprite():getName() == CrawlerDozer.DIRT_SPRITE
end

local function isSmallStone(obj)
	local props = obj and obj:getProperties()
	if not props or not props:has("CustomName") then
		return false
	end
	return SMALL_STONE_NAMES[props:get("CustomName")] == true
end

local function isScrapableClutter(obj, floor)
	if not obj or obj == floor then
		return false
	end
	if instanceof(obj, "IsoTree") then
		return false
	end
	if obj.isOres and obj:isOres() then
		return false
	end
	if obj.isBush and obj:isBush() then
		return true
	end
	if obj.isGrassLike and obj:isGrassLike() then
		return true
	end
	if isSmallStone(obj) then
		return true
	end
	local sprite = obj:getSprite()
	if sprite and sprite:getProperties() and sprite:getProperties():has(IsoFlagType.canBeRemoved) then
		return true
	end
	return false
end

local function clearScrapableClutter(sq)
	local floor = sq:getFloor()
	local objs = sq:getObjects()
	local remove = {}
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if isScrapableClutter(obj, floor) then
			remove[#remove + 1] = obj
		end
	end
	for i = 1, #remove do
		sq:transmitRemoveItemFromSquare(remove[i])
	end
end

function CrawlerDozer.Server.scrapeSquare(sq)
	if not sq or not sq:getFloor() then
		return
	end
	if sq:has(IsoFlagType.water) then
		return
	end
	clearScrapableClutter(sq)
	if squareAlreadyDirt(sq) then
		return
	end
	local floor = sq:addFloor(CrawlerDozer.DIRT_SPRITE)
	if not floor then
		return
	end
	floor:getModData().pouredFloor = CrawlerDozer.DIRT_TYPE
	if isServer() then
		floor:transmitModData()
	end
	sq:disableErosion()
	sq:RecalcProperties()
	sq:DirtySlice()
end

function CrawlerDozer.Server.scrapeDirt(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not playerIsDriver(player, vehicle) then
		return
	end
	if not CrawlerDozer.bladeDig(vehicle) then
		return
	end
	if CrawlerDozer.forwardKmh(vehicle) < CrawlerDozer.SCRAPE_MIN_SPEED then
		return
	end
	local cell = getCell()
	if not cell or not args.squares then
		return
	end
	for i = 1, #args.squares do
		local spot = args.squares[i]
		local sq = cell:getGridSquare(spot.x, spot.y, spot.z)
		CrawlerDozer.Server.scrapeSquare(sq)
	end
end

local function dropDueLoot()
	if #pendingLoot == 0 then
		return
	end
	local now = getTimestampMs()
	local cell = getCell()
	local i = 1
	while i <= #pendingLoot do
		local job = pendingLoot[i]
		if now < job.due then
			i = i + 1
		else
			table.remove(pendingLoot, i)
			if cell then
				local sq = cell:getGridSquare(job.x, job.y, job.z)
				if sq then
					CrawlerDozer.Loot.dropWood(sq, job.sprite, job.yield)
					CrawlerDozer.Loot.spawnStump(sq, job.sprite)
				end
			end
		end
	end
end

Events.OnTick.Add(dropDueLoot)

Events.OnClientCommand.Add(function(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "setBlade" then
		local height = args.bladeHeight
		if height == nil then
			height = args.bladeDown
		end
		CrawlerDozer.Server.setBlade(player, args.vehicle, height)
	elseif command == "pushTree" then
		CrawlerDozer.Server.pushTree(player, args)
	elseif command == "knockTree" then
		CrawlerDozer.Server.knockTree(player, args)
	elseif command == "cancelPush" then
		CrawlerDozer.Server.cancelPush(player, args)
	elseif command == "scrapeDirt" then
		CrawlerDozer.Server.scrapeDirt(player, args)
	end
end)

function CrawlerDozer.Server.warnMissingBlade()
	if missingBlade then
		return
	end
	missingBlade = true
	print("[CrawlerDozer] vehicle script has no attachment blade")
end
