-- Cat D4H OROPS operator dashboard: replaces vanilla ISVehicleDashboard while driving.
require "ISUI/ISPanel"
require "Vehicles/ISUI/ISVehicleDashboard"
require "Vehicles/ISUI/ISVehicleGauge"
require "Vehicles/ISUI/ISVehicleMenu"
require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}

local RPM_FACE_MAX = 7000
local MPH_FACE_MAX = 40
local GAUGE_MIN_DEG = 140
local GAUGE_MAX_DEG = 400
local GAUGE_NEEDLE_LEN = 38

CrawlerDozerOperatorDashboard = ISPanel:derive("CrawlerDozerOperatorDashboard")

local _instances = {}

local function tex(path)
	return getTexture(path)
end

function CrawlerDozerOperatorDashboard.getInstance(playerNum)
	local dash = _instances[playerNum]
	if dash then
		return dash
	end
	local playerObj = getSpecificPlayer(playerNum)
	if not playerObj then
		return nil
	end
	dash = CrawlerDozerOperatorDashboard:new(playerNum, playerObj)
	dash:initialise()
	dash:instantiate()
	_instances[playerNum] = dash
	return dash
end

function CrawlerDozerOperatorDashboard:initialise()
	ISPanel.initialise(self)
end

function CrawlerDozerOperatorDashboard:createChildren()
	-- Custom 580x168 CAT-trimmed trapezoid in the spirit of vanilla PZ.
	self.backgroundTex = ISImage:new(0, 0, self.dashboardBG:getWidth(), self.dashboardBG:getHeight(), self.dashboardBG)
	self.backgroundTex:initialise()
	self.backgroundTex:instantiate()
	self:addChild(self.backgroundTex)

	-- Gear box center (87, 54..84)
	self.btn_partSpeed = ISLabel:new(87, 54, 30, "N", 1, 1, 1, 0.92, UIFont.Medium, true)
	self.btn_partSpeed.center = true
	self.btn_partSpeed:initialise()
	self.btn_partSpeed:instantiate()
	self.btn_partSpeed.tooltip = getText("Tooltip_Dashboard_Shift")
	self:addChild(self.btn_partSpeed)

	-- Top-left pill (116..226, 20..50): Engine + Battery
	self.engineTex = ISImage:new(128, 24, self.iconEngine:getWidthOrig(), self.iconEngine:getHeightOrig(), self.iconEngine)
	self.engineTex:initialise()
	self.engineTex:instantiate()
	self.engineTex.onclick = CrawlerDozerOperatorDashboard.onClickEngine
	self.engineTex.mouseovertext = getText("Tooltip_Dashboard_Engine")
	self.engineTex.target = self
	self:addChild(self.engineTex)

	self.batteryTex = ISImage:new(166, 24, self.iconBattery:getWidthOrig(), self.iconBattery:getHeightOrig(), self.iconBattery)
	self.batteryTex:initialise()
	self.batteryTex:instantiate()
	self.batteryTex.mouseovertext = getText("Tooltip_Dashboard_Battery")
	self:addChild(self.batteryTex)

	-- Top-right pill (354..464, 20..50): Headlights + Radio
	self.lightsTex = ISImage:new(368, 24, self.iconLights:getWidthOrig(), self.iconLights:getHeightOrig(), self.iconLights)
	self.lightsTex:initialise()
	self.lightsTex:instantiate()
	self.lightsTex.onclick = CrawlerDozerOperatorDashboard.onClickHeadlights
	self.lightsTex.mouseovertext = getText("Tooltip_Dashboard_Headlights")
	self.lightsTex.target = self
	self:addChild(self.lightsTex)

	self.radioTex = ISImage:new(428, 25, 20, 20, self.iconRadio)
	self.radioTex.scaledWidth = 20
	self.radioTex.scaledHeight = 20
	self.radioTex:initialise()
	self.radioTex:instantiate()
	self.radioTex.onclick = CrawlerDozerOperatorDashboard.onClickRadio
	self.radioTex.mouseovertext = getText("Tooltip_Dashboard_Radio")
	self.radioTex.target = self
	self:addChild(self.radioTex)

	-- Left-wing blade Raise/Lower (well 52..106, 92..156): stacked 50x28 halves.
	self.bladeRaiseTex = ISImage:new(54, 94, self.iconBladeRaise:getWidthOrig(), self.iconBladeRaise:getHeightOrig(), self.iconBladeRaise)
	self.bladeRaiseTex:initialise()
	self.bladeRaiseTex:instantiate()
	self.bladeRaiseTex.onclick = CrawlerDozerOperatorDashboard.onClickBladeRaise
	self.bladeRaiseTex.target = self
	self.bladeRaiseTex.backgroundColor = { r = 1, g = 1, b = 1, a = 1 }
	self:addChild(self.bladeRaiseTex)

	self.bladeLowerTex = ISImage:new(54, 124, self.iconBladeLower:getWidthOrig(), self.iconBladeLower:getHeightOrig(), self.iconBladeLower)
	self.bladeLowerTex:initialise()
	self.bladeLowerTex:instantiate()
	self.bladeLowerTex.onclick = CrawlerDozerOperatorDashboard.onClickBladeLower
	self.bladeLowerTex.target = self
	self.bladeLowerTex.backgroundColor = { r = 1, g = 1, b = 1, a = 1 }
	self:addChild(self.bladeLowerTex)

	-- Right-wing ignition centered at (498, 74)
	local igW = self.iconIgnition:getWidthOrig()
	local igH = self.iconIgnition:getHeightOrig()
	self.ignitionTex = ISImage:new(498 - igW / 2, 74 - igH / 2, igW, igH, self.iconIgnition)
	self.ignitionTex:initialise()
	self.ignitionTex:instantiate()
	self.ignitionTex.onclick = CrawlerDozerOperatorDashboard.onClickKeys
	self.ignitionTex.target = self
	self.ignitionTex.mouseovertext = getText("Tooltip_Dashboard_KeysIgnition")
	self:addChild(self.ignitionTex)

	-- Right-wing winch rocker directly below ignition (well 476..520, 100..158); always visible.
	self.winchTex = ISImage:new(478, 102, self.iconWinchOff:getWidthOrig(), self.iconWinchOff:getHeightOrig(), self.iconWinchOff)
	self.winchTex:initialise()
	self.winchTex:instantiate()
	self.winchTex.onclick = CrawlerDozerOperatorDashboard.onClickWinch
	self.winchTex.mouseovertext = "Winch Reel"
	self.winchTex.target = self
	self.winchTex.backgroundColor = { r = 1, g = 1, b = 1, a = 1 }
	self.winchTex:setVisible(true)
	self:addChild(self.winchTex)

	-- Center fuel gauge (vanilla 80x80)
	local fx = (self.backgroundTex:getWidth() / 2) - 40
	local fy = 16
	self.fuelGauge = ISVehicleGauge:new(fx, fy, self.gaugeFull, 40, 37, 180, 0)
	self.fuelGauge:initialise()
	self.fuelGauge:instantiate()
	self.fuelGauge:setNeedleWidth(25)
	self:addChild(self.fuelGauge)

	self.leftSideFuel = ISImage:new(fx - 20 + 40, fy + 55, self.leftSideFuelTex:getWidthOrig(), self.leftSideFuelTex:getHeightOrig(), self.leftSideFuelTex)
	self.leftSideFuel:initialise()
	self.leftSideFuel:instantiate()
	self:addChild(self.leftSideFuel)

	self.rightSideFuel = ISImage:new(fx + 10 + 40, fy + 55, self.rightSideFuelTex:getWidthOrig(), self.rightSideFuelTex:getHeightOrig(), self.rightSideFuelTex)
	self.rightSideFuel:initialise()
	self.rightSideFuel:instantiate()
	self:addChild(self.rightSideFuel)

	-- Full 260-degree chrome dials (116x106, needle pivot 58,58)
	self.engineGauge = ISVehicleGauge:new(122, 56, self.engineGaugeTex, 58, 58, GAUGE_MIN_DEG, GAUGE_MAX_DEG)
	self.engineGauge:initialise()
	self.engineGauge:instantiate()
	self.engineGauge:setNeedleWidth(GAUGE_NEEDLE_LEN)
	self:addChild(self.engineGauge)

	self.speedGauge = ISVehicleGauge:new(342, 56, self.speedGaugeTex, 58, 58, GAUGE_MIN_DEG, GAUGE_MAX_DEG)
	self.speedGauge:initialise()
	self.speedGauge:instantiate()
	self.speedGauge:setNeedleWidth(GAUGE_NEEDLE_LEN)
	self:addChild(self.speedGauge)

	self:onResolutionChange()
