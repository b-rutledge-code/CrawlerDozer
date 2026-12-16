-- Authority for blade state, size-scaled tree push, tree removal, delayed logs, dirt scrape, and blade smash.
-- Single player calls these directly. A multiplayer client sends the same commands.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/TreeKnockLoot"
require "CrawlerDozer/ServerUtil"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

-- vehicleId -> { x, y, z, startMs, lastMs, holdMs }
local pushes = {}
local pendingLoot = {}
local missingBlade = false

-- Hand-pickup and small pickaxe ground-cover CustomNames (may live on boulders_* / crafting_ore_*).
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
	FlintBoulder = true,
	LimestoneBoulder = true,
}

function CrawlerDozer.Server.setBlade(player, vehicleId, height)
	local vehicle = getVehicleById(vehicleId)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	CrawlerDozer.setBladeHeight(vehicle, nextHeight)
	if isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
	if nextHeight ~= CrawlerDozer.BLADE_HEIGHT_DIG then
		pushes[vehicleId] = nil
	end
end


local bladeScratch = Vector3f.new()

local function pushStillValid(vehicle, args)
	if not args then
		return false
	end
	local blade = vehicle and vehicle:getAttachmentWorldPos("blade", bladeScratch) or nil
	return CrawlerDozer.treePushStillValid(
		vehicle,
		args.x,
		args.y,
		CrawlerDozer.PUSH_CONTACT_SERVER_HALF,
		blade
	)
end

