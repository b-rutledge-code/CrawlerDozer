-- Shared gates for the dozer blade. Same numbers on the driver and the authority.

CrawlerDozer = CrawlerDozer or {}

CrawlerDozer.SCRIPT = "CrawlerDozer"
CrawlerDozer.MODULE = "CrawlerDozer"
CrawlerDozer.BLADE_KEY = "Toggle Dozer Blade"
-- Hinge poses (degrees about X in vehicle script space). Negative tip rises; positive digs below grade.
CrawlerDozer.BLADE_HEIGHT_UP = "up"
CrawlerDozer.BLADE_HEIGHT_GROUND = "ground"
CrawlerDozer.BLADE_HEIGHT_DIG = "dig"
CrawlerDozer.BLADE_ANGLE_UP = -28
CrawlerDozer.BLADE_ANGLE_GROUND = 0
CrawlerDozer.BLADE_ANGLE_DIG = 10
CrawlerDozer.BLADE_TRAVEL_SECONDS = 1.5
-- C-frame rear pin in script offset units (Y = up, Z = forward; builder m * 0.42).
CrawlerDozer.BLADE_HINGE_Y = 0.004
CrawlerDozer.BLADE_HINGE_Z = 0.294
CrawlerDozer.BLADE_PART = "Blade"
CrawlerDozer.BLADE_MODEL = "Default"
CrawlerDozer.BLADE_CYCLE = {
	CrawlerDozer.BLADE_HEIGHT_UP,
	CrawlerDozer.BLADE_HEIGHT_GROUND,
	CrawlerDozer.BLADE_HEIGHT_DIG,
}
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
-- Active push continuity: blade stays near the locked trunk while driving forward.
CrawlerDozer.PUSH_CONTACT_HALF = 0.85
CrawlerDozer.PUSH_CONTACT_SERVER_HALF = 1.35
CrawlerDozer.PUSH_REVERSE_KMH = -0.5
-- Brief grace for Bullet trunk-rebound ticks where CarController momentarily brakes.
CrawlerDozer.PUSH_GAS_GRACE_MS = 350

-- Diesel guzzler: GasTank update feeds vanilla burn with elapsedMinutes * this.
CrawlerDozer.FUEL_CONSUMPTION_MUL = 5

-- Dig stance: closed-loop crawl clamp (tiles/s error * mass * gain, capped).
CrawlerDozer.BLADE_CRAWL_KMH = 1.0
-- Velocity-error gain / cap (same shape as winch pull; holds against engineForce).
CrawlerDozer.BLADE_DRAG_GAIN = 12.0
CrawlerDozer.BLADE_DRAG_MAX = 28.0

-- Handling / differential track visuals (match vehicle_crawlerdozer.txt maxSpeed).
CrawlerDozer.MAX_SPEED_KMH = 7
-- VehicleScript.getSteeringClamp opens to 0.9 at rest; normalize against that.
CrawlerDozer.STEER_REF = 0.9
-- Fraction of forward speed mixed across sides at full steer.
CrawlerDozer.TRACK_DIFF_FRAC = 0.85
-- Visual counter-rotate (km/h) at near-stop full steer (left reverse / right forward for left turn).
CrawlerDozer.TRACK_PIVOT_KMH = 1.2
-- Low-speed yaw assist: central force + nose torque via addImpulse (client phys).
CrawlerDozer.YAW_ASSIST = 0.08
CrawlerDozer.YAW_STEER_MIN = 0.08
CrawlerDozer.YAW_NOSE_M = 0.65
CrawlerDozer.YAW_GAS_MUL = 1.0
CrawlerDozer.YAW_IDLE_MUL = 0.55
-- Grounded crush: prone/crawler zombies and corpses under the chassis.
CrawlerDozer.CRUSH_MIN_SPEED = 0.5
CrawlerDozer.CRUSH_CORPSE_SIZE = 0.05
CrawlerDozer.CRUSH_MARGIN = 0.15
CrawlerDozer.CRUSH_INTERVAL_MS = 100
CrawlerDozer.CRUSH_SQUISH_SOUND = "VehicleRunOverBody"
CrawlerDozer.CRUSH_SQUISH_INTERVAL_MS = 500
-- Ragdoll under tracks: min flop time before settle+kill; hard cap if still upright.
CrawlerDozer.CRUSH_RAGDOLL_MIN_MS = 1200
CrawlerDozer.CRUSH_RAGDOLL_MAX_MS = 2500
CrawlerDozer.CRUSH_FALL_MOD = "crawlerDozerCrushFallAt"
CrawlerDozer.CRUSH_SCAN = 2
-- Blade up: nose strip ahead of chassis front (local Z past forward half-extent).
-- Blade attachment sits past extents (script z 1.20 * model.scale 1.82 ≈ 2.18 world);
-- depth covers chassis front → past blade tip.
CrawlerDozer.CRUSH_NOSE_DEPTH = 1.4
CrawlerDozer.CRUSH_SCAN_NOSE = 4

