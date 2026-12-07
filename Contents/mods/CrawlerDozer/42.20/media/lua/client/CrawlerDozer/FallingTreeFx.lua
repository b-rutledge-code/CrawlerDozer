-- Driver-only tip-over on the knocked trunk tile. Rotates the tree texture
-- (trunk plus seasonal canopy layer) around the stump via
-- ISUIElement.drawTextureAllPoint (screen-space corners).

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
		local fallMs = fall.fallMs or CrawlerDozer.FALL_MS_REF
		local raw = (now - fall.startMs) / fallMs
		if raw >= 1 then
			table.remove(active, i)
		else
			local t = easeInQuad(raw)
			local angleRad = fall.tipSign * (PI * 0.5) * t
			local alpha = 1
			if raw > 0.7 then
				alpha = 1 - (raw - 0.7) / 0.3
			end

			local pivotX = isoToScreenX(pn, fall.x + 0.5, fall.y + 0.5, fall.z)
			local pivotY = isoToScreenY(pn, fall.x + 0.5, fall.y + 0.5, fall.z)
			local cosA = math.cos(angleRad)
			local sinA = math.sin(angleRad)
			-- Stump on pivot (y=0), canopy at -h. Only the tipped quad — no upright twin.
			drawLayer(self, fall.tex, -fall.w * 0.5, -fall.h, fall.w, fall.h,
				zoom, pivotX, pivotY, cosA, sinA, alpha)
			if fall.foliage then
				drawLayer(self, fall.foliage, fall.foliageLeft, fall.foliageTop, fall.foliageW, fall.foliageH,
					zoom, pivotX, pivotY, cosA, sinA, alpha)
			end
			i = i + 1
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
