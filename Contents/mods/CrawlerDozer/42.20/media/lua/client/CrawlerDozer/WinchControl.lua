-- Cat 54 recovery winch: V radial UX, cable render, walk clamp, closed-loop Bullet pull.

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/DozerImpulse"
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
local lastReelSyncMs = 0
local lastLenNotify = false
-- Saved parking-brake values while light tow brakes are applied. Keyed by vehicle id.
local savedBrakes = {}
-- Last hull-wrap side (1 = left, -1 = right) per dozer id for front-centerline hysteresis.
local wrapSides = {}
local pullingVid = nil

local function sendAuth(command, args)
	local player = getPlayer()
	if not player then
		return
	end
	if isClient() then
		sendClientCommand(player, CrawlerDozer.MODULE, command, args)
		return
	end
	local fn = CrawlerDozer.Server and CrawlerDozer.Server[command]
	if fn then
		fn(player, args)
	end
end

local function halo(player, text)
	if player and HaloTextHelper and HaloTextHelper.addGoodText then
		HaloTextHelper.addGoodText(player, text)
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

-- --- Timed actions -----------------------------------------------------------------

local ISWinchAction = ISBaseTimedAction:derive("ISWinchAction")

function ISWinchAction:isValid()
	if not self.character or not self.dozer then
		return false
	end
	if self.kind == "grab" or self.kind == "stow" or self.kind == "unhookOutside" then
		return CrawlerDozer.winchDistToPlayer(self.dozer, self.character) <= CrawlerDozer.WINCH_GRAB_DIST + 0.5
	end
	if self.kind == "hook" then
		return self.target ~= nil
			and CrawlerDozer.winchDistXY(self.character:getX(), self.character:getY(), self.target:getX(), self.target:getY())
				<= CrawlerDozer.WINCH_HOOK_DIST + 1.0
	end
	return true
end

function ISWinchAction:waitToStart()
	if self.target then
		self.character:faceThisObject(self.target)
	elseif self.dozer then
		self.character:faceThisObject(self.dozer)
	end
	return self.character:shouldBeTurning()
end

function ISWinchAction:update()
	if self.target then
		self.character:faceThisObject(self.target)
	elseif self.dozer then
		self.character:faceThisObject(self.dozer)
	end
end

function ISWinchAction:start()
	self:setActionAnim("Loot")
	self.character:reportEvent("EventLootItem")
	if self.kind == "grab" or self.kind == "hook" then
		self.sound = self.character:playSound("AttachRopeAnimal")
	elseif self.kind == "stow" or self.kind == "unhookOutside" then
		self.sound = self.character:playSound("VehicleTowAttach")
	end
end

function ISWinchAction:stop()
	if self.sound then
		self.character:stopOrTriggerSound(self.sound)
	end
	ISBaseTimedAction.stop(self)
end

function ISWinchAction:perform()
	if self.sound then
		self.character:stopOrTriggerSound(self.sound)
	end
	ISBaseTimedAction.perform(self)
end

function ISWinchAction:complete()
	local vid = self.dozer:getId()
	if self.kind == "grab" then
		sendAuth("grabWinch", { vehicle = vid })
	elseif self.kind == "stow" then
		sendAuth("dropWinch", { vehicle = vid })
		halo(self.character, "Winch line stowed")
	elseif self.kind == "hook" then
		sendAuth("hookWinch", { vehicle = vid, target = self.target:getId() })
		halo(self.character, "Winch hooked")
	elseif self.kind == "unhookOutside" then
		local w = CrawlerDozer.winchMod(self.dozer)
		if w and w.targetVehicleId then
			clearPullState(getVehicleById(w.targetVehicleId))
		end
		sendAuth("unhookWinch", { vehicle = vid })
		halo(self.character, "Winch unhooked")
	end
	return true
end

function ISWinchAction:getDuration()
	if self.character:isTimedActionInstant() then
		return 1
	end
	return 40
end