end

function CrawlerDozerOperatorDashboard:getAlphaFlick(default)
	if self.flickingTimer > 0 then
		self.flickingTimer = self.flickingTimer - 1
		if self.flickAlphaUp then
			self.flickAlpha = self.flickAlpha + 0.2
			if self.flickAlpha >= 1 then
				self.flickAlpha = 0.8
				self.flickAlphaUp = false
			end
		else
			self.flickAlpha = self.flickAlpha - 0.2
			if self.flickAlpha <= 0 then
				self.flickAlpha = 0.2
				self.flickAlphaUp = true
			end
		end
		return self.flickAlpha
	end
	return default
end

function CrawlerDozerOperatorDashboard:setVehicle(vehicle)
	self.vehicle = vehicle
	for _, gauge in ipairs(self.gauges) do
		gauge:setVisible(false)
	end
	self.gauges = {}
	if not vehicle then
		self:removeFromUIManager()
		return
	end

	local part = vehicle:getPartById("GasTank")
	if part and part:isContainer() and part:getContainerContentType() then
		self.gasTank = part
		if self.vehicle:isEngineRunning() then
			self.fuelValue = self.gasTank:getContainerContentAmount() / self.gasTank:getContainerCapacity()
		else
			self.fuelValue = 0.0
		end
		self.fuelGauge:setVisible(true)
		self.leftSideFuel:setVisible(false)
		self.rightSideFuel:setVisible(false)
		local gasArea = part:getArea()
		if gasArea then
			if vehicle:leftSideFuel() then
				self.leftSideFuel:setVisible(true)
			elseif vehicle:rightSideFuel() then
				self.rightSideFuel:setVisible(true)
			end
		end
		table.insert(self.gauges, self.fuelGauge)
	else
		self.gasTank = nil
		self.fuelGauge:setVisible(false)
	end

	self.engineGauge:setVisible(true)
	table.insert(self.gauges, self.engineGauge)
	self.speedGauge:setVisible(true)
	table.insert(self.gauges, self.speedGauge)

	if #self.gauges > 0 then
		self:setVisible(true)
		self:addToUIManager()
		self:onResolutionChange()
	else
		self:removeFromUIManager()
	end
	if not ISUIHandler.allUIVisible then
		self:removeFromUIManager()
	end
