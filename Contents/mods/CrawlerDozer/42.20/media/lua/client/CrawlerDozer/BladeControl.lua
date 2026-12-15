-- Blade Dig ↔ Ground ↔ Up while driving. Gameplay reads modData.bladeHeight;
-- BladeAnim interpolates the mesh to the matching pose. V radial + keys +
-- dashboard all funnel through applyBlade via raise / lower.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/VehicleRadial"

CrawlerDozer = CrawlerDozer or {}

local BLADE_ICON_RAISE = "media/ui/crawlerdozer/cd_blade_raise.png"
local BLADE_ICON_LOWER = "media/ui/crawlerdozer/cd_blade_lower.png"

local function registerBladeKeys()
	if not keyBinding then
		return
	end
	local haveRaise = false
	local haveLower = false
	local haveHeader = false
	for i = 1, #keyBinding do
		local v = keyBinding[i].value
		if v == CrawlerDozer.BLADE_KEY_RAISE then
			haveRaise = true
		elseif v == CrawlerDozer.BLADE_KEY_LOWER then
			haveLower = true
		elseif v == "[Crawler Dozer]" then
			haveHeader = true
		end
	end
	if haveRaise and haveLower then
		return
	end
	if not haveHeader then
		table.insert(keyBinding, { value = "[Crawler Dozer]" })
	end
	if not haveLower then
		table.insert(keyBinding, { value = CrawlerDozer.BLADE_KEY_LOWER, key = Keyboard.KEY_LBRACKET })
	end
	if not haveRaise then
		table.insert(keyBinding, { value = CrawlerDozer.BLADE_KEY_RAISE, key = Keyboard.KEY_RBRACKET })
	end
end

registerBladeKeys()

local function applyBlade(vehicle, height)
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	CrawlerDozer.setBladeHeight(vehicle, nextHeight)
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.setTarget then
		CrawlerDozer.BladeAnim.setTarget(vehicle, nextHeight, false)
	end
	local player = getPlayer()
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, "setBlade", {
			vehicle = vehicle:getId(),
			bladeHeight = nextHeight,
		})
	elseif isServer() and vehicle.transmitModData then
		vehicle:transmitModData()
	end
end

function CrawlerDozer.setBladeHeightFromUI(vehicle, height)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	applyBlade(vehicle, height)
end

function CrawlerDozer.raiseBladeHeight(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local nextHeight = CrawlerDozer.raisedBladeHeight(CrawlerDozer.bladeHeight(vehicle))
	if not nextHeight then
		return
	end
	applyBlade(vehicle, nextHeight)
end

function CrawlerDozer.lowerBladeHeight(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	local nextHeight = CrawlerDozer.loweredBladeHeight(CrawlerDozer.bladeHeight(vehicle))
	if not nextHeight then
		return
	end
	applyBlade(vehicle, nextHeight)
end

local function drivingDozer(player, vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return false
	end
	return vehicle:getDriver() == player or (vehicle.isDriver and vehicle:isDriver(player))
end

local function addBladeInsideSlices(menu, player, vehicle)
	if not menu or not drivingDozer(player, vehicle) then
		return
	end
	local iconRaise = getTexture(BLADE_ICON_RAISE)
	local iconLower = getTexture(BLADE_ICON_LOWER)
	-- Radial lays out first-added toward the bottom of this pair; Raise last so it sits on top.
	menu:addSlice("Lower", iconLower, function()
		local live = player:getVehicle()
		if not drivingDozer(player, live) then
			return
		end
		CrawlerDozer.lowerBladeHeight(live)
	end)
	menu:addSlice("Raise", iconRaise, function()
		local live = player:getVehicle()
		if not drivingDozer(player, live) then
			return
		end
		CrawlerDozer.raiseBladeHeight(live)
	end)
end

CrawlerDozer.registerRadialMenu("blade", {
	inside = addBladeInsideSlices,
})

local function bladeKeyVehicle()
	local player = getPlayer()
	if not player then
		return nil
	end
	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return nil
	end
	return vehicle
end

-- Remove before redefine so reload_lua_file does not stack handlers.
Events.OnKeyPressed.Remove(CrawlerDozer.onBladeKeyPressed)
Events.OnKeyPressed.Remove(CrawlerDozer.onBladeRaiseKeyPressed)
Events.OnKeyPressed.Remove(CrawlerDozer.onBladeLowerKeyPressed)

function CrawlerDozer.onBladeRaiseKeyPressed(key)
	if not getCore():isKey(CrawlerDozer.BLADE_KEY_RAISE, key) then
		return
	end
	local vehicle = bladeKeyVehicle()
	if vehicle then
		CrawlerDozer.raiseBladeHeight(vehicle)
	end
end

function CrawlerDozer.onBladeLowerKeyPressed(key)
	if not getCore():isKey(CrawlerDozer.BLADE_KEY_LOWER, key) then
		return
	end
	local vehicle = bladeKeyVehicle()
	if vehicle then
		CrawlerDozer.lowerBladeHeight(vehicle)
	end
end

-- Legacy name cleared so old stacked handlers drop on reload.
CrawlerDozer.onBladeKeyPressed = nil

Events.OnKeyPressed.Add(CrawlerDozer.onBladeRaiseKeyPressed)
Events.OnKeyPressed.Add(CrawlerDozer.onBladeLowerKeyPressed)
