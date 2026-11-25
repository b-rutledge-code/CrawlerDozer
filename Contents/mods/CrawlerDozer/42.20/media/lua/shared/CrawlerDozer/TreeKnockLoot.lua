-- Vanilla IsoTree.dropWood mix, plus the jumbo stump sprite when that tree defines one.
-- Item full types match the ItemKey calls in IsoTree.dropWood.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Loot = CrawlerDozer.Loot or {}

local TREES = {
	{ name = "e_redmaple", leaves = false },
	{ name = "e_easternredbud", leaves = false },
	{ name = "e_dogwood", leaves = false },
	{ name = "e_cockspurhawthorn", leaves = false },
	{ name = "e_carolinasilverbell", leaves = false },
	{ name = "e_americanlinden", leaves = false },
	{ name = "e_canadianhemlock", leaves = true },
	{ name = "e_americanholly", leaves = true },
	{ name = "e_yellowwood", leaves = false },
	{ name = "e_virginiapine", leaves = true },
	{ name = "e_riverbirch", leaves = false },
}

local STUMP_BY_SPRITE = nil

local function buildStumps()
	local map = {}
	local types = { "JUMBOXL", "JUMBOXXL" }
	for itree = 1, #TREES do
		local tree = TREES[itree]
		local index = itree - 1
		local section = math.floor(index / 8)
		local column = index % 8
		local ntrees = tree.leaves and 2 or 6
		for t = 1, #types do
			local typ = types[t]
			for i = 0, ntrees - 1 do
				local snowny = (i == 1) and 1 or 0
				local stumpIndex = column + 8 + snowny * 32 + section * 64
				map[tree.name .. typ .. "_1_" .. i] = "e_stumps_" .. typ .. "_" .. stumpIndex
			end
		end
	end
	return map
end

function CrawlerDozer.Loot.stumpSprite(spriteName)
	if not spriteName then
		return nil
	end
	if not STUMP_BY_SPRITE then
		STUMP_BY_SPRITE = buildStumps()
	end
	return STUMP_BY_SPRITE[spriteName]
end

local function isOak(name, lower)
	return string.find(lower, "oak", 1, true) ~= nil
		or name == "vegetation_trees_01_13"
		or name == "vegetation_trees_01_14"
		or name == "vegetation_trees_01_15"
end

local function isPine(name, lower)
	return string.find(lower, "pine", 1, true) ~= nil
		or name == "vegetation_trees_01_08"
		or name == "vegetation_trees_01_09"
		or name == "vegetation_trees_01_010"
		or name == "vegetation_trees_01_011"
end

local function oneIn(roll)
	return roll > 0 and ZombRand(roll) == 0
end

local function drop(sq, fullType)
	sq:AddWorldInventoryItem(fullType, 0, 0, 0)
end

-- Same branches as IsoTree.dropWood. Call after the standing tree is gone.
function CrawlerDozer.Loot.dropWood(sq, spriteName, logYield)
	if not sq then
		return
	end
	local name = spriteName or ""
	local lower = string.lower(name)
	local yield = logYield or 0
	local roll = math.min(6 - yield, 4)
	local season = ClimateManager.getInstance():getSeasonName()
	local holly = string.find(lower, "holly", 1, true) ~= nil and (season == "Autumn" or season == "Winter")
	local acorn = isOak(name, lower)
	local pinecone = isPine(name, lower)

	if yield == 1 then
		drop(sq, "Base.TreeBranch2")
	end
	if yield == 2 then
		drop(sq, "Base.Sapling")
		drop(sq, "Base.Log")
	end
	if yield > 2 then
		for i = 0, yield - 2 do
			drop(sq, "Base.Log")
			if i > 2 and oneIn(roll) then
				drop(sq, "Base.LargeBranch")
			end
			if i > 2 and oneIn(roll) then
				drop(sq, "Base.Sapling")
			end
			if acorn and oneIn(roll * 2) then
				drop(sq, "Base.Acorn")
			end
			if pinecone and oneIn(roll) then
				drop(sq, "Base.Pinecone")
			end
			if holly and oneIn(roll * 2) then
				drop(sq, "Base.HollyBerry")
			end
		end
	end

	for _ = 1, yield do
		if oneIn(roll) then
			drop(sq, "Base.TreeBranch2")
		end
		if oneIn(roll) then
			drop(sq, "Base.Twigs")
		end
	end

	drop(sq, "Base.Splinters")
end

function CrawlerDozer.Loot.spawnStump(sq, spriteName)
	local stumpName = CrawlerDozer.Loot.stumpSprite(spriteName)
	if not stumpName or not sq then
		return
	end
	local sprite = getSprite(stumpName)
	if not sprite then
		print("[CrawlerDozer] missing stump sprite " .. stumpName)
		return
	end
	local stump = IsoObject.new(getCell(), sq, sprite)
	if isServer() and stump.transmitCompleteItemToClients then
		stump:transmitCompleteItemToClients()
	end
end