function ISWinchAction:new(character, dozer, kind, target)
	local o = ISBaseTimedAction.new(self, character)
	o.dozer = dozer
	o.kind = kind
	o.target = target
	o.maxTime = o:getDuration()
	return o
end

local function queueWinchAction(player, dozer, kind, target)
	ISTimedActionQueue.add(ISWinchAction:new(player, dozer, kind, target))
end

-- --- Radial menu -------------------------------------------------------------------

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
				getTexture("media/ui/ZoomIn.png"),
				function()
					queueWinchAction(player, vehicle, "grab")
				end
			)
		elseif state == CrawlerDozer.WINCH_STATE_CARRYING then
			local w = CrawlerDozer.winchMod(vehicle)
			if w and w.carrierId == CrawlerDozer.playerWinchId(player) and near then
				menu:addSlice(
					"Stow Winch Line",
					getTexture("media/ui/ZoomOut.png"),
					function()
						queueWinchAction(player, vehicle, "stow")
					end
				)
			end
		elseif state == CrawlerDozer.WINCH_STATE_HOOKED and near then
			menu:addSlice(
				"Unhook Winch",
				getTexture("media/ui/ZoomOut.png"),
				function()
					queueWinchAction(player, vehicle, "unhookOutside")
				end
			)
		end
		return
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
		getTexture("media/ui/ZoomIn.png"),
		function()
			queueWinchAction(player, carrying, "hook", vehicle)
		end
	)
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
			getTexture("media/ui/ZoomOut.png"),
			function()
				sendAuth("setWinchReel", { vehicle = vehicle:getId(), reeling = false })
			end
		)
	else
		menu:addSlice(
			"Reel In",
			getTexture("media/ui/ZoomIn.png"),
			function()
				local live = player:getVehicle()
				if not live or not live:isEngineRunning() then
					halo(player, "Start the engine to reel")
					return
				end
				local liveW = CrawlerDozer.winchMod(live)
				if liveW then
					liveW.reeling = true
				end
				sendAuth("setWinchReel", { vehicle = live:getId(), reeling = true })
				lastLenNotify = false
				halo(player, "Winch reeling in")
			end
		)
	end
	menu:addSlice(
		"Unhook Winch",
		getTexture("media/ui/ZoomOut.png"),
		function()
			local liveW = CrawlerDozer.winchMod(vehicle)
			if liveW and liveW.targetVehicleId then
				clearPullState(getVehicleById(liveW.targetVehicleId))
			end
			sendAuth("unhookWinch", { vehicle = vehicle:getId() })
			halo(player, "Winch unhooked")
		end
	)
end

-- Inject winch slices after the prior radial builder. Persist the base across reloads
-- so hot-reload does not stack wrappers (duplicate Grab/Reel/Unhook slices).
local function winchShowRadialMenu(playerObj)
	local base = CrawlerDozer._winchRadialBase
	if base then
		base(playerObj)
	end
	local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
	if not menu then
		return
	end
	local vehicle = playerObj:getVehicle()
	if vehicle then
		addWinchInsideSlices(menu, playerObj, vehicle)
		return
	end
	local outside = ISVehicleMenu.getVehicleToInteractWith(playerObj)
	if outside then
		addWinchOutsideSlices(menu, playerObj, outside)
	end
end

if not CrawlerDozer._winchRadialBase then
	CrawlerDozer._winchRadialBase = ISVehicleMenu.showRadialMenu
end
ISVehicleMenu.showRadialMenu = winchShowRadialMenu
CrawlerDozer._winchShowRadialMenu = winchShowRadialMenu

-- --- Carry clamp / auto-drop -------------------------------------------------------

local function dropCarried(player, dozer, reason)
	if not dozer then
		return
	end
	sendAuth("dropWinch", { vehicle = dozer:getId() })
	halo(player, reason or "Dropped winch line")
end

