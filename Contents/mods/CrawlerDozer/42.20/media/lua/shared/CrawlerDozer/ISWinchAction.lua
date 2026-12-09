-- MP-safe winch timed action. Global + shared so the dedicated server can
-- resolve ISWinchAction.new (NetTimedAction). :new params are networkable
-- ids/coords only — vehicle/square objects do not survive the wire.

require "TimedActions/ISBaseTimedAction"
require "CrawlerDozer/CrawlerDozerConfig"

ISWinchAction = ISBaseTimedAction:derive("ISWinchAction")

local function dozerOf(action)
	if not action.dozerId then
		return nil
	end
	return getVehicleById(action.dozerId)
end

local function targetOf(action)
	if not action.targetId then
		return nil
	end
	return getVehicleById(action.targetId)
end

local function sendWinchAuth(player, command, args)
	if not player or not command then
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
	if not isClient() then
		return
	end
	if player and HaloTextHelper and HaloTextHelper.addGoodText then
		HaloTextHelper.addGoodText(player, text)
	end
end

function ISWinchAction:isValid()
	if not self.character or not self.dozerId then
		return false
	end
	local dozer = dozerOf(self)
	if not dozer then
		return false
	end
	if self.kind == "grab" or self.kind == "stow" then
		return CrawlerDozer.winchDistToPlayer(dozer, self.character) <= CrawlerDozer.WINCH_GRAB_DIST + 0.5
	end
	if self.kind == "hook" or self.kind == "unhookOutside" then
		local target = targetOf(self)
		if not target then
			return false
		end
		if self.kind == "unhookOutside" then
			local w = CrawlerDozer.winchMod(dozer)
			if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or w.targetVehicleId ~= target:getId() then
				return false
			end
		end
		return CrawlerDozer.winchDistXY(self.character:getX(), self.character:getY(), target:getX(), target:getY())
			<= CrawlerDozer.WINCH_HOOK_DIST + 1.0
	end
	if self.kind == "hookAnchor" then
		local w = CrawlerDozer.winchMod(dozer)
		if not w or w.state ~= CrawlerDozer.WINCH_STATE_CARRYING then
			return false
		end
		if w.carrierId ~= CrawlerDozer.playerWinchId(self.character) then
			return false
		end
		if not self.anchorX then
			return false
		end
		local cell = getCell()
		local sq = cell and cell:getGridSquare(self.anchorX, self.anchorY, self.anchorZ) or nil
		local kind, obj = CrawlerDozer.winchAnchorOnSquare(sq, self.anchorNorth)
		if not kind then
			return false
		end
		local ok = CrawlerDozer.winchAnchorable(dozer, kind, obj)
		if not ok then
			return false
		end
		local hx, hy = self.anchorX + 0.5, self.anchorY + 0.5
		if kind == "garage" then
			local _, ax, ay = CrawlerDozer.winchGarageDoorCenter(obj)
			if ax and ay then
				hx, hy = ax, ay
			end
		end
		return CrawlerDozer.winchDistXY(self.character:getX(), self.character:getY(), hx, hy)
			<= CrawlerDozer.WINCH_HOOK_DIST
	end
	if self.kind == "smashScreenGlass" then
		local w = CrawlerDozer.winchMod(dozer)
		if not w or w.state ~= CrawlerDozer.WINCH_STATE_CARRYING then
			return false
		end
		if w.carrierId ~= CrawlerDozer.playerWinchId(self.character) then
			return false
		end
		if not self.anchorX then
			return false
		end
		local cell = getCell()
		local sq = cell and cell:getGridSquare(self.anchorX, self.anchorY, self.anchorZ) or nil
		local screen = sq and CrawlerDozer.winchSecurityScreenOnSquare(sq) or nil
		if not screen then
			return false
		end
		if CrawlerDozer.winchScreenGlassSmashed(sq) then
			return false
		end
		return CrawlerDozer.winchDistXY(self.character:getX(), self.character:getY(), self.anchorX + 0.5, self.anchorY + 0.5)
			<= CrawlerDozer.WINCH_HOOK_DIST
	end
	if self.kind == "unhookAnchor" then
		local w = CrawlerDozer.winchMod(dozer)
		if not w or w.state ~= CrawlerDozer.WINCH_STATE_HOOKED or not w.targetAnchor then
			return false
		end
		local a = w.targetAnchor
		if a.z ~= self.anchorZ then
			return false
		end
		if a.x ~= self.anchorX or a.y ~= self.anchorY then
			if a.north == nil then
				return false
			end
			local cell = getCell()
			local hookedSq = cell and cell:getGridSquare(a.x, a.y, a.z) or nil
			local hookedDoor = hookedSq and CrawlerDozer.winchGarageDoorOnSquare(hookedSq, a.north) or nil
			if not hookedDoor then
				return false
			end
			local segs = CrawlerDozer.winchGarageDoorObjects(hookedDoor)
			local onDoor = false
			for i = 1, #segs do
				local ssq = segs[i]:getSquare()
				if ssq and ssq:getX() == self.anchorX and ssq:getY() == self.anchorY and ssq:getZ() == self.anchorZ then
					onDoor = true
					break
				end
			end
			if not onDoor then
				return false
			end
		end
		local hx = a.ax or (a.x + 0.5)
		local hy = a.ay or (a.y + 0.5)
		return CrawlerDozer.winchDistXY(self.character:getX(), self.character:getY(), hx, hy)
			<= CrawlerDozer.WINCH_HOOK_DIST
	end
	return true
