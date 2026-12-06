-- Blade up / ground / dig while driving. Gameplay reads modData.bladeHeight;
-- BladeAnim interpolates the mesh to the matching pose.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local HALO = {
	[CrawlerDozer.BLADE_HEIGHT_UP] = "Blade raising",
	[CrawlerDozer.BLADE_HEIGHT_GROUND] = "Blade ground level",
	[CrawlerDozer.BLADE_HEIGHT_DIG] = "Blade digging",
}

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
	table.insert(keyBinding, { value = CrawlerDozer.BLADE_KEY, key = Keyboard.KEY_LBRACKET })
end

registerBladeKey()

local function applyBlade(vehicle, height)
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	CrawlerDozer.setBladeHeight(vehicle, nextHeight)
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.setTarget then
		CrawlerDozer.BladeAnim.setTarget(vehicle, nextHeight, false)
	end
	local player = getPlayer()
	if player then
		HaloTextHelper.addGoodText(player, HALO[nextHeight] or "Blade moving")
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "setBlade", {
			vehicle = vehicle:getId(),
			bladeHeight = nextHeight,
		})
	elseif isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
end

function CrawlerDozer.cycleBladeHeight(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	applyBlade(vehicle, CrawlerDozer.nextBladeHeight(CrawlerDozer.bladeHeight(vehicle)))
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnKeyPressed.Remove(CrawlerDozer.onBladeKeyPressed)

function CrawlerDozer.onBladeKeyPressed(key)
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
	CrawlerDozer.cycleBladeHeight(vehicle)
end

Events.OnKeyPressed.Add(CrawlerDozer.onBladeKeyPressed)