end

function CrawlerDozerOperatorDashboard:checkEngineFull()
	for i = 0, self.vehicle:getPartCount() do
		local part = self.vehicle:getPartByIndex(i)
		if part and part:getLuaFunction("checkEngine") and not VehicleUtils.callLua(part:getLuaFunction("checkEngine"), self.vehicle, part) then
			return false
		end
	end
	return true
end

function CrawlerDozerOperatorDashboard:prerender()
	if not self.vehicle or not ISUIHandler.allUIVisible then
		return
	end
	local alpha = self:getAlphaFlick(0.65)
	local greyBg = { r = 0.5, g = 0.5, b = 0.5, a = alpha }
	local goodColor = {
		r = getCore():getGoodHighlitedColor():getR(),
		g = getCore():getGoodHighlitedColor():getG(),
		b = getCore():getGoodHighlitedColor():getB(),
		a = alpha,
	}
	local badColor = {
		r = getCore():getBadHighlitedColor():getR(),
		g = getCore():getBadHighlitedColor():getG(),
		b = getCore():getBadHighlitedColor():getB(),
		a = alpha,
	}

	if self.gasTank then
		local current = 0.0
		if self.vehicle:isEngineRunning() or self.vehicle:isKeysInIgnition() then
			current = self.gasTank:getContainerContentAmount() / self.gasTank:getContainerCapacity()
		end
		if self.fuelValue < current then
			self.fuelValue = math.min(self.fuelValue + 0.015 * (30 / getPerformance():getUIRenderFPS()), current)
		elseif self.fuelValue > current then
			self.fuelValue = math.max(self.fuelValue - 0.05 * (30 / getPerformance():getUIRenderFPS()), current)
		end
		self.fuelGauge:setValue(self.fuelValue)

		local engineSpeedValue = 0
		local speedValue = 0
		if self.vehicle:isEngineRunning() then
			local rpm = self.vehicle:getEngineSpeed() or 0
			engineSpeedValue = math.max(0, math.min(1, rpm / RPM_FACE_MAX))
			speedValue = math.max(0, math.min(1, math.abs(self.vehicle:getCurrentSpeedKmHour()) / MPH_FACE_MAX))
		end
		self.engineGauge:setValue(engineSpeedValue)
		self.speedGauge:setValue(speedValue)
	end

	self.batteryTex.backgroundColor = greyBg
	if not self:checkEngineFull() and self.vehicle:isKeysInIgnition() and (not self.vehicle:isEngineRunning() and not self.vehicle:isEngineStarted()) then
		self.engineTex.backgroundColor = badColor
	else
		if self.vehicle:isEngineRunning() then
			local cond = self.vehicle:getPartById("Engine"):getCondition()
			local color = ColorInfo.new(0, 0, 0, 1)
			getCore():getBadHighlitedColor():interp(getCore():getGoodHighlitedColor(), cond / 100, color)
			self.engineTex.backgroundColor = { r = color:getR(), g = color:getG(), b = color:getB(), a = alpha }
			self.btn_partSpeed.name = self.vehicle:getTransmissionNumberLetter()
		elseif self.vehicle:isEngineStarted() then
			self.engineTex.backgroundColor = { r = 1, g = 0.5, b = 0.1, a = alpha }
			self.btn_partSpeed.name = "P"
		else
			self.engineTex.backgroundColor = greyBg
			self.btn_partSpeed.name = "P"
		end
	end

	if self.vehicle:isEngineRunning() or self.vehicle:isKeysInIgnition() then
		if self.vehicle:getBatteryCharge() > 0 then
			local color = ColorInfo.new(0, 0, 0, 1)
			local charge = self.vehicle:getBatteryCharge()
			getCore():getBadHighlitedColor():interp(getCore():getGoodHighlitedColor(), charge, color)
			self.batteryTex.backgroundColor = { r = color:getR(), g = color:getG(), b = color:getB(), a = alpha }
		else
			self.batteryTex.backgroundColor = badColor
		end
	end

	if not self.vehicle:isKeysInIgnition() then
		if self.character:getInventory():haveThisKeyId(self.vehicle:getKeyId()) then
			self.ignitionTex.mouseovertext = getText("Tooltip_Dashboard_PutKeysInIgnition")
		else
			self.ignitionTex.mouseovertext = getText("Tooltip_Dashboard_NoKey")
		end
		if self.vehicle:isHotwired() then
			self.ignitionTex.mouseovertext = getText("Tooltip_Dashboard_Hotwired")
		end
	end

	if self.vehicle:isKeysInIgnition() and not self.vehicle:isHotwired() and not (self.vehicle:isEngineRunning() or self.vehicle:isStarting()) then
		self.ignitionTex.texture = self.iconIgnitionKey
		self.ignitionTex.mouseovertext = getText("Tooltip_Dashboard_KeysIgnition")
	elseif (self.vehicle:isEngineRunning() or self.vehicle:isStarting()) and not self.vehicle:isHotwired() then
		self.ignitionTex.texture = self.iconIgnitionStarted
	elseif self.vehicle:isHotwired() then
		self.ignitionTex.texture = self.iconIgnitionHotwired
	else
		self.ignitionTex.texture = self.iconIgnition
	end

	if (self.ignitionTex.texture == self.iconIgnitionKey) or (self.ignitionTex.texture == self.iconIgnitionStarted) then
		if not self.wasKeyInIgnition then
			self.wasKeyInIgnition = true
			if self.character then
				self.character:playSound("VehicleInsertIgnitionKey")
			end
		end
	else
		if self.wasKeyInIgnition then
			self.wasKeyInIgnition = false
			if self.character then
				self.character:playSound("VehicleRemoveIgnitionKey")
			end
		end
	end

	if self.vehicle:getHeadlightsOn() and not self.vehicle:getHeadlightCanEmmitLight() then
		self.lightsTex.backgroundColor = badColor
	elseif self.vehicle:getHeadlightsOn() then
		self.lightsTex.backgroundColor = goodColor
	else
		self.lightsTex.backgroundColor = greyBg
	end

	if (self.vehicle:isEngineRunning() or self.vehicle:isKeysInIgnition()) and self.vehicle:getRemainingFuelPercentage() < 15 then
		self.fuelGauge:setTexture(self.gaugeLow)
		if self.vehicle:getRemainingFuelPercentage() < 5 then
			self.fuelGauge:setTexture(self.gaugeEmpty)
		end
	else
		self.fuelGauge:setTexture(self.gaugeFull)
	end

	self.radioTex.backgroundColor = greyBg
	local radio = self.vehicle:getPartById("Radio")
	if radio and radio:getDeviceData() and radio:getDeviceData():getIsTurnedOn() then
		self.radioTex.backgroundColor = goodColor
	end
	if self.vehicle:isKeysInIgnition() or (self.vehicle:isHotwired() and (self.vehicle:isEngineRunning() or self.vehicle:isStarting())) and self.vehicle:getBatteryCharge() > 0 then
		if not radio or not radio:getInventoryItem() then
			self.radioTex.backgroundColor = badColor
		end
	end

	-- Blade Raise / Lower: highlight only the side that is sweeping.
	local idleBg = { r = 1, g = 1, b = 1, a = 1 }
	local activeBg = { r = 1.0, g = 0.85, b = 0.25, a = 1.0 }
	local raising = false
	local lowering = false
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.isMoving and CrawlerDozer.BladeAnim.isMoving(self.vehicle) then
		local ang = CrawlerDozer.BladeAnim.getAngle(self.vehicle)
		local target = CrawlerDozer.bladeAngleForHeight(CrawlerDozer.bladeHeight(self.vehicle))
		if ang and target then
			-- Raise = tip rises = angle decreases toward target.
			raising = ang > target + 0.25
			lowering = ang < target - 0.25
		end
	end
	if self.bladeRaiseTex then
		self.bladeRaiseTex.backgroundColor = raising and activeBg or idleBg
		self.bladeRaiseTex.mouseovertext = nil
	end
	if self.bladeLowerTex then
		self.bladeLowerTex.backgroundColor = lowering and activeBg or idleBg
		self.bladeLowerTex.mouseovertext = nil
	end

	-- Winch rocker always visible at full opacity inside right wing
	self.winchTex:setVisible(true)
	self.winchTex.backgroundColor = { r = 1, g = 1, b = 1, a = 1 }
	local hooked = CrawlerDozer.winchState(self.vehicle) == CrawlerDozer.WINCH_STATE_HOOKED
	local w = CrawlerDozer.winchMod(self.vehicle)
	local reeling = hooked and w and w.reeling
	if reeling then
		self.winchTex.texture = self.iconWinchOn
		self.winchTex.mouseovertext = "Stop Reeling"
	elseif hooked then
		self.winchTex.texture = self.iconWinchReady
		self.winchTex.mouseovertext = "Reel In"
	else
		self.winchTex.texture = self.iconWinchOff
		self.winchTex.mouseovertext = "Winch (hook a target to reel)"
	end
