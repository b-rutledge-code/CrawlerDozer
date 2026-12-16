-- Driver-only overlay FX: tree tip-over and security-screen winch bust-out.
-- Draws via ISUIElement.drawTextureAllPoint (screen-space corners).

require "ISUI/ISUIElement"
require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/CrawlerDozerSound"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Fx = CrawlerDozer.Fx or {}

local active = {}
local PI = math.pi
local overlay = nil

local function screenDelta(x, y, z, dirX, dirY)
	local x0 = IsoUtils.XToScreen(x, y, z, 0)
	local y0 = IsoUtils.YToScreen(x, y, z, 0)
	local x1 = IsoUtils.XToScreen(x + dirX, y + dirY, z, 0)
	local y1 = IsoUtils.YToScreen(x + dirX, y + dirY, z, 0)
	return x1 - x0, y1 - y0
end

local function easeInQuad(t)
	return t * t
end

local function easeOutQuad(t)
	return 1 - (1 - t) * (1 - t)
end

local function rotXY(lx, ly, cosA, sinA)
	return lx * cosA - ly * sinA, lx * sinA + ly * cosA
end

local function spriteTexture(spriteName)
	local sprite = spriteName and getSprite(spriteName)
	if not sprite then
		return nil
	end
	local tex = sprite:getTextureForCurrentFrame(IsoDirections.N)
	if not tex and sprite.getTextureForFrame then
		tex = sprite:getTextureForFrame(0, IsoDirections.N)
	end
	return tex
end

-- One tipped layer. left/top/w/h are world pixels relative to the stump pivot.
local function drawLayer(ui, tex, left, top, w, h, zoom, pivotX, pivotY, cosA, sinA, alpha)
	local l = left / zoom
	local t = top / zoom
	local r = (left + w) / zoom
	local b = (top + h) / zoom
	local tlx, tly = rotXY(l, t, cosA, sinA)
	local trx, tryY = rotXY(r, t, cosA, sinA)
	local brx, bry = rotXY(r, b, cosA, sinA)
	local blx, bly = rotXY(l, b, cosA, sinA)
	ui:drawTextureAllPoint(
		tex,
		pivotX + tlx, pivotY + tly,
		pivotX + trx, pivotY + tryY,
		pivotX + brx, pivotY + bry,
		pivotX + blx, pivotY + bly,
		1, 1, 1, alpha
	)
end

local FallOverlay = ISUIElement:derive("CrawlerDozerFallOverlay")

function FallOverlay:new()
	local o = ISUIElement:new(0, 0, getCore():getScreenWidth(), getCore():getScreenHeight())
	setmetatable(o, self)
	self.__index = self
	o.wantMouseEvents = false
	return o
end

-- Java UIElement.onRightMouseDown: a Lua handler that returns nil consumes the
-- click (unlike left click, which honors consumeMouseEvents). Empty ISUIElement
-- stubs return nil, so this fullscreen overlay would eat world context menus.
function FallOverlay:onRightMouseDown(_x, _y)
	return false
end

function FallOverlay:onRightMouseUp(_x, _y)
	return false
end

function FallOverlay:onMouseDown(_x, _y)
	return false
end

function FallOverlay:onMouseUp(_x, _y)
	return false
end

function FallOverlay:initialise()
	ISUIElement.initialise(self)
end

function FallOverlay:prerender()
	if #active > 0 then
		self:bringToTop()
	end
end

