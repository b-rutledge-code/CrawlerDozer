-- Blade up / blade down while driving. Gameplay reads modData.bladeDown.
-- Mesh raise/lower is later; this toggle only stores the state.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local function registerBladeKey()
	if not keyBinding then
		return
	end
	for i = 1, #keyBinding do
		if keyBinding[i].value == CrawlerDozer.BLADE_KEY then
			return
		end
	end
	table.insert(keyBinding, { value = "[Crawler Dozer]" })
	table.insert(keyBinding, { value = CrawlerDozer.BLADE_KEY, key = Keyboard.KEY_N })
end

registerBladeKey()

local function applyBlade(vehicle, down)
	vehicle:getModData().bladeDown = down
	local player = getPlayer()
	if player then
		if down then
			HaloTextHelper.addGoodText(player, "Blade down")
		else
			HaloTextHelper.addGoodText(player, "Blade up")
		end
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "setBlade", {
			vehicle = vehicle:getId(),
			bladeDown = down,
		})
	elseif isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
end

local function onKeyPressed(key)
	if not getCore():isKey(CrawlerDozer.BLADE_KEY, key) then
		return
	end
	local player = getPlayer()
	if not player then
		return
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end
	applyBlade(vehicle, not CrawlerDozer.bladeDown(vehicle))
end

Events.OnKeyPressed.Add(onKeyPressed)