end

function CrawlerDozerOperatorDashboard:render()
end

function CrawlerDozerOperatorDashboard:onResolutionChange()
	local screenLeft = getPlayerScreenLeft(self.playerNum)
	local screenTop = getPlayerScreenTop(self.playerNum)
	local screenWidth = getPlayerScreenWidth(self.playerNum)
	local screenHeight = getPlayerScreenHeight(self.playerNum)
	if self.backgroundTex == nil then
		return
	end

	self:setHeight(self.backgroundTex:getHeight())
	self:setWidth(self.backgroundTex:getWidth())
	self:setX(screenLeft + (screenWidth - self.backgroundTex:getWidth()) / 2)
	-- Flush with bottom of screen (no floating grass gap).
	self:setY(screenTop + screenHeight - self.height)

	self.backgroundTex:setX(0)
	self.backgroundTex:setY(0)

	if self.btn_partSpeed ~= nil then
		self.btn_partSpeed:setX(87)
		self.btn_partSpeed:setY(54)
	end
	if self.engineTex then
		self.engineTex:setX(128)
		self.engineTex:setY(24)
	end
	if self.batteryTex then
		self.batteryTex:setX(166)
		self.batteryTex:setY(24)
	end
	if self.lightsTex then
		self.lightsTex:setX(368)
		self.lightsTex:setY(24)
	end
	if self.radioTex then
		self.radioTex:setX(428)
		self.radioTex:setY(25)
	end
	if self.bladeRaiseTex then
		self.bladeRaiseTex:setX(54)
		self.bladeRaiseTex:setY(94)
	end
	if self.bladeLowerTex then
		self.bladeLowerTex:setX(54)
		self.bladeLowerTex:setY(124)
	end
	if self.ignitionTex then
		self.ignitionTex:setX(498 - self.iconIgnition:getWidthOrig() / 2)
		self.ignitionTex:setY(74 - self.iconIgnition:getHeightOrig() / 2)
	end
	if self.winchTex then
		self.winchTex:setX(478)
		self.winchTex:setY(102)
	end

	local fx = (self.backgroundTex:getWidth() / 2) - 40
	local fy = 16
	if self.fuelGauge then
		self.fuelGauge:setX(fx)
		self.fuelGauge:setY(fy)
	end
	if self.leftSideFuel then
		self.leftSideFuel:setX(fx - 20 + 40)
		self.leftSideFuel:setY(fy + 55)
	end
	if self.rightSideFuel then
		self.rightSideFuel:setX(fx + 10 + 40)
		self.rightSideFuel:setY(fy + 55)
	end
	if self.engineGauge then
		self.engineGauge:setX(122)
		self.engineGauge:setY(56)
	end
	if self.speedGauge then
		self.speedGauge:setX(342)
		self.speedGauge:setY(56)
	end
