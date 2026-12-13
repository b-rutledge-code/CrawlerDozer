-- Grant the dozer driver local physics on an unoccupied blade-lift target (MP).

require "CrawlerDozer/CrawlerDozerConfig"
require "CrawlerDozer/ServerUtil"

CrawlerDozer = CrawlerDozer or {}
CrawlerDozer.Server = CrawlerDozer.Server or {}

local function grantTargetAuth(player, target)
	if not player or not target or target:getDriver() then
		return
	end
	if target.authorizationChanged then
		target:authorizationChanged(player)
	end
end

local function releaseTargetAuth(target)
	if not target or target:getDriver() then
		return
	end
	if target.authorizationChanged then
		target:authorizationChanged(nil)
	end
end

function CrawlerDozer.Server.bladeLiftGrant(player, args)
	if not player or not args then
		return
	end
	local dozer = args.vehicle and getVehicleById(args.vehicle) or nil
	if not CrawlerDozer.Server.playerIsDriver(player, dozer) then
		return
	end
	local target = args.target and getVehicleById(args.target) or nil
	if not target or target == dozer then
		return
	end
	if not CrawlerDozer.inBladeLiftZone(dozer, target) then
		return
	end
	grantTargetAuth(player, target)
end

function CrawlerDozer.Server.bladeLiftRelease(player, args)
	if not player or not args then
		return
	end
	local target = args.target and getVehicleById(args.target) or nil
	if not target then
		return
	end
	releaseTargetAuth(target)
end

Events.OnClientCommand.Remove(CrawlerDozer.Server.onBladeLiftCommand)

function CrawlerDozer.Server.onBladeLiftCommand(module, command, player, args)
	if module ~= CrawlerDozer.MODULE or not args then
		return
	end
	if command == "bladeLiftGrant" then
		CrawlerDozer.Server.bladeLiftGrant(player, args)
	elseif command == "bladeLiftRelease" then
		CrawlerDozer.Server.bladeLiftRelease(player, args)
	end
end

Events.OnClientCommand.Add(CrawlerDozer.Server.onBladeLiftCommand)