function CrawlerDozer.Server.cancelPush(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	pushes[args.vehicle] = nil
end

-- Driver reports continued contact. The clock starts on the first packet of a contact
-- and resets when the tree changes or the reports gap out.
function CrawlerDozer.Server.pushTree(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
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
	local tree = CrawlerDozer.treeOnSquare(sq)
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

local function tellDriver(player, spriteName, foliageName, x, y, z, dirX, dirY, fallMs)
	-- Local authority (SP / listen host) draws here; dedicated sends to the driver.
	if CrawlerDozer.Fx then
		CrawlerDozer.Fx.start(spriteName, x, y, z, dirX, dirY, foliageName, fallMs)
	end
	if isServer() then
		sendServerCommand(player, CrawlerDozer.MODULE, "treeFell", {
			sprite = spriteName,
			foliage = foliageName,
			x = x,
			y = y,
			z = z,
			dirX = dirX,
			dirY = dirY,
			fallMs = fallMs,
		})
	end
end

function CrawlerDozer.Server.knockTree(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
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
	local tree = CrawlerDozer.treeOnSquare(sq)
	if not tree then
		pushes[args.vehicle] = nil
		return
	end

	local size = tree.getSize and tree:getSize() or 4
	local fallMs = CrawlerDozer.fallMsForSize(size)
	local sprite = tree:getSprite()
	local spriteName = sprite and sprite:getName() or nil
	-- Seasonal canopy is the first attached sprite (IsoTree.render foliageTexture).
	local foliageName = nil
	if tree:hasAttachedAnimSprites() then
		foliageName = tree:getAttachedAnimSprite():get(0):getName()
	end
	local yield = tree:getLogYield()
	sq:transmitRemoveItemFromSquare(tree)
	pushes[args.vehicle] = nil

	table.insert(pendingLoot, {
		due = now + fallMs,
		x = args.x,
		y = args.y,
		z = args.z,
		sprite = spriteName,
		yield = yield,
	})
	tellDriver(player, spriteName, foliageName, args.x, args.y, args.z, args.dirX or 0, args.dirY or 1, fallMs)
end

local function squareAlreadyDirt(sq)
	local floor = sq:getFloor()
	if not floor or not floor:getSprite() then
		return false
	end
	return floor:getSprite():getName() == CrawlerDozer.DIRT_SPRITE
end

-- Vanilla shovel soft earth: dirt (incl. grass), gravel, sand, clay.
local function isSoftEarthSquare(sq)
	local groundType = ISShovelGroundCursor.GetDirtGravelSand(sq)
	return groundType == "dirt"
		or groundType == "gravel"
		or groundType == "sand"
		or groundType == "clay"
end

local function isSmallStone(obj)
	local props = obj and obj:getProperties()
	if not props or not props:has("CustomName") then
		return false
	end
	return SMALL_STONE_NAMES[props:get("CustomName")] == true
end

-- Vanilla shovelGround vegetation clear, plus dig extras shovel never removes
-- (stumps, hand-pickup / small pickaxe stones, grassLike sheets without flags).
local function isScrapableClutter(obj, floor)
	if not obj or obj == floor then
		return false
	end
	if instanceof(obj, "IsoTree") then
		return false
	end
	-- Small stones/flint on boulder sheets before the large-ore skip.
	if isSmallStone(obj) then
		return true
	end
	if obj.isOres and obj:isOres() then
		return false
	end
	if obj.isStump and obj:isStump() then
		return true
	end
	if obj.isGrassLike and obj:isGrassLike() then
		return true
	end
	local sprite = obj:getSprite()
	if not sprite then
		return false
	end
	local props = sprite:getProperties()
	if props and props:has(IsoFlagType.canBeRemoved) then
		return true
	end
	if props and props:has(IsoFlagType.vegitation) and obj:getType() ~= IsoObjectType.tree then
		return true
	end
	local name = sprite:getName()
	if name and luautils.stringStarts(name, "blends_grassoverlays") then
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
	if not isSoftEarthSquare(sq) then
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
	-- Leave pouredFloor unset. Road Builder gravel treats pouredFloor dirt as road and
	-- skips edge blends / gap fillers against it; scrape dirt should stay blendable terrain.
	-- Erosion is disabled below; squareAlreadyDirt keys off the dirt sprite alone.
	sq:disableErosion()
	sq:RecalcProperties()
	sq:DirtySlice()
end

function CrawlerDozer.Server.scrapeDirt(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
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

-- Wood / Metal (chain-link + solid) / Barbwire / Sandbag / Other (railings).
-- Short wrought iron: FenceTypeLow MetalGate only.
-- Tall MetalGate high (military / unvaultable pole fences) and RoadBlock stay.
local SMASHABLE_FENCE_TYPES = {
	Wood = true,
	Metal = true,
	Barbwire = true,
	Sandbag = true,
	Other = true,
}
local SMASHABLE_FENCE_LOW_ONLY = {
	MetalGate = true,
}

local function fenceProps(obj)
	if not obj then
		return nil
	end
	local props = obj:getProperties()
	if props and (props:get("FenceTypeLow") or props:get("FenceTypeHigh")) then
		return props
	end
	local sprite = obj:getSprite()
	return sprite and sprite:getProperties() or props
end

local function fenceTypeAllowed(obj)
	local props = fenceProps(obj)
	if not props then
		return false
	end
	local low = props:get("FenceTypeLow")
	if low and (SMASHABLE_FENCE_TYPES[low] or SMASHABLE_FENCE_LOW_ONLY[low]) then
		return true
	end
	local high = props:get("FenceTypeHigh")
	return high and SMASHABLE_FENCE_TYPES[high] == true
end

-- Baby wire / farm wire and lone posts: often MetalWire with no BrokenFences map,
-- or CustomName Fence Post without FenceType*.
local function isSmashableWireOrPost(obj)
	if fenceTypeAllowed(obj) then
		return true
	end
	local props = obj and obj:getProperties()
	if not props then
		local sprite = obj and obj:getSprite()
		props = sprite and sprite:getProperties() or nil
	end
	if not props then
		return false
	end
	if props:has("CustomName") and props:get("CustomName") == "Fence Post" then
		return true
	end
	local mat = props:get("Material")
	local mat2 = props:get("Material2")
	return mat == "MetalWire" or mat2 == "MetalWire"
end

local function breakDirForFence(obj, vehicle)
	local props = fenceProps(obj)
	if props and props:has(IsoFlagType.collideN) then
		if vehicle:getY() >= obj:getY() then
			return IsoDirections.N
		end
		return IsoDirections.S
	end
	if vehicle:getX() >= obj:getX() then
		return IsoDirections.W
	end
	return IsoDirections.E
end

-- Rolling scrape speed, or jammed at 0 with forward gas held (fences and props).
local function bladeSmashMoving(vehicle)
	local speed = CrawlerDozer.forwardKmh(vehicle)
	if speed >= CrawlerDozer.SCRAPE_MIN_SPEED then
		return true
	end
	return speed >= 0 and CrawlerDozer.forwardPushing(vehicle)
end

local function smashFenceObject(obj, vehicle)
	if not obj or not vehicle or not isSmashableWireOrPost(obj) then
		return
	end
	local bent = BentFences.getInstance()
	local broken = BrokenFences.getInstance()
	local bendable = bent:isBendableFence(obj)
	local breakable = broken:isBreakableObject(obj)
	local dir = breakDirForFence(obj, vehicle)
	if bendable then
		-- ThumpData.bendStage is not exposed to Lua; isBentObject means already bent.
		if bent:isBentObject(obj) then
			bent:smashFence(obj, dir)
		else
			bent:bendFence(obj, dir)
		end
		return
	end
	if breakable then
		broken:destroyFence(obj, dir)
		return
	end
	if instanceof(obj, "IsoThumpable") then
		obj:destroy()
		return
	end
	-- Barbwire / MetalWire / posts: HitByCar tiles with no BrokenFences debris map.
	local sq = obj:getSquare()
	if not sq then
		return
	end
	BrokenFences.getInstance():addItems(obj, sq)
	getSoundManager():PlayWorldSound("BreakObject", sq, 1.0, 20, 1.0, true)
	sq:transmitRemoveItemFromSquare(obj)
end

-- World props smashed by removing the tile (no BrokenFences map).
-- Hydrant: CustomName Standpipe. Stop sign: CustomName Sign + GroupName Stop
-- (street_decoration_01_0..3). Picnic: CustomName Picknic Table, or camping
-- CustomName Table + GroupName Picknic. Road sawhorse: CustomName Block +
-- GroupName Road (construction_01_8 / _9).
local function objectProps(obj)
	if not obj then
		return nil
	end
	local props = obj:getProperties()
	if props then
		return props
	end
	local sprite = obj:getSprite()
	return sprite and sprite:getProperties() or nil
end

-- Plastic outdoor furniture: patio chairs, patio/folding tables, and small plastic patio tables.
local PLASTIC_OUTDOOR_SPRITES = {
	furniture_seating_outdoor_01_16 = true,
	furniture_seating_outdoor_01_17 = true,
	furniture_seating_outdoor_01_18 = true,
	furniture_seating_outdoor_01_19 = true,
	furniture_tables_high_01_44 = true,
	furniture_tables_high_01_45 = true,
	furniture_tables_high_01_46 = true,
	furniture_tables_high_01_47 = true,
	furniture_tables_high_01_56 = true,
	furniture_tables_high_01_57 = true,
	furniture_tables_high_01_58 = true,
	furniture_tables_high_01_59 = true,
	furniture_tables_low_01_20 = true,
	furniture_tables_low_01_21 = true,
}

local function isPlasticOutdoorProp(obj)
	local sprite = obj and obj:getSprite()
	local name = sprite and sprite:getName() or nil
	return name ~= nil and PLASTIC_OUTDOOR_SPRITES[name] == true
end

local function isRoadBlockProp(obj)
	local props = objectProps(obj)
	if not props then
		return false
	end
	local custom = props:has("CustomName") and props:get("CustomName") or nil
	local group = props:has("GroupName") and props:get("GroupName") or nil
	return custom == "Block" and group == "Road"
end

-- Intact stop signs + HitByCar bent leftovers (DamagedSprite for _0/_1/_2/_3).
local STOP_SIGN_SPRITES = {
	street_decoration_01_0 = true,
	street_decoration_01_1 = true,
	street_decoration_01_2 = true,
	street_decoration_01_3 = true,
	damaged_objects_01_0 = true,
	damaged_objects_01_2 = true,
	damaged_objects_01_3 = true,
}

local function isStopSignProp(obj)
	local sprite = obj and obj:getSprite()
	local name = sprite and sprite:getName() or nil
	if name ~= nil and STOP_SIGN_SPRITES[name] == true then
		return true
	end
	local props = objectProps(obj)
	if not props then
		return false
	end
	local custom = props:has("CustomName") and props:get("CustomName") or nil
	local group = props:has("GroupName") and props:get("GroupName") or nil
	return custom == "Sign" and group == "Stop"
end

local function isSmashableProp(obj)
	if isPlasticOutdoorProp(obj) or isStopSignProp(obj) then
		return true
	end
	local props = objectProps(obj)
	if not props then
		local sprite = obj and obj:getSprite()
		local name = sprite and sprite:getName() or nil
		return name == "street_decoration_01_12"
			or name == "construction_01_8"
			or name == "construction_01_9"
	end
	local custom = props:has("CustomName") and props:get("CustomName") or nil
	if custom == "Standpipe" or custom == "Picknic Table" then
		return true
	end
	if custom == "Table" and props:has("GroupName") and props:get("GroupName") == "Picknic" then
		return true
	end
	if isRoadBlockProp(obj) then
		return true
	end
	local sprite = obj:getSprite()
	local name = sprite and sprite:getName() or nil
	return name == "street_decoration_01_12"
		or name == "construction_01_8"
		or name == "construction_01_9"
end

local function bladeNearProp(bladeX, bladeY, obj)
	if bladeX == nil or bladeY == nil or not obj then
		return false
	end
	local sq = obj:getSquare()
	if not sq then
		return false
	end
	-- Stop signs / bent leftovers are thin poles; StopCar stops the hull before the
	-- tip reaches tile center, so use a wider hit than fence-edge half.
	local h = isStopSignProp(obj) and 1.5 or CrawlerDozer.FENCE_CONTACT_HALF
	local dx = bladeX - (sq:getX() + 0.5)
	local dy = bladeY - (sq:getY() + 0.5)
	return (dx * dx + dy * dy) <= (h * h)
end

-- Multi-tile furniture (picnic tables): gather every SpriteGrid piece so scrap
-- scales with the whole object, not one tile.
local function collectSpriteGridObjects(obj)
	local members = { obj }
	local sprite = obj and obj:getSprite()
	local grid = sprite and sprite:getSpriteGrid() or nil
	local sq = obj and obj:getSquare()
	if not grid or not sq then
		return members
	end
	local gx = grid:getSpriteGridPosX(sprite)
	local gy = grid:getSpriteGridPosY(sprite)
	if gx < 0 or gy < 0 then
		return members
	end
	local cell = getCell()
	if not cell then
		return members
	end
	local anchorX = sq:getX() - gx
	local anchorY = sq:getY() - gy
	local z = sq:getZ()
	members = {}
	local seen = {}
	for x = 0, grid:getWidth() - 1 do
		for y = 0, grid:getHeight() - 1 do
			local gspr = grid:getSprite(x, y)
			local gsq = cell:getGridSquare(anchorX + x, anchorY + y, z)
			if gspr and gsq then
				local want = gspr:getName()
				local objs = gsq:getObjects()
				for i = 0, objs:size() - 1 do
					local o = objs:get(i)
					local os = o:getSprite()
					local name = os and os:getName() or nil
					if name == want and not seen[o] then
						seen[o] = true
						members[#members + 1] = o
						break
					end
				end
			end
		end
	end
	if #members == 0 then
		return { obj }
	end
	return members
end

local function isPicnicTableProp(obj)
	local props = objectProps(obj)
	if not props then
		return false
	end
	local custom = props:has("CustomName") and props:get("CustomName") or nil
	if custom == "Picknic Table" then
		return true
	end
	return custom == "Table" and props:has("GroupName") and props:get("GroupName") == "Picknic"
end

local function smashPropObject(obj)
	local hitSq = obj and obj:getSquare()
	if not hitSq then
		return
	end
	local picnic = isPicnicTableProp(obj)
	local plastic = isPlasticOutdoorProp(obj)
	local members = collectSpriteGridObjects(obj)
	local broken = BrokenFences.getInstance()
	for i = 1, #members do
		local piece = members[i]
		local sq = piece:getSquare()
		if sq then
			if piece.dumpContentsInSquare then
				piece:dumpContentsInSquare()
			end
			if plastic then
				sq:AddWorldInventoryItem("Base.UnusableWood", ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
			else
				-- Material scrap once per tile (table is multi-sprite).
				broken:addItems(piece, sq)
			end
			sq:transmitRemoveItemFromSquare(piece)
		end
	end
	-- Picnic tables are heavy; addItems alone is fence-scale. Pad wood at the hit square.
	if picnic then
		local n = math.max(4, #members * 2)
		for _ = 1, n do
			hitSq:AddWorldInventoryItem("Base.UnusableWood", ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
		end
		if ZombRand(2) == 0 then
			hitSq:AddWorldInventoryItem("Base.Nails", ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
		end
	end
	getSoundManager():PlayWorldSound("BreakObject", hitSq, 1.0, 20, 1.0, true)
end

function CrawlerDozer.Server.smashSquare(sq, vehicle, bladeX, bladeY)
	if not sq or not vehicle then
		return
	end
	local objs = sq:getObjects()
	local smash = {}
	local props = {}
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if isSmashableWireOrPost(obj)
			and CrawlerDozer.bladeNearFenceEdge(bladeX, bladeY, obj, CrawlerDozer.FENCE_CONTACT_HALF)
		then
			smash[#smash + 1] = obj
		elseif isSmashableProp(obj) and bladeNearProp(bladeX, bladeY, obj) then
			props[#props + 1] = obj
		end
	end
	for i = 1, #smash do
		smashFenceObject(smash[i], vehicle)
	end
	for i = 1, #props do
		smashPropObject(props[i])
	end
end

function CrawlerDozer.Server.smashBlade(player, args)
	local vehicle = getVehicleById(args.vehicle)
	if not CrawlerDozer.Server.playerIsDriver(player, vehicle) then
		return
	end
	if not CrawlerDozer.bladePlowReady(vehicle) then
		return
	end
	if not bladeSmashMoving(vehicle) then
		return
	end
	local cell = getCell()
	if not cell or not args.squares then
		return
	end
	local bladeX, bladeY = args.bladeX, args.bladeY
	if bladeX == nil or bladeY == nil then
		local tip = vehicle:getAttachmentWorldPos("blade", bladeScratch)
		if not tip then
			return
		end
		bladeX, bladeY = tip:x(), tip:y()
	end
	for i = 1, #args.squares do
		local spot = args.squares[i]
		local sq = cell:getGridSquare(spot.x, spot.y, spot.z)
		CrawlerDozer.Server.smashSquare(sq, vehicle, bladeX, bladeY)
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
		CrawlerDozer.Server.setBlade(player, args.vehicle, args.bladeHeight)
	elseif command == "pushTree" then
		CrawlerDozer.Server.pushTree(player, args)
	elseif command == "knockTree" then
		CrawlerDozer.Server.knockTree(player, args)
	elseif command == "cancelPush" then
		CrawlerDozer.Server.cancelPush(player, args)
	elseif command == "scrapeDirt" then
		CrawlerDozer.Server.scrapeDirt(player, args)
	elseif command == "smashBlade" then
		CrawlerDozer.Server.smashBlade(player, args)
	end
end)

function CrawlerDozer.Server.warnMissingBlade()
	if missingBlade then
		return
	end
	missingBlade = true
	print("[CrawlerDozer] vehicle script has no attachment blade")
end