end

function CrawlerDozerOperatorDashboard:onClickEngine()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	if not self.vehicle then return end
	if self.vehicle:isEngineRunning() then
		ISVehicleMenu.onShutOff(self.character)
	else
		ISVehicleMenu.onStartEngine(self.character)
	end
end

function CrawlerDozerOperatorDashboard:onClickHeadlights()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	ISVehicleMenu.onToggleHeadlights(self.character)
end

function CrawlerDozerOperatorDashboard:onClickRadio()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	local radio = self.vehicle:getPartById("Radio")
	if not radio or not radio:getInventoryItem() or not radio:getDeviceData() then return end
	getSoundManager():playUISound("VehicleRadioButton")
	if radio:getDeviceData():getIsTurnedOn() then
		radio:getDeviceData():setIsTurnedOn(false)
		if ISRadioWindow.isActive(self.character, radio) then
			ISRadioWindow.closeIfActive(self.character, radio)
		end
		return
	end
	if ISRadioWindow.isActive(self.character, radio) then
		ISRadioWindow.closeIfActive(self.character, radio)
	else
		ISVehicleMenu.onSignalDevice(self.character, radio)
	end
end

function CrawlerDozerOperatorDashboard:onClickKeys()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	if not self.vehicle then return end
	if self.vehicle:isEngineRunning() then
		ISVehicleMenu.onShutOff(self.character)
	elseif not self.vehicle:isEngineStarted() then
		self.vehicle:setKeysInIgnition(not self.vehicle:isKeysInIgnition())
	end