-- Cab dwell meter (open OROPS): upright zeds at cab while slow → pressure → breach.
CrawlerDozer.DWELL_CLEAR_KMH = 3.0
CrawlerDozer.DWELL_WARN_MS = 12000
CrawlerDozer.DWELL_COUNT_MUL = 0.5
CrawlerDozer.DWELL_COUNT_CAP = 2.5
CrawlerDozer.DWELL_IMMINENT_FRAC = 0.75
CrawlerDozer.DWELL_IMMINENT_MS = 2000
CrawlerDozer.DWELL_DRAIN_MOVE_MS = 2500
CrawlerDozer.DWELL_DRAIN_QUIET_MS = 8000
CrawlerDozer.DWELL_QUIET_UNBREACH_MS = 3000
CrawlerDozer.DWELL_QUIET_CLAMP = 0.65
CrawlerDozer.DWELL_SCAN = 3
CrawlerDozer.DWELL_AREA = "SeatFrontLeft"
CrawlerDozer.DWELL_DOOR = "DoorFrontLeft"
CrawlerDozer.DWELL_THUMP_INTERVAL_MAX = 2000
CrawlerDozer.DWELL_THUMP_INTERVAL_MIN = 400
CrawlerDozer.DWELL_CLIMB_INTERVAL_MS = 2800
CrawlerDozer.DWELL_CLIMB_SOUND = "CrawlerDozerClimbOn"
CrawlerDozer.DWELL_THUMP_SOUND = "ZombieThumpVehicle"
CrawlerDozer.DWELL_PRESSURE_SYNC_MS = 1000