local function onPlayerUpdate(player)
	if not player or player ~= getPlayer() then
		return
	end
	local dozer = CrawlerDozer.findCarryingDozer(player)
	if not dozer then
		return
	end
	if player:getVehicle() then
		dropCarried(player, dozer, "Dropped winch line")
		return
	end
	if player:isRunning() or player:isSprinting() then
		dropCarried(player, dozer, "Dropped winch line")
		return
	end
	if player:isDead() then
		dropCarried(player, dozer, "Dropped winch line")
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
-- intersects local AABB `box`. Returns nil if the box does not occlude any part of the segment.
local function occludeInterval(p0x, p0y, p0z, vx, vy, vz, dx, dy, dz, box)
	local uMin, uMax = 0.0, 1.0
	local nL, nU = 1, 0
	occLa[1], occLb[1] = 0.02, 0.0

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

local function visibleSpans(p0, p1, rdx, rdy, rdz, boxes)
	local spans = { { 0.0, 1.0 } }
	local vx = p1.lx - p0.lx
	local vy = p1.ly - p0.ly
	local vz = p1.lz - p0.lz
	for b = 1, #boxes do
		local o0, o1 = occludeInterval(p0.lx, p0.ly, p0.lz, vx, vy, vz, rdx, rdy, rdz, boxes[b])
		if o0 and o1 > o0 + 1e-4 then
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
			spans = nextSpans
			if #spans == 0 then
				return spans
			end
		end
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

local function drawCablePath(vehicle, path, totalDist)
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
	local halfW = math.max(CABLE_HALF_W, CABLE_HALF_W_MIN_ZOOM * zoom)
	local renderer = getRenderer()

	-- Orthographic PZ camera ray toward viewer is (+3, +3, +1) in (isoX, isoY, worldZ).
	local vx, vy = vehicle:getX(), vehicle:getY()
	local a = vehicle:getLocalPos(vx, vy, 0, camRayA)
	local bRay = vehicle:getLocalPos(vx + 3.0, vy + 3.0, 0, camRayB)
	local rdx = bRay:x() - a:x()
	local rdy = 1.0
	local rdz = bRay:z() - a:z()
	local boxes = CrawlerDozer.bladeUp(vehicle) and OCCLUDE_BOXES_UP or OCCLUDE_BOXES_DOWN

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
			local spans = visibleSpans(pa, pb, rdx, rdy, rdz, boxes)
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
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) then
			local state = CrawlerDozer.winchState(vehicle)
			if state == CrawlerDozer.WINCH_STATE_CARRYING or state == CrawlerDozer.WINCH_STATE_HOOKED then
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
							drawCablePath(vehicle, path, dist)
						end
					else
						local w = CrawlerDozer.winchMod(vehicle)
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
								drawCablePath(vehicle, path, dist)
							end
						end
					end
				end
			end
		end
	end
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
end

-- Soft-start window after board (vanilla ERP soft-attach analogue).
local TAUT_SOFT_MS = 400
local settledWinchVid = nil
local tautSoftUntilMs = 0
local claimedAuthVid = nil

local function releaseDriverWinch(vehicle)
	clearWinchHold()
	restoreWinchEngineCut()
	if pullingVid then
		clearPullState(getVehicleById(pullingVid))
	end
	if vehicle and claimedAuthVid == vehicle:getId() then
		sendAuth("releaseWinchAuth", { vehicle = vehicle:getId() })
		claimedAuthVid = nil
	end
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
		if pullingVid then
			clearPullState(getVehicleById(pullingVid))
		end
		if claimedAuthVid == vehicle:getId() then
			sendAuth("releaseWinchAuth", { vehicle = vehicle:getId() })
			claimedAuthVid = nil
		end
		settledWinchVid = nil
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
		halo(player, "Winch line broke free")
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
				if not lastLenNotify then
					lastLenNotify = true
					halo(player, "Winch fully reeled")
				end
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

-- Run DozerImpulse after winch sets this tick's hold.
if CrawlerDozer.rebindDozerImpulseLate then
	CrawlerDozer.rebindDozerImpulseLate()
end