end

function CrawlerDozerOperatorDashboard:onClickBladeRaise()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	if not self.vehicle then return end
	CrawlerDozer.raiseBladeHeight(self.vehicle)
end

function CrawlerDozerOperatorDashboard:onClickBladeLower()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	if not self.vehicle then return end
	CrawlerDozer.lowerBladeHeight(self.vehicle)
end

function CrawlerDozerOperatorDashboard:onClickWinch()
	if getGameSpeed() == 0 then return end
	if getGameSpeed() > 1 then setGameSpeed(1) end
	if not self.vehicle then return end
	local w = CrawlerDozer.winchMod(self.vehicle)
	if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	if w.reeling then
		CrawlerDozer.stopWinchReel(self.character, self.vehicle)
	else
		CrawlerDozer.startWinchReel(self.character, self.vehicle)
	end
end

function CrawlerDozerOperatorDashboard:damageFlick()
	self.flickAlpha = 0
	self.flickAlphaUp = true
	self.flickingTimer = 100
end

function CrawlerDozerOperatorDashboard:new(playerNum, chr)
	local o = ISPanel:new(0, 0, 200, 200)
	setmetatable(o, self)
	self.__index = self
	o.playerNum = playerNum
	o.character = chr
	o.gauges = {}
	o.fuelValue = 0
	o.flickingTimer = 0
	o.flickAlpha = 0
	o.flickAlphaUp = true
	-- Custom CAT-trimmed plate (unique basename to avoid UI2.pack 'dashboard' collision).
	o.dashboardBG = tex("media/ui/crawlerdozer/cd_hud_panel.png")
	o.iconEngine = tex("media/ui/vehicles/icon_enginetrouble_light.png")
	o.iconLights = tex("media/ui/vehicles/icon_headlights_light.png")
	o.iconBattery = tex("media/ui/vehicles/icon_lowbattery_light.png")
	o.iconRadio = tex("Icon_Radio_Speaker")
	o.iconIgnition = tex("media/ui/vehicles/ignition.png")
	o.iconIgnitionKey = tex("media/ui/vehicles/ignition_key_off.png")
	o.iconIgnitionStarted = tex("media/ui/vehicles/ignition_key_on.png")
	o.iconIgnitionHotwired = tex("media/ui/vehicles/ignition_hotwired.png")
	o.iconBladeRaise = tex("media/ui/crawlerdozer/blade_raise.png")
	o.iconBladeLower = tex("media/ui/crawlerdozer/blade_lower.png")
	o.iconWinchOff = tex("media/ui/crawlerdozer/winch_rocker_off.png")
	o.iconWinchReady = tex("media/ui/crawlerdozer/winch_rocker_ready.png")
	o.iconWinchOn = tex("media/ui/crawlerdozer/winch_rocker_on.png")
	o.gaugeFull = tex("media/ui/vehicles/rj-vehicle_fuelguage-full.png")
	o.gaugeLow = tex("media/ui/vehicles/rj-vehicle_fuelguage-low.png")
	o.gaugeEmpty = tex("media/ui/vehicles/rj-vehicle_fuelguage-empty.png")
	o.engineGaugeTex = tex("media/ui/crawlerdozer/gauge_rpm.png")
	o.speedGaugeTex = tex("media/ui/crawlerdozer/gauge_speed.png")
	o.leftSideFuelTex = tex("media/ui/ArrowLeft.png")
	o.rightSideFuelTex = tex("media/ui/ArrowRight.png")
	o:setWidth(o.dashboardBG:getWidth())
	o.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
	o.borderColor = { r = 0, g = 0, b = 0, a = 0 }
	return o
