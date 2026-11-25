-- Shared gates for the dozer blade. Same numbers on the driver and the authority.

CrawlerDozer = CrawlerDozer or {}

CrawlerDozer.SCRIPT = "CrawlerDozer"
CrawlerDozer.MODULE = "CrawlerDozer"
CrawlerDozer.BLADE_KEY = "Toggle Dozer Blade"
CrawlerDozer.DIRT_SPRITE = "blends_natural_01_64"
CrawlerDozer.DIRT_TYPE = "dirt"
-- Forward km/h band for tree push. Jam at 0 still locks when gas is held on a trunk.
CrawlerDozer.KNOCK_SPEED_MIN = 0
CrawlerDozer.KNOCK_SPEED_MAX = 5
-- Push hold scales with IsoTree:getSize() (1–8): size * this, floored by PUSH_MS_MIN.
CrawlerDozer.PUSH_MS_PER_SIZE = 500
CrawlerDozer.PUSH_MS_MIN = 1000
-- Tip-over draw, then logs land.
CrawlerDozer.FALL_MS = 1200
-- applyImpulseFromHitPlant mul. Velocity * this * mass, opposed, once per tick
-- while the push is held so crawl speed bleeds and the gas has to stay down.
CrawlerDozer.PUSH_IMPULSE = 0.03
-- Dirt scrape while rolling forward. Separate from the knock band.
CrawlerDozer.SCRAPE_MIN_SPEED = 0.8
-- Server drops a push when the driver's updates stop arriving.
CrawlerDozer.PUSH_GAP_MS = 2000

function CrawlerDozer.isDozer(vehicle)
	return vehicle and vehicle:getScript() and vehicle:getScript():getName() == CrawlerDozer.SCRIPT
end

function CrawlerDozer.bladeDown(vehicle)
	local data = vehicle and vehicle:getModData()
	return data ~= nil and data.bladeDown == true
end

function CrawlerDozer.forwardKmh(vehicle)
	return vehicle:getCurrentSpeedKmHour()
end

-- Hold time before knock. Size 1 = 1s, size 4 = 2s, size 8 = 4s.
function CrawlerDozer.pushMsForSize(size)
	local s = tonumber(size) or 4
	if s < 1 then
		s = 1
	elseif s > 8 then
		s = 8
	end
	local ms = s * CrawlerDozer.PUSH_MS_PER_SIZE
	if ms < CrawlerDozer.PUSH_MS_MIN then
		return CrawlerDozer.PUSH_MS_MIN
	end
	return ms
end