end

function ISWinchAction:waitToStart()
	local target = targetOf(self)
	local dozer = dozerOf(self)
	if target then
		self.character:faceThisObject(target)
	elseif self.anchorX then
		self.character:faceLocation(self.anchorX, self.anchorY)
	elseif dozer then
		self.character:faceThisObject(dozer)
	end
	return self.character:shouldBeTurning()
end

function ISWinchAction:update()
	local target = targetOf(self)
	local dozer = dozerOf(self)
	if target then
		self.character:faceThisObject(target)
	elseif self.anchorX then
		self.character:faceLocation(self.anchorX, self.anchorY)
	elseif dozer then
		self.character:faceThisObject(dozer)
	end
end

function ISWinchAction:start()
	self:setActionAnim("Loot")
	self.character:reportEvent("EventLootItem")
	if self.kind == "grab" or self.kind == "hook" or self.kind == "hookAnchor" then
		self.sound = self.character:playSound("AttachRopeAnimal")
	elseif self.kind == "smashScreenGlass" then
		self.sound = self.character:playSound("SmashWindow")
	elseif self.kind == "stow" or self.kind == "unhookOutside" or self.kind == "unhookAnchor" then
		self.sound = self.character:playSound("VehicleTowAttach")
	end
end

function ISWinchAction:stop()
	if self.sound then
		self.character:stopOrTriggerSound(self.sound)
	end
	ISBaseTimedAction.stop(self)
end

-- Client FX only. Authority runs in complete() on the server / SP.
function ISWinchAction:perform()
	if self.sound then
		self.character:stopOrTriggerSound(self.sound)
	end
	if isClient() or not isServer() then
		if self.kind == "unhookOutside" or self.kind == "unhookAnchor" then
			local dozer = dozerOf(self)
			local w = dozer and CrawlerDozer.winchMod(dozer)
			if w and w.targetVehicleId and CrawlerDozer.clearWinchPullState then
				CrawlerDozer.clearWinchPullState(getVehicleById(w.targetVehicleId))
			end
		end
		if CrawlerDozer.invalidateWinchCarryCache then
			CrawlerDozer.invalidateWinchCarryCache()
		end
		if self.kind == "stow" then
			halo(self.character, "Winch line stowed")
		elseif self.kind == "hook" or self.kind == "hookAnchor" then
			halo(self.character, "Winch hooked")
		elseif self.kind == "smashScreenGlass" then
			halo(self.character, "Window smashed")
		elseif self.kind == "unhookOutside" or self.kind == "unhookAnchor" then
			halo(self.character, "Winch unhooked")
		end
	end
	ISBaseTimedAction.perform(self)
end

function ISWinchAction:complete()
	local vid = self.dozerId
	if self.kind == "grab" then
		sendWinchAuth(self.character, "grabWinch", { vehicle = vid })
	elseif self.kind == "stow" then
		sendWinchAuth(self.character, "dropWinch", { vehicle = vid })
	elseif self.kind == "hook" then
		sendWinchAuth(self.character, "hookWinch", { vehicle = vid, target = self.targetId })
	elseif self.kind == "hookAnchor" then
		local args = {
			vehicle = vid,
			x = self.anchorX,
			y = self.anchorY,
			z = self.anchorZ,
		}
		if self.anchorNorth ~= nil then
			args.north = self.anchorNorth
		end
		sendWinchAuth(self.character, "hookWinchAnchor", args)
	elseif self.kind == "smashScreenGlass" then
		sendWinchAuth(self.character, "smashWinchScreenGlass", {
			vehicle = vid,
			x = self.anchorX,
			y = self.anchorY,
			z = self.anchorZ,
		})
	elseif self.kind == "unhookOutside" or self.kind == "unhookAnchor" then
		sendWinchAuth(self.character, "unhookWinch", { vehicle = vid })
	end
	return true
end

function ISWinchAction:getDuration()
	if self.character:isTimedActionInstant() then
		return 1
	end
	return 40
end

-- Param names are serialized by NetTimedAction — keep them ids/coords, not objects.
function ISWinchAction:new(character, dozerId, kind, targetId, anchorX, anchorY, anchorZ, anchorNorth)
	local o = ISBaseTimedAction.new(self, character)
	o.dozerId = dozerId
	o.kind = kind
	o.targetId = targetId
	o.anchorX = anchorX
	o.anchorY = anchorY
	o.anchorZ = anchorZ
	o.anchorNorth = anchorNorth
	o.maxTime = o:getDuration()
	return o
end
