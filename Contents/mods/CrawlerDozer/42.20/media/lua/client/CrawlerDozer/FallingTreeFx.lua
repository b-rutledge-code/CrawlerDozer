-- Driver-only tip-over on the knocked trunk tile. Rotates the tree texture
-- around the stump via ISUIElement.drawTextureAllPoint (screen-space corners).

require "ISUI/ISUIElement"
require "CrawlerDozer/CrawlerDozerConfig"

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
		local raw = (now - fall.startMs) / CrawlerDozer.FALL_MS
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
			local w = fall.w / zoom
			local h = fall.h / zoom
			local cosA = math.cos(angleRad)
			local sinA = math.sin(angleRad)
			-- Stump on pivot (y=0), canopy at -h. Only the tipped quad — no upright twin.
			local tlx, tly = rotXY(-w * 0.5, -h, cosA, sinA)
			local trx, tryY = rotXY(w * 0.5, -h, cosA, sinA)
			local brx, bry = rotXY(w * 0.5, 0, cosA, sinA)
			local blx, bly = rotXY(-w * 0.5, 0, cosA, sinA)
			self:drawTextureAllPoint(
				fall.tex,
				pivotX + tlx, pivotY + tly,
				pivotX + trx, pivotY + tryY,
				pivotX + brx, pivotY + bry,
				pivotX + blx, pivotY + bly,
				1, 1, 1, alpha
			)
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

function CrawlerDozer.Fx.start(spriteName, x, y, z, dirX, dirY)
	local sprite = spriteName and getSprite(spriteName)
	if not sprite then
		print("[CrawlerDozer] fx skip: no sprite " .. tostring(spriteName))
		return
	end
	local tex = sprite:getTextureForCurrentFrame(IsoDirections.N)
	if not tex and sprite.getTextureForFrame then
		tex = sprite:getTextureForFrame(0, IsoDirections.N)
	end
	if not tex then
		print("[CrawlerDozer] fx skip: no texture " .. tostring(spriteName))
		return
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

	local player = getPlayer()
	if player and player:getEmitter() then
		player:getEmitter():playSound("FallingTree")
	end

	ensureOverlay()
	print(string.format(
		"[CrawlerDozer] fx start tile=%d,%d,%d tex=%dx%d sprite=%s",
		x, y, z, tex:getWidth(), tex:getHeight(), tostring(spriteName)
	))

	table.insert(active, {
		tex = tex,
		x = x,
		y = y,
		z = z,
		w = tex:getWidth(),
		h = tex:getHeight(),
		tipSign = tipSign,
		startMs = getTimestampMs(),
	})
end

local function registerFxTestHook()
	if not PzDevMcpHooks or not PzDevMcpHooks.register then
		return
	end
	PzDevMcpHooks.register("CrawlerDozer.fx_test", function(_payload)
		local player = getPlayer()
		if not player then
			return { ok = false, error = "no player" }
		end
		local x = math.floor(player:getX())
		local y = math.floor(player:getY())
		local z = math.floor(player:getZ())
		CrawlerDozer.Fx.start("e_americanlindenJUMBO_1_0", x, y, z, 1, 0)
		return { ok = true, x = x, y = y, z = z, active = #active }
	end)
end

if not CrawlerDozer._fallingTreeFxBound then
	CrawlerDozer._fallingTreeFxBound = true
	Events.OnGameStart.Add(registerFxTestHook)
end
registerFxTestHook()
