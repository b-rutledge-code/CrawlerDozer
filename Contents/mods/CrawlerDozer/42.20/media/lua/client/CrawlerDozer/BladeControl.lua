-- Blade up / ground / dig while driving. Gameplay reads modData.bladeHeight;
-- BladeAnim interpolates the mesh to the matching pose. V radial + keybind +
-- dashboard all funnel through applyBlade.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/VehicleRadial"

CrawlerDozer = CrawlerDozer or {}

local BLADE_RADIAL_LABEL = {
	[CrawlerDozer.BLADE_HEIGHT_UP] = "Blade: Up",
	[CrawlerDozer.BLADE_HEIGHT_GROUND] = "Blade: Ground",
	[CrawlerDozer.BLADE_HEIGHT_DIG] = "Blade: Dig",
}

local BLADE_RADIAL_ICON = {
	[CrawlerDozer.BLADE_HEIGHT_UP] = "media/ui/crawlerdozer/cd_blade_up.png",
	[CrawlerDozer.BLADE_HEIGHT_GROUND] = "media/ui/crawlerdozer/cd_blade_ground.png",
	[CrawlerDozer.BLADE_HEIGHT_DIG] = "media/ui/crawlerdozer/cd_blade_dig.png",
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

-- Next cycle pose; Ground→Up when a car is on the blade face.
local function nextBladeForVehicle(vehicle)
	local cur = CrawlerDozer.bladeHeight(vehicle)
	local nextHeight = CrawlerDozer.nextBladeHeight(cur)
	if cur == CrawlerDozer.BLADE_HEIGHT_GROUND
		and nextHeight == CrawlerDozer.BLADE_HEIGHT_DIG
		and CrawlerDozer.findBladeLiftTarget(vehicle)
	then
		return CrawlerDozer.BLADE_HEIGHT_UP
	end
	return nextHeight
end

function CrawlerDozer.cycleBladeHeight(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return
	end
	applyBlade(vehicle, nextBladeForVehicle(vehicle))
end

local function addBladeInsideSlices(menu, player, vehicle)
	if not menu or not player or not CrawlerDozer.isDozer(vehicle) then
		return
	end
	-- Prefer getDriver identity (same as keybind); fall back to isDriver for edge seats.
	local driving = vehicle:getDriver() == player or (vehicle.isDriver and vehicle:isDriver(player))
	if not driving then
		return
	end
	local nextHeight = nextBladeForVehicle(vehicle)
	local label = BLADE_RADIAL_LABEL[nextHeight] or "Blade"
	local iconPath = BLADE_RADIAL_ICON[nextHeight] or BLADE_RADIAL_ICON[CrawlerDozer.BLADE_HEIGHT_GROUND]
	local icon = getTexture(iconPath)
	menu:addSlice(label, icon, function()
		local live = player:getVehicle()
		if not CrawlerDozer.isDozer(live) then
			return
		end
		local stillDriving = live:getDriver() == player or (live.isDriver and live:isDriver(player))
		if not stillDriving then
			return
		end
		CrawlerDozer.cycleBladeHeight(live)
	end)
end

CrawlerDozer.registerRadialMenu("blade", {
	inside = addBladeInsideSlices,
})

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
