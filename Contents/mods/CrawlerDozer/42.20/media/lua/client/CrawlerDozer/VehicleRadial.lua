-- Shared vehicle V-radial registry. One ISVehicleMenu.showRadialMenu wrapper;
-- consumers register inside/outside slice builders by stable id so hot-reload
-- updates callbacks in place without stacking or clobbering wrappers.

require "Vehicles/ISUI/ISVehicleMenu"

CrawlerDozer = CrawlerDozer or {}

CrawlerDozer._radialHandlers = CrawlerDozer._radialHandlers or {}

-- Deterministic injection order for registered builders.
local RADIAL_ORDER = { "blade", "winch" }

function CrawlerDozer.registerRadialMenu(id, handlers)
	if type(id) ~= "string" or id == "" then
		return
	end
	CrawlerDozer._radialHandlers[id] = handlers or {}
end

local function invokeHandlers(kind, menu, playerObj, vehicle)
	local handlers = CrawlerDozer._radialHandlers
	if not handlers then
		return
	end
	local seen = {}
	for i = 1, #RADIAL_ORDER do
		local id = RADIAL_ORDER[i]
		local entry = handlers[id]
		seen[id] = true
		local fn = entry and entry[kind]
		if type(fn) == "function" then
			fn(menu, playerObj, vehicle)
		end
	end
	for id, entry in pairs(handlers) do
		if not seen[id] then
			local fn = entry and entry[kind]
			if type(fn) == "function" then
				fn(menu, playerObj, vehicle)
			end
		end
	end
end

local function crawlerShowRadialMenu(playerObj)
	local base = CrawlerDozer._radialBase
	if base then
		base(playerObj)
	end
	-- DumpTruck pattern: always inject after base. Vanilla toggle-close returns with an
	-- empty/hidden menu; addSlice on that is harmless. Visibility gates dropped slices.
	local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
	if not menu then
		return
	end
	local vehicle = playerObj:getVehicle()
	if vehicle then
		invokeHandlers("inside", menu, playerObj, vehicle)
		return
	end
	local outside = ISVehicleMenu.getVehicleToInteractWith(playerObj)
	if outside then
		invokeHandlers("outside", menu, playerObj, outside)
	end
end

-- Re-bind every load. If a prior wrap was captured as _radialBase (hot-reload of this
-- file after itself), unwrap once so we never nest crawler→crawler.
local current = ISVehicleMenu.showRadialMenu
if CrawlerDozer._crawlerShowRadialMenu and current == CrawlerDozer._crawlerShowRadialMenu then
	current = CrawlerDozer._radialBase or current
end
if not CrawlerDozer._radialBase or CrawlerDozer._radialBase == CrawlerDozer._crawlerShowRadialMenu then
	CrawlerDozer._radialBase = current
end
ISVehicleMenu.showRadialMenu = crawlerShowRadialMenu
CrawlerDozer._crawlerShowRadialMenu = crawlerShowRadialMenu
