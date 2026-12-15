-- Cat 54 recovery winch: vehicle V for grab/stow/hook/reel; right-click for world
-- anchors; unhook only at the hooked target; cable render, walk clamp, Bullet pull.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/DozerImpulse"
require "CrawlerDozer/ISWinchAction"
require "CrawlerDozer/VehicleRadial"
require "CrawlerDozer/FallingTreeFx"
require "Vehicles/ISUI/ISVehicleMenu"
require "TimedActions/ISBaseTimedAction"

CrawlerDozer = CrawlerDozer or {}

local fairPos = Vector3f.new()
local hitchPos = Vector3f.new()
local camRayA = Vector3f.new()
local camRayB = Vector3f.new()
local impulse = Vector3f.new()
local relPos = Vector3f.new()
local velScratch = Vector3f.new()
local forwardScratch = Vector3f.new()
local lastReelSyncMs = 0
-- Saved parking-brake values while light tow brakes are applied. Keyed by vehicle id.
local savedBrakes = {}
-- Last hull-wrap side (1 = left, -1 = right) per dozer id for front-centerline hysteresis.
local wrapSides = {}
-- Sticky yaw sign while self-reel pivots rear toward a world anchor (1 | -1).
local alignYawSigns = {}
local pullingVid = nil
-- Client-local rip progress while reeling a security screen (seconds).
local screenRipProgress = {}
-- Carrying-dozer lookup for OnPlayerUpdate.
-- Hot cache while carrying; longer empty TTL when no cable activity is known.
local CARRY_CACHE_MS = 250
local CARRY_IDLE_MS = 500
local carryCache = { at = 0, dozer = nil, empty = true }
-- Cable OnPostRender: skip cell vehicle walks while every winch is stowed.
-- Idle discovery (remote grabs) at most every CABLE_IDLE_SCAN_MS; local grab/stow
-- bumps via noteWinchCableActivity / invalidateCarryCache.
local CABLE_IDLE_SCAN_MS = 500
local CABLE_PENDING_MS = 750
local activeCableVids = {}
local activeCableCount = 0
local idleCableScanMs = 0
local cablePendingUntilMs = 0

local function bumpCableScan()
	idleCableScanMs = 0
end

local function clearActiveCables()
	activeCableVids = {}
	activeCableCount = 0
end

local function setActiveCable(vid, on)
	if not vid then
		return
	end
	if on then
		if not activeCableVids[vid] then
			activeCableVids[vid] = true
			activeCableCount = activeCableCount + 1
		end
	elseif activeCableVids[vid] then
		activeCableVids[vid] = nil
		activeCableCount = activeCableCount - 1
		if activeCableCount < 0 then
			activeCableCount = 0
		end
	end
end

local function anyActiveCable()
	return activeCableCount > 0
end

local function noteWinchCableActivity(vid, kind)
	bumpCableScan()
	if not vid then
		return
	end
	if kind == "grab" or kind == "hook" or kind == "hookAnchor" then
		setActiveCable(vid, true)
		-- Keep scanning until modData state catches up (SP complete / MP sync).
		cablePendingUntilMs = getTimestampMs() + CABLE_PENDING_MS
	elseif kind == "stow" or kind == "unhookOutside" or kind == "unhookAnchor" or kind == "drop" then
		setActiveCable(vid, false)
		cablePendingUntilMs = 0
	end
end

local function invalidateCarryCache()
	carryCache.at = 0
	carryCache.dozer = nil
	carryCache.empty = true
	bumpCableScan()
end

local function sendAuth(command, args)
	CrawlerDozer.sendClientAuth(command, args)
	if not args or not args.vehicle then
		return
	end
	if command == "grabWinch" then
		noteWinchCableActivity(args.vehicle, "grab")
	elseif command == "hookWinch" then
		noteWinchCableActivity(args.vehicle, "hook")
	elseif command == "hookWinchAnchor" then
		noteWinchCableActivity(args.vehicle, "hookAnchor")
	elseif command == "dropWinch" then
		noteWinchCableActivity(args.vehicle, "drop")
	elseif command == "unhookWinch" then
		noteWinchCableActivity(args.vehicle, "unhookOutside")
	end
end

local function restoreBrakes(target)
	if not target then
		return
	end
	local tid = target:getId()
	local saved = savedBrakes[tid]
	if saved == nil then
		return
	end
	if target.setBrakingForce then
		target:setBrakingForce(saved)
	end
	savedBrakes[tid] = nil
end

-- Vanilla-style light wheel drag while winching. park() feeds getBrakingForce() into Bullet.
local function applyTowBrakes(target)
	if not target or not target.getBrakingForce or not target.setBrakingForce then
		return
	end
	-- Occupied targets keep the driver's own brakes.
	if target.getDriver and target:getDriver() ~= nil then
		restoreBrakes(target)
		return
	end
	local tid = target:getId()
	if savedBrakes[tid] == nil then
		savedBrakes[tid] = target:getBrakingForce() or 0
	end
	local towBrake = CrawlerDozer.WINCH_TOW_BRAKE
	local scriptName = target.getScriptName and target:getScriptName() or ""
	-- Vanilla updateTrailer uses 0 for trailers, 10 for cars.
	if string.find(scriptName, "Trailer", 1, true) then
		towBrake = 0
	else
		towBrake = math.min(savedBrakes[tid], CrawlerDozer.WINCH_TOW_BRAKE)
	end
	target:setBrakingForce(towBrake)
end

local function clearPullState(target)
	restoreBrakes(target)
	pullingVid = nil
end

-- Shared timed action calls these from perform() on the client.
CrawlerDozer.clearWinchPullState = clearPullState
CrawlerDozer.invalidateWinchCarryCache = invalidateCarryCache
CrawlerDozer.noteWinchCableActivity = noteWinchCableActivity

-- Keep light tow brakes while the target is still rolling; restore park once settled.
local function coastOrClearPull(target)
	if not target or pullingVid ~= target:getId() then
		clearPullState(target)
		return
	end
	local speed = math.abs(target:getCurrentSpeedKmHour() or 0)
	if speed > CrawlerDozer.WINCH_COAST_STOP_KMH then
		applyTowBrakes(target)
		return
	end
	clearPullState(target)
end

-- --- Timed actions (shared ISWinchAction) ------------------------------------------

local function queueWinchAction(player, dozer, kind, target, anchorSq, anchorNorth)
	local dozerId = dozer and dozer:getId() or nil
	if not dozerId then
		return
	end
	-- targetId is only for vehicle hook/unhook. Anchor kinds pass IsoTree / boulder /
	-- screen / garage objects that have no getId — calling it crashes Kahlua.
	local targetId = nil
	if (kind == "hook" or kind == "unhookOutside") and target and target.getId then
		targetId = target:getId()
	end
	local ax, ay, az = nil, nil, nil
	if anchorSq then
		ax = anchorSq:getX()
		ay = anchorSq:getY()
		az = anchorSq:getZ()
	end
	ISTimedActionQueue.add(ISWinchAction:new(player, dozerId, kind, targetId, ax, ay, az, anchorNorth))
end

local function walkToScreenExterior(player, dozer, sq)
	if not player or not sq then
		return false
	end
	local exterior = CrawlerDozer.winchScreenExteriorSquare(sq)
	if exterior and exterior.canStand and exterior:canStand() then
		local cur = player:getCurrentSquare()
		if cur == exterior then
			return true
		end
		local diffX = math.abs(exterior:getX() + 0.5 - player:getX())
		local diffY = math.abs(exterior:getY() + 0.5 - player:getY())
		if diffX <= 1.6 and diffY <= 1.6 and cur and cur.canReachTo and cur:canReachTo(exterior) then
			return true
		end
		ISTimedActionQueue.clear(player)
		ISTimedActionQueue.add(ISWalkToTimedAction:new(player, exterior))
		return true
	end
	-- Fallback: walkAdj but ban interior/room adj tiles (and the window square).
	local excludeList = CrawlerDozer.winchAnchorWalkTiles(dozer, sq)
	excludeList = CrawlerDozer.winchScreenInteriorWalkExclude(sq, excludeList)
	return luautils.walkAdj(player, sq, false, excludeList)
end

local function walkToGaragePullSide(player, dozer, door)
	if not player or not door then
		return false, nil, nil
	end
	local center = CrawlerDozer.winchGarageDoorCenter(door)
	if not center then
		return false, nil, nil
	end
	local pull = CrawlerDozer.winchGarageDoorPullSideSquare(center, dozer:getX(), dozer:getY())
	local csq = center:getSquare()
	if not pull or not csq then
		return false, nil, nil
	end
	local north = CrawlerDozer.winchGarageDoorNorth(center)
	if pull.canStand and pull:canStand() then
		local cur = player:getCurrentSquare()
		if cur == pull then
			return true, csq, north
		end
		local diffX = math.abs(pull:getX() + 0.5 - player:getX())
		local diffY = math.abs(pull:getY() + 0.5 - player:getY())
		if diffX <= 1.6 and diffY <= 1.6 and cur and cur.canReachTo and cur:canReachTo(pull) then
			return true, csq, north
		end
		ISTimedActionQueue.clear(player)
		ISTimedActionQueue.add(ISWalkToTimedAction:new(player, pull))
		return true, csq, north
	end
	local excludeList = CrawlerDozer.winchAnchorWalkTiles(dozer, csq)
	if luautils.walkAdj(player, csq, false, excludeList) then
		return true, csq, north
	end
	return false, nil, nil
end

local function queueAnchorHook(player, dozer, kind, obj)
	local sq = obj and obj.getSquare and obj:getSquare() or nil
	if not sq then
		return
	end
	if kind == "screen" then
		if walkToScreenExterior(player, dozer, sq) then
			queueWinchAction(player, dozer, "hookAnchor", obj, sq)
		end
		return
	end
	if kind == "garage" then
		local ok, centerSq, north = walkToGaragePullSide(player, dozer, obj)
		if ok and centerSq then
			queueWinchAction(player, dozer, "hookAnchor", obj, centerSq, north)
		end
		return
	end
	local excludeList = CrawlerDozer.winchAnchorWalkTiles(dozer, sq)
	if luautils.walkAdj(player, sq, false, excludeList) then
		queueWinchAction(player, dozer, "hookAnchor", obj, sq)
	end
end

local function queueSmashScreenGlass(player, dozer, screen)
	local sq = screen and screen.getSquare and screen:getSquare() or nil
	if not sq then
		return
	end
	if walkToScreenExterior(player, dozer, sq) then
		queueWinchAction(player, dozer, "smashScreenGlass", screen, sq)
	end
end

local function queueAnchorUnhook(player, dozer, sq, obj)
	if not sq then
		return
	end
	local kind = CrawlerDozer.winchAnchorOnSquare(sq)
	if kind == "screen" then
		if walkToScreenExterior(player, dozer, sq) then
			queueWinchAction(player, dozer, "unhookAnchor", obj, sq)
		end
		return
	end
	if kind == "garage" or (obj and CrawlerDozer.winchIsGarageDoor(obj)) then
		local door = obj
		if not CrawlerDozer.winchIsGarageDoor(door) then
			door = CrawlerDozer.winchGarageDoorOnSquare(sq)
		end
		local ok, centerSq, north = walkToGaragePullSide(player, dozer, door)
		if ok and centerSq then
			queueWinchAction(player, dozer, "unhookAnchor", door, centerSq, north)
		end
		return
	end
	if luautils.walkAdj(player, sq) then
		queueWinchAction(player, dozer, "unhookAnchor", obj, sq)
	end
end

local function winchAnchorUnavailableTip(kind, reason)
	if reason == "glass" then
		return "Smash the glass first"
	end
	if reason == "small" then
		return "Tree is too small to anchor winch"
	end
	if kind == "boulder" then
		return "Boulder is out of winch cable range"
	end
	if kind == "screen" then
		return "Security screen is out of winch cable range"
	end
	if kind == "garage" then
		return "Garage door is out of winch cable range"
	end
	return "Tree is out of winch cable range"
end

-- --- Radial menu (vehicles / dozer only; world anchors use right-click) ------------

local WINCH_ICON_HOOK_ON = "media/ui/crawlerdozer/cd_winch_hook_on.png"
local WINCH_ICON_HOOK_OFF = "media/ui/crawlerdozer/cd_winch_hook_off.png"
local WINCH_ICON_REEL_ON = "media/ui/crawlerdozer/cd_winch_reel_on.png"
local WINCH_ICON_REEL_OFF = "media/ui/crawlerdozer/cd_winch_reel_off.png"

local function nearWinch(player, vehicle)
	local fairDist = CrawlerDozer.winchDistToPlayer(vehicle, player)
	if fairDist <= CrawlerDozer.WINCH_GRAB_DIST then
		return true
	end
	-- Fallback: player close to the hull (fairlead probe can miss on odd facing).
	return player:DistToProper(vehicle) <= CrawlerDozer.WINCH_GRAB_DIST
end

local function addWinchOutsideSlices(menu, player, vehicle)
	if CrawlerDozer.isDozer(vehicle) then
		local state = CrawlerDozer.winchState(vehicle)
		local near = nearWinch(player, vehicle)
		if state == CrawlerDozer.WINCH_STATE_STOWED and near then
			menu:addSlice(
				"Grab Winch Line",
				getTexture(WINCH_ICON_HOOK_ON),
				function()
					queueWinchAction(player, vehicle, "grab")
				end
			)
		elseif state == CrawlerDozer.WINCH_STATE_CARRYING then
			local w = CrawlerDozer.winchMod(vehicle)
			if w and w.carrierId == CrawlerDozer.playerWinchId(player) then
				if near then
					menu:addSlice(
						"Stow Winch Line",
						getTexture(WINCH_ICON_HOOK_OFF),
						function()
							queueWinchAction(player, vehicle, "stow")
						end
					)
				end
			end
		end
		return
	end

	-- Unhook at the hooked target vehicle (not at the dozer).
	local hookedDozer = CrawlerDozer.findHookedDozerForTarget(vehicle)
	if hookedDozer then
		local attach, hitchDist = CrawlerDozer.winchBestHitch(vehicle, player:getX(), player:getY())
		if attach and hitchDist <= CrawlerDozer.WINCH_HOOK_DIST then
			menu:addSlice(
				"Unhook Winch",
				getTexture(WINCH_ICON_HOOK_OFF),
				function()
					queueWinchAction(player, hookedDozer, "unhookOutside", vehicle)
				end
			)
		end
	end

	local carrying = CrawlerDozer.findCarryingDozer(player)
	if not carrying or vehicle == carrying then
		return
	end
	local fair = CrawlerDozer.winchFairleadWorld(carrying, fairPos)
	if not fair then
		return
	end
	local attach, hitchDist = CrawlerDozer.winchBestHitch(vehicle, player:getX(), player:getY())
	if not attach or hitchDist > CrawlerDozer.WINCH_HOOK_DIST then
		return
	end
	local hitch = vehicle:getAttachmentWorldPos(attach, hitchPos)
	local hx = hitch and hitch:x() or vehicle:getX()
	local hy = hitch and hitch:y() or vehicle:getY()
	local cableDist = CrawlerDozer.winchCableDist(carrying, fair, hx, hy)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return
	end
	menu:addSlice(
		"Hook Winch",
		getTexture(WINCH_ICON_HOOK_ON),
		function()
			queueWinchAction(player, carrying, "hook", vehicle)
		end
	)