-- Cat 54 recovery winch (15-tile cable, V radial only).
CrawlerDozer.WINCH_ATTACHMENT = "winchfairlead"
-- Cable origin: trailer hitch XY (known-good rear station) + world-up into the case/fairlead throat.
-- Do not raise this toward ROPS height — iso projects high Z at the hitch into the rear screen.
CrawlerDozer.WINCH_FAIRLEAD_ABOVE_TRAILER = 0.12
-- Carried hook height at player hand/waist (world Z floors; 1.0 = one full story).
CrawlerDozer.WINCH_CARRY_Z_OFFSET = 0.30
-- Hull-wrap footprint in dozer-local XZ tiles (just outside LGP tracks ±0.93 and blade ±0.99).
CrawlerDozer.WINCH_WRAP_HX = 1.02
CrawlerDozer.WINCH_WRAP_Z_REAR = -1.28
CrawlerDozer.WINCH_WRAP_Z_FRONT = 1.94
-- Centerline hysteresis (tiles) when wrapped around the front so left/right does not flicker.
CrawlerDozer.WINCH_WRAP_HYSTERESIS = 0.25
CrawlerDozer.WINCH_MAX_DIST = 15.0
CrawlerDozer.WINCH_MIN_DIST = 1.8
CrawlerDozer.WINCH_BREAK_DIST = 18.0
CrawlerDozer.WINCH_REEL_SPEED = 3.0
-- Reel will not shorten more than this past the live hitch distance (pull catches up first).
CrawlerDozer.WINCH_MAX_STRETCH = 0.35
-- Closed-loop Bullet pull (tiles/s crawl, addImpulse gain / cap, hitch yaw lever).
CrawlerDozer.WINCH_PULL_SPEED = 4.5
CrawlerDozer.WINCH_PULL_GAIN = 5.0
CrawlerDozer.WINCH_PULL_MAX = 12.0
CrawlerDozer.WINCH_YAW_LEVER = 1.0
-- Burnt / 0-wheel wrecks: multiply pull gain/cap/speed (vanilla towed burnt mass-fudge analogue).
CrawlerDozer.WINCH_BURNT_PULL_GAIN_MUL = 10.0
CrawlerDozer.WINCH_BURNT_PULL_MAX_MUL = 10.0
CrawlerDozer.WINCH_BURNT_PULL_SPEED_MUL = 3.5
-- Two-sided inelastic taut hold while hooked (engine running).
CrawlerDozer.WINCH_TAUT_DEADBAND = 0.08
CrawlerDozer.WINCH_TAUT_GAIN = 8.0
CrawlerDozer.WINCH_TAUT_MAX_EXCESS_SPEED = 8.0
CrawlerDozer.WINCH_TAUT_PULL_GAIN = 10.0
CrawlerDozer.WINCH_TAUT_PULL_MAX = 22.0
CrawlerDozer.WINCH_DOZER_HOLD_GAIN = 14.0
CrawlerDozer.WINCH_DOZER_HOLD_MAX = 32.0
-- Light wheel braking while winch-towing (vanilla CarController.updateTrailer uses 10.0F).
CrawlerDozer.WINCH_TOW_BRAKE = 10.0
-- Slack-coast: restore full parked brakes once the target drops to this speed.
CrawlerDozer.WINCH_COAST_STOP_KMH = 0.3
CrawlerDozer.WINCH_GRAB_DIST = 3.5
CrawlerDozer.WINCH_HOOK_DIST = 3.5
CrawlerDozer.WINCH_STATE_STOWED = "stowed"
CrawlerDozer.WINCH_STATE_CARRYING = "carrying"
CrawlerDozer.WINCH_STATE_HOOKED = "hooked"

function CrawlerDozer.isDozer(vehicle)
	return vehicle and vehicle:getScript() and vehicle:getScript():getName() == CrawlerDozer.SCRIPT
end

function CrawlerDozer.bladeAngleForHeight(height)
	if height == CrawlerDozer.BLADE_HEIGHT_DIG then
		return CrawlerDozer.BLADE_ANGLE_DIG
	elseif height == CrawlerDozer.BLADE_HEIGHT_GROUND then
		return CrawlerDozer.BLADE_ANGLE_GROUND
	end
	return CrawlerDozer.BLADE_ANGLE_UP
end

function CrawlerDozer.normalizeBladeHeight(height)
	if height == CrawlerDozer.BLADE_HEIGHT_UP
		or height == CrawlerDozer.BLADE_HEIGHT_GROUND
		or height == CrawlerDozer.BLADE_HEIGHT_DIG then
		return height
	end
	return nil
end

-- Authority pose. Missing bladeHeight + legacy bladeDown == true → dig.
function CrawlerDozer.bladeHeight(vehicle)
	local data = vehicle and vehicle:getModData()
	if not data then
		return CrawlerDozer.BLADE_HEIGHT_UP
	end
	local height = CrawlerDozer.normalizeBladeHeight(data.bladeHeight)
	if height then
		return height
	end
	if data.bladeDown == true then
		return CrawlerDozer.BLADE_HEIGHT_DIG
	end
	return CrawlerDozer.BLADE_HEIGHT_UP