local function renderTree(ui, fall, pn, zoom, now)
	local fallMs = fall.fallMs or CrawlerDozer.FALL_MS_REF
	local settleFrac = CrawlerDozer.FALL_SETTLE_FRAC or 0.35
	local settleMs = fallMs * settleFrac
	if settleMs < 1 then
		settleMs = 1
	end
	local elapsed = now - fall.startMs
	if elapsed >= fallMs + settleMs then
		return false
	end

	local landAngle = PI * 0.5
	local angleRad
	local alpha = 1
	if elapsed < fallMs then
		-- Tip-over: full opacity until the baked ground hit at fallMs.
		local t = easeInQuad(elapsed / fallMs)
		angleRad = fall.tipSign * landAngle * t
	else
		-- Land: short damp bounce off 90°, then fade (same settle pattern as screen rip).
		local after = (elapsed - fallMs) / settleMs
		local bounceAmp = CrawlerDozer.FALL_BOUNCE_RAD or 0.12
		local bounce = bounceAmp * math.exp(-6 * after) * math.abs(math.sin(after * PI * 3))
		angleRad = fall.tipSign * (landAngle - bounce)
		local fadeStart = CrawlerDozer.FALL_FADE_START or 0.25
		if fadeStart < 0 then
			fadeStart = 0
		elseif fadeStart > 0.95 then
			fadeStart = 0.95
		end
		if after >= fadeStart then
			alpha = 1 - (after - fadeStart) / math.max(0.001, 1 - fadeStart)
			if alpha < 0 then
				alpha = 0
			end
		end
	end

	local pivotX = isoToScreenX(pn, fall.x + 0.5, fall.y + 0.5, fall.z)
	local pivotY = isoToScreenY(pn, fall.x + 0.5, fall.y + 0.5, fall.z)
	local cosA = math.cos(angleRad)
	local sinA = math.sin(angleRad)
	-- Stump on pivot (y=0), canopy at -h. Only the tipped quad — no upright twin.
	drawLayer(ui, fall.tex, -fall.w * 0.5, -fall.h, fall.w, fall.h,
		zoom, pivotX, pivotY, cosA, sinA, alpha)
	if fall.foliage then
		drawLayer(ui, fall.foliage, fall.foliageLeft, fall.foliageTop, fall.foliageW, fall.foliageH,
			zoom, pivotX, pivotY, cosA, sinA, alpha)
	end
	return true
end

local function renderScreenRip(ui, fall, pn, zoom, now)
	local flyMs = fall.fallMs or CrawlerDozer.WINCH_SCREEN_FLY_MS or 700
	local raw = (now - fall.startMs) / flyMs
	if raw >= 1 then
		return false
	end

	local landFrac = fall.landFrac or CrawlerDozer.WINCH_SCREEN_LAND_FRAC or 0.55
	local fadeFrac = fall.fadeFrac or CrawlerDozer.WINCH_SCREEN_FADE_FRAC or 0.75
	if landFrac < 0.05 then
		landFrac = 0.05
	elseif landFrac > 0.95 then
		landFrac = 0.95
	end
	if fadeFrac <= landFrac then
		fadeFrac = math.min(0.99, landFrac + 0.15)
	end

	local wx, wy, wz
	local angleRad
	if raw < landFrac then
		local u = easeOutQuad(raw / landFrac)
		wx = fall.fromX + (fall.toX - fall.fromX) * u
		wy = fall.fromY + (fall.toY - fall.fromY) * u
		-- Peak mid-flight; back to ground at land.
		wz = fall.fromZ + 0.35 * 4 * u * (1 - u)
		angleRad = fall.tipSign * (PI * 70 / 180) * u
	else
		wx = fall.toX
		wy = fall.toY
		local after = (raw - landFrac) / math.max(0.001, 1 - landFrac)
		-- Short bounce damp on the scrap square.
		wz = fall.toZ + 0.08 * math.exp(-6 * after) * math.abs(math.sin(after * PI * 3))
		angleRad = fall.tipSign * (PI * 70 / 180)
	end

	local alpha = 1
	if raw >= fadeFrac then
		alpha = 1 - (raw - fadeFrac) / math.max(0.001, 1 - fadeFrac)
		if alpha < 0 then
			alpha = 0
		end
	end

	local pivotX = isoToScreenX(pn, wx, wy, wz)
	local pivotY = isoToScreenY(pn, wx, wy, wz)
	local cosA = math.cos(angleRad)
	local sinA = math.sin(angleRad)
	-- Center on the pivot so wall texture offsets do not swing the mesh indoors.
	drawLayer(ui, fall.tex, -fall.w * 0.5, -fall.h * 0.5, fall.w, fall.h,
		zoom, pivotX, pivotY, cosA, sinA, alpha)
	return true
end

function FallOverlay:render()
	local sw = getCore():getScreenWidth()
	local sh = getCore():getScreenHeight()
	self:setWidth(sw)
	self:setHeight(sh)
	if self.javaObject then
		self.javaObject:setWidth(sw)
		self.javaObject:setHeight(sh)
	end
	if #active == 0 then
		self:setVisible(false)
		return
	end
	self:setVisible(true)
	local player = getPlayer()
	if not player then
		return
	end
	local pn = player:getPlayerNum()
	local zoom = getCore():getZoom(pn)
	if not zoom or zoom < 0.001 then
		zoom = 1
	end
	local now = getTimestampMs()
	local i = 1
	while i <= #active do
		local fall = active[i]
		local alive
		if fall.kind == "screen" then
			alive = renderScreenRip(self, fall, pn, zoom, now)
		else
			alive = renderTree(self, fall, pn, zoom, now)
		end
		if alive then
			i = i + 1
		else
			table.remove(active, i)
		end
	end