end

function CrawlerDozer.startWinchReel(player, vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return false
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return false
	end
	if not vehicle:isEngineRunning() then
		return false
	end
	w.reeling = true
	sendAuth("setWinchReel", { vehicle = vehicle:getId(), reeling = true })
	return true
end

function CrawlerDozer.stopWinchReel(player, vehicle)
	if not player or not CrawlerDozer.isDozer(vehicle) then
		return false
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return false
	end
	sendAuth("setWinchReel", { vehicle = vehicle:getId(), reeling = false })
	return true
end

local function addWinchInsideSlices(menu, player, vehicle)
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		return
	end
	if w.reeling then
		menu:addSlice(
			"Stop Reeling",
			getTexture(WINCH_ICON_REEL_OFF),
			function()
				CrawlerDozer.stopWinchReel(player, vehicle)
			end
		)
	else
		menu:addSlice(
			"Reel In",
			getTexture(WINCH_ICON_REEL_ON),
			function()
				CrawlerDozer.startWinchReel(player, vehicle)
			end
		)
	end
end

CrawlerDozer.registerRadialMenu("winch", {
	inside = addWinchInsideSlices,
	outside = addWinchOutsideSlices,
})

-- Drop prior direct showRadialMenu wrap / foot-V hijack from older builds.
if CrawlerDozer._winchShowRadialMenu and ISVehicleMenu.showRadialMenu == CrawlerDozer._winchShowRadialMenu then
	ISVehicleMenu.showRadialMenu = CrawlerDozer._crawlerShowRadialMenu or CrawlerDozer._radialBase or ISVehicleMenu.showRadialMenu
end
CrawlerDozer._winchShowRadialMenu = nil
CrawlerDozer._winchRadialBase = nil
if CrawlerDozer._winchOnKeyStartPressed then
	Events.OnKeyStartPressed.Remove(CrawlerDozer._winchOnKeyStartPressed)
	CrawlerDozer._winchOnKeyStartPressed = nil
end
if CrawlerDozer._winchOnKeyPressed then
	Events.OnKeyPressed.Remove(CrawlerDozer._winchOnKeyPressed)
	CrawlerDozer._winchOnKeyPressed = nil
end
if CrawlerDozer._winchToggleUIBase and ISUIHandler then
	ISUIHandler.toggleUI = CrawlerDozer._winchToggleUIBase
	CrawlerDozer._winchToggleUIBase = nil
end

-- --- World-object context menu (tree / boulder / screen / garage picker) ----------

-- Vanilla FBO pick only fans ~3 tiles SE of the mouse; tall trunks need more.
local WINCH_TREE_PICK_FAN = 5

local function addTreePickSeed(seeds, seen, x, y, z)
	if not x or not y or not z then
		return
	end
	local key = x .. "," .. y .. "," .. z
	if seen[key] then
		return
	end
	seen[key] = true
	seeds[#seeds + 1] = { x = x, y = y, z = z }
end

local function findTreeUnderClick(player, worldobjects)
	local tree
	for i = 1, #worldobjects do
		local obj = worldobjects[i]
		if instanceof(obj, "IsoTree") then
			return obj
		end
	end
	for i = 1, #worldobjects do
		local obj = worldobjects[i]
		local sq = obj and obj.getSquare and obj:getSquare() or nil
		if sq and sq.getTree then
			tree = sq:getTree()
			if tree then
				return tree
			end
		end
	end
	local mx = getMouseXScaled()
	local my = getMouseYScaled()
	if IsoObjectPicker and IsoObjectPicker.Instance and IsoObjectPicker.Instance.PickTree then
		local picked = IsoObjectPicker.Instance:PickTree(mx, my)
		if instanceof(picked, "IsoTree") then
			return picked
		end
	end
	local cell = getCell()
	if not cell or not player then
		return nil
	end
	local z = math.floor(player:getZ())
	local seeds = {}
	local seen = {}
	for i = 1, #worldobjects do
		local obj = worldobjects[i]
		local sq = obj and obj.getSquare and obj:getSquare() or nil
		if sq then
			addTreePickSeed(seeds, seen, sq:getX(), sq:getY(), sq:getZ())
		end
	end
	addTreePickSeed(
		seeds,
		seen,
		math.floor(screenToIsoX(player:getPlayerNum(), mx, my, z)),
		math.floor(screenToIsoY(player:getPlayerNum(), mx, my, z)),
		z
	)
	local best
	local bestScore
	for s = 1, #seeds do
		local seed = seeds[s]
		for dy = 0, WINCH_TREE_PICK_FAN do
			for dx = 0, WINCH_TREE_PICK_FAN do
				local sq = cell:getGridSquare(seed.x + dx, seed.y + dy, seed.z)
				local candidate = sq and sq.getTree and sq:getTree() or nil
				if candidate then
					local score = dx + dy
					if not best or score < bestScore then
						best = candidate
						bestScore = score
					end
				end
			end
		end
	end
	return best
end

local function onFillWinchContextMenu(playerIndex, context, worldobjects, test)
	local player = getSpecificPlayer(playerIndex)
	if not player or player:getVehicle() then
		return
	end
	local carrying = CrawlerDozer.findCarryingDozer(player)
	local tree = findTreeUnderClick(player, worldobjects)
	local boulder
	local screen
	local garage
	for i = 1, #worldobjects do
		local obj = worldobjects[i]
		if not boulder and obj and obj.isOres and obj:isOres() then
			boulder = obj
		end
		if not screen and CrawlerDozer.winchIsSecurityScreen(obj) then
			screen = obj
		end
		if not garage and CrawlerDozer.winchIsGarageDoor(obj) then
			garage = obj
		end
	end
	if not boulder then
		for i = 1, #worldobjects do
			local obj = worldobjects[i]
			local sq = obj and obj.getSquare and obj:getSquare() or nil
			if sq then
				boulder = CrawlerDozer.winchOreBoulderOnSquare(sq)
				if boulder then
					break
				end
			end
		end
	end
	if not screen then
		for i = 1, #worldobjects do
			local obj = worldobjects[i]
			local sq = obj and obj.getSquare and obj:getSquare() or nil
			if sq then
				screen = CrawlerDozer.winchSecurityScreenOnSquare(sq)
				if screen then
					break
				end
			end
		end
	end
	if not garage then
		for i = 1, #worldobjects do
			local obj = worldobjects[i]
			local sq = obj and obj.getSquare and obj:getSquare() or nil
			if sq then
				garage = CrawlerDozer.winchGarageDoorOnSquare(sq)
				if garage then
					break
				end
			end
		end
	end
	if garage then
		local center = CrawlerDozer.winchGarageDoorCenter(garage)
		if center then
			garage = center
		end
	end

	local function trySmashScreen(obj)
		if not carrying or not obj then
			return false
		end
		local sq = obj.getSquare and obj:getSquare() or nil
		if not sq or math.floor(player:getZ()) ~= sq:getZ() then
			return false
		end
		if CrawlerDozer.winchScreenGlassSmashed(sq) then
			return false
		end
		if not CrawlerDozer.winchScreenInCableRange(carrying, obj) then
			return false
		end
		if test == true then
			return ISWorldObjectContextMenu.setTest()
		end
		context:addOption("Smash Window", worldobjects, function()
			queueSmashScreenGlass(player, carrying, obj)
		end)
		return false
	end

	local function tryHook(kind, obj, label)
		if not carrying or not obj then
			return false
		end
		local sq = obj.getSquare and obj:getSquare() or nil
		if not sq or math.floor(player:getZ()) ~= sq:getZ() then
			return false
		end
		if test == true then
			return ISWorldObjectContextMenu.setTest()
		end
		local option = context:addOption(label, worldobjects, function()
			queueAnchorHook(player, carrying, kind, obj)
		end)
		local ok, reason = CrawlerDozer.winchAnchorable(carrying, kind, obj)
		if not ok then
			option.notAvailable = true
			option.toolTip = ISWorldObjectContextMenu.addToolTip()
			option.toolTip.description = winchAnchorUnavailableTip(kind, reason)
		end
		return false
	end

	if trySmashScreen(screen) then
		return true
	end
	if tryHook("screen", screen, "Hook Winch to Security Screen") then
		return true
	end
	if tryHook("garage", garage, "Hook Winch to Garage Door") then
		return true
	end
	if tryHook("tree", tree, "Hook Winch to Tree") then
		return true
	end
	if tryHook("boulder", boulder, "Hook Winch to Boulder") then
		return true
	end

	local function tryUnhook(obj)
		if not obj then
			return false
		end
		local sq = obj.getSquare and obj:getSquare() or nil
		local dozer = CrawlerDozer.findHookedDozerForAnchor(sq)
		if not dozer then
			return false
		end
		if test == true then
			return ISWorldObjectContextMenu.setTest()
		end
		context:addOption("Unhook Winch", worldobjects, function()
			queueAnchorUnhook(player, dozer, sq, obj)
		end)
		return false
	end
	if tryUnhook(screen) then
		return true
	end
	if tryUnhook(garage) then
		return true
	end
	if tryUnhook(tree) then
		return true
	end
	if tryUnhook(boulder) then
		return true
	end
end

if CrawlerDozer._winchOnFillContext then
	Events.OnFillWorldObjectContextMenu.Remove(CrawlerDozer._winchOnFillContext)
end
CrawlerDozer._winchOnFillContext = onFillWinchContextMenu
Events.OnFillWorldObjectContextMenu.Add(onFillWinchContextMenu)

-- --- Carry clamp / auto-drop -------------------------------------------------------

local function cachedCarryingDozer(player)
	local now = getTimestampMs()
	local pid = CrawlerDozer.playerWinchId(player)
	if carryCache.at > 0 and (now - carryCache.at) < CARRY_CACHE_MS then
		if carryCache.empty then
			return nil
		end
		local dozer = carryCache.dozer
		if dozer
			and CrawlerDozer.winchState(dozer) == CrawlerDozer.WINCH_STATE_CARRYING
		then
			local w = CrawlerDozer.winchMod(dozer)
			if w and w.carrierId == pid then
				return dozer
			end
		end
	end
	-- No local cable activity: rare idle probe only (save reload / missed note).
	local known = anyActiveCable() or now < cablePendingUntilMs
	if not known and carryCache.empty and carryCache.at > 0 and (now - carryCache.at) < CARRY_IDLE_MS then
		return nil
	end
	local dozer = CrawlerDozer.findCarryingDozer(player)
	carryCache.at = now
	carryCache.dozer = dozer
	carryCache.empty = dozer == nil
	return dozer
end

local function dropCarried(dozer)
	if not dozer then
		return
	end
	sendAuth("dropWinch", { vehicle = dozer:getId() })
	invalidateCarryCache()
end

local function onPlayerUpdate(player)
	if not player or player ~= getPlayer() then
		return
	end
	local dozer = cachedCarryingDozer(player)
	if not dozer then
		return
	end
	if player:getVehicle() then
		dropCarried(dozer)
		return
	end
	if player:isRunning() or player:isSprinting() then
		dropCarried(dozer)
		return
	end
	if player:isDead() then
		dropCarried(dozer)
		return
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, fairPos)
	if not fair then
		return
	end
	local px, py = player:getX(), player:getY()
	local vid = dozer:getId()
	local path, dist, usedSide = CrawlerDozer.winchCablePath(
		dozer,
		fair,
		px,
		py,
		player:getZ() + CrawlerDozer.WINCH_CARRY_Z_OFFSET,
		wrapSides[vid]
	)
	wrapSides[vid] = usedSide
	local maxd = CrawlerDozer.WINCH_MAX_DIST
	if path and dist > maxd then
		local n = #path
		local anchor = path[n - 1]
		local lastLen = CrawlerDozer.winchDistXY(anchor.x, anchor.y, px, py)
		local prefixLen = dist - lastLen
		local rem = math.max(0.05, maxd - prefixLen)
		if lastLen > 0.001 then
			local dx = px - anchor.x
			local dy = py - anchor.y
			local scale = rem / lastLen
			player:setX(anchor.x + dx * scale)
			player:setY(anchor.y + dy * scale)
			if player.setLx then
				player:setLx(player:getX())
				player:setLy(player:getY())
			end
		end
	end
end

if CrawlerDozer._winchOnPlayerUpdate then
	Events.OnPlayerUpdate.Remove(CrawlerDozer._winchOnPlayerUpdate)
end
CrawlerDozer._winchOnPlayerUpdate = onPlayerUpdate
Events.OnPlayerUpdate.Add(onPlayerUpdate)

-- --- Cable render (textured braided wire-rope ribbon) ------------------------------

local CABLE_TEX_PATH = "media/textures/Vehicles/crawlerdozer_winch_cable.png"
-- Thin round rope in FBO px; core is ~55% of strip height so visual width ≈ 2.5–3 px.
local CABLE_HALF_W = 2.4
local CABLE_HALF_W_MIN_ZOOM = 1.2
-- Longer tile so fine hatch doesn't fatten into candy-cane bands.
local CABLE_TILE_LEN = 56
local cableTex = nil
local cableU0, cableU1, cableV0, cableV1 = 0, 1, 0, 1

local function ensureCableTex()
	if cableTex then
		return cableTex
	end
	cableTex = getTexture(CABLE_TEX_PATH)
	if cableTex then
		cableU0 = cableTex:getXStart()
		cableU1 = cableTex:getXEnd()
		cableV0 = cableTex:getYStart()
		cableV1 = cableTex:getYEnd()
	end
	return cableTex
end

local function ropeColor(dist)
	-- Bright steel base; cylinder shade + braid grooves live in the texture.
	local r, g, b = 0.92, 0.92, 0.90
	if dist > 10 then
		local t = (dist - 10) / 5
		if t > 1 then
			t = 1
		end
		r = 0.92 + 0.08 * t
		g = 0.92 - 0.57 * t
		b = 0.90 - 0.65 * t
	end
	return r, g, b
end

local function worldToFbo(playerNum, x, y, z, zoom)
	local sx = (isoToScreenX(playerNum, x, y, z) - IsoCamera.getScreenLeft(playerNum)) * zoom
	local sy = (isoToScreenY(playerNum, x, y, z) - IsoCamera.getScreenTop(playerNum)) * zoom
	return sx, sy
end

-- Local 3D occlusion boxes (lx = left/right tiles, ly = PZ floors above ground, lz = fwd/aft tiles).
-- Slightly inset from wrap corners (hx=1.02, zRear=-1.28, zFront=1.94) so near-side bends never self-occlude.
local OCCLUDE_BOXES_DOWN = {
	{ -0.94, 0.00, -1.20,  0.94, 0.44,  1.20 }, -- lower chassis + LGP tracks
	{ -0.80, 0.42, -1.24,  0.80, 0.94,  0.28 }, -- cab / OROPS posts, screens, roof
	{ -0.42, 0.22,  0.15,  0.42, 0.56,  1.24 }, -- engine hood + radiator guard
	{ -0.99, 0.00,  1.58,  0.99, 0.40,  1.90 }, -- front blade (lowered)
	{ -0.28, 0.14, -1.60,  0.28, 0.34, -1.15 }, -- rear winch case (below fairlead throat)
}
local OCCLUDE_BOXES_UP = {
	{ -0.94, 0.00, -1.20,  0.94, 0.44,  1.20 },
	{ -0.80, 0.42, -1.24,  0.80, 0.94,  0.28 },
	{ -0.42, 0.22,  0.15,  0.42, 0.56,  1.24 },
	{ -0.99, 0.18,  1.45,  0.99, 0.62,  1.85 }, -- front blade (raised)
	{ -0.28, 0.14, -1.60,  0.28, 0.34, -1.15 },
}

local occLa = { 0.02, 0, 0, 0 }
local occLb = { 0.0,  0, 0, 0 }
local occUa = { 0, 0, 0 }
local occUb = { 0, 0, 0 }

local function clipAxisU(p0, v, lo, hi, uMin, uMax)
	if math.abs(v) < 1e-7 then
		if p0 < lo or p0 > hi then
			return 1, 0
		end
		return uMin, uMax
	end
	local t0 = (lo - p0) / v
	local t1 = (hi - p0) / v
	if t0 > t1 then
		t0, t1 = t1, t0
	end
	if t0 > uMin then
		uMin = t0
	end
	if t1 < uMax then
		uMax = t1
	end
	return uMin, uMax
end

-- Exact sub-interval [uMin, uMax] of segment P0 + u*V whose orthographic camera ray (+D, t >= 0.02)
-- intersects local AABB `box`. Optional tMax caps how far along the view ray an occluder may sit
-- (world walls need this so a facade does not hide the whole parking lot). Returns nil if no hit.
local function occludeInterval(p0x, p0y, p0z, vx, vy, vz, dx, dy, dz, box, tMax)
	local uMin, uMax = 0.0, 1.0
	local nL, nU = 1, 0
	occLa[1], occLb[1] = 0.02, 0.0
	if tMax then
		nU = 1
		occUa[1], occUb[1] = tMax, 0.0
	end

	if math.abs(dx) < 1e-6 then
		uMin, uMax = clipAxisU(p0x, vx, box[1], box[4], uMin, uMax)
		if uMin >= uMax then
			return nil
		end
	else
		local inv = 1.0 / dx
		local a0, b0 = (box[1] - p0x) * inv, -vx * inv
		local a1, b1 = (box[4] - p0x) * inv, -vx * inv
		if dx < 0 then
			a0, b0, a1, b1 = a1, b1, a0, b0
		end
		nL = nL + 1
		occLa[nL], occLb[nL] = a0, b0
		nU = nU + 1
		occUa[nU], occUb[nU] = a1, b1
	end

	if math.abs(dy) < 1e-6 then
		uMin, uMax = clipAxisU(p0y, vy, box[2], box[5], uMin, uMax)
		if uMin >= uMax then
			return nil
		end
	else
		local inv = 1.0 / dy
		local a0, b0 = (box[2] - p0y) * inv, -vy * inv
		local a1, b1 = (box[5] - p0y) * inv, -vy * inv
		if dy < 0 then
			a0, b0, a1, b1 = a1, b1, a0, b0
		end
		nL = nL + 1
		occLa[nL], occLb[nL] = a0, b0
		nU = nU + 1
		occUa[nU], occUb[nU] = a1, b1
	end

	if math.abs(dz) < 1e-6 then
		uMin, uMax = clipAxisU(p0z, vz, box[3], box[6], uMin, uMax)
		if uMin >= uMax then
			return nil
		end
	else
		local inv = 1.0 / dz
		local a0, b0 = (box[3] - p0z) * inv, -vz * inv
		local a1, b1 = (box[6] - p0z) * inv, -vz * inv
		if dz < 0 then
			a0, b0, a1, b1 = a1, b1, a0, b0
		end
		nL = nL + 1
		occLa[nL], occLb[nL] = a0, b0
		nU = nU + 1
		occUa[nU], occUb[nU] = a1, b1
	end

	for i = 1, nL do
		local lai, lbi = occLa[i], occLb[i]
		for j = 1, nU do
			local coeff = lbi - occUb[j]
			local rhs = occUa[j] - lai
			if math.abs(coeff) < 1e-7 then
				if rhs < 0 then
					return nil
				end
			elseif coeff > 0 then
				local lim = rhs / coeff
				if lim < uMax then
					uMax = lim
				end
			else
				local lim = rhs / coeff
				if lim > uMin then
					uMin = lim
				end
			end
			if uMin >= uMax then
				return nil
			end
		end
	end
	return uMin, uMax
end

local PHYSICS_FLOOR_M = 2.44949
local VEHICLE_ORIGIN_Y_BIAS = -0.02
local VEHICLE_BOX_INSET = 0.03
local VEHICLE_OCCLUDE_MARGIN = 16.0
local WORLD_OCCLUDE_MARGIN = 1.0
-- Solid walls/garage: face volume through the tile.
local WORLD_OCCLUDE_EXTERIOR = 0.15
local WORLD_OCCLUDE_DEPTH = 1.0
-- Slight run-pad so adjacent wall tiles merge into one face volume.
local WORLD_OCCLUDE_FACE_PAD = 0.75
local WORLD_OCCLUDE_T_MAX = 0.32
-- Security screens: sample MetalBars TileDepthTexture (bar vs gap). keepPixels+reload
-- so getPixel works after GPU upload (engine clears CPU pixels otherwise).
local SCREEN_DEPTH_STEPS = 48
-- Hook tip sits at mid-panel depth UV; cable FBO offset from tip walks the silhouette.
local SCREEN_DEPTH_TIP_U = 64
local SCREEN_DEPTH_TIP_V = 120
local WORLD_OCCLUDE_Z0 = 0.05
local WORLD_OCCLUDE_Z1 = 1.70
local WORLD_OCCLUDE_COLUMN_HALF = 0.20
local depthPixelsKept = {}

local occVehA = Vector3f.new()
local occVehB = Vector3f.new()
local vehicleBoxesCache = {}

local function addOccludeBox(boxes, ox, oy, oz, ex, ey, ez, rx, ry, rz)
	local hx = math.max(0.02, ex * 0.5 - VEHICLE_BOX_INSET)
	local hy = math.max(0.02, ey * 0.5 - VEHICLE_BOX_INSET)
	local hz = math.max(0.02, ez * 0.5 - VEHICLE_BOX_INSET)
	if math.abs(rx) > 0.1 or math.abs(ry) > 0.1 or math.abs(rz) > 0.1 then
		local rad = math.pi / 180.0
		local cx, sx = math.cos(rx * rad), math.sin(rx * rad)
		local cy, sy = math.cos(ry * rad), math.sin(ry * rad)
		local cz, sz = math.cos(rz * rad), math.sin(rz * rad)
		-- M = Rx(rx) * Ry(ry) * Rz(rz); rows of M^T = columns of M (vehicle-local -> box-local).
		boxes[#boxes + 1] = {
			ox = ox, oy = oy, oz = oz,
			aabb = { -hx, -hy, -hz, hx, hy, hz },
			t11 = cy * cz,
			t12 = cx * sz + sx * sy * cz,
			t13 = sx * sz - cx * sy * cz,
			t21 = -cy * sz,
			t22 = cx * cz - sx * sy * sz,
			t23 = sx * cz + cx * sy * sz,
			t31 = sy,
			t32 = -sx * cy,
			t33 = cx * cy,
		}
	else
		boxes[#boxes + 1] = {
			aabb = { ox - hx, oy - hy, oz - hz, ox + hx, oy + hy, oz + hz },
		}
	end
end

local function getVehicleOccludeBoxes(script)
	if not script then
		return nil
	end
	local name = script:getFullName()
	local cached = vehicleBoxesCache[name]
	if cached ~= nil then
		return cached
	end
	local boxes = {}
	local count = script:getPhysicsShapeCount()
	if script:hasPhysicsChassisShape() and script:useChassisPhysicsCollision() then
		local com = script:getCenterOfMassOffset()
		local ext = script:getPhysicsChassisShape()
		addOccludeBox(boxes, com:x(), com:y(), com:z(), ext:x(), ext:y(), ext:z(), 0, 0, 0)
	end
	for i = 0, count - 1 do
		local shape = script:getPhysicsShape(i)
		if shape and shape:getTypeString() == "box" then
			local off = shape:getOffset()
			local ext = shape:getExtents()
			local rot = shape:getRotate()
			addOccludeBox(boxes, off:x(), off:y(), off:z(), ext:x(), ext:y(), ext:z(), rot:x(), rot:y(), rot:z())
		end
	end
	if #boxes == 0 then
		local com = script:getCenterOfMassOffset()
		local ext = script:getExtents()
		if com and ext then
			addOccludeBox(boxes, com:x(), com:y(), com:z(), ext:x(), ext:y(), ext:z(), 0, 0, 0)
		end
	end
	vehicleBoxesCache[name] = boxes
	return boxes
end

local function subtractInterval(spans, o0, o1)
	if not o0 or o1 <= o0 + 1e-4 then
		return spans
	end
	local nextSpans = {}
	for s = 1, #spans do
		local s0, s1 = spans[s][1], spans[s][2]
		if o1 <= s0 or o0 >= s1 then
			nextSpans[#nextSpans + 1] = spans[s]
		else
			if o0 > s0 + 1e-4 then
				nextSpans[#nextSpans + 1] = { s0, o0 }
			end
			if o1 < s1 - 1e-4 then
				nextSpans[#nextSpans + 1] = { o1, s1 }
			end
		end
	end
	return nextSpans
end

local function clipSpansByBoxes(spans, p0x, p0y, p0z, vx, vy, vz, rdx, rdy, rdz, boxes, tMax)
	for b = 1, #boxes do
		local o0, o1 = occludeInterval(p0x, p0y, p0z, vx, vy, vz, rdx, rdy, rdz, boxes[b], tMax)
		spans = subtractInterval(spans, o0, o1)
		if #spans == 0 then
			return spans
		end
	end
	return spans
end

-- Hide spans where the cable segment itself is inside a world AABB (meets panel / passes through wall).
local function clipSpansInsideBoxes(spans, p0x, p0y, p0z, vx, vy, vz, boxes)
	for b = 1, #boxes do
		local box = boxes[b]
		local uMin, uMax = 0.0, 1.0
		uMin, uMax = clipAxisU(p0x, vx, box[1], box[4], uMin, uMax)
		if uMin < uMax then
			uMin, uMax = clipAxisU(p0y, vy, box[2], box[5], uMin, uMax)
		end
		if uMin < uMax then
			uMin, uMax = clipAxisU(p0z, vz, box[3], box[6], uMin, uMax)
		end
		if uMin < uMax then
			spans = subtractInterval(spans, uMin, uMax)
			if #spans == 0 then
				return spans
			end
		end
	end
	return spans
end

local function clipSpansByVehicleBoxes(spans, p0x, p0y, p0z, vx, vy, vz, rdx, rdy, rdz, boxes)
	for b = 1, #boxes do
		local entry = boxes[b]
		local o0, o1
		if entry.t11 then
			local qx = p0x - entry.ox
			local qy = p0y - entry.oy
			local qz = p0z - entry.oz
			o0, o1 = occludeInterval(
				entry.t11 * qx + entry.t12 * qy + entry.t13 * qz,
				entry.t21 * qx + entry.t22 * qy + entry.t23 * qz,
				entry.t31 * qx + entry.t32 * qy + entry.t33 * qz,
				entry.t11 * vx + entry.t12 * vy + entry.t13 * vz,
				entry.t21 * vx + entry.t22 * vy + entry.t23 * vz,
				entry.t31 * vx + entry.t32 * vy + entry.t33 * vz,
				entry.t11 * rdx + entry.t12 * rdy + entry.t13 * rdz,
				entry.t21 * rdx + entry.t22 * rdy + entry.t23 * rdz,
				entry.t31 * rdx + entry.t32 * rdy + entry.t33 * rdz,
				entry.aabb
			)
		else
			o0, o1 = occludeInterval(p0x, p0y, p0z, vx, vy, vz, rdx, rdy, rdz, entry.aabb)
		end
		spans = subtractInterval(spans, o0, o1)
		if #spans == 0 then
			return spans
		end
	end
	return spans
end

local function collectVehicleOccluders(dozer, path, allVehicles)
	if not allVehicles or #allVehicles <= 1 then
		return nil
	end
	local minX, maxX = path[1].x, path[1].x
	local minY, maxY = path[1].y, path[1].y
	for i = 2, #path do
		local px, py = path[i].x, path[i].y
		if px < minX then minX = px end
		if px > maxX then maxX = px end
		if py < minY then minY = py end
		if py > maxY then maxY = py end
	end
	minX = minX - VEHICLE_OCCLUDE_MARGIN
	maxX = maxX + VEHICLE_OCCLUDE_MARGIN
	minY = minY - VEHICLE_OCCLUDE_MARGIN
	maxY = maxY + VEHICLE_OCCLUDE_MARGIN
	local dozerZ = dozer:getZ() or 0

	local occluders = nil
	for i = 1, #allVehicles do
		local other = allVehicles[i]
		if other and other ~= dozer then
			local ox, oy, oz = other:getX(), other:getY(), other:getZ() or 0
			if math.abs(oz - dozerZ) <= 1.0 and ox >= minX and ox <= maxX and oy >= minY and oy <= maxY then
				local a = other:getLocalPos(ox, oy, 0, camRayA)
				local bRay = other:getLocalPos(ox + 3.0, oy + 3.0, 0, camRayB)
				if a and bRay then
					local isOtherDozer = CrawlerDozer.isDozer(other)
					local boxes = isOtherDozer
						and (CrawlerDozer.bladeUp(other) and OCCLUDE_BOXES_UP or OCCLUDE_BOXES_DOWN)
						or getVehicleOccludeBoxes(other:getScript())
					if boxes and #boxes > 0 then
						occluders = occluders or {}
						occluders[#occluders + 1] = {
							vehicle = other,
							isDozer = isOtherDozer,
							baseZ = oz,
							debugZ = isOtherDozer and 0 or other:getDebugZ(),
							rdx = bRay:x() - a:x(),
							rdy = isOtherDozer and 1.0 or PHYSICS_FLOOR_M,
							rdz = bRay:z() - a:z(),
							boxes = boxes,
						}
					end
				end
			end
		end
	end
	return occluders
end

local function worldObjProps(obj)
	if not obj then
		return nil
	end
	local sprite = obj.getSprite and obj:getSprite() or nil
	if sprite and sprite.getProperties then
		local props = sprite:getProperties()
		if props then
			return props
		end
	end
	return obj.getProperties and obj:getProperties() or nil
end

-- True wall / window / door-wall faces only. collide/Hoppable on approach tiles
-- were adding slabs that cut the cable short of the facade.
local function worldEdgeFaces(props)
	if not props then
		return false, false
	end
	local north = props:has(IsoFlagType.WallN) or props:has(IsoFlagType.WallNTrans)
		or props:has(IsoFlagType.WindowN) or props:has(IsoFlagType.windowN)
		or props:has(IsoFlagType.DoorWallN)
		or props:has(IsoFlagType.WallNW)
	local west = props:has(IsoFlagType.WallW) or props:has(IsoFlagType.WallWTrans)
		or props:has(IsoFlagType.WindowW) or props:has(IsoFlagType.windowW)
		or props:has(IsoFlagType.DoorWallW)
		or props:has(IsoFlagType.WallNW)
	return north, west
end

local function worldIsVolumeSolid(props)
	if not props then
		return false
	end
	-- solidfloor is the ground plane — never an occluder column.
	return props:has(IsoFlagType.solid) or props:has(IsoFlagType.solidtrans)
end

local function addWorldNorthSlab(boxes, sx, sy, sz)
	local pad = WORLD_OCCLUDE_FACE_PAD
	local ext = WORLD_OCCLUDE_EXTERIOR
	boxes[#boxes + 1] = {
		sx - pad, sy - ext, sz + WORLD_OCCLUDE_Z0,
		sx + 1.0 + pad, sy + WORLD_OCCLUDE_DEPTH, sz + WORLD_OCCLUDE_Z1,
	}
end

local function addWorldWestSlab(boxes, sx, sy, sz)
	local pad = WORLD_OCCLUDE_FACE_PAD
	local ext = WORLD_OCCLUDE_EXTERIOR
	boxes[#boxes + 1] = {
		sx - ext, sy - pad, sz + WORLD_OCCLUDE_Z0,
		sx + WORLD_OCCLUDE_DEPTH, sy + 1.0 + pad, sz + WORLD_OCCLUDE_Z1,
	}
end

-- Security-screen face: window:isNorth() when present (same as winchScreenExteriorSquare).
local function worldScreenFaces(sq, obj)
	local window = CrawlerDozer.winchScreenWindow and CrawlerDozer.winchScreenWindow(sq) or nil
	if window and window.isNorth then
		if window:isNorth() then
			return true, false
		end
		return false, true
	end
	local props = worldObjProps(obj)
	if not props then
		return false, false
	end
	if props:has(IsoFlagType.WallNTrans) or props:has(IsoFlagType.collideN) or props:has(IsoFlagType.cutN) then
		return true, false
	end
	if props:has(IsoFlagType.WallWTrans) or props:has(IsoFlagType.collideW) or props:has(IsoFlagType.cutW) then
		return false, true
	end
	return false, false
end

-- Keep CPU depth pixels after GPU upload so Lua getPixel works.
local function ensureDepthPixels(dt)
	local tileset = dt:getTileset()
	local name = tileset:getName()
	if depthPixelsKept[name] then
		return true
	end
	tileset:setKeepPixels(true)
	if dt:getPixels() == nil then
		tileset:reload()
	end
	depthPixelsKept[name] = true
	return true
end

local function resolveScreenDepthTex(obj)
	local spr = obj:getSprite()
	if not spr then
		return nil, nil
	end
	local dt = spr.depthTexture
	if not dt or dt:isEmpty() then
		local name = spr:getName()
		dt = TileDepthTextureManager.getInstance():getTextureFromTileName(name)
	end
	if not dt or dt:isEmpty() then
		return nil, spr
	end
	ensureDepthPixels(dt)
	return dt, spr
end

local function addScreenDepthOccluder(list, sq, obj, north, west)
	if not north and not west then
		return
	end
	local dt, spr = resolveScreenDepthTex(obj)
	if not dt or not spr then
		return
	end
	list[#list + 1] = {
		obj = obj,
		spr = spr,
		dt = dt,
		sx = sq:getX(),
		sy = sq:getY(),
		sz = sq:getZ(),
		north = north == true,
		west = west == true,
	}
end

-- Depth UV = tip atlas UV + cable FBO offset from tip (same space the ribbon is drawn).
-- Far approach stays OOB; near tip walks bar/gap texels instead of jumping into a solid block.
local function worldToDepthUV(playerNum, zoom, occ, wx, wy, wz)
	if occ.tipX == nil or occ.tipY == nil or occ.tipZ == nil then
		return -1, -1
	end
	if wx == nil or wy == nil or wz == nil then
		return -1, -1
	end
	local z = zoom
	if not z or z < 0.01 then
		z = 1.0
	end
	local tipFx, tipFy = worldToFbo(playerNum, occ.tipX, occ.tipY, occ.tipZ, z)
	local fx, fy = worldToFbo(playerNum, wx, wy, wz, z)
	return SCREEN_DEPTH_TIP_U + (fx - tipFx) / z, SCREEN_DEPTH_TIP_V + (fy - tipFy) / z
end

local function depthTexelSolid(dt, u, v)
	local w = dt:getWidth()
	local h = dt:getHeight()
	if u < 0 or v < 0 or u >= w or v >= h then
		return false
	end
	-- load(): alpha==0 → -1 (gap); alpha>0 → depth in [0,1] (bar metal).
	return dt:getPixel(math.floor(u), math.floor(v)) >= 0.0
end

-- Hide where depth UV lands on solid bar texels (no world-face gate — iso overlap is screen-space).
local function clipSpansByScreenDepth(spans, p0, p1, screens)
	if not screens or #screens == 0 then
		return spans
	end
	local player = getPlayer()
	if not player then
		return spans
	end
	local playerNum = player:getPlayerNum()
	local zoom = getCore():getZoom(playerNum)
	local vx = p1.x - p0.x
	local vy = p1.y - p0.y
	local vz = p1.z - p0.z
	local steps = SCREEN_DEPTH_STEPS
	for si = 1, #screens do
		local occ = screens[si]
		local dt = occ.dt
		local hide0 = nil
		for i = 0, steps do
			local t = i / steps
			local x = p0.x + vx * t
			local y = p0.y + vy * t
			local z = p0.z + vz * t
			local u, v = worldToDepthUV(playerNum, zoom, occ, x, y, z)
			local solid = depthTexelSolid(dt, u, v)
			if solid then
				if hide0 == nil then
					hide0 = math.max(0.0, (i - 0.5) / steps)
				end
			elseif hide0 ~= nil then
				local hide1 = math.min(1.0, (i - 0.5) / steps)
				spans = subtractInterval(spans, hide0, hide1)
				hide0 = nil
				if #spans == 0 then
					return spans
				end
			end
		end
		if hide0 ~= nil then
			spans = subtractInterval(spans, hide0, 1.0)
			if #spans == 0 then
				return spans
			end
		end
	end
	return spans
end

local function addWorldColumn(boxes, sx, sy, sz)
	local cx = sx + 0.5
	local cy = sy + 0.5
	local h = WORLD_OCCLUDE_COLUMN_HALF
	boxes[#boxes + 1] = {
		cx - h, cy - h, sz + WORLD_OCCLUDE_Z0,
		cx + h, cy + h, sz + WORLD_OCCLUDE_Z1,
	}
end

local function addWorldFaceSlabs(boxes, sx, sy, sz, north, west)
	if north then
		addWorldNorthSlab(boxes, sx, sy, sz)
	end
	if west then
		addWorldWestSlab(boxes, sx, sy, sz)
	end
end

local function collectWorldOccluders(path)
	if not path or #path < 1 then
		return nil, nil
	end
	local cell = getCell()
	if not cell then
		return nil, nil
	end
	local minX, maxX = path[1].x, path[1].x
	local minY, maxY = path[1].y, path[1].y
	local minZ, maxZ = path[1].z, path[1].z
	for i = 2, #path do
		local p = path[i]
		local px, py, pz = p.x, p.y, p.z
		if px < minX then minX = px end
		if px > maxX then maxX = px end
		if py < minY then minY = py end
		if py > maxY then maxY = py end
		if pz < minZ then minZ = pz end
		if pz > maxZ then maxZ = pz end
	end
	local x0 = math.floor(minX - WORLD_OCCLUDE_MARGIN)
	local x1 = math.floor(maxX + WORLD_OCCLUDE_MARGIN)
	local y0 = math.floor(minY - WORLD_OCCLUDE_MARGIN)
	local y1 = math.floor(maxY + WORLD_OCCLUDE_MARGIN)
	local z0 = math.floor(minZ)
	local z1 = math.floor(maxZ)

	local boxes = {}
	local screenDepths = {}
	for z = z0, z1 do
		for x = x0, x1 do
			for y = y0, y1 do
				local sq = cell:getGridSquare(x, y, z)
				if sq and sq.getObjects then
					local sx, sy, sz = sq:getX(), sq:getY(), sq:getZ()
					local objs = sq:getObjects()
					local addedEdge = false
					local addedScreen = false
					-- Screen tile: depth silhouette only — never the window/wall solid volume.
					for i = 0, objs:size() - 1 do
						local obj = objs:get(i)
						if obj and CrawlerDozer.winchIsSecurityScreen(obj) then
							local north, west = worldScreenFaces(sq, obj)
							local before = #screenDepths
							addScreenDepthOccluder(screenDepths, sq, obj, north, west)
							addedScreen = addedScreen or (#screenDepths > before)
						end
					end
					if not addedScreen then
						for i = 0, objs:size() - 1 do
							local obj = objs:get(i)
							if obj then
								if CrawlerDozer.winchIsGarageDoor(obj) then
									if CrawlerDozer.winchGarageDoorNorth(obj) then
										addWorldNorthSlab(boxes, sx, sy, sz)
										addedEdge = true
									else
										addWorldWestSlab(boxes, sx, sy, sz)
										addedEdge = true
									end
								else
									local props = worldObjProps(obj)
									local north, west = worldEdgeFaces(props)
									addWorldFaceSlabs(boxes, sx, sy, sz, north, west)
									addedEdge = addedEdge or north or west
									if not north and not west and not addedEdge and worldIsVolumeSolid(props) then
										addWorldColumn(boxes, sx, sy, sz)
									end
								end
							end
						end
						if not addedEdge then
							local sqProps = sq.getProperties and sq:getProperties() or nil
							local north, west = worldEdgeFaces(sqProps)
							addWorldFaceSlabs(boxes, sx, sy, sz, north, west)
							addedEdge = north or west
						end
						if not addedEdge and sq.getTree and sq:getTree() then
							addWorldColumn(boxes, sx, sy, sz)
						end
					end
				end
			end
		end
	end
	if #boxes == 0 then
		boxes = nil
	end
	if #screenDepths == 0 then
		screenDepths = nil
	end
	return boxes, screenDepths
end

local function visibleSpans(p0, p1, rdx, rdy, rdz, boxes, occluders, worldBoxes, screenDepths)
	local spans = { { 0.0, 1.0 } }
	spans = clipSpansByBoxes(spans, p0.lx, p0.ly, p0.lz, p1.lx - p0.lx, p1.ly - p0.ly, p1.lz - p0.lz, rdx, rdy, rdz, boxes)
	if #spans == 0 then
		return spans
	end
	if occluders then
		for i = 1, #occluders do
			local occ = occluders[i]
			local other = occ.vehicle
			local la = other:getLocalPos(p0.x, p0.y, 0, occVehA)
			local lb = other:getLocalPos(p1.x, p1.y, 0, occVehB)
			if la and lb then
				local p0x, p0z = la:x(), la:z()
				local p1x, p1z = lb:x(), lb:z()
				local p0y, p1y
				if occ.isDozer then
					p0y = p0.z - occ.baseZ
					p1y = p1.z - occ.baseZ
					spans = clipSpansByBoxes(spans, p0x, p0y, p0z, p1x - p0x, p1y - p0y, p1z - p0z, occ.rdx, occ.rdy, occ.rdz, occ.boxes)
				else
					p0y = (p0.z - occ.debugZ) * PHYSICS_FLOOR_M + VEHICLE_ORIGIN_Y_BIAS
					p1y = (p1.z - occ.debugZ) * PHYSICS_FLOOR_M + VEHICLE_ORIGIN_Y_BIAS
					spans = clipSpansByVehicleBoxes(spans, p0x, p0y, p0z, p1x - p0x, p1y - p0y, p1z - p0z, occ.rdx, occ.rdy, occ.rdz, occ.boxes)
				end
				if #spans == 0 then
					return spans
				end
			end
		end
	end
	if worldBoxes and #worldBoxes > 0 then
		local vx = p1.x - p0.x
		local vy = p1.y - p0.y
		local vz = p1.z - p0.z
		spans = clipSpansInsideBoxes(spans, p0.x, p0.y, p0.z, vx, vy, vz, worldBoxes)
		if #spans == 0 then
			return spans
		end
		spans = clipSpansByBoxes(
			spans,
			p0.x, p0.y, p0.z,
			vx, vy, vz,
			3.0, 3.0, 1.0,
			worldBoxes,
			WORLD_OCCLUDE_T_MAX
		)
		if #spans == 0 then
			return spans
		end
	end
	-- Screens: hide where MetalBars depth texels are solid (gaps stay visible).
	if screenDepths and #screenDepths > 0 then
		spans = clipSpansByScreenDepth(spans, p0, p1, screenDepths)
	end
	return spans
end

local function drawCableRibbon(tex, renderer, sx0, sy0, dx, dy, len, p0, p1, halfW, uvStart, r, g, b)
	if p1 - p0 < 0.5 then
		return
	end
	local inv = 1.0 / len
	local ux = dx * inv
	local uy = dy * inv
	local ox = -uy * halfW
	local oy = ux * halfW
	local uSpan = cableU1 - cableU0
	local t = p0
	while t < p1 do
		local phase = (uvStart + t) % CABLE_TILE_LEN
		if phase < 0 then
			phase = phase + CABLE_TILE_LEN
		end
		local step = CABLE_TILE_LEN - phase
		if step < 0.01 then
			phase = 0
			step = CABLE_TILE_LEN
		end
		local t1 = math.min(p1, t + step)
		if t1 <= t then
			break
		end
		local x0 = sx0 + ux * t
		local y0 = sy0 + uy * t
		local x1 = sx0 + ux * t1
		local y1 = sy0 + uy * t1
		local u0 = cableU0 + uSpan * (phase / CABLE_TILE_LEN)
		local u1 = cableU0 + uSpan * ((phase + (t1 - t)) / CABLE_TILE_LEN)
		-- Quad: start-left, start-right, end-right, end-left (v0 bottom → v1 top of strip).
		renderer:render(
			tex,
			x0 - ox, y0 - oy,
			x0 + ox, y0 + oy,
			x1 + ox, y1 + oy,
			x1 - ox, y1 - oy,
			u0, cableV0,
			u0, cableV1,
			u1, cableV1,
			u1, cableV0,
			r, g, b, 1.0
		)
		t = t1
	end
end

-- Guarantee screen depth / garage slab on the hooked tile (collection can miss sprite flags).
local function appendAnchorOccluder(worldBoxes, screenDepths, kind, tx, ty, tz)
	if (kind ~= "screen" and kind ~= "garage") or not tx or not ty then
		return worldBoxes, screenDepths
	end
	local cell = getCell()
	if not cell then
		return worldBoxes, screenDepths
	end
	local sx = math.floor(tx)
	local sy = math.floor(ty)
	local sz = math.floor(tz or 0)
	local sq = cell:getGridSquare(sx, sy, sz)
	if not sq then
		return worldBoxes, screenDepths
	end
	if kind == "garage" then
		local door = CrawlerDozer.winchGarageDoorOnSquare and CrawlerDozer.winchGarageDoorOnSquare(sq) or nil
		local north = CrawlerDozer.winchGarageDoorNorth and CrawlerDozer.winchGarageDoorNorth(door) or nil
		worldBoxes = worldBoxes or {}
		if north == false then
			addWorldWestSlab(worldBoxes, sx, sy, sz)
		else
			addWorldNorthSlab(worldBoxes, sx, sy, sz)
		end
		return worldBoxes, screenDepths
	end
	local screen = CrawlerDozer.winchSecurityScreenOnSquare and CrawlerDozer.winchSecurityScreenOnSquare(sq) or nil
	if not screen then
		return worldBoxes, screenDepths
	end
	local north, west = worldScreenFaces(sq, screen)
	screenDepths = screenDepths or {}
	addScreenDepthOccluder(screenDepths, sq, screen, north, west)
	return worldBoxes, screenDepths
end

local function drawCablePath(vehicle, path, totalDist, allVehicles, anchorKind, ax, ay, az)
	if not path or #path < 2 then
		return
	end
	local tex = ensureCableTex()
	local r, g, b = ropeColor(totalDist)
	local player = getPlayer()
	if not player then
		return
	end
	local playerNum = player:getPlayerNum()
	local zoom = getCore():getZoom(playerNum)
	-- Thickness tracks zoom so the ribbon doesn't look fat/thin when zooming.
	local halfW = math.max(CABLE_HALF_W_MIN_ZOOM, CABLE_HALF_W * zoom)
	local renderer = getRenderer()

	-- Orthographic PZ camera ray toward viewer is (+3, +3, +1) in (isoX, isoY, worldZ).
	local vx, vy = vehicle:getX(), vehicle:getY()
	local a = vehicle:getLocalPos(vx, vy, 0, camRayA)
	local bRay = vehicle:getLocalPos(vx + 3.0, vy + 3.0, 0, camRayB)
	local rdx = bRay:x() - a:x()
	local rdy = 1.0
	local rdz = bRay:z() - a:z()
	local boxes = CrawlerDozer.bladeUp(vehicle) and OCCLUDE_BOXES_UP or OCCLUDE_BOXES_DOWN
	local occluders = collectVehicleOccluders(vehicle, path, allVehicles)
	local worldBoxes, screenDepths = collectWorldOccluders(path)
	worldBoxes, screenDepths = appendAnchorOccluder(worldBoxes, screenDepths, anchorKind, ax, ay, az)
	-- Tip-anchored UV only when hooked to a screen; never clip neighbors without tipX/Y/Z.
	if anchorKind == "screen" and screenDepths and ax ~= nil and ay ~= nil and az ~= nil then
		local tipSx, tipSy = math.floor(ax), math.floor(ay)
		local tipOnly = nil
		for i = 1, #screenDepths do
			local o = screenDepths[i]
			if o.sx == tipSx and o.sy == tipSy then
				o.tipX, o.tipY, o.tipZ = ax, ay, az
				tipOnly = { o }
				break
			end
		end
		screenDepths = tipOnly
	else
		screenDepths = nil
	end
	local uvStart = 0.0
	local n = #path
	for i = 1, n - 1 do
		local pa = path[i]
		local pb = path[i + 1]
		local sx0, sy0 = worldToFbo(playerNum, pa.x, pa.y, pa.z, zoom)
		local sx1, sy1 = worldToFbo(playerNum, pb.x, pb.y, pb.z, zoom)
		local dx = sx1 - sx0
		local dy = sy1 - sy0
		local len = math.sqrt(dx * dx + dy * dy)
		if len >= 0.5 then
			local spans = visibleSpans(pa, pb, rdx, rdy, rdz, boxes, occluders, worldBoxes, screenDepths)
			for s = 1, #spans do
				local u0, u1 = spans[s][1], spans[s][2]
				if not tex then
					local ax = pa.x + (pb.x - pa.x) * u0
					local ay = pa.y + (pb.y - pa.y) * u0
					local az = pa.z + (pb.z - pa.z) * u0
					local bx = pa.x + (pb.x - pa.x) * u1
					local by = pa.y + (pb.y - pa.y) * u1
					local bz = pa.z + (pb.z - pa.z) * u1
					renderIsoLine(ax, ay, az, bx, by, bz, 1, r, g, b, 1.0)
				else
					local p0 = u0 * len
					local p1 = u1 * len
					-- Overlap slightly at visible interior bend corners so sharp turns have no wedge gap.
					if i > 1 and u0 <= 1e-4 then
						p0 = p0 - halfW * 0.55
					end
					if i < n - 1 and u1 >= 1.0 - 1e-4 then
						p1 = p1 + halfW * 0.55
					end
					drawCableRibbon(tex, renderer, sx0, sy0, dx, dy, len, p0, p1, halfW, uvStart, r, g, b)
				end
			end
			uvStart = uvStart + len
		end
	end
end

local function onPostRender()
	local player = getPlayer()
	if not player then
		return
	end
	local cell = player:getCell()
	if not cell then
		return
	end
	local vehicles = cell:getVehicles()
	if not vehicles then
		return
	end
	local now = getTimestampMs()
	local knownActive = anyActiveCable()
	-- No cable out: skip the vehicle walk most frames; idle-scan for remote grabs.
	if not knownActive and now < idleCableScanMs then
		return
	end

	local active = nil
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) then
			local state = CrawlerDozer.winchState(vehicle)
			if state == CrawlerDozer.WINCH_STATE_CARRYING or state == CrawlerDozer.WINCH_STATE_HOOKED then
				active = active or {}
				active[#active + 1] = { vehicle = vehicle, state = state }
			end
		end
	end

	if not active then
		if now < cablePendingUntilMs then
			-- Optimistic grab/hook: state not synced yet; scan again next frame.
			return
		end
		clearActiveCables()
		idleCableScanMs = now + CABLE_IDLE_SCAN_MS
		return
	end
	clearActiveCables()
	for i = 1, #active do
		setActiveCable(active[i].vehicle:getId(), true)
	end
	cablePendingUntilMs = 0
	idleCableScanMs = now + CABLE_IDLE_SCAN_MS

	-- Full cell list only while drawing (vehicle occlusion).
	local allVehicles = {}
	it = vehicles:iterator()
	while it:hasNext() do
		allVehicles[#allVehicles + 1] = it:next()
	end

	for idx = 1, #active do
		local vehicle = active[idx].vehicle
		local state = active[idx].state
		local fair = CrawlerDozer.winchFairleadWorld(vehicle, fairPos)
		if fair then
			local vid = vehicle:getId()
			if state == CrawlerDozer.WINCH_STATE_CARRYING then
				local w = CrawlerDozer.winchMod(vehicle)
				local carrier = player
				if w and w.carrierId ~= CrawlerDozer.playerWinchId(player) then
					carrier = nil
					if getPlayerByOnlineID then
						carrier = getPlayerByOnlineID(w.carrierId)
					end
				end
				if carrier then
					local path, dist, usedSide = CrawlerDozer.winchCablePath(
						vehicle,
						fair,
						carrier:getX(),
						carrier:getY(),
						carrier:getZ() + CrawlerDozer.WINCH_CARRY_Z_OFFSET,
						wrapSides[vid]
					)
					wrapSides[vid] = usedSide
					drawCablePath(vehicle, path, dist, allVehicles, nil, nil, nil, nil)
				end
			else
				local w = CrawlerDozer.winchMod(vehicle)
				if w and w.targetAnchor then
					local loaded, kind, obj, tx, ty, tz = CrawlerDozer.winchAnchor(w)
					if loaded and obj and tx then
						local path, dist, usedSide = CrawlerDozer.winchCablePath(
							vehicle,
							fair,
							tx,
							ty,
							tz,
							wrapSides[vid]
						)
						wrapSides[vid] = usedSide
						drawCablePath(vehicle, path, dist, allVehicles, kind, tx, ty, tz)
					end
				else
					local target = w and w.targetVehicleId and getVehicleById(w.targetVehicleId)
					if target and w.targetAttachment then
						local hitch = target:getAttachmentWorldPos(w.targetAttachment, hitchPos)
						if hitch then
							local path, dist, usedSide = CrawlerDozer.winchCablePath(
								vehicle,
								fair,
								hitch:x(),
								hitch:y(),
								hitch:z(),
								wrapSides[vid]
							)
							wrapSides[vid] = usedSide
							drawCablePath(vehicle, path, dist, allVehicles, nil, nil, nil, nil)
						end
					end
				end
			end
		end
	end
end

if CrawlerDozer._winchOnPostUIDraw then
	Events.OnPostUIDraw.Remove(CrawlerDozer._winchOnPostUIDraw)
	CrawlerDozer._winchOnPostUIDraw = nil
end
if CrawlerDozer._winchOnPostRender then
	Events.OnPostRender.Remove(CrawlerDozer._winchOnPostRender)
end
CrawlerDozer._winchOnPostRender = onPostRender
Events.OnPostRender.Add(onPostRender)

-- --- Reel + long-rope taut physics (synthetic max-length constraint) --------------

-- Burnt / wheelless chassis: sliding box, needs stronger haul than rolling cars.
local function isWreckHaulTarget(target)
	if not target then
		return false
	end
	if target.isBurnt and target:isBurnt() then
		return true
	end
	local script = target.getScript and target:getScript() or nil
	if script and script.getWheelCount and script:getWheelCount() == 0 then
		return true
	end
	return false
end

-- Closed-loop pull toward fairlead. Bullet vel: x=isoX, z=isoY. Force at hitch offset
-- (relPos.y=0) so the hooked bumper yaws toward the cable without pitching airborne.
-- Wrecks use central impulse + burnt gain/cap multipliers (belly-scrape boxes).
-- Dozer counter-hold goes through DozerImpulse (single addImpulse slot per tick).
local function applyVelocityPull(target, hitch, dx, dy, desiredSpeed, pullGain, pullMax)
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.001 or desiredSpeed < 0.01 then
		return
	end
	dx, dy = dx / len, dy / len
	if target.setPhysicsActive then
		target:setPhysicsActive(true)
	end
	target:getLinearVelocity(velScratch)
	local vAlong = velScratch:x() * dx + velScratch:z() * dy
	local mass = target.getFudgedMass and target:getFudgedMass() or target:getMass()
	local err = desiredSpeed - vAlong
	if err <= 0 then
		return
	end
	local gain = pullGain or CrawlerDozer.WINCH_PULL_GAIN
	local capMul = pullMax or CrawlerDozer.WINCH_PULL_MAX
	local wreck = isWreckHaulTarget(target)
	if wreck then
		gain = gain * (CrawlerDozer.WINCH_BURNT_PULL_GAIN_MUL or 1)
		capMul = capMul * (CrawlerDozer.WINCH_BURNT_PULL_MAX_MUL or 1)
	end
	local strength = err * mass * gain
	local cap = mass * capMul
	if strength > cap then
		strength = cap
	end
	if strength < 0.01 then
		return
	end
	impulse:set(dx * strength, 0, dy * strength)
	if wreck then
		-- Central force: hitch yaw lever fights a grounded wheelless box.
		relPos:set(0, 0, 0)
	else
		local lever = CrawlerDozer.WINCH_YAW_LEVER
		relPos:set((hitch:x() - target:getX()) * lever, 0, (hitch:y() - target:getY()) * lever)
	end
	target:addImpulse(impulse, relPos)
end

local function tickDt()
	local gt = getGameTime and getGameTime() or nil
	local mul = 1
	if gt and gt.getMultiplier then
		mul = gt:getMultiplier() or 1
	end
	if mul < 0.05 then
		mul = 0.05
	end
	return (1 / 60) * mul
end

local function unitXY(dx, dy)
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.001 then
		return 0, 0, 0
	end
	return dx / len, dy / len, len
end

-- Pending dozer hold for DozerImpulse provider (fx, fz, rx, rz).
local winchHoldFx, winchHoldFz, winchHoldRx, winchHoldRz = 0, 0, 0, 0
local winchHoldActive = false

local function clearWinchHold()
	winchHoldActive = false
	winchHoldFx, winchHoldFz, winchHoldRx, winchHoldRz = 0, 0, 0, 0
end

local function setWinchHold(fx, fz, rx, rz)
	winchHoldFx, winchHoldFz = fx, fz
	winchHoldRx, winchHoldRz = rx or 0, rz or 0
	winchHoldActive = true
end

CrawlerDozer.registerDozerImpulseProvider("winchHold", function(_vehicle)
	if not winchHoldActive then
		return nil
	end
	return winchHoldFx, winchHoldFz, winchHoldRx, winchHoldRz
end)

-- Hard rope: cut dozer engine power while over stretch budget (restore after).
-- getEngineLoudness returns scaled storage; setEngineFeature wants the input value.
local LOUDNESS_SCALE = 0.37037036
local engineCut = nil

local function loudnessInputFor(stored)
	local n = math.floor((stored or 0) / LOUDNESS_SCALE + 0.5)
	return math.max(0, n)
end

local function restoreWinchEngineCut()
	if not engineCut or not engineCut.vehicle then
		engineCut = nil
		return
	end
	local v = engineCut.vehicle
	if v.setEngineFeature and engineCut.power then
		v:setEngineFeature(engineCut.quality, engineCut.loudnessIn, engineCut.power)
	end
	sendAuth("setWinchEngineCut", { vehicle = v:getId(), cut = nil })
	engineCut = nil
end

local function cutWinchEngine(vehicle)
	if engineCut or not vehicle or not vehicle.setEngineFeature then
		return
	end
	local power = vehicle:getEnginePower()
	if not power or power <= 0 then
		return
	end
	engineCut = {
		vehicle = vehicle,
		quality = vehicle:getEngineQuality(),
		loudnessIn = loudnessInputFor(vehicle:getEngineLoudness()),
		power = power,
	}
	vehicle:setEngineFeature(engineCut.quality, engineCut.loudnessIn, 0)
	sendAuth("setWinchEngineCut", {
		vehicle = vehicle:getId(),
		cut = {
			quality = engineCut.quality,
			loudnessIn = engineCut.loudnessIn,
			power = engineCut.power,
		},
	})
end

-- Soft-start window after board (vanilla ERP soft-attach analogue).
local TAUT_SOFT_MS = 400
local settledWinchVid = nil
local tautSoftUntilMs = 0
local claimedAuthVid = nil
local lastTreeShudderMs = 0
local lastTreeCreakMs = 0
local lastAnchorCheckMs = 0
-- Saved parking brake while self-recovery reel drops park resistance.
local selfReelBrakeVid = nil
local selfReelBrakeSaved = nil
-- Breakaway hysteresis: stay in crawl after the static kick until nearly stopped.
local selfReelBrokeStatic = false

local function restoreSelfReelBrakes(vehicle)
	local v = vehicle
	if selfReelBrakeVid ~= nil then
		if not v or v.getId == nil or v:getId() ~= selfReelBrakeVid then
			v = getVehicleById(selfReelBrakeVid)
		end
	end
	local saved = selfReelBrakeSaved
	selfReelBrakeVid = nil
	selfReelBrakeSaved = nil
	if not v then
		return
	end
	-- Recompute from installed brake parts (survives Lua reload; saved float does not).
	if v.updatePartStats then
		v:updatePartStats()
		return
	end
	if v.setBrakingForce and saved ~= nil then
		v:setBrakingForce(saved)
	end
end

local function releaseSelfReelBrakes(vehicle)
	if not vehicle or not vehicle.getBrakingForce or not vehicle.setBrakingForce then
		return
	end
	local vid = vehicle:getId()
	if selfReelBrakeVid ~= vid then
		selfReelBrakeSaved = vehicle:getBrakingForce() or 0
		selfReelBrakeVid = vid
	end
	vehicle:setBrakingForce(0)
end

-- Heal brakes left at 0 after a failed self-reel restore (e.g. mid-reel Lua reload).
local function healDozerBrakesIfDead(vehicle)
	if not vehicle or not vehicle.getBrakingForce or not vehicle.updatePartStats then
		return
	end
	if vehicle:getBrakingForce() ~= 0 then
		return
	end
	vehicle:updatePartStats()
end

local function releaseDriverWinch(vehicle)
	clearWinchHold()
	restoreWinchEngineCut()
	restoreSelfReelBrakes(vehicle)
	if pullingVid then
		clearPullState(getVehicleById(pullingVid))
	end
	if vehicle then
		local vid = vehicle:getId()
		alignYawSigns[vid] = nil
		local w = CrawlerDozer.winchMod(vehicle)
		if w and w.reeling then
			w.reeling = false
		end
		if claimedAuthVid == vid then
			sendAuth("releaseWinchAuth", { vehicle = vid })
			claimedAuthVid = nil
		end
	end
end

-- Planted facade rip (security screens + garage doors).
local RIP_TARGET = {
	screen = {
		seconds = function() return CrawlerDozer.WINCH_SCREEN_RIP_SEC or 2.5 end,
		command = "ripWinchScreen",
		strainSound = function()
			return CrawlerDozer.WINCH_SCREEN_STRAIN_SOUND or "ZombieThumpMetalPoleGate"
		end,
		strainMs = function() return CrawlerDozer.WINCH_SCREEN_STRAIN_MS or 800 end,
		shake = false,
	},
	garage = {
		seconds = function() return CrawlerDozer.WINCH_GARAGE_RIP_SEC or 3.5 end,
		command = "ripWinchGarageDoor",
		strainSound = "ZombieThumpGarageDoor",
		strainMs = function() return CrawlerDozer.WINCH_GARAGE_STRAIN_MS or 950 end,
		shake = true,
	},
}
local lastRipStrainMs = {}
local screenShakeSettleMs = {}
-- Cached Hit_Door enum stolen once from a forceable door (false = unavailable).
local hitDoorEffect = nil

local function stealHitDoorFrom(sampleObj, player)
	if not sampleObj or not player or not sampleObj.forceStruggleEffects then
		return nil
	end
	sampleObj:forceStruggleEffects(player)
	local oref = sampleObj.getObjectRenderEffects and sampleObj:getObjectRenderEffects() or nil
	local stolen = oref and oref.type or nil
	if stolen ~= nil then
		return stolen
	end
	return nil
end

-- Prefer sampleObj when forceable (garage); otherwise scan nearby doors so MetalBars
-- screens can still get Hit_Door via setRenderEffect without forceStruggleEffects.
local function findForceableDoorNear(player, radius)
	if not player then
		return nil
	end
	local cell = player:getCell()
	if not cell then
		return nil
	end
	local px = math.floor(player:getX())
	local py = math.floor(player:getY())
	local pz = math.floor(player:getZ())
	local r = radius or 12
	for x = px - r, px + r do
		for y = py - r, py + r do
			local sq = cell:getGridSquare(x, y, pz)
			if sq then
				local objs = sq:getObjects()
				if objs then
					for i = 0, objs:size() - 1 do
						local o = objs:get(i)
						if o and o.forceStruggleEffects then
							return o
						end
					end
				end
			end
		end
	end
	return nil
end

local function resolveHitDoorEffect(sampleObj)
	if hitDoorEffect == false then
		return nil
	end
	if hitDoorEffect ~= nil then
		return hitDoorEffect
	end
	if RenderEffectType and RenderEffectType.Hit_Door then
		hitDoorEffect = RenderEffectType.Hit_Door
		return hitDoorEffect
	end
	-- RenderEffectType is not Lua-exposed; capture the enum via a one-shot struggle shudder.
	local player = getPlayer()
	local stolen = stealHitDoorFrom(sampleObj, player)
	if not stolen then
		stolen = stealHitDoorFrom(findForceableDoorNear(player, 16), player)
	end
	if stolen ~= nil then
		hitDoorEffect = stolen
		return hitDoorEffect
	end
	-- Do not poison the cache on a MetalBars miss — retry next pulse once a door is in range.
	return nil
end

local function shakeFacadeObject(obj)
	if not obj then
		return
	end
	local effect = resolveHitDoorEffect(obj)
	if effect and obj.setRenderEffect then
		obj:setRenderEffect(effect, true)
		return
	end
	-- Fallback: vanilla struggle shudder (also plays a short locked chirp).
	local player = getPlayer()
	if player and obj.forceStruggleEffects then
		obj:forceStruggleEffects(player)
	end
end

-- MetalBars screens: garage-style strain pulse (Hit_Door + short ±px kick, then rest).
local screenShakeBase = { obj = nil, ox = nil, oy = nil, phase = 0 }

local function resetScreenGrate(obj)
	if not obj or screenShakeBase.obj ~= obj then
		return
	end
	if obj.setOffsetX and screenShakeBase.ox ~= nil then
		obj:setOffsetX(screenShakeBase.ox)
	end
	if obj.setOffsetY and screenShakeBase.oy ~= nil then
		obj:setOffsetY(screenShakeBase.oy)
	end
	if obj.invalidateRenderChunkLevel then
		obj:invalidateRenderChunkLevel(256)
	end
end

local function pulseScreenGrate(obj)
	if not obj then
		return
	end
	if screenShakeBase.obj ~= obj then
		screenShakeBase.obj = obj
		screenShakeBase.ox = obj.getOffsetX and obj:getOffsetX() or 0
		screenShakeBase.oy = obj.getOffsetY and obj:getOffsetY() or 0
		screenShakeBase.phase = 0
	end
	-- Same Hit_Door pulse garage doors use (stolen enum / struggle).
	shakeFacadeObject(obj)
	if not obj.setOffsetX or not obj.setOffsetY then
		return
	end
	local amp = math.floor(tonumber(CrawlerDozer.WINCH_SCREEN_SHAKE_PX) or 2)
	if amp < 1 then
		amp = 1
	elseif amp > 3 then
		amp = 3
	end
	screenShakeBase.phase = (screenShakeBase.phase or 0) + 1
	local p = screenShakeBase.phase
	local jx = (p % 2 == 0) and amp or -amp
	local jy = (p % 4 < 2) and amp or -amp
	obj:setOffsetX(screenShakeBase.ox + jx)
	obj:setOffsetY(screenShakeBase.oy + jy)
	if obj.invalidateRenderChunkLevel then
		obj:invalidateRenderChunkLevel(256)
	end
end

local function shakeRipTarget(kind, obj)
	if not obj then
		return
	end
	if kind == "screen" then
		pulseScreenGrate(obj)
		return
	end
	if kind == "garage" and CrawlerDozer.winchGarageDoorObjects then
		local segs = CrawlerDozer.winchGarageDoorObjects(obj)
		if segs and #segs > 0 then
			local effect = resolveHitDoorEffect(segs[1])
			if effect then
				for i = 1, #segs do
					local seg = segs[i]
					if seg and seg.setRenderEffect then
						seg:setRenderEffect(effect, true)
					end
				end
			else
				-- One segment only so fallback locked chirps do not stack.
				shakeFacadeObject(segs[1])
			end
			return
		end
	end
	shakeFacadeObject(obj)
end

local function tickRipTarget(vehicle, w, kind, obj, tx, ty, tz)
	local cfg = RIP_TARGET[kind]
	if not cfg then
		return true
	end
	local fair = CrawlerDozer.winchFairleadWorld(vehicle, fairPos)
	if not fair then
		clearWinchHold()
		restoreWinchEngineCut()
		return true
	end
	local vid = vehicle:getId()
	local path, dist, usedSide = CrawlerDozer.winchCablePath(vehicle, fair, tx, ty, tz, wrapSides[vid])
	wrapSides[vid] = usedSide
	if not path then
		clearWinchHold()
		restoreWinchEngineCut()
		return true
	end
	-- Facade rips never apply winch impulses; leave the hull alone.
	clearWinchHold()
	restoreWinchEngineCut()
	if dist > CrawlerDozer.WINCH_BREAK_DIST then
		screenRipProgress[vid] = nil
		lastRipStrainMs[vid] = nil
		sendAuth("unhookWinch", { vehicle = vid })
		return true
	end

	if settledWinchVid ~= vid then
		settledWinchVid = vid
		w.reeling = false
		screenRipProgress[vid] = 0
		lastRipStrainMs[vid] = nil
		tautSoftUntilMs = getTimestampMs() + TAUT_SOFT_MS
		sendAuth("claimWinchAuth", { vehicle = vid })
		claimedAuthVid = vid
		sendAuth("setWinchReel", { vehicle = vid, reeling = false })
		return true
	end

	local dt = tickDt()
	local engineOn = vehicle:isEngineRunning()
	local nowMs = getTimestampMs()
	-- Keep paid-out length matched to live span so the cable renders without tension physics.
	local pay = math.max(CrawlerDozer.WINCH_TREE_MIN_CABLE or 2.0, dist)
	if pay > (CrawlerDozer.WINCH_MAX_DIST or 15) then
		pay = CrawlerDozer.WINCH_MAX_DIST or 15
	end
	if math.abs((tonumber(w.cableLength) or 0) - pay) > 0.05 then
		w.cableLength = pay
		if nowMs - lastReelSyncMs > 250 then
			lastReelSyncMs = nowMs
			sendAuth("updateCableLength", {
				vehicle = vid,
				cableLength = pay,
				allowPayOut = true,
				reeling = w.reeling == true,
			})
		end
	end

	if not engineOn then
		screenRipProgress[vid] = 0
		lastRipStrainMs[vid] = nil
		if w.reeling then
			w.reeling = false
			sendAuth("setWinchReel", { vehicle = vid, reeling = false })
		end
		return true
	end

	if w.reeling then
		-- Timer-only: strain audio / door shudder, then authority rip. No plant / haul.
		local progress = (screenRipProgress[vid] or 0) + dt
		screenRipProgress[vid] = progress
		local strainSound = cfg.strainSound
		if type(strainSound) == "function" then
			strainSound = strainSound()
		end
		local strainMs = cfg.strainMs and cfg.strainMs() or nil
		if strainMs then
			local last = lastRipStrainMs[vid] or 0
			if nowMs - last >= strainMs then
				lastRipStrainMs[vid] = nowMs
				if strainSound then
					local sm = getSoundManager and getSoundManager() or nil
					if sm and sm.PlayWorldSoundImpl then
						sm:PlayWorldSoundImpl(strainSound, false, tx, ty, tz, 0, 20, 1.0, false)
					end
				end
				if cfg.shake then
					shakeRipTarget(kind, obj)
					if kind == "screen" then
						local hold = tonumber(CrawlerDozer.WINCH_SCREEN_SHAKE_HOLD_MS) or 120
						screenShakeSettleMs[vid] = nowMs + hold
					end
				end
			end
		end
		if kind == "screen" and screenShakeSettleMs[vid] and nowMs >= screenShakeSettleMs[vid] then
			resetScreenGrate(obj)
			screenShakeSettleMs[vid] = nil
		end
		local need = cfg.seconds()
		if progress >= need then
			screenRipProgress[vid] = nil
			lastRipStrainMs[vid] = nil
			screenShakeSettleMs[vid] = nil
			resetScreenGrate(obj)
			screenShakeBase.obj = nil
			w.reeling = false
			local a = w.targetAnchor
			sendAuth(cfg.command, {
				vehicle = vid,
				x = a and a.x or math.floor(tx),
				y = a and a.y or math.floor(ty),
				z = a and a.z or math.floor(tz),
			})
		end
		return true
	end

	screenRipProgress[vid] = 0
	lastRipStrainMs[vid] = nil
	screenShakeSettleMs[vid] = nil
	return true
end

local function tickWorldAnchor(player, vehicle, w)
	local loaded, kind, obj, tx, ty, tz = CrawlerDozer.winchAnchor(w)
	if not loaded then
		clearWinchHold()
		restoreWinchEngineCut()
		return true
	end
	if not obj then
		clearWinchHold()
		restoreWinchEngineCut()
		sendAuth("checkWinchAnchor", { vehicle = vehicle:getId() })
		return true
	end
	if kind == "screen" or kind == "garage" then
		return tickRipTarget(vehicle, w, kind, obj, tx, ty, tz)
	end
	local fair = CrawlerDozer.winchFairleadWorld(vehicle, fairPos)
	if not fair then
		clearWinchHold()
		restoreWinchEngineCut()
		return true
	end
	local vid = vehicle:getId()
	local path, dist, usedSide = CrawlerDozer.winchCablePath(vehicle, fair, tx, ty, tz, wrapSides[vid])
	wrapSides[vid] = usedSide
	if not path then
		clearWinchHold()
		restoreWinchEngineCut()
		return true
	end
	if dist > CrawlerDozer.WINCH_BREAK_DIST then
		clearWinchHold()
		restoreWinchEngineCut()
		sendAuth("unhookWinch", { vehicle = vid })
		return true
	end

	if settledWinchVid ~= vid then
		settledWinchVid = vid
		w.reeling = false
		clearWinchHold()
		restoreWinchEngineCut()
		tautSoftUntilMs = getTimestampMs() + TAUT_SOFT_MS
		sendAuth("claimWinchAuth", { vehicle = vid })
		claimedAuthVid = vid
		sendAuth("setWinchReel", { vehicle = vid, reeling = false })
		return true
	end

	local cableLength = tonumber(w.cableLength) or dist
	local dt = tickDt()
	local engineOn = vehicle:isEngineRunning()
	local softScale = 1.0
	local nowMs = getTimestampMs()
	if nowMs < tautSoftUntilMs then
		softScale = 0.1 + 0.9 * ((TAUT_SOFT_MS - (tautSoftUntilMs - nowMs)) / TAUT_SOFT_MS)
	end

	-- Self-recovery always hauls fairlead → anchor (straight). Wrap path is for cable length/render only.
	local uX, uY = unitXY(tx - fair:x(), ty - fair:y())
	local mass = vehicle.getFudgedMass and vehicle:getFudgedMass() or vehicle:getMass()
	vehicle:getForwardVector(forwardScratch)
	-- Yaw only when the cable is off the nose/tail line; rear-on pulls stay straight.
	local lat = math.abs(forwardScratch:x() * uY - forwardScratch:z() * uX)
	local yawScale = math.min(1, lat * 1.25)
	local leverMul = (CrawlerDozer.WINCH_SELF_YAW_LEVER or 0.30) * yawScale
	local leverRx = (fair:x() - vehicle:getX()) * leverMul
	local leverRz = (fair:y() - vehicle:getY()) * leverMul

	local function velAlong(veh, ux, uy)
		veh:getLinearVelocity(velScratch)
		return velScratch:x() * ux + velScratch:z() * uy
	end

	local vAlong = velAlong(vehicle, uX, uY)
	local outwardSpeed = math.max(0, -vAlong)
	local gear = vehicle.getTransmissionNumber and vehicle:getTransmissionNumber() or 0
	local gearSign = 0
	if gear > 0 then
		gearSign = 1
	elseif gear < 0 then
		gearSign = -1
	end
	local fwdDot = forwardScratch:x() * uX + forwardScratch:z() * uY
	local intentOut = vehicle:isGasPedalPressed() and gearSign * fwdDot < 0

	if w.reeling and engineOn then
		restoreWinchEngineCut()
		local clearance = CrawlerDozer.winchHullClearance(vehicle, tx, ty)
		local finishAt = CrawlerDozer.WINCH_TREE_CLEARANCE + CrawlerDozer.WINCH_TREE_FINISH_MARGIN
		if clearance <= finishAt then
			w.reeling = false
			selfReelBrokeStatic = false
			-- Paid-out length matches live stretch so taut hold does not keep hauling into the trunk.
			local stopLen = math.max(CrawlerDozer.WINCH_TREE_MIN_CABLE, dist)
			w.cableLength = stopLen
			-- Kill leftover approach speed so coast does not HitByVehicle-one-shot the trunk.
			vehicle:getLinearVelocity(velScratch)
			local vx, vz = velScratch:x(), velScratch:z()
			local speed2 = vx * vx + vz * vz
			if speed2 > 0.0001 and vehicle.applyImpulseGeneric then
				local inv = 1.0 / math.sqrt(speed2)
				local damp = mass * (CrawlerDozer.WINCH_SELF_FINISH_DAMP or 14.0)
				vehicle:applyImpulseGeneric(vehicle:getX(), vehicle:getY(), vehicle:getZ(), -vx * inv, -vz * inv, 0, damp)
			end
			clearWinchHold()
			restoreSelfReelBrakes(vehicle)
			sendAuth("updateCableLength", {
				vehicle = vid,
				cableLength = stopLen,
				reeling = false,
				allowPayOut = true,
			})
			return true
		end
		-- Rear must face the anchor and sit on-centerline before any reel/haul.
		local rearAlign = -fwdDot
		local alignDot = CrawlerDozer.WINCH_SELF_ALIGN_DOT or 0.95
		local alignLat = CrawlerDozer.WINCH_SELF_ALIGN_LAT or 0.18
		local aligning = rearAlign < alignDot or lat > alignLat

		releaseSelfReelBrakes(vehicle)
		if vehicle.setBraking then
			vehicle:setBraking(false)
		end
		if vehicle.setPhysicsActive then
			vehicle:setPhysicsActive(true)
		end

		if aligning then
			selfReelBrokeStatic = false
			clearWinchHold()
			local fx, fz = forwardScratch:x(), forwardScratch:z()
			local flen = math.sqrt(fx * fx + fz * fz)
			if flen > 1e-4 then
				fx, fz = fx / flen, fz / flen
			end
			-- Rotate forward toward -u (rear toward cable). Sticky sign when ~180° flipped.
			local cross = fx * (-uY) - fz * (-uX)
			local sign = alignYawSigns[vid]
			if math.abs(cross) > 0.12 then
				sign = cross > 0 and 1 or -1
				alignYawSigns[vid] = sign
			elseif not sign then
				sign = usedSide or 1
				if sign == 0 then
					sign = 1
				end
				alignYawSigns[vid] = sign
			end
			local misalign = math.max(0, math.min(1, (alignDot - rearAlign) / (1 + alignDot)))
			misalign = misalign * misalign
			local strength = mass * (CrawlerDozer.WINCH_SELF_ALIGN_YAW or 40.0) * (0.25 + 0.75 * misalign)
			local lx, lz = -fz * sign, fx * sign
			vehicle:getLinearVelocity(velScratch)
			local latSpeed = math.abs(velScratch:x() * (-fz) + velScratch:z() * fx)
			local softAt = CrawlerDozer.WINCH_SELF_ALIGN_LAT_SOFT or 0.35
			local cutAt = CrawlerDozer.WINCH_SELF_ALIGN_LAT_CUT or 1.4
			if latSpeed > softAt and cutAt > softAt then
				strength = strength * math.max(0, 1 - (latSpeed - softAt) / (cutAt - softAt))
			end
			-- Couple through impulsesFromHitObjects so parked high-friction crawlers actually pivot.
			if strength >= 0.01 and (lx ~= 0 or lz ~= 0) and vehicle.applyImpulseGeneric then
				local lever = CrawlerDozer.WINCH_SELF_ALIGN_LEVER or 0.85
				local cx, cy, cz = vehicle:getX(), vehicle:getY(), vehicle:getZ()
				local nx, ny = cx + fx * lever, cy + fz * lever
				local tx, ty = cx - fx * lever, cy - fz * lever
				vehicle:applyImpulseGeneric(nx, ny, cz, lx, lz, 0, strength)
				vehicle:applyImpulseGeneric(tx, ty, cz, -lx, -lz, 0, strength)
			end
			return true
		end


		alignYawSigns[vid] = nil
		-- Same ratchet as vehicle reel: only shorten once lined up for a straight haul.
		local newLen = cableLength - CrawlerDozer.WINCH_SELF_REEL_SPEED * dt
		local floor = math.max(CrawlerDozer.WINCH_TREE_MIN_CABLE, dist - CrawlerDozer.WINCH_MAX_STRETCH)
		if newLen < floor then
			newLen = floor
		end
		if newLen > cableLength then
			newLen = cableLength
		end
		cableLength = newLen
		w.cableLength = newLen
		if nowMs - lastReelSyncMs > 200 then
			lastReelSyncMs = nowMs
			sendAuth("updateCableLength", {
				vehicle = vid,
				cableLength = newLen,
				reeling = true,
			})
		end
		-- Taper earlier so approach softens before finish clearance.
		local taper = math.max(0, math.min(1, (clearance - CrawlerDozer.WINCH_TREE_CLEARANCE) / 2.5))
		local targetSpeed = CrawlerDozer.WINCH_SELF_PULL_SPEED * taper
		local speedError = math.max(0, targetSpeed - vAlong)
		local crawlGain = CrawlerDozer.WINCH_SELF_GENERIC_CRAWL or 3.2
		local crawlPull = math.min(mass * crawlGain * 5.0, mass * crawlGain * (0.35 + speedError * 3.5))
		-- Hysteresis: center breakaway once, then steady center haul + light fairlead yaw.
		if vAlong > 0.12 then
			selfReelBrokeStatic = true
		elseif vAlong < 0.02 then
			vehicle:getLinearVelocity(velScratch)
			local spd2 = velScratch:x() * velScratch:x() + velScratch:z() * velScratch:z()
			if spd2 < 0.01 then
				selfReelBrokeStatic = false
			end
		end
		local needBreakaway = not selfReelBrokeStatic and vAlong < 0.08
		if (uX ~= 0 or uY ~= 0) and vehicle.applyImpulseGeneric then
			local haul = crawlPull
			if needBreakaway then
				haul = mass * (CrawlerDozer.WINCH_SELF_BREAKAWAY or 100.0)
			elseif vAlong > targetSpeed + 0.12 then
				haul = mass * (CrawlerDozer.WINCH_SELF_FINISH_DAMP or 14.0) * 0.25
				uX, uY = -uX, -uY
			end
			-- Center haul once rear faces the cable.
			vehicle:applyImpulseGeneric(vehicle:getX(), vehicle:getY(), vehicle:getZ(), uX, uY, 0, haul)
			-- Mild fairlead yaw only when still slightly off-axis.
			if yawScale > 0.08 and not needBreakaway and haul == crawlPull then
				local yawF = mass * (CrawlerDozer.WINCH_SELF_YAW_FORCE or 6.0) * yawScale
				setWinchHold(uX * yawF, uY * yawF, leverRx, leverRz)
			else
				clearWinchHold()
			end
			if kind == "tree" and obj and haul == crawlPull then
				if nowMs - lastTreeShudderMs >= CrawlerDozer.WINCH_TREE_SHUDDER_MS then
					lastTreeShudderMs = nowMs
					if obj.WeaponHitEffects then
						obj:WeaponHitEffects(player, nil)
					end
				end
				if nowMs - lastTreeCreakMs >= CrawlerDozer.SOUND_TREE_CREAK_MS then
					lastTreeCreakMs = nowMs
					if CrawlerDozer.Sound and CrawlerDozer.Sound.playWorld then
						CrawlerDozer.Sound.playWorld(vehicle, CrawlerDozer.SOUND_TREE_CREAK, 1.0)
					end
				end
			end
		else
			clearWinchHold()
		end
		return true
	end

	selfReelBrokeStatic = false

	if not engineOn then
		clearWinchHold()
		restoreWinchEngineCut()
		restoreSelfReelBrakes(vehicle)
		selfReelBrokeStatic = false
		if w.reeling then
			w.reeling = false
			sendAuth("setWinchReel", { vehicle = vid, reeling = false })
		end
		return true
	end

	restoreSelfReelBrakes(vehicle)
	local deadband = CrawlerDozer.WINCH_TAUT_DEADBAND
	if dist > cableLength + deadband then
		local excess = dist - cableLength
		local strength = math.min(
			mass * CrawlerDozer.WINCH_DOZER_HOLD_MAX,
			mass * CrawlerDozer.WINCH_DOZER_HOLD_GAIN * (excess + outwardSpeed)
		)
		if excess <= CrawlerDozer.WINCH_MAX_STRETCH then
			strength = strength * softScale
		end
		if strength >= 0.01 and (uX ~= 0 or uY ~= 0) then
			setWinchHold(uX * strength, uY * strength, leverRx, leverRz)
		else
			clearWinchHold()
		end
		if excess > CrawlerDozer.WINCH_MAX_STRETCH and (outwardSpeed > 0.15 or intentOut) then
			cutWinchEngine(vehicle)
		else
			restoreWinchEngineCut()
		end
	else
		clearWinchHold()
		restoreWinchEngineCut()
	end
	return true
end

local function onTick()
	local player = getPlayer()
	if not player then
		clearWinchHold()
		restoreWinchEngineCut()
		if pullingVid then
			clearPullState(getVehicleById(pullingVid))
		end
		settledWinchVid = nil
		claimedAuthVid = nil
		return
	end

	-- World-anchor cleanup (empty seat included). Skip when no known cables / no dozers.
	local nowCheck = getTimestampMs()
	if nowCheck - lastAnchorCheckMs >= CrawlerDozer.WINCH_TREE_CHECK_MS then
		lastAnchorCheckMs = nowCheck
		if anyActiveCable() or nowCheck < cablePendingUntilMs then
			local dozers = CrawlerDozer.getCellDozers(player:getCell())
			for i = 1, #dozers do
				local v = dozers[i]
				local ww = CrawlerDozer.winchMod(v)
				if ww and ww.state == CrawlerDozer.WINCH_STATE_HOOKED and ww.targetAnchor then
					local loaded, kind, obj = CrawlerDozer.winchAnchor(ww)
					if loaded and not obj then
						sendAuth("checkWinchAnchor", { vehicle = v:getId() })
					end
				end
			end
		end
	end

	local vehicle = player:getVehicle()
	if not CrawlerDozer.isDozer(vehicle) or vehicle:getDriver() ~= player then
		-- Leaving the seat: drop hold/auth for the previously settled hooked tow.
		if settledWinchVid then
			local prev = getVehicleById(settledWinchVid)
			releaseDriverWinch(prev)
			settledWinchVid = nil
		else
			clearWinchHold()
			restoreWinchEngineCut()
			if pullingVid then
				clearPullState(getVehicleById(pullingVid))
			end
		end
		return
	end
	local w = CrawlerDozer.winchMod(vehicle)
	if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED then
		clearWinchHold()
		restoreWinchEngineCut()
		restoreSelfReelBrakes(vehicle)
		healDozerBrakesIfDead(vehicle)
		if pullingVid then
			clearPullState(getVehicleById(pullingVid))
		end
		if claimedAuthVid == vehicle:getId() then
			sendAuth("releaseWinchAuth", { vehicle = vehicle:getId() })
			claimedAuthVid = nil
		end
		if vehicle then
			screenRipProgress[vehicle:getId()] = nil
		end
		settledWinchVid = nil
		return
	end

	-- Saved engine-cut restore (vanilla writes cut power into the save).
	if w.engineCut and not engineCut then
		local cut = w.engineCut
		if vehicle.setEngineFeature and cut.power then
			vehicle:setEngineFeature(cut.quality, cut.loudnessIn, cut.power)
		end
		w.engineCut = nil
		sendAuth("setWinchEngineCut", { vehicle = vehicle:getId(), cut = nil })
	end

	if w.targetAnchor then
		tickWorldAnchor(player, vehicle, w)
		return
	end

	local target = w.targetVehicleId and getVehicleById(w.targetVehicleId)
	if not target then
		clearWinchHold()
		restoreWinchEngineCut()
		if pullingVid then
			clearPullState(getVehicleById(pullingVid))
		end
		sendAuth("unhookWinch", { vehicle = vehicle:getId() })
		return
	end
	local fair = CrawlerDozer.winchFairleadWorld(vehicle, fairPos)
	local hitch = target:getAttachmentWorldPos(w.targetAttachment or "trailer", hitchPos)
	if not fair or not hitch then
		clearWinchHold()
		restoreWinchEngineCut()
		return
	end
	local vid = vehicle:getId()
	local path, dist, usedSide = CrawlerDozer.winchCablePath(vehicle, fair, hitch:x(), hitch:y(), hitch:z(), wrapSides[vid])
	wrapSides[vid] = usedSide
	if not path then
		clearWinchHold()
		restoreWinchEngineCut()
		return
	end
	if dist > CrawlerDozer.WINCH_BREAK_DIST then
		clearWinchHold()
		restoreWinchEngineCut()
		clearPullState(target)
		sendAuth("unhookWinch", { vehicle = vid })
		return
	end

	-- Board settle: always stop reel, keep cableLength, claim MP tow auth.
	if settledWinchVid ~= vid then
		settledWinchVid = vid
		w.reeling = false
		clearPullState(target)
		clearWinchHold()
		restoreWinchEngineCut()
		tautSoftUntilMs = getTimestampMs() + TAUT_SOFT_MS
		sendAuth("claimWinchAuth", { vehicle = vid })
		claimedAuthVid = vid
		sendAuth("setWinchReel", { vehicle = vid, reeling = false })
		return
	end

	local cableLength = tonumber(w.cableLength) or dist
	local dt = tickDt()
	local anchor = path[#path - 1]
	local nextPt = path[2] or path[#path]
	local tdx, tdy = unitXY(anchor.x - hitch:x(), anchor.y - hitch:y())
	local ddx, ddy = unitXY(nextPt.x - path[1].x, nextPt.y - path[1].y)
	local deadband = CrawlerDozer.WINCH_TAUT_DEADBAND
	local engineOn = vehicle:isEngineRunning()

	-- Soft-start gain scale (vanilla ERP soft window analogue).
	local softScale = 1.0
	local nowMs = getTimestampMs()
	if nowMs < tautSoftUntilMs then
		softScale = 0.1 + 0.9 * ((TAUT_SOFT_MS - (tautSoftUntilMs - nowMs)) / TAUT_SOFT_MS)
	end

	local function applyDozerHold(excess, vDozerOut, vTargetIn)
		local vSep = math.max(0, vDozerOut - vTargetIn)
		local stretch = math.max(0, excess)
		local maxStretch = math.max(0.15, CrawlerDozer.WINCH_MAX_STRETCH)
		local over = stretch - maxStretch
		-- Hold ramps with excess so a stuck target blocks free drive-off.
		local stretchFactor = 1 + stretch / maxStretch
		-- Soft-start only while within the stretch budget; over-budget is steel.
		local holdSoft = over > 0 and 1.0 or softScale
		local demand = (stretch * CrawlerDozer.WINCH_DOZER_HOLD_GAIN + vSep * CrawlerDozer.WINCH_DOZER_HOLD_GAIN)
			* stretchFactor
			* holdSoft
		local mass = vehicle.getFudgedMass and vehicle:getFudgedMass() or vehicle:getMass()
		local strength = mass * demand
		local cap = mass * CrawlerDozer.WINCH_DOZER_HOLD_MAX * stretchFactor
		if strength > cap then
			strength = cap
		end
		if over > 0 then
			strength = strength + mass * over * (CrawlerDozer.WINCH_DOZER_HOLD_GAIN * 3)
			-- Kill drive: engine cut + shed speed along travel (DumpTruck bed-governor pattern).
			cutWinchEngine(vehicle)
			if vehicle.applyImpulseFromHitPlant then
				local frac = math.min(0.85, 0.25 + over * 0.35)
				vehicle:applyImpulseFromHitPlant(vehicle, frac)
			end
		else
			restoreWinchEngineCut()
		end
		if strength < 0.01 or (ddx == 0 and ddy == 0) then
			clearWinchHold()
			return
		end
		-- Pull dozer toward hitch (fairlead → cable).
		setWinchHold(ddx * strength, ddy * strength, fair:x() - vehicle:getX(), fair:y() - vehicle:getY())
	end

	local function velAlong(veh, ux, uy)
		veh:getLinearVelocity(velScratch)
		return velScratch:x() * ux + velScratch:z() * uy
	end

	if w.reeling then
		if not engineOn then
			w.reeling = false
			clearWinchHold()
			clearPullState(target)
			sendAuth("setWinchReel", { vehicle = vehicle:getId(), reeling = false })
		else
			local newLen = cableLength - CrawlerDozer.WINCH_REEL_SPEED * dt
			local floor = math.max(CrawlerDozer.WINCH_MIN_DIST, dist - CrawlerDozer.WINCH_MAX_STRETCH)
			if newLen < floor then
				newLen = floor
			end
			-- Ratchet: paid-out length only shortens while hooked.
			if newLen > cableLength then
				newLen = cableLength
			end
			-- Done only when the hitch itself is at the bumper stop (cable may hit MIN first).
			local stopped = dist <= CrawlerDozer.WINCH_MIN_DIST + 0.35
			if stopped then
				newLen = CrawlerDozer.WINCH_MIN_DIST
			end
			cableLength = newLen
			w.cableLength = newLen
			if stopped then
				w.reeling = false
				clearWinchHold()
				clearPullState(target)
			end
			local now = getTimestampMs()
			if now - lastReelSyncMs > 200 or stopped then
				lastReelSyncMs = now
				sendAuth("updateCableLength", {
					vehicle = vehicle:getId(),
					cableLength = newLen,
					reeling = not stopped,
				})
			end
			if not stopped then
				local desired = CrawlerDozer.WINCH_PULL_SPEED
				if isWreckHaulTarget(target) then
					desired = desired * (CrawlerDozer.WINCH_BURNT_PULL_SPEED_MUL or 1)
				end
				local taper = dist - CrawlerDozer.WINCH_MIN_DIST
				if taper < 1.5 then
					desired = desired * (taper / 1.5)
				end
				if dist > cableLength then
					desired = desired + math.min(dist - cableLength, 2.0) * 0.5
				end
				applyTowBrakes(target)
				pullingVid = target:getId()
				applyVelocityPull(target, hitch, tdx, tdy, desired, CrawlerDozer.WINCH_PULL_GAIN, CrawlerDozer.WINCH_PULL_MAX)
				if dist > cableLength + deadband then
					local vDozerOut = -velAlong(vehicle, ddx, ddy)
					local vTargetIn = velAlong(target, tdx, tdy)
					applyDozerHold(dist - cableLength, vDozerOut, vTargetIn)
				else
					clearWinchHold()
				end
			end
		end
		return
	end

	-- Fixed paid-out length: over length → hold the dozer toward the hitch.
	-- Moving or over stretch budget → haul the target. Idle under stretch = no vacuum.
	if engineOn and dist > cableLength + deadband then
		local excess = dist - cableLength
		local vDozerOut = -velAlong(vehicle, ddx, ddy)
		local vTargetIn = velAlong(target, tdx, tdy)
		local dozerSpeed = math.abs(CrawlerDozer.forwardKmh(vehicle) or 0)
		local towing = dozerSpeed > 0.4 or vDozerOut > 0.15
		local overBudget = excess > CrawlerDozer.WINCH_MAX_STRETCH
		applyDozerHold(excess, vDozerOut, vTargetIn)
		if towing or overBudget then
			local catchUp = math.min(excess * CrawlerDozer.WINCH_TAUT_GAIN, CrawlerDozer.WINCH_TAUT_MAX_EXCESS_SPEED)
			local desired = math.max(0, vDozerOut) + catchUp * (overBudget and 1.0 or softScale)
			if overBudget then
				desired = math.max(desired, CrawlerDozer.WINCH_PULL_SPEED)
				if isWreckHaulTarget(target) then
					desired = desired * (CrawlerDozer.WINCH_BURNT_PULL_SPEED_MUL or 1)
				end
			end
			applyTowBrakes(target)
			pullingVid = target:getId()
			applyVelocityPull(
				target,
				hitch,
				tdx,
				tdy,
				desired,
				CrawlerDozer.WINCH_TAUT_PULL_GAIN,
				CrawlerDozer.WINCH_TAUT_PULL_MAX
			)
		else
			coastOrClearPull(target)
		end
	else
		-- Slack cable or engine off: coast under light tow brakes until settled.
		clearWinchHold()
		restoreWinchEngineCut()
		if not engineOn then
			clearPullState(target)
		else
			coastOrClearPull(target)
		end
	end
end

local function onExitVehicle(character)
	if character ~= getPlayer() then
		return
	end
	invalidateCarryCache()
	-- OnExitVehicle fires after exit; character:getVehicle() is nil.
	if settledWinchVid then
		local prev = getVehicleById(settledWinchVid)
		releaseDriverWinch(prev)
		settledWinchVid = nil
	else
		clearWinchHold()
		if pullingVid then
			clearPullState(getVehicleById(pullingVid))
		end
	end
end

if CrawlerDozer._winchOnTick then
	Events.OnTick.Remove(CrawlerDozer._winchOnTick)
end
CrawlerDozer._winchOnTick = onTick
Events.OnTick.Add(onTick)

if CrawlerDozer._winchOnExitVehicle then
	Events.OnExitVehicle.Remove(CrawlerDozer._winchOnExitVehicle)
end
CrawlerDozer._winchOnExitVehicle = onExitVehicle
Events.OnExitVehicle.Add(onExitVehicle)

local function onServerCommand(module, command, args)
	if module ~= CrawlerDozer.MODULE or command ~= "screenRipped" or not args then
		return
	end
	if CrawlerDozer.Fx and CrawlerDozer.Fx.startScreenRip then
		CrawlerDozer.Fx.startScreenRip(
			args.sprite,
			args.fromX, args.fromY, args.fromZ,
			args.toX, args.toY, args.toZ
		)
	end
end

if CrawlerDozer._winchOnServerCommand then
	Events.OnServerCommand.Remove(CrawlerDozer._winchOnServerCommand)
end
CrawlerDozer._winchOnServerCommand = onServerCommand
Events.OnServerCommand.Add(onServerCommand)

-- Run DozerImpulse after winch sets this tick's hold.
if CrawlerDozer.rebindDozerImpulseLate then
	CrawlerDozer.rebindDozerImpulseLate()
end