end

-- --- Vanilla dashboard swap (reload-safe) ---------------------------------------

local function drivingDozer(character)
	if not character or not instanceof(character, "IsoPlayer") or not character:isLocalPlayer() then
		return false
	end
	local vehicle = character:getVehicle()
	return CrawlerDozer.isDozer(vehicle) and vehicle:isDriver(character)
end

if not CrawlerDozer._vanillaDash then
	CrawlerDozer._vanillaDash = {
		setVehicle = ISVehicleDashboard.setVehicle,
		addToUIManager = ISVehicleDashboard.addToUIManager,
		removeFromUIManager = ISVehicleDashboard.removeFromUIManager,
		onResolutionChange = ISVehicleDashboard.onResolutionChange,
		damageFlick = ISVehicleDashboard.damageFlick,
	}
end

local vanilla = CrawlerDozer._vanillaDash

function ISVehicleDashboard:setVehicle(vehicle)
	local playerNum = self.playerNum
	local op = CrawlerDozerOperatorDashboard.getInstance(playerNum)
	if vehicle and CrawlerDozer.isDozer(vehicle) then
		vanilla.setVehicle(self, nil)
		self:removeFromUIManager()
		if op then
			op.character = self.character
			op:setVehicle(vehicle)
		end
		return
	end
	if op then
		op:setVehicle(nil)
	end
	vanilla.setVehicle(self, vehicle)
end

function ISVehicleDashboard:addToUIManager()
	local playerObj = self.character or getSpecificPlayer(self.playerNum)
	if drivingDozer(playerObj) then
		local op = CrawlerDozerOperatorDashboard.getInstance(self.playerNum)
		if op then
			op.character = playerObj
			op:setVehicle(playerObj:getVehicle())
		end
		return
	end
	vanilla.addToUIManager(self)
end

function ISVehicleDashboard:removeFromUIManager()
	local op = _instances[self.playerNum]
	if op then
		ISPanel.removeFromUIManager(op)
	end
	vanilla.removeFromUIManager(self)
end

function ISVehicleDashboard:onResolutionChange()
	local op = _instances[self.playerNum]
	if op and op.vehicle then
		op:onResolutionChange()
		return
	end
	vanilla.onResolutionChange(self)
end

function ISVehicleDashboard.damageFlick(character)
	if drivingDozer(character) then
		local op = CrawlerDozerOperatorDashboard.getInstance(character:getPlayerNum())
		if op then
			op:damageFlick()
		end
		return
	end
	vanilla.damageFlick(character)
end