end

function CrawlerDozer.setBladeHeight(vehicle, height)
	if not vehicle then
		return
	end
	local nextHeight = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	local data = vehicle:getModData()
	data.bladeHeight = nextHeight
	data.bladeDown = nextHeight ~= CrawlerDozer.BLADE_HEIGHT_UP
end

function CrawlerDozer.nextBladeHeight(height)
	local cur = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	local cycle = CrawlerDozer.BLADE_CYCLE
	for i = 1, #cycle do
		if cycle[i] == cur then
			return cycle[(i % #cycle) + 1]
		end
	end
	return CrawlerDozer.BLADE_HEIGHT_GROUND
end

function CrawlerDozer.bladeUp(vehicle)
	return CrawlerDozer.bladeHeight(vehicle) == CrawlerDozer.BLADE_HEIGHT_UP
end

function CrawlerDozer.bladeGround(vehicle)
	return CrawlerDozer.bladeHeight(vehicle) == CrawlerDozer.BLADE_HEIGHT_GROUND
end

function CrawlerDozer.bladeDig(vehicle)
	return CrawlerDozer.bladeHeight(vehicle) == CrawlerDozer.BLADE_HEIGHT_DIG
end

-- Legacy alias: ground or dig (blade engaged below travel pose).
function CrawlerDozer.bladeDown(vehicle)
	return not CrawlerDozer.bladeUp(vehicle)
end

-- Scraping / tree push wait until the mesh has finished digging.
function CrawlerDozer.bladeFullyDig(vehicle)
	if not CrawlerDozer.bladeDig(vehicle) then
		return false
	end
	local angle = CrawlerDozer.BLADE_ANGLE_DIG
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle then
		angle = CrawlerDozer.BladeAnim.getAngle(vehicle) or CrawlerDozer.BLADE_ANGLE_DIG
	end
	return math.abs(angle - CrawlerDozer.BLADE_ANGLE_DIG) < 0.5
end

function CrawlerDozer.bladeFullyDown(vehicle)
	return CrawlerDozer.bladeFullyDig(vehicle)
end

function CrawlerDozer.forwardKmh(vehicle)
	return vehicle:getCurrentSpeedKmHour()
end

-- Forward throttle only (isGasPedalPressed is also true in reverse).
-- TransmissionNumber: R=-1, N=0, Speed1+=1.
function CrawlerDozer.forwardPushing(vehicle)
	if not vehicle or not vehicle:isEngineRunning() then
		return false
	end
	if not vehicle:isGasPedalPressed() then
		return false
	end
	local gear = vehicle:getTransmissionNumber()
	return gear ~= nil and gear > 0
end

function CrawlerDozer.bladeNearTrunk(blade, x, y, half)
	if not blade or x == nil or y == nil then
		return false
	end
	local h = half or CrawlerDozer.PUSH_CONTACT_HALF
	return math.abs(blade:x() - (x + 0.5)) <= h and math.abs(blade:y() - (y + 0.5)) <= h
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

-- getCurrentSteering: positive = left turn (approaches -clientControls.steering).
function CrawlerDozer.steeringNorm(vehicle)
	local s = 0
	if vehicle and vehicle.getCurrentSteering then
		s = vehicle:getCurrentSteering() or 0
	end
	local n = s / CrawlerDozer.STEER_REF
	if n > 1 then
		n = 1
	elseif n < -1 then
		n = -1
	end
	return n
end

-- Left/right belt rates (km/h). Positive = forward crawl visual (Fwd* bands).
-- Positive steer (left): left slows / reverses, right speeds up.
function CrawlerDozer.trackRatesKmh(vehicle)
	local speed = CrawlerDozer.forwardKmh(vehicle) or 0
	local steer = CrawlerDozer.steeringNorm(vehicle)
	local half = speed * steer * CrawlerDozer.TRACK_DIFF_FRAC
	local pivot = 0
	if math.abs(speed) < 0.5 and math.abs(steer) > 0.15 then
		pivot = CrawlerDozer.TRACK_PIVOT_KMH * steer
	end
	return speed - half - pivot, speed + half + pivot
end

function CrawlerDozer.isGroundedZombie(chr)
	return chr and instanceof(chr, "IsoZombie") and chr:isAlive() and chr:isProne()
end

function CrawlerDozer.isUprightZombie(chr)
	return chr and instanceof(chr, "IsoZombie") and chr:isAlive() and not chr:isProne()
end

-- Alive prone, or a B42 ragdoll still colliding with the chassis (alive or dead).
function CrawlerDozer.isCrushZombieTarget(chr)
	if not chr or not instanceof(chr, "IsoZombie") then
		return false
	end
	if chr:isAlive() and chr:isProne() then
		return true
	end
	return chr:isRagdoll() or chr:isRagdollSimulationActive()
end

function CrawlerDozer.isCrushRagdolling(chr)
	return chr and (chr:isRagdoll() or chr:isRagdollSimulationActive())
end

-- On the ground enough to settle (prone/floor, or ragdoll no longer upright).
function CrawlerDozer.isCrushFallen(chr)
	if not chr then
		return false
	end
	if chr:isProne() or chr:isOnFloor() then
		return true
	end
	if not CrawlerDozer.isCrushRagdolling(chr) then
		return true
	end
	if chr:isOnBack() then
		return true
	end
	return not chr:isUpright()
end

-- True when settle+kill may run. Ragdolls need min flop time + fallen, or max wait.
function CrawlerDozer.crushReadyToFinish(chr)
	if not chr then
		return false
	end
	local data = chr:getModData()
	if not CrawlerDozer.isCrushRagdolling(chr) then
		data[CrawlerDozer.CRUSH_FALL_MOD] = nil
		return true
	end
	local now = getTimestampMs()
	local started = data[CrawlerDozer.CRUSH_FALL_MOD]
	if not started then
		data[CrawlerDozer.CRUSH_FALL_MOD] = now
		return false
	end
	local elapsed = now - started
	if elapsed >= CrawlerDozer.CRUSH_RAGDOLL_MAX_MS then
		data[CrawlerDozer.CRUSH_FALL_MOD] = nil
		return true
	end
	if elapsed >= CrawlerDozer.CRUSH_RAGDOLL_MIN_MS and CrawlerDozer.isCrushFallen(chr) then
		data[CrawlerDozer.CRUSH_FALL_MOD] = nil
		return true
	end
	return false
end

-- Drop active Bullet ragdoll so becomeCorpse / Kill leaves a static body in place.
function CrawlerDozer.settleRagdoll(chr)
	if not chr then
		return
	end
	local data = chr:getModData()
	data[CrawlerDozer.CRUSH_FALL_MOD] = nil
	chr:setUsePhysicHitReaction(false)
	chr:setRagdollFall(false)
	chr:setVehicleCollision(false)
	chr:releaseRagdollController()
end

local lastSquishMs = 0

-- Vanilla wheel squish (VehicleRunOverBody); crawl is under the 10 km/h Java gate.
function CrawlerDozer.playCrushSquish(x, y, z)
	local sm = getSoundManager()
	if not sm then
		return
	end
	local now = getTimestampMs()
	if now - lastSquishMs < CrawlerDozer.CRUSH_SQUISH_INTERVAL_MS then
		return
	end
	lastSquishMs = now
	sm:PlayWorldSoundImpl(CrawlerDozer.CRUSH_SQUISH_SOUND, false, x, y, z, 0, 20, 1.0, false)
end

-- Pack fill rate: 1 zed = 1×, 2 = 1.5×, 3 = 2×, 4+ capped at 2.5×.
function CrawlerDozer.dwellFillMul(count)
	local n = tonumber(count) or 0
	if n < 1 then
		return 0
	end
	local mul = 1 + CrawlerDozer.DWELL_COUNT_MUL * (n - 1)
	if mul > CrawlerDozer.DWELL_COUNT_CAP then
		return CrawlerDozer.DWELL_COUNT_CAP
	end
	return mul
end

function CrawlerDozer.dwellClearWanted(vehicle)
	if not vehicle or not CrawlerDozer.bladeUp(vehicle) then
		return false
	end
	return math.abs(CrawlerDozer.forwardKmh(vehicle)) > CrawlerDozer.DWELL_CLEAR_KMH
end

function CrawlerDozer.inDwellCab(vehicle, chr)
	if not vehicle or not chr then
		return false
	end
	return vehicle:isInArea(CrawlerDozer.DWELL_AREA, chr)
end

-- Rolling at crush speed, or jammed at 0 with the gas held (same as tree push).
function CrawlerDozer.crushWanted(vehicle)
	if not vehicle or not vehicle:isEngineRunning() then
		return false
	end
	if math.abs(CrawlerDozer.forwardKmh(vehicle)) >= CrawlerDozer.CRUSH_MIN_SPEED then
		return true
	end
	return vehicle:isGasPedalPressed()
end

local crushLocal = Vector3f.new()

-- Chassis XZ box in vehicle local space (extents + CRUSH_MARGIN).
function CrawlerDozer.inCrushFootprint(vehicle, wx, wy, wz)
	if not vehicle then
		return false
	end
	local script = vehicle:getScript()
	if not script then
		return false
	end
	local pos = vehicle:getLocalPos(wx, wy, wz, crushLocal)
	local ext = script:getExtents()
	local com = script:getCenterOfMassOffset()
	local m = CrawlerDozer.CRUSH_MARGIN
	local hx = ext:x() / 2 + m
	local hz = ext:z() / 2 + m
	local x = pos:x() - com:x()
	local z = pos:z() - com:z()
	return x > -hx and x < hx and z > -hz and z < hz
end

-- Strip just ahead of the chassis front (same width as crush footprint).
function CrawlerDozer.inNoseStrip(vehicle, wx, wy, wz)
	if not vehicle then
		return false
	end
	local script = vehicle:getScript()
	if not script then
		return false
	end
	local pos = vehicle:getLocalPos(wx, wy, wz, crushLocal)
	local ext = script:getExtents()
	local com = script:getCenterOfMassOffset()
	local m = CrawlerDozer.CRUSH_MARGIN
	local hx = ext:x() / 2 + m
	local front = ext:z() / 2 + m
	local x = pos:x() - com:x()
	local z = pos:z() - com:z()
	return x > -hx and x < hx and z >= front and z <= front + CrawlerDozer.CRUSH_NOSE_DEPTH
end

-- Kill / soften when under hull, or in the nose strip while blade is up.
function CrawlerDozer.inCrushOrNose(vehicle, wx, wy, wz)
	if CrawlerDozer.inCrushFootprint(vehicle, wx, wy, wz) then
		return true
	end
	return CrawlerDozer.bladeUp(vehicle) and CrawlerDozer.inNoseStrip(vehicle, wx, wy, wz)
end

-- Separate scratches: fairlead + hitch must not share a Vector3f (aliasing
-- made hookWinch measure a bogus ~19-tile wrapped path and reject the hook).
local winchFairleadScratch = Vector3f.new()
local winchHitchScratch = Vector3f.new()

function CrawlerDozer.playerWinchId(player)
	if not player then
		return nil
	end
	if player.getOnlineID then
		local oid = player:getOnlineID()
		if oid ~= nil and oid ~= -1 then
			return oid
		end
	end
	return player:getPlayerNum()
end

function CrawlerDozer.winchMod(vehicle)
	if not vehicle then
		return nil
	end
	local data = vehicle:getModData()
	if not data.winch then
		data.winch = {
			state = CrawlerDozer.WINCH_STATE_STOWED,
		}
	end
	return data.winch
end

function CrawlerDozer.winchState(vehicle)
	local w = CrawlerDozer.winchMod(vehicle)
	if not w or not w.state then
		return CrawlerDozer.WINCH_STATE_STOWED
	end
	return w.state
end

function CrawlerDozer.winchFairleadWorld(vehicle, out)
	out = out or winchFairleadScratch
	if not vehicle then
		return nil
	end
	-- Lock XY to the drawbar hitch; only lift into the winch throat (avoids iso ROPS overlap).
	local pos = vehicle:getAttachmentWorldPos("trailer", out)
	if pos then
		pos:set(pos:x(), pos:y(), pos:z() + (CrawlerDozer.WINCH_FAIRLEAD_ABOVE_TRAILER or 0.12))
		return pos
	end
	pos = vehicle:getAttachmentWorldPos(CrawlerDozer.WINCH_ATTACHMENT, out)
	if pos then
		return pos
	end
	return vehicle:getWorldPos(0, 0.18, -0.91, out)
end

function CrawlerDozer.winchDistXY(ax, ay, bx, by)
	local dx = ax - bx
	local dy = ay - by
	return math.sqrt(dx * dx + dy * dy)
end

local winchLocalA = Vector3f.new()
local winchLocalB = Vector3f.new()
local winchWorldTmp = Vector3f.new()

-- Route the winch cable from the rear fairlead around the dozer's horizontal hull footprint
-- so it bends around rear/front corners instead of cutting through the cab/tracks.
-- Returns: pts ({ { x, y, z, lx, ly, lz }, ... }), totalXYDist, wrapSide (1 | -1 | nil).
function CrawlerDozer.winchCablePath(vehicle, fair, ex, ey, ez, prevSide)
	if not vehicle or not fair then
		return nil, 0, nil
	end
	local fx, fy, fz = fair:x(), fair:y(), fair:z()
	local baseZ = vehicle:getZ() or 0
	local endZ = ez or baseZ

	local fLoc = vehicle:getLocalPos(fx, fy, 0, winchLocalA)
	local eLoc = vehicle:getLocalPos(ex, ey, 0, winchLocalB)
	local flx, flz = fLoc:x(), fLoc:z()
	local elx, elz = eLoc:x(), eLoc:z()

	local hx = CrawlerDozer.WINCH_WRAP_HX
	local zRear = CrawlerDozer.WINCH_WRAP_Z_REAR
	local zFront = CrawlerDozer.WINCH_WRAP_Z_FRONT
	local hyst = CrawlerDozer.WINCH_WRAP_HYSTERESIS

	local side
	if elz > zFront and prevSide and math.abs(elx) < hyst then
		side = prevSide
	else
		side = elx >= 0 and 1 or -1
	end

	local ax = side * elx
	-- Test whether the straight segment fairlead -> end cuts inside the rear corner (side * hx, zRear).
	-- In mirrored coordinates (ax >= 0 on the chosen side), positive cross means end is forward of the corner ray.
	local cross = (hx - side * flx) * (elz - flz) - (zRear - flz) * (ax - side * flx)
	local needRear = cross > 0
	local needFront = needRear and elz > zFront and ax < hx

	local pts = {
		{ x = fx, y = fy, z = fz, lx = flx, ly = fz - baseZ, lz = flz },
	}
	local usedSide = nil
	if needRear then
		usedSide = side
		local rx = side * hx
		local rw = vehicle:getWorldPos(rx, 0, zRear, winchWorldTmp)
		pts[#pts + 1] = { x = rw:x(), y = rw:y(), z = fz, lx = rx, ly = 0, lz = zRear }
		if needFront then
			local fw = vehicle:getWorldPos(rx, 0, zFront, winchWorldTmp)
			pts[#pts + 1] = { x = fw:x(), y = fw:y(), z = fz, lx = rx, ly = 0, lz = zFront }
		end
	end
	pts[#pts + 1] = { x = ex, y = ey, z = endZ, lx = elx, ly = endZ - baseZ, lz = elz }

	-- Compute cumulative XY length and interpolate world Z smoothly along the wrapped path.
	local totalLen = 0
	local cum = { 0 }
	for i = 2, #pts do
		local seg = CrawlerDozer.winchDistXY(pts[i - 1].x, pts[i - 1].y, pts[i].x, pts[i].y)
		totalLen = totalLen + seg
		cum[i] = totalLen
	end
	if totalLen > 0.001 then
		for i = 2, #pts - 1 do
			local frac = cum[i] / totalLen
			local wz = fz + (endZ - fz) * frac
			pts[i].z = wz
			pts[i].ly = wz - baseZ
		end
	else
		for i = 2, #pts - 1 do
			pts[i].z = fz
			pts[i].ly = fz - baseZ
		end
	end
	return pts, totalLen, usedSide
end

function CrawlerDozer.winchCableDist(vehicle, fair, ex, ey)
	local _, totalLen = CrawlerDozer.winchCablePath(vehicle, fair, ex, ey, fair and fair:z() or 0)
	return totalLen
end

function CrawlerDozer.winchDistToPlayer(vehicle, player)
	local pos = CrawlerDozer.winchFairleadWorld(vehicle)
	if not pos or not player then
		return 999
	end
	return CrawlerDozer.winchDistXY(pos:x(), pos:y(), player:getX(), player:getY())
end

function CrawlerDozer.winchBestHitch(vehicle, fromX, fromY)
	if not vehicle or not vehicle.getAttachmentWorldPos then
		return nil, 999
	end
	local bestName, bestD
	local names = { "trailer", "trailerfront" }
	for i = 1, #names do
		local name = names[i]
		local pos = vehicle:getAttachmentWorldPos(name, winchHitchScratch)
		if pos then
			local d = CrawlerDozer.winchDistXY(pos:x(), pos:y(), fromX, fromY)
			if not bestD or d < bestD then
				bestName = name
				bestD = d
			end
		end
	end
	return bestName, bestD or 999
end

function CrawlerDozer.findCarryingDozer(player)
	if not player then
		return nil
	end
	local pid = CrawlerDozer.playerWinchId(player)
	local cell = player:getCell()
	if not cell then
		return nil
	end
	local vehicles = cell:getVehicles()
	if not vehicles then
		return nil
	end
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) and CrawlerDozer.winchState(vehicle) == CrawlerDozer.WINCH_STATE_CARRYING then
			local w = CrawlerDozer.winchMod(vehicle)
			if w and w.carrierId == pid then
				return vehicle
			end
		end
	end
	return nil
end

function CrawlerDozer.findHookedDozerForTarget(target)
	if not target then
		return nil
	end
	local tid = target:getId()
	local cell = getCell()
	if target.getCell then
		cell = target:getCell() or cell
	end
	if not cell then
		return nil
	end
	local vehicles = cell:getVehicles()
	if not vehicles then
		return nil
	end
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) and CrawlerDozer.winchState(vehicle) == CrawlerDozer.WINCH_STATE_HOOKED then
			local w = CrawlerDozer.winchMod(vehicle)
			if w and w.targetVehicleId == tid then
				return vehicle
			end
		end
	end
	return nil
end

function CrawlerDozer.clearWinchState(vehicle)
	local w = CrawlerDozer.winchMod(vehicle)
	if not w then
		return
	end
	w.state = CrawlerDozer.WINCH_STATE_STOWED
	w.carrierId = nil
	w.targetVehicleId = nil
	w.targetAttachment = nil
	w.cableLength = nil
	w.reeling = false
end
