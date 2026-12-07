-- Shared authority helpers for client-command handlers.

require "CrawlerDozer/CrawlerDozerConfig"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

function CrawlerDozer.Server.playerIsDriver(player, vehicle)
	return player and vehicle and CrawlerDozer.isDozer(vehicle) and vehicle:getDriver() == player
end

function CrawlerDozer.Server.zombieOnSquare(sq, id, x, y)
	if not sq then
		return nil
	end
	local moving = sq:getMovingObjects()
	local best, bestD
	for i = 0, moving:size() - 1 do
		local obj = moving:get(i)
		if instanceof(obj, "IsoZombie") then
			if id ~= nil and obj:getOnlineID() == id then
				return obj
			end
			local dx = obj:getX() - x
			local dy = obj:getY() - y
			local d = dx * dx + dy * dy
			if not bestD or d < bestD then
				best, bestD = obj, d
			end
		end
	end
	if best and bestD < 0.36 then
		return best
	end
	return nil
end

function CrawlerDozer.Server.bodyOnSquare(sq, x, y)
	if not sq then
		return nil
	end
	local statics = sq:getStaticMovingObjects()
	local best, bestD
	for i = 0, statics:size() - 1 do
		local obj = statics:get(i)
		if instanceof(obj, "IsoDeadBody") then
			local dx = obj:getX() - x
			local dy = obj:getY() - y
			local d = dx * dx + dy * dy
			if not bestD or d < bestD then
				best, bestD = obj, d
			end
		end
	end
	if best and bestD < 0.36 then
		return best
	end
	return nil
end