end

local function ensureOverlay()
	if overlay and overlay.javaObject and not overlay.removed then
		overlay:setVisible(true)
		overlay:bringToTop()
		return
	end
	overlay = FallOverlay:new()
	overlay:initialise()
	overlay:instantiate()
	overlay:setCapture(false)
	overlay:setFollowGameWorld(false)
	overlay:setVisible(true)
	overlay:addToUIManager()
	overlay:bringToTop()
end

-- foliageName: the tree's seasonal canopy sprite (IsoTree attachedAnimSprite[0]), or nil.
-- fallMs: tip-over duration; SFX pitch scales so the baked impact lands at fallMs.
function CrawlerDozer.Fx.start(spriteName, x, y, z, dirX, dirY, foliageName, fallMs)
	local tex = spriteTexture(spriteName)
	if not tex then
		return
	end
	local foliage = spriteTexture(foliageName)
	local duration = tonumber(fallMs) or CrawlerDozer.FALL_MS_REF
	if duration < 1 then
		duration = CrawlerDozer.FALL_MS_REF
	end

	local dx = dirX or 0
	local dy = dirY or 0
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.001 then
		dx, dy = 0, 1
		len = 1
	end
	dx, dy = dx / len, dy / len

	local sx = screenDelta(x, y, z, dx, dy)
	local tipSign = (sx >= 0) and 1 or -1

	-- Crack/fall/hit on the dozer emitter; pitch stretches the baked FALL_MS_REF hit.
	local player = getPlayer()
	if player then
		local name = (ZombRand(2) == 0) and CrawlerDozer.SOUND_TREE_FALL_01 or CrawlerDozer.SOUND_TREE_FALL_02
		local pitch = CrawlerDozer.FALL_MS_REF / duration
		CrawlerDozer.Sound.play(player:getVehicle(), name, CrawlerDozer.SOUND_TREE_FALL_VOL, pitch)
	end

	ensureOverlay()

	local fall = {
		kind = "tree",
		tex = tex,
		x = x,
		y = y,
		z = z,
		w = tex:getWidth(),
		h = tex:getHeight(),
		tipSign = tipSign,
		fallMs = duration,
		startMs = getTimestampMs(),
	}
	if foliage then
		-- Trunk and canopy are trimmed crops of one sprite frame; the difference in
		-- their crop offsets registers the canopy on the trunk (FBORenderTrees).
		fall.foliage = foliage
		fall.foliageLeft = -fall.w * 0.5 + (foliage:getOffsetX() - tex:getOffsetX())
		fall.foliageTop = -fall.h + (foliage:getOffsetY() - tex:getOffsetY())
		fall.foliageW = foliage:getWidth()
		fall.foliageH = foliage:getHeight()
	end
	table.insert(active, fall)
end

-- Security-screen grate flies from the window square to the scrap square, lands, fades.
function CrawlerDozer.Fx.startScreenRip(spriteName, fromX, fromY, fromZ, toX, toY, toZ)
	local tex = spriteTexture(spriteName)
	if not tex then
		return
	end

	local fx = (tonumber(fromX) or 0) + 0.5
	local fy = (tonumber(fromY) or 0) + 0.5
	local fz = tonumber(fromZ) or 0
	local tx = (tonumber(toX) or fromX or 0) + 0.5
	local ty = (tonumber(toY) or fromY or 0) + 0.5
	local tz = tonumber(toZ) or fz

	local sx = screenDelta(fx, fy, fz, tx - fx, ty - fy)
	local tipSign = (sx >= 0) and 1 or -1

	ensureOverlay()

	local duration = tonumber(CrawlerDozer.WINCH_SCREEN_FLY_MS) or 700
	if duration < 1 then
		duration = 700
	end

	table.insert(active, {
		kind = "screen",
		tex = tex,
		fromX = fx,
		fromY = fy,
		fromZ = fz,
		toX = tx,
		toY = ty,
		toZ = tz,
		w = tex:getWidth(),
		h = tex:getHeight(),
		tipSign = tipSign,
		fallMs = duration,
		landFrac = tonumber(CrawlerDozer.WINCH_SCREEN_LAND_FRAC) or 0.55,
		fadeFrac = tonumber(CrawlerDozer.WINCH_SCREEN_FADE_FRAC) or 0.75,
		startMs = getTimestampMs(),
	})
end
