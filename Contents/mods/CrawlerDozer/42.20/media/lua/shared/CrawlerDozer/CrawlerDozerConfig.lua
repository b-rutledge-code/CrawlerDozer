-- Shared gates for the dozer blade. Same numbers on the driver and the authority.

CrawlerDozer = CrawlerDozer or {}

CrawlerDozer.SCRIPT = "CrawlerDozer"
CrawlerDozer.MODULE = "CrawlerDozer"
CrawlerDozer.BLADE_KEY_RAISE = "Raise Dozer Blade"
CrawlerDozer.BLADE_KEY_LOWER = "Lower Dozer Blade"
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
-- Rest models (immutable script transforms). BLADE_MODEL is Ground.
CrawlerDozer.BLADE_MODEL = "Default"
CrawlerDozer.BLADE_MODEL_UP = "PoseUp"
CrawlerDozer.BLADE_MODEL_DIG = "PoseDig"
CrawlerDozer.BLADE_REST_MODELS = {
	CrawlerDozer.BLADE_MODEL_UP,
	CrawlerDozer.BLADE_MODEL,
	CrawlerDozer.BLADE_MODEL_DIG,
}
CrawlerDozer.BLADE_POOL_SIZE = 32
CrawlerDozer.BLADE_POOL_MODELS = {}
for i = 1, CrawlerDozer.BLADE_POOL_SIZE do
	CrawlerDozer.BLADE_POOL_MODELS[i] = string.format("Blade%02d", i)
end
CrawlerDozer.BLADE_ALL_MODELS = {}
for _, modelId in ipairs(CrawlerDozer.BLADE_REST_MODELS) do
	CrawlerDozer.BLADE_ALL_MODELS[#CrawlerDozer.BLADE_ALL_MODELS + 1] = modelId
end
for _, modelId in ipairs(CrawlerDozer.BLADE_POOL_MODELS) do
	CrawlerDozer.BLADE_ALL_MODELS[#CrawlerDozer.BLADE_ALL_MODELS + 1] = modelId
end
-- Low → high ladder for raise/lower (no wrap).
CrawlerDozer.BLADE_LADDER = {
	CrawlerDozer.BLADE_HEIGHT_DIG,
	CrawlerDozer.BLADE_HEIGHT_GROUND,
	CrawlerDozer.BLADE_HEIGHT_UP,
}
CrawlerDozer.DIRT_SPRITE = "blends_natural_01_64"
CrawlerDozer.DIRT_TYPE = "dirt"
-- Forward km/h band for tree push. Jam at 0 still locks when gas is held on a trunk.
CrawlerDozer.KNOCK_SPEED_MIN = 0
CrawlerDozer.KNOCK_SPEED_MAX = 5
-- Push hold scales with IsoTree:getSize() (1–8): size * this, floored by PUSH_MS_MIN.
CrawlerDozer.PUSH_MS_PER_SIZE = 500
CrawlerDozer.PUSH_MS_MIN = 1000
-- Tip-over / fall SFX reference: masters bake the ground impact at this offset.
-- Live tip-over and loot delay use fallMsForSize; pitch = FALL_MS_REF / fallMs.
CrawlerDozer.FALL_MS_REF = 1200
CrawlerDozer.FALL_MS_MIN = 700
CrawlerDozer.FALL_MS_PER_SIZE_STEP = 186
-- After tip hits ground at fallMs: bounce + fade as a fraction of fallMs.
-- Sound pitch and loot stay on fallMs (impact); settle is visual only.
CrawlerDozer.FALL_SETTLE_FRAC = 0.35
CrawlerDozer.FALL_BOUNCE_RAD = 0.12
CrawlerDozer.FALL_FADE_START = 0.25
-- applyImpulseFromHitPlant mul. Velocity * this * mass, opposed, once per tick
-- while the push is held so crawl speed bleeds and the gas has to stay down.
CrawlerDozer.PUSH_IMPULSE = 0.03
-- Trunk push track slip: belts and track rumble run at this rate while the hull is jammed.
CrawlerDozer.PUSH_SLIP_KMH = 3.5
-- Slip stamp lifetime; the driver refreshes it every pushing tick.
CrawlerDozer.PUSH_SLIP_HOLD_MS = 250
-- Trunk push hull shudder: rocking couple (mass mul, applyImpulseGeneric) lifting
-- alternating front corners, one kick every PUSH_SHUDDER_MS plus 0..PUSH_SHUDDER_JITTER_MS.
CrawlerDozer.PUSH_SHUDDER_KICK = 0.6
CrawlerDozer.PUSH_SHUDDER_MS = 130
CrawlerDozer.PUSH_SHUDDER_JITTER_MS = 90
-- Kick point in tiles from the hull center: forward, and sideways toward the kicked track.
CrawlerDozer.PUSH_SHUDDER_NOSE = 0.9
CrawlerDozer.PUSH_SHUDDER_SIDE = 0.45
-- Dirt scrape while rolling forward. Separate from the knock band.
CrawlerDozer.SCRAPE_MIN_SPEED = 0.8
-- Server drops a push when the driver's updates stop arriving.
CrawlerDozer.PUSH_GAP_MS = 2000
-- Active push continuity: blade stays near the locked trunk while driving forward.
CrawlerDozer.PUSH_CONTACT_HALF = 0.85
CrawlerDozer.PUSH_CONTACT_SERVER_HALF = 1.35
-- Blade tip must be this close to the fence edge/center before smash (world units).
CrawlerDozer.FENCE_CONTACT_HALF = 0.75
-- Bullet speed is |linear velocity| signed by forward travel, so a jammed hull that
-- rocks under the push shudder reads about +/-1.3 km/h. The band clears that swing.
CrawlerDozer.PUSH_REVERSE_KMH = -2.5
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
-- Blade up: nose strip ahead of chassis front (local Z past forward half-extent).
-- Blade attachment sits past extents (script z 1.20 * model.scale 1.82 ≈ 2.18 world);
-- depth covers chassis front → past blade tip.
CrawlerDozer.CRUSH_NOSE_DEPTH = 1.4
CrawlerDozer.CRUSH_SCAN_NOSE = 4

-- Blade Ground/Dig living plow (vehicle-local XZ, same space as getLocalPos / WINCH_WRAP_*).
CrawlerDozer.BLADE_PLOW_HX = 1.05
CrawlerDozer.BLADE_PLOW_Z_FRONT = 2.05
CrawlerDozer.BLADE_PLOW_RADIUS = 0.25
CrawlerDozer.BLADE_PLOW_REVERSE_KMH = -0.2
CrawlerDozer.BLADE_PLOW_REMOTE_MS = 100
-- Lateral peel per tick toward the nearer blade corner (~1.8 tiles/s at 60 Hz).
CrawlerDozer.BLADE_PLOW_SPILL_STEP = 0.03
-- Re-trigger stagger / path interrupt at most this often while surfing the blade.
CrawlerDozer.BLADE_PLOW_STAGGER_MS = 900
CrawlerDozer.BLADE_PLOW_STAGGER_MOD = "crawlerDozerPlowStaggerAt"
-- Corpses only plow while rolling forward (or jammed forward with gas).
CrawlerDozer.BLADE_CORPSE_PLOW_MIN_KMH = 0.2
-- Blade vehicle lift: Ground face contact → raise tips the car's near end.
-- Local XZ strip; Z covers chassis front through a sedan half-length past tip.
CrawlerDozer.BLADE_LIFT_HX = 1.6
-- Long enough for dump-truck COM when the tip is under the rear overhang.
CrawlerDozer.BLADE_LIFT_Z_MAX = 7.0
-- Tip-to-center fallback; long trucks use tip-vs-chassis below.
CrawlerDozer.BLADE_LIFT_TIP_DIST = 3.5
-- How far past front/rear bumper the tip still counts as against that vehicle.
CrawlerDozer.BLADE_LIFT_BUMPER = 1.0
-- Allow a crawl under the bumper before raise; faster aborts lift/unstick.
CrawlerDozer.BLADE_LIFT_MAX_KMH = 10.0
-- Tip rise over Ground→Up (meters). Matches ~0.9 m Up pose tip rise.
CrawlerDozer.BLADE_LIFT_TIP_RISE_M = 0.9
-- Pitch couple / under-blade jack via applyImpulseGeneric (engine *30).
-- Lua strength is mass mul, same units as PUSH_SHUDDER_KICK (0.6).
-- Tip under chassis: pure up jack closed-loop on getUpVectorDot (tires win soft couples).
-- Face contact only: far-side couple. Rate-limit — every-frame CAP~1 flips sedans.
CrawlerDozer.BLADE_LIFT_MS = 40
CrawlerDozer.BLADE_LIFT_GAIN = 12.0
CrawlerDozer.BLADE_LIFT_CAP = 0.85
CrawlerDozer.BLADE_LIFT_DESIRED_UP = 0.2
CrawlerDozer.BLADE_LIFT_DOWN_FRAC = 0.9
CrawlerDozer.BLADE_LIFT_DOWN_BACK = 2.0
CrawlerDozer.BLADE_LIFT_PITCH_ONLY = 0.25
-- Tip world Z ≤ vehicle floor + this counts as under the rocker/chassis.
CrawlerDozer.BLADE_LIFT_UNDER_Z = 0.7
-- Under-blade tip: closed-loop couple (not pure up — pure up launches the rear).
CrawlerDozer.BLADE_LIFT_CAP_UNDER = 1.05
-- Soft tip — stop around ~22° from upright (cos 22° ≈ 0.927).
CrawlerDozer.BLADE_LIFT_TIP_DOT_MIN = 0.93
-- Abort upward punches once rising/falling too fast (stops launch + bounce re-fire).
CrawlerDozer.BLADE_LIFT_VUP_MAX = 0.35
CrawlerDozer.BLADE_LIFT_VUP_FALL = -0.06
-- Horizontal unstick while tip is under/against (Bullet nests the hulls otherwise).
-- Only while not raising — sep + jack together pops the rear.
CrawlerDozer.BLADE_LIFT_SEP = 0.22
CrawlerDozer.BLADE_LIFT_SEP_DOZER = 0.14
-- Shared proximity scan radius (covers crush nose + cab dwell).
CrawlerDozer.PROX_SCAN = 4
-- Shared corpse scan refresh (BladePush / ZombieCrush read live positions between scans).
CrawlerDozer.CORPSE_SCAN_MS = 100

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
-- One-shot on breach enter: IncreasePanic(N) → vanilla HeartBeat volume = panic/100.
CrawlerDozer.DWELL_BREACH_PANIC = 20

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
-- Self-recovery world anchors: size 4+ trees and ore boulders (isOres).
CrawlerDozer.WINCH_TREE_MIN_SIZE = 4
CrawlerDozer.WINCH_TREE_Z_OFFSET = 0.30
CrawlerDozer.WINCH_BOULDER_Z_OFFSET = 0.20
CrawlerDozer.WINCH_TREE_CLEARANCE = 1.0
CrawlerDozer.WINCH_TREE_FINISH_MARGIN = 0.75
CrawlerDozer.WINCH_TREE_MIN_CABLE = 0.3
CrawlerDozer.WINCH_SELF_PULL_SPEED = 1.35
CrawlerDozer.WINCH_SELF_REEL_SPEED = 0.95
CrawlerDozer.WINCH_SELF_PULL_GAIN = 55.0
CrawlerDozer.WINCH_SELF_PULL_MAX = 48.0
-- Self-reel: yaw rear toward the anchor until aligned, then center haul.
-- Haul + align pivot both use applyImpulseGeneric (*30 Bullet). Mild post-align yaw uses DozerImpulse.
CrawlerDozer.WINCH_SELF_BREAKAWAY = 100.0
CrawlerDozer.WINCH_SELF_GENERIC_CRAWL = 3.2
CrawlerDozer.WINCH_SELF_YAW_FORCE = 6.0
CrawlerDozer.WINCH_SELF_FINISH_DAMP = 14.0
CrawlerDozer.WINCH_SELF_YAW_LEVER = 0.30
-- Rear-face align: -forward·(fair→anchor) must reach this before haul (1 = rear on cable).
CrawlerDozer.WINCH_SELF_ALIGN_DOT = 0.95
-- Also require cable nearly on the centerline before haul (lat = |forward×u|).
CrawlerDozer.WINCH_SELF_ALIGN_LAT = 0.18
-- Align pivot couple: mass mul on each nose/tail applyImpulseGeneric (scales with misalign).
CrawlerDozer.WINCH_SELF_ALIGN_YAW = 40.0
-- Nose/tail lever for the align couple (tiles from center along forward).
CrawlerDozer.WINCH_SELF_ALIGN_LEVER = 0.85
-- Soften align once lateral slide (tiles/s) is already building.
CrawlerDozer.WINCH_SELF_ALIGN_LAT_SOFT = 0.35
CrawlerDozer.WINCH_SELF_ALIGN_LAT_CUT = 1.4
CrawlerDozer.WINCH_TREE_SHUDDER_MS = 900
CrawlerDozer.WINCH_TREE_CHECK_MS = 1000
-- Security-screen rip targets (MetalBars + makeWindowInvincible): smash glass, then reel grate off.
-- Hook dead-center on the panel; Z ≈ ⅔ up visible MetalBars (iso; ≥0.70 read as top rail).
CrawlerDozer.WINCH_SCREEN_Z_OFFSET = 0.50
CrawlerDozer.WINCH_SCREEN_RIP_SEC = 2.5
-- Strain audio while reeling (no in-frame grate shake).
CrawlerDozer.WINCH_SCREEN_STRAIN_MS = 950
CrawlerDozer.WINCH_SCREEN_STRAIN_SOUND = "ZombieThumpMetalPoleGate"
CrawlerDozer.WINCH_SCREEN_SHAKE_HOLD_MS = 120
CrawlerDozer.WINCH_SCREEN_SHAKE_PX = 2
-- Driver-local bust-out overlay after the tile leaves (same pattern as tree fall).
CrawlerDozer.WINCH_SCREEN_FLY_MS = 700
CrawlerDozer.WINCH_SCREEN_LAND_FRAC = 0.55
CrawlerDozer.WINCH_SCREEN_FADE_FRAC = 0.75
CrawlerDozer.WINCH_SCREEN_BREAK_NOISE_RADIUS = 45
-- Garage-door rip targets (closed multi-tile IsoDoor / IsoThumpable): hook bottom center, reel off.
CrawlerDozer.WINCH_GARAGE_Z_OFFSET = 0.05
CrawlerDozer.WINCH_GARAGE_RIP_SEC = 3.5
CrawlerDozer.WINCH_GARAGE_STRAIN_MS = 950
CrawlerDozer.WINCH_GARAGE_BREAK_NOISE_RADIUS = 45

-- Custom vehicle audio (file clips + Lua gain/pitch).
CrawlerDozer.SOUND_ENGINE_LOOP = "CrawlerDozerEngineLoop"
CrawlerDozer.SOUND_TRACK_LOOP = "CrawlerDozerTrackLoop"
CrawlerDozer.SOUND_DIRT_SCRAPE = "CrawlerDozerDirtScrapeLoop"
CrawlerDozer.SOUND_WINCH_LOOP = "CrawlerDozerWinchLoop"
CrawlerDozer.SOUND_BLADE_RAISE = "CrawlerDozerBladeRaise"
CrawlerDozer.SOUND_BLADE_LOWER = "CrawlerDozerBladeLower"
CrawlerDozer.SOUND_TREE_CREAK = "CrawlerDozerTreeCreak"
CrawlerDozer.SOUND_TREE_SHAKE = "CrawlerDozerTreeShake"
CrawlerDozer.SOUND_WOOD_SNAP = "CrawlerDozerWoodSnap"
-- Tip-over clips (VNK / Mark Hall); each knock picks one at random.
CrawlerDozer.SOUND_TREE_FALL_01 = "CrawlerDozerTreeFall01"
CrawlerDozer.SOUND_TREE_FALL_02 = "CrawlerDozerTreeFall02"
CrawlerDozer.SOUND_TREE_FALL_VOL = 1.0
-- Diesel loop: RPM maps getEngineSpeed() 0..7000 into pitch/volume.
CrawlerDozer.SOUND_ENGINE_RPM_MAX = 7000
CrawlerDozer.SOUND_ENGINE_PITCH_IDLE = 0.88
CrawlerDozer.SOUND_ENGINE_PITCH_PEAK = 1.22
CrawlerDozer.SOUND_ENGINE_VOL_IDLE = 0.65
CrawlerDozer.SOUND_ENGINE_VOL_PEAK = 0.85
-- Track loop: starts at TRACK_START_KMH, hysteresis release below TRACK_STOP_KMH.
CrawlerDozer.SOUND_TRACK_START_KMH = 0.3
CrawlerDozer.SOUND_TRACK_STOP_KMH = 0.25
CrawlerDozer.SOUND_TRACK_PITCH_MIN = 0.82
CrawlerDozer.SOUND_TRACK_PITCH_MAX = 1.18
CrawlerDozer.SOUND_TRACK_VOL_MIN = 0.45
CrawlerDozer.SOUND_TRACK_VOL_MAX = 0.90
CrawlerDozer.SOUND_TRACK_VOL_FULL_KMH = 3.5
-- Surface grit under the track rumble (vanilla VehicleRoadMaterial → 4 buckets).
CrawlerDozer.SOUND_SURFACE_HARD = "CrawlerDozerSurfaceHard"
CrawlerDozer.SOUND_SURFACE_GRAVEL = "CrawlerDozerSurfaceGravel"
CrawlerDozer.SOUND_SURFACE_SOFT = "CrawlerDozerSurfaceSoft"
CrawlerDozer.SOUND_SURFACE_WET = "CrawlerDozerSurfaceWet"
CrawlerDozer.SOUND_SURFACE_VOL = 0.80
-- Per-bucket mul on top of SOUND_SURFACE_VOL (wet HF sits out front; duck in Lua).
CrawlerDozer.SOUND_SURFACE_BUCKET_VOL = {
	hard = 1.0,
	gravel = 0.30,
	soft = 0.30,
	wet = 0.30,
}
CrawlerDozer.SOUND_SURFACE_HOLD_MS = 200
CrawlerDozer.SOUND_SURFACE_BUCKET = {
	Concrete = "hard",
	Wood = "hard",
	Railroad = "hard",
	Carpet = "hard",
	Gravel = "gravel",
	Dirt = "soft",
	Sand = "soft",
	Grass = "soft",
	Puddle = "wet",
	Snow = "wet",
}
CrawlerDozer.SOUND_SURFACE_BY_BUCKET = {
	hard = CrawlerDozer.SOUND_SURFACE_HARD,
	gravel = CrawlerDozer.SOUND_SURFACE_GRAVEL,
	soft = CrawlerDozer.SOUND_SURFACE_SOFT,
	wet = CrawlerDozer.SOUND_SURFACE_WET,
}
CrawlerDozer.SOUND_SCRAPE_VOL = 0.75
CrawlerDozer.SOUND_WINCH_VOL = 0.80
CrawlerDozer.SOUND_BLADE_VOL = 0.90
-- Tree push one-shots while locked on a trunk.
CrawlerDozer.SOUND_TREE_SHAKE_MS = 2200
CrawlerDozer.SOUND_TREE_CREAK_MS = 1500
CrawlerDozer.SOUND_WOOD_SNAP_FRAC = 0.75

local function soundStartsWith(s, prefix)
	return type(s) == "string" and string.sub(s, 1, #prefix) == prefix
end

local function soundEndsWith(s, suffix)
	return type(s) == "string" and #s >= #suffix and string.sub(s, -#suffix) == suffix
end

-- Floor material matching vanilla ParameterVehicleRoadMaterial (sprite / snow / puddle).
function CrawlerDozer.roadMaterial(vehicle)
	if not vehicle then
		return "Concrete"
	end
	local square = vehicle:getCurrentSquare()
	if not square then
		return "Concrete"
	end
	local cell = square:getCell()
	if cell and cell.gridSquareIsSnow and cell:gridSquareIsSnow(square:getX(), square:getY(), square:getZ()) then
		return "Snow"
	end

	local floor = nil
	local objects = square:getObjects()
	if objects then
		for i = 0, objects:size() - 1 do
			local obj = objects:get(i)
			local sprite = obj and obj:getSprite()
			if sprite then
				local props = sprite:getProperties()
				if not floor and props and props:has(IsoFlagType.solidfloor) then
					floor = obj
				end
				local name = sprite:getName()
				if name and (soundStartsWith(name, "industry_railroad_") or string.find(name, "industry_railroad_", 1, true)) then
					return "Railroad"
				end
			end
		end
	end

	if floor and floor:getSprite() and floor:getSprite():getName() then
		local floorName = floor:getSprite():getName()
		if soundEndsWith(floorName, "blends_natural_01_5")
			or soundEndsWith(floorName, "blends_natural_01_6")
			or soundEndsWith(floorName, "blends_natural_01_7")
			or soundEndsWith(floorName, "blends_natural_01_0")
		then
			return "Sand"
		elseif soundEndsWith(floorName, "blends_natural_01_64")
			or soundEndsWith(floorName, "blends_natural_01_69")
			or soundEndsWith(floorName, "blends_natural_01_70")
			or soundEndsWith(floorName, "blends_natural_01_71")
		then
			return "Dirt"
		elseif soundStartsWith(floorName, "blends_natural_01") or string.find(floorName, "blends_natural_01", 1, true) then
			return "Grass"
		elseif soundEndsWith(floorName, "blends_street_01_48")
			or soundEndsWith(floorName, "blends_street_01_53")
			or soundEndsWith(floorName, "blends_street_01_54")
			or soundEndsWith(floorName, "blends_street_01_55")
		then
			return "Gravel"
		elseif soundStartsWith(floorName, "floors_interior_tilesandwood_01_")
			or string.find(floorName, "floors_interior_tilesandwood_01_", 1, true)
		then
			local index = tonumber(string.match(floorName, "floors_interior_tilesandwood_01_(%d+)"))
			if index and index > 40 and index < 48 then
				return "Wood"
			end
			return "Concrete"
		elseif soundStartsWith(floorName, "carpentry_02_") or string.find(floorName, "carpentry_02_", 1, true) then
			return "Wood"
		elseif string.find(floorName, "interior_carpet_", 1, true) then
			return "Carpet"
		else
			local puddles = square:getPuddlesInGround() or 0
			if puddles > 0.1 then
				return "Puddle"
			end
			return "Concrete"
		end
	end

	return "Concrete"
end

function CrawlerDozer.surfaceBucket(vehicle)
	local mat = CrawlerDozer.roadMaterial(vehicle)
	return CrawlerDozer.SOUND_SURFACE_BUCKET[mat] or "hard"
end

function CrawlerDozer.surfaceSoundName(bucket)
	return CrawlerDozer.SOUND_SURFACE_BY_BUCKET[bucket or "hard"] or CrawlerDozer.SOUND_SURFACE_HARD
end

function CrawlerDozer.isDozer(vehicle)
	return vehicle and vehicle:getScript() and vehicle:getScript():getName() == CrawlerDozer.SCRIPT
end

function CrawlerDozer.vehicleId(vehicle)
	if vehicle and vehicle.getId then
		return vehicle:getId()
	end
	return tostring(vehicle)
end

-- SP calls Server[command] locally; MP sends the same command to authority.
function CrawlerDozer.sendClientAuth(command, args)
	local player = getPlayer()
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

function CrawlerDozer.treeOnSquare(sq)
	if not sq then
		return nil
	end
	if sq.getTree then
		local tree = sq:getTree()
		if tree then
			return tree
		end
	end
	local objs = sq:getObjects()
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if instanceof(obj, "IsoTree") then
			return obj
		end
	end
	return nil
end

function CrawlerDozer.gearNumber(vehicle)
	if vehicle and vehicle.getTransmissionNumber then
		return vehicle:getTransmissionNumber() or 0
	end
	return 0
end

local treePushBladeScratch = Vector3f.new()

-- Active tree push stays valid while dig blade, forward gear band, and blade near trunk.
-- contactHalf differs client (PUSH_CONTACT_HALF) vs server (PUSH_CONTACT_SERVER_HALF).
function CrawlerDozer.treePushStillValid(vehicle, x, y, contactHalf, bladePos)
	if not vehicle or x == nil or y == nil then
		return false
	end
	if not CrawlerDozer.bladeDig(vehicle) or not vehicle:isEngineRunning() then
		return false
	end
	if CrawlerDozer.gearNumber(vehicle) < 0 then
		return false
	end
	local speed = CrawlerDozer.forwardKmh(vehicle)
	if speed < CrawlerDozer.PUSH_REVERSE_KMH or speed > CrawlerDozer.KNOCK_SPEED_MAX then
		return false
	end
	local blade = bladePos
	if not blade then
		blade = vehicle:getAttachmentWorldPos("blade", treePushBladeScratch)
	end
	if not blade then
		return false
	end
	return CrawlerDozer.bladeNearTrunk(blade, x, y, contactHalf)
end

function CrawlerDozer.bladeAngleForHeight(height)
	if height == CrawlerDozer.BLADE_HEIGHT_DIG then
		return CrawlerDozer.BLADE_ANGLE_DIG
	elseif height == CrawlerDozer.BLADE_HEIGHT_GROUND then
		return CrawlerDozer.BLADE_ANGLE_GROUND
	end
	return CrawlerDozer.BLADE_ANGLE_UP
end

function CrawlerDozer.bladeModelForHeight(height)
	if height == CrawlerDozer.BLADE_HEIGHT_DIG then
		return CrawlerDozer.BLADE_MODEL_DIG
	elseif height == CrawlerDozer.BLADE_HEIGHT_GROUND then
		return CrawlerDozer.BLADE_MODEL
	end
	return CrawlerDozer.BLADE_MODEL_UP
end

function CrawlerDozer.normalizeBladeHeight(height)
	if height == CrawlerDozer.BLADE_HEIGHT_UP
		or height == CrawlerDozer.BLADE_HEIGHT_GROUND
		or height == CrawlerDozer.BLADE_HEIGHT_DIG then
		return height
	end
	return nil
end

-- Authority pose: modData.bladeHeight = up | ground | dig.
function CrawlerDozer.bladeHeight(vehicle)
	local data = vehicle and vehicle:getModData()
	if not data then
		return CrawlerDozer.BLADE_HEIGHT_UP
	end
	local height = CrawlerDozer.normalizeBladeHeight(data.bladeHeight)
	if height then
		return height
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
	data.bladeDown = nil
end

-- One step up Dig→Ground→Up; nil at Up.
function CrawlerDozer.raisedBladeHeight(height)
	local cur = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	local ladder = CrawlerDozer.BLADE_LADDER
	for i = 1, #ladder do
		if ladder[i] == cur then
			return ladder[i + 1]
		end
	end
	return nil
end

-- One step down Up→Ground→Dig; nil at Dig.
function CrawlerDozer.loweredBladeHeight(height)
	local cur = CrawlerDozer.normalizeBladeHeight(height) or CrawlerDozer.BLADE_HEIGHT_UP
	local ladder = CrawlerDozer.BLADE_LADDER
	for i = 1, #ladder do
		if ladder[i] == cur then
			if i <= 1 then
				return nil
			end
			return ladder[i - 1]
		end
	end
	return nil
end

function CrawlerDozer.bladeUp(vehicle)
	return CrawlerDozer.bladeHeight(vehicle) == CrawlerDozer.BLADE_HEIGHT_UP
end

function CrawlerDozer.bladeDig(vehicle)
	return CrawlerDozer.bladeHeight(vehicle) == CrawlerDozer.BLADE_HEIGHT_DIG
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

-- Ground or Dig mesh has reached / passed the Ground hinge angle.
function CrawlerDozer.bladePlowReady(vehicle)
	local height = CrawlerDozer.bladeHeight(vehicle)
	if height ~= CrawlerDozer.BLADE_HEIGHT_GROUND and height ~= CrawlerDozer.BLADE_HEIGHT_DIG then
		return false
	end
	local angle = CrawlerDozer.bladeAngleForHeight(height)
	if CrawlerDozer.BladeAnim and CrawlerDozer.BladeAnim.getAngle then
		angle = CrawlerDozer.BladeAnim.getAngle(vehicle) or angle
	end
	return angle >= (CrawlerDozer.BLADE_ANGLE_GROUND - 0.5)
end

-- Parked or forward with a lowered blade; reverse disengages.
function CrawlerDozer.bladePlowWanted(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return false
	end
	if not CrawlerDozer.bladePlowReady(vehicle) then
		return false
	end
	return CrawlerDozer.forwardKmh(vehicle) >= CrawlerDozer.BLADE_PLOW_REVERSE_KMH
end

local bladeLiftLocal = Vector3f.new()
local bladeLiftTip = Vector3f.new()
local bladeLiftFwd = Vector3f.new()
local bladeLiftOnOther = Vector3f.new()

-- Tip against other's chassis or just outside front/rear bumper (long trucks from the rear).
function CrawlerDozer.tipAgainstVehicle(other, tipX, tipY, tipZ)
	if not other or tipX == nil then
		return false
	end
	if CrawlerDozer.inCrushFootprint(other, tipX, tipY, tipZ) then
		return true
	end
	local script = other:getScript()
	if not script or not script.getExtents then
		return false
	end
	local pos = other:getLocalPos(tipX, tipY, tipZ, bladeLiftOnOther)
	local ext = script:getExtents()
	local com = script:getCenterOfMassOffset()
	local bumper = CrawlerDozer.BLADE_LIFT_BUMPER or 1.0
	local hx = ext:x() / 2 + 0.35
	local hz = ext:z() / 2
	local x = pos:x() - com:x()
	local z = pos:z() - com:z()
	if math.abs(x) > hx then
		return false
	end
	-- Just outside rear face, or just outside front face.
	if z >= -hz - bumper and z <= -hz + 0.5 then
		return true
	end
	if z <= hz + bumper and z >= hz - 0.5 then
		return true
	end
	return false
end

-- Unoccupied vehicle on the blade face (same floor). Tip-vs-chassis OR tip proximity OR strip.
function CrawlerDozer.inBladeLiftZone(dozer, other)
	if not dozer or not other or other == dozer then
		return false
	end
	if other.getDriver and other:getDriver() then
		return false
	end
	if math.floor(dozer:getZ()) ~= math.floor(other:getZ()) then
		return false
	end
	local ox, oy = other:getX(), other:getY()
	local tip = dozer:getAttachmentWorldPos("blade", bladeLiftTip)
	if tip then
		-- Primary: tip under/against this vehicle (sedan side or dump-truck rear).
		if CrawlerDozer.tipAgainstVehicle(other, tip:x(), tip:y(), tip:z()) then
			return true
		end
		local dx, dy = ox - tip:x(), oy - tip:y()
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist <= CrawlerDozer.BLADE_LIFT_TIP_DIST then
			dozer:getForwardVector(bladeLiftFwd)
			local fx, fy = bladeLiftFwd:x(), bladeLiftFwd:z()
			local flen = math.sqrt(fx * fx + fy * fy)
			if flen > 0.001 then
				fx, fy = fx / flen, fy / flen
			end
			-- Ahead of tip or slightly behind (jammed under the face).
			if dx * fx + dy * fy >= -0.75 then
				return true
			end
		end
	end
	local pos = dozer:getLocalPos(ox, oy, other:getZ(), bladeLiftLocal)
	local lx, lz = pos:x(), pos:z()
	if math.abs(lx) > CrawlerDozer.BLADE_LIFT_HX then
		return false
	end
	-- Allow deep jam: mid-chassis through past a long truck half-length.
	if lz < 0.2 or lz > CrawlerDozer.BLADE_LIFT_Z_MAX then
		return false
	end
	return true
end

-- Nearest unoccupied vehicle on the blade face, or nil.
function CrawlerDozer.findBladeLiftTarget(dozer)
	if not dozer then
		return nil
	end
	local cell = dozer.getCell and dozer:getCell() or getCell()
	if not cell then
		return nil
	end
	local vehicles = cell:getVehicles()
	if not vehicles then
		return nil
	end
	local tip = dozer:getAttachmentWorldPos("blade", bladeLiftTip)
	local best, bestDist = nil, nil
	local it = vehicles:iterator()
	while it:hasNext() do
		local other = it:next()
		if CrawlerDozer.inBladeLiftZone(dozer, other) then
			local dist
			if tip then
				local dx = other:getX() - tip:x()
				local dy = other:getY() - tip:y()
				dist = math.sqrt(dx * dx + dy * dy)
			else
				local pos = dozer:getLocalPos(other:getX(), other:getY(), other:getZ(), bladeLiftLocal)
				dist = pos:z()
			end
			if not bestDist or dist < bestDist then
				best, bestDist = other, dist
			end
		end
	end
	return best
end

-- Blade tip iso XY + contact height (attachment Z + hinge rise). Returns tipX, tipY, tipZ.
function CrawlerDozer.bladeLiftTipWorld(dozer, angle, out)
	out = out or bladeLiftTip
	local tip = dozer:getAttachmentWorldPos("blade", out)
	if not tip then
		return nil
	end
	local span = CrawlerDozer.BLADE_ANGLE_GROUND - CrawlerDozer.BLADE_ANGLE_UP
	local rise = 0
	if span > 0.001 and angle ~= nil then
		local t = (CrawlerDozer.BLADE_ANGLE_GROUND - angle) / span
		if t < 0 then
			t = 0
		elseif t > 1 then
			t = 1
		end
		rise = CrawlerDozer.BLADE_LIFT_TIP_RISE_M * t
	end
	return tip:x(), tip:y(), tip:z() + rise
end

-- Living zombie eligible for blade plow (active Bullet ragdolls stay on crush).
function CrawlerDozer.isBladePlowZombie(chr)
	if not chr or not instanceof(chr, "IsoZombie") or not chr:isAlive() then
		return false
	end
	if chr:isRagdollSimulationActive() then
		return false
	end
	return true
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

-- Corpses plow while blade ready and moving forward (or jammed with forward gas).
function CrawlerDozer.bladeCorpsePlowWanted(vehicle)
	if not CrawlerDozer.isDozer(vehicle) then
		return false
	end
	if not CrawlerDozer.bladePlowReady(vehicle) then
		return false
	end
	if CrawlerDozer.forwardKmh(vehicle) >= CrawlerDozer.BLADE_CORPSE_PLOW_MIN_KMH then
		return true
	end
	return CrawlerDozer.forwardPushing(vehicle)
end

local function squareCoordsEqual(a, b)
	if not a or not b then
		return false
	end
	return a:getX() == b:getX() and a:getY() == b:getY() and a:getZ() == b:getZ()
end

-- Relocate an IsoDeadBody; soft-transfer square when the grid cell changes.
-- No removeCorpse/addCorpse (drops diedBoneTransforms). No invalidateCorpse (atlas wipe).
-- Must dirty FBO corpse cache: renderCorpsesInWorld only walks cachedSquares_Corpses,
-- rebuilt when the chunk level is dirty — otherwise the body blinks off until something
-- else dirties the chunk. 130 = DIRTY_CORPSE|OBJECT_REMOVE; 66 = DIRTY_CORPSE|OBJECT_ADD.
-- Compare squares by x/y/z — Lua == on Java userdata is unreliable.
-- remove(body) is ArrayList.remove(Object); never remove(luaNumber) (wrong overload / freeze).
function CrawlerDozer.applyBladeCorpsePush(body, nx, ny)
	if not body or nx == nil or ny == nil then
		return false
	end
	local cell = getCell()
	if not cell then
		return false
	end
	local oz = body:getZ() or 0
	local oldSq = body:getSquare()
	local newSq = cell:getGridSquare(math.floor(nx), math.floor(ny), math.floor(oz))
	if not newSq then
		return false
	end
	body:setX(nx)
	body:setY(ny)
	if squareCoordsEqual(oldSq, newSq) then
		local statics = newSq:getStaticMovingObjects()
		if not statics:contains(body) then
			statics:add(body)
			body:invalidateRenderChunkLevel(66)
		end
		return true
	end
	if oldSq then
		body:invalidateRenderChunkLevel(130)
	end
	local newStatics = newSq:getStaticMovingObjects()
	if not newStatics:contains(body) then
		newStatics:add(body)
	end
	body:setSquare(newSq)
	body:setCurrent(newSq)
	if oldSq then
		local oldStatics = oldSq:getStaticMovingObjects()
		if oldStatics:contains(body) then
			oldStatics:remove(body)
		end
	end
	body:invalidateRenderChunkLevel(66)
	return true
end

function CrawlerDozer.bladeNearTrunk(blade, x, y, half)
	if not blade or x == nil or y == nil then
		return false
	end
	local h = half or CrawlerDozer.PUSH_CONTACT_HALF
	return math.abs(blade:x() - (x + 0.5)) <= h and math.abs(blade:y() - (y + 0.5)) <= h
end

local function clampFence(v, a, b)
	if v < a then
		return a
	end
	if v > b then
		return b
	end
	return v
end

-- True when (bladeX, bladeY) is within half of the fence edge and/or tile center.
-- Edge-only was too strict for wire: posts (center) smashed while the wire edge
-- stayed out of range when the blade sat inside the fence tile.
function CrawlerDozer.bladeNearFenceEdge(bladeX, bladeY, obj, half)
	if bladeX == nil or bladeY == nil or not obj then
		return false
	end
	local sq = obj:getSquare()
	if not sq then
		return false
	end
	local props = obj:getProperties()
	local sprite = obj:getSprite()
	local spriteProps = sprite and sprite:getProperties() or nil
	if not props then
		props = spriteProps
	end
	if not props then
		return false
	end
	local function hasFlag(flag)
		return props:has(flag) or (spriteProps and spriteProps:has(flag))
	end
	local h = half or CrawlerDozer.FENCE_CONTACT_HALF
	local limit = h * h
	local sx, sy = sq:getX(), sq:getY()
	local best = limit + 1
	local function consider(px, py)
		local dx = bladeX - px
		local dy = bladeY - py
		local d = dx * dx + dy * dy
		if d < best then
			best = d
		end
	end
	if hasFlag(IsoFlagType.collideN) or hasFlag(IsoFlagType.HoppableN) then
		consider(clampFence(bladeX, sx, sx + 1), sy)
	end
	if hasFlag(IsoFlagType.collideW) or hasFlag(IsoFlagType.HoppableW) then
		consider(sx, clampFence(bladeY, sy, sy + 1))
	end
	-- Always allow tile-center contact so wire panels match post smash range.
	consider(sx + 0.5, sy + 0.5)
	return best <= limit
end

local function clampTreeSize(size)
	local s = tonumber(size) or 4
	if s < 1 then
		return 1
	elseif s > 8 then
		return 8
	end
	return s
end

-- Hold time before knock. Size 1 = 1s, size 4 = 2s, size 8 = 4s.
function CrawlerDozer.pushMsForSize(size)
	local s = clampTreeSize(size)
	local ms = s * CrawlerDozer.PUSH_MS_PER_SIZE
	if ms < CrawlerDozer.PUSH_MS_MIN then
		return CrawlerDozer.PUSH_MS_MIN
	end
	return ms
end

-- Tip-over + SFX duration. Size 1 ≈ 700 ms, size 8 ≈ 2000 ms.
function CrawlerDozer.fallMsForSize(size)
	local s = clampTreeSize(size)
	return CrawlerDozer.FALL_MS_MIN + (s - 1) * CrawlerDozer.FALL_MS_PER_SIZE_STEP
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

-- vehicleId -> ms until which the belts slip against a jammed trunk push.
CrawlerDozer._pushSlipUntil = CrawlerDozer._pushSlipUntil or {}

function CrawlerDozer.markPushSlip(vehicle, now)
	CrawlerDozer._pushSlipUntil[vehicle:getId()] = now + CrawlerDozer.PUSH_SLIP_HOLD_MS
end

function CrawlerDozer.clearPushSlip(vehicleId)
	CrawlerDozer._pushSlipUntil[vehicleId] = nil
end

function CrawlerDozer.pushSlipping(vehicle)
	local untilMs = CrawlerDozer._pushSlipUntil[vehicle:getId()]
	return untilMs ~= nil and getTimestampMs() <= untilMs
end

-- Left/right belt rates (km/h). Positive = forward crawl visual (Fwd* bands).
-- Positive steer (left): left slows / reverses, right speeds up.
-- During a trunk push both belts turn at PUSH_SLIP_KMH or faster.
function CrawlerDozer.trackRatesKmh(vehicle)
	local speed = CrawlerDozer.forwardKmh(vehicle) or 0
	local steer = CrawlerDozer.steeringNorm(vehicle)
	local half = speed * steer * CrawlerDozer.TRACK_DIFF_FRAC
	local pivot = 0
	if math.abs(speed) < 0.5 and math.abs(steer) > 0.15 then
		pivot = CrawlerDozer.TRACK_PIVOT_KMH * steer
	end
	local left = speed - half - pivot
	local right = speed + half + pivot
	if CrawlerDozer.pushSlipping(vehicle) then
		local slip = CrawlerDozer.PUSH_SLIP_KMH
		if left < slip then
			left = slip
		end
		if right < slip then
			right = slip
		end
	end
	return left, right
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

local plowLocal = Vector3f.new()
local plowWorld = Vector3f.new()
local proxCache = { id = nil, stamp = nil, zombies = nil }

local function proxStamp()
	local core = getCore and getCore() or nil
	if core and core.getFrameCounter then
		return core:getFrameCounter()
	end
	return getTimestampMs()
end

-- Shared cell dozer list for BladeAnim / TrackAnim / Sound.
-- Present: one walk per frame (proxStamp). Empty: probe again after 500 ms.
local CELL_DOZER_EMPTY_MS = 500
local cellDozerCache = { stamp = nil, emptyUntil = nil, list = nil, hasDozers = false }

function CrawlerDozer.getCellDozers(cell)
	if not cell then
		return {}
	end
	local now = getTimestampMs()
	if cellDozerCache.list then
		if cellDozerCache.hasDozers then
			if cellDozerCache.stamp == proxStamp() then
				return cellDozerCache.list
			end
		elseif cellDozerCache.emptyUntil and now < cellDozerCache.emptyUntil then
			return cellDozerCache.list
		end
	end
	local list = {}
	local vehicles = cell:getVehicles()
	if vehicles then
		local it = vehicles:iterator()
		while it:hasNext() do
			local vehicle = it:next()
			if CrawlerDozer.isDozer(vehicle) then
				list[#list + 1] = vehicle
			end
		end
	end
	cellDozerCache.list = list
	cellDozerCache.stamp = proxStamp()
	cellDozerCache.hasDozers = #list > 0
	if cellDozerCache.hasDozers then
		cellDozerCache.emptyUntil = nil
	else
		cellDozerCache.emptyUntil = now + CELL_DOZER_EMPTY_MS
	end
	return list
end

local function squareHasStandingTree(sq)
	if not sq then
		return false
	end
	if sq.getTree then
		local tree = sq:getTree()
		if tree then
			return true
		end
	end
	local objs = sq:getObjects()
	for o = 0, objs:size() - 1 do
		if instanceof(objs:get(o), "IsoTree") then
			return true
		end
	end
	return false
end

-- True when a zombie may stand at (wx, wy, wz) from curSq without clipping walls/trees/void.
function CrawlerDozer.bladePlowTileClear(curSq, wx, wy, wz)
	local cell = getCell()
	if not cell then
		return false
	end
	local dst = cell:getGridSquare(math.floor(wx), math.floor(wy), math.floor(wz))
	if not dst or not dst:TreatAsSolidFloor() then
		return false
	end
	if squareHasStandingTree(dst) then
		return false
	end
	if curSq and curSq ~= dst and curSq.isBlockedTo and curSq:isBlockedTo(dst) then
		return false
	end
	return true
end

-- Chassis front in vehicle-local Z (getLocalPos space).
function CrawlerDozer.bladePlowChassisFront(vehicle)
	local script = vehicle and vehicle:getScript()
	if not script then
		return 0.96
	end
	local ext = script:getExtents()
	local com = script:getCenterOfMassOffset()
	return com:z() + ext:z() / 2
end

-- Local XZ blade strip ahead of the chassis (absolute getLocalPos space).
function CrawlerDozer.inBladePlowZone(vehicle, wx, wy, wz)
	if not vehicle then
		return false
	end
	local pos = vehicle:getLocalPos(wx, wy, wz or 0, plowLocal)
	local lx, lz = pos:x(), pos:z()
	local hx = CrawlerDozer.BLADE_PLOW_HX
	local zFront = CrawlerDozer.BLADE_PLOW_Z_FRONT
	local radius = CrawlerDozer.BLADE_PLOW_RADIUS
	local zRear = CrawlerDozer.bladePlowChassisFront(vehicle)
	return lx >= -hx and lx <= hx and lz >= zRear and lz <= (zFront + radius)
end

local function localToWorldXY(vehicle, lx, lz, out)
	local w = vehicle:getWorldPos(lx, 0, lz, out or plowWorld)
	return w:x(), w:y()
end

-- Corpses: hold on the blade face at current lateral position (no side peel).
-- Returns wx, wy when clear; nil when trapped / already clear of zone.
function CrawlerDozer.computeBladeCorpsePushTarget(vehicle, wx, wy, wz, curSq)
	if not vehicle or wx == nil or wy == nil then
		return nil
	end
	wz = wz or 0
	if not CrawlerDozer.inBladePlowZone(vehicle, wx, wy, wz) then
		return nil
	end
	local pos = vehicle:getLocalPos(wx, wy, wz, plowLocal)
	local lx = pos:x()
	local zFace = CrawlerDozer.BLADE_PLOW_Z_FRONT + CrawlerDozer.BLADE_PLOW_RADIUS
	local nx, ny = localToWorldXY(vehicle, lx, zFace, plowWorld)
	if CrawlerDozer.bladePlowTileClear(curSq, nx, ny, wz) then
		return nx, ny
	end
	nx, ny = localToWorldXY(vehicle, lx, CrawlerDozer.BLADE_PLOW_Z_FRONT, plowWorld)
	if CrawlerDozer.bladePlowTileClear(curSq, nx, ny, wz) then
		return nx, ny
	end
	return nil
end

-- Living: hold on the blade face and drift toward the nearer left/right corner.
-- Returns wx, wy when a clear destination exists; nil when trapped / already clear of zone.
function CrawlerDozer.computeBladePushTarget(vehicle, wx, wy, wz, curSq)
	if not vehicle or wx == nil or wy == nil then
		return nil
	end
	wz = wz or 0
	if not CrawlerDozer.inBladePlowZone(vehicle, wx, wy, wz) then
		return nil
	end
	local pos = vehicle:getLocalPos(wx, wy, wz, plowLocal)
	local lx = pos:x()
	local zFace = CrawlerDozer.BLADE_PLOW_Z_FRONT + CrawlerDozer.BLADE_PLOW_RADIUS
	local hx = CrawlerDozer.BLADE_PLOW_HX
	local radius = CrawlerDozer.BLADE_PLOW_RADIUS
	local spill = CrawlerDozer.BLADE_PLOW_SPILL_STEP
	local side = 1
	if lx < 0 then
		side = -1
	end
	local cornerX = side * (hx + radius)
	local targetX = lx + side * spill
	if (side > 0 and targetX > cornerX) or (side < 0 and targetX < cornerX) then
		targetX = cornerX
	end

	local function tryAt(tx, tz)
		local nx, ny = localToWorldXY(vehicle, tx, tz, plowWorld)
		if CrawlerDozer.bladePlowTileClear(curSq, nx, ny, wz) then
			return nx, ny
		end
		return nil
	end

	local nx, ny = tryAt(targetX, zFace)
	if nx then
		return nx, ny
	end
	-- Blocked ahead-lateral: keep walking lx toward the corner in larger steps.
	local x = lx
	local step = math.max(spill, 0.2)
	while (side > 0 and x < cornerX) or (side < 0 and x > cornerX) do
		x = x + side * step
		if (side > 0 and x > cornerX) or (side < 0 and x < cornerX) then
			x = cornerX
		end
		nx, ny = tryAt(x, zFace)
		if nx then
			return nx, ny
		end
		if x == cornerX then
			break
		end
	end
	nx, ny = tryAt(cornerX, CrawlerDozer.BLADE_PLOW_Z_FRONT)
	if nx then
		return nx, ny
	end
	return nil
end

function CrawlerDozer.applyBladePush(chr, nx, ny)
	if not chr or nx == nil or ny == nil then
		return false
	end
	if chr.getPathFindBehavior2 then
		local pf = chr:getPathFindBehavior2()
		if pf and pf.cancel then
			pf:cancel()
		end
	end
	local data = chr:getModData()
	local now = getTimestampMs()
	local last = data[CrawlerDozer.BLADE_PLOW_STAGGER_MOD]
	if not last or (now - last) >= CrawlerDozer.BLADE_PLOW_STAGGER_MS then
		data[CrawlerDozer.BLADE_PLOW_STAGGER_MOD] = now
		if chr.setStaggerBack then
			chr:setStaggerBack(true)
		end
	end
	chr:setX(nx)
	chr:setY(ny)
	if chr.setCurrentSquareFromPosition then
		chr:setCurrentSquareFromPosition(nx, ny)
	end
	return true
end

-- One neighborhood zombie scan per vehicle per frame (BladePush / CabDwell / ZombieCrush).
function CrawlerDozer.getNearbyZombies(vehicle)
	if not vehicle then
		return nil
	end
	local id = vehicle:getId()
	local stamp = proxStamp()
	if proxCache.id == id and proxCache.stamp == stamp and proxCache.zombies then
		return proxCache.zombies
	end
	local cell = getCell()
	if not cell then
		proxCache.id = id
		proxCache.stamp = stamp
		proxCache.zombies = {}
		return proxCache.zombies
	end
	local z = math.floor(vehicle:getZ())
	local cx = math.floor(vehicle:getX())
	local cy = math.floor(vehicle:getY())
	local scan = CrawlerDozer.PROX_SCAN
	local zombies = {}
	local seen = {}
	for dx = -scan, scan do
		for dy = -scan, scan do
			local sq = cell:getGridSquare(cx + dx, cy + dy, z)
			if sq then
				local moving = sq:getMovingObjects()
				for i = 0, moving:size() - 1 do
					local obj = moving:get(i)
					if instanceof(obj, "IsoZombie") then
						local oid = obj:getOnlineID()
						local key = oid
						if key == nil or key == -1 then
							key = obj
						end
						if not seen[key] then
							seen[key] = true
							table.insert(zombies, obj)
						end
					end
				end
			end
		end
	end
	proxCache.id = id
	proxCache.stamp = stamp
	proxCache.zombies = zombies
	return zombies
end

local corpseCache = { id = nil, at = nil, bodies = nil }

-- One neighborhood IsoDeadBody scan per vehicle per CORPSE_SCAN_MS (BladePush / ZombieCrush).
-- Holds body references: callers read live x/y/z and filter by their own zone, so
-- bodies the blade moves between scans stay current.
function CrawlerDozer.getNearbyCorpses(vehicle)
	if not vehicle then
		return nil
	end
	local id = vehicle:getId()
	local now = getTimestampMs()
	if corpseCache.id == id and corpseCache.bodies
		and (now - corpseCache.at) < CrawlerDozer.CORPSE_SCAN_MS
	then
		return corpseCache.bodies
	end
	local bodies = {}
	local cell = getCell()
	if cell then
		local z = math.floor(vehicle:getZ())
		local cx = math.floor(vehicle:getX())
		local cy = math.floor(vehicle:getY())
		local scan = CrawlerDozer.PROX_SCAN
		for dx = -scan, scan do
			for dy = -scan, scan do
				local sq = cell:getGridSquare(cx + dx, cy + dy, z)
				if sq then
					local statics = sq:getStaticMovingObjects()
					for i = 0, statics:size() - 1 do
						local obj = statics:get(i)
						if instanceof(obj, "IsoDeadBody") then
							table.insert(bodies, obj)
						end
					end
				end
			end
		end
	end
	corpseCache.id = id
	corpseCache.at = now
	corpseCache.bodies = bodies
	return bodies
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
	local dozers = CrawlerDozer.getCellDozers(player:getCell())
	for i = 1, #dozers do
		local vehicle = dozers[i]
		if CrawlerDozer.winchState(vehicle) == CrawlerDozer.WINCH_STATE_CARRYING then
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
	local dozers = CrawlerDozer.getCellDozers(cell)
	for i = 1, #dozers do
		local vehicle = dozers[i]
		if CrawlerDozer.winchState(vehicle) == CrawlerDozer.WINCH_STATE_HOOKED then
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
	w.targetAnchor = nil
	w.cableLength = nil
	w.reeling = false
	-- w.engineCut is left for saved-cut restore; only an engine-power restore clears it.
end

local winchHullLocalScratch = Vector3f.new()

function CrawlerDozer.winchOreBoulderOnSquare(sq)
	if not sq or not sq.getObjects then
		return nil
	end
	local objs = sq:getObjects()
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if obj and obj.isOres and obj:isOres() then
			return obj
		end
	end
	return nil
end

local function winchObjProps(obj)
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

function CrawlerDozer.winchIsSecurityScreen(obj)
	local props = winchObjProps(obj)
	if not props then
		return false
	end
	if not props:has(IsoFlagType.makeWindowInvincible) then
		return false
	end
	local material = props:has("Material") and props:get("Material") or nil
	return material == "MetalBars"
end

function CrawlerDozer.winchIsGarageDoor(obj)
	if not obj then
		return false
	end
	if IsoDoor.getGarageDoorIndex(obj) == -1 then
		return false
	end
	if obj.IsOpen and obj:IsOpen() then
		return false
	end
	return true
end

function CrawlerDozer.winchGarageDoorNorth(obj)
	if not obj then
		return nil
	end
	if obj.getNorth then
		return obj:getNorth()
	end
	return nil
end

function CrawlerDozer.winchGarageDoorOnSquare(sq, north)
	if not sq or not sq.getSpecialObjects then
		return nil
	end
	local specials = sq:getSpecialObjects()
	for i = 0, specials:size() - 1 do
		local obj = specials:get(i)
		if CrawlerDozer.winchIsGarageDoor(obj) then
			if north == nil then
				return obj
			end
			local doorNorth = CrawlerDozer.winchGarageDoorNorth(obj)
			if doorNorth == north then
				return obj
			end
		end
	end
	return nil
end

function CrawlerDozer.winchGarageDoorObjects(door)
	return buildUtil.getGarageDoorObjects(door)
end

-- Adjacent tile on the dozer/player side of the door plane (never the vanishing door tile).
function CrawlerDozer.winchGarageDoorPullSideSquare(door, refX, refY)
	if not door or refX == nil or refY == nil then
		return nil
	end
	local sq = door.getSquare and door:getSquare() or nil
	if not sq then
		return nil
	end
	local north = CrawlerDozer.winchGarageDoorNorth(door)
	local sx, sy = sq:getX(), sq:getY()
	if north then
		-- North-edge door plane at y = sy.
		if refY < sy then
			return sq:getAdjacentSquare(IsoDirections.N)
		end
		return sq:getAdjacentSquare(IsoDirections.S)
	end
	-- West-edge door plane at x = sx.
	if refX < sx then
		return sq:getAdjacentSquare(IsoDirections.W)
	end
	return sq:getAdjacentSquare(IsoDirections.E)
end

-- Center segment + bottom-center hook point of the whole multi-tile door.
-- Returns centerSegment, ax, ay.
function CrawlerDozer.winchGarageDoorCenter(door)
	if not door then
		return nil, nil, nil
	end
	local segs = CrawlerDozer.winchGarageDoorObjects(door)
	if not segs or #segs < 1 then
		return nil, nil, nil
	end
	local north = CrawlerDozer.winchGarageDoorNorth(door)
	local minX, maxX = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	for i = 1, #segs do
		local s = segs[i]:getSquare()
		if s then
			local x, y = s:getX(), s:getY()
			if x < minX then minX = x end
			if x > maxX then maxX = x end
			if y < minY then minY = y end
			if y > maxY then maxY = y end
		end
	end
	if minX == math.huge then
		return nil, nil, nil
	end
	local ax, ay
	if north then
		ax = (minX + maxX + 1) / 2
		ay = minY
	else
		ax = minX
		ay = (minY + maxY + 1) / 2
	end
	local centerSeg = segs[1]
	local bestKey = math.huge
	for i = 1, #segs do
		local s = segs[i]:getSquare()
		if s then
			local sx, sy = s:getX(), s:getY()
			local contains = false
			if north then
				contains = sy == ay and ax >= sx and ax <= (sx + 1)
			else
				contains = sx == ax and ay >= sy and ay <= (sy + 1)
			end
			if contains then
				local key = north and sx or sy
				if key < bestKey then
					bestKey = key
					centerSeg = segs[i]
				end
			end
		end
	end
	return centerSeg, ax, ay
end

-- Vanilla Disassemble scrap for one garage-door tile (MetalPlates profile when Material blank).
function CrawlerDozer.dropGarageDoorSegmentScrap(segment, scrapSq, character)
	if not segment or not scrapSq then
		return 0
	end
	local props = ISMoveableSpriteProps.new(segment:getSprite())
	props.object = segment
	if not props.material then
		props.material = "MetalPlates"
		props.material2 = "MetalPlates"
	end
	local items = props:getScrapItemsList(character)
	if not items then
		return 0
	end
	return props:addAllScrapItemsToSquare(scrapSq, items)
end

-- Drop vanilla MetalBars scrap yields on a square (same table / chance math as torch deconstruct).
function CrawlerDozer.dropMetalBarsScrap(square, character)
	if not square or not square.AddWorldInventoryItem then
		return 0
	end
	local defs = ISMoveableDefinitions and ISMoveableDefinitions:getInstance() or nil
	local scrapDef = defs and defs.getScrapDefinition and defs.getScrapDefinition("MetalBars") or nil
	if not scrapDef then
		return 0
	end
	local skillChance = 10
	if character and scrapDef.perk and character.getPerkLevel then
		skillChance = 10 + character:getPerkLevel(scrapDef.perk) * 10
	end
	if scrapDef.baseChance then
		skillChance = skillChance + scrapDef.baseChance
	end
	if skillChance < 0 then
		skillChance = 0
	elseif skillChance > 100 then
		skillChance = 100
	end
	local returnItems = scrapDef.returnItemsStatic
	if not returnItems or #returnItems < 1 then
		returnItems = scrapDef.returnItems
	end
	local added = 0
	if returnItems then
		for i = 1, #returnItems do
			local v = returnItems[i]
			local itemType = v and v.returnItem
			local maxAmount = v and v.maxAmount or 0
			local chancePerRoll = v and v.chancePerRoll or 0
			if itemType and maxAmount > 0 and chancePerRoll > 0 then
				local chance = (chancePerRoll / 100) * skillChance
				for _ = 1, maxAmount do
					if ZombRandFloat(0, 101) < chance then
						local item = instanceItem(itemType)
						if item then
							square:AddWorldInventoryItem(item, ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
							added = added + 1
						end
					end
				end
			end
		end
	end
	if added == 0 and scrapDef.unusableItem then
		local rolls = ZombRand(1, 3)
		for _ = 1, rolls do
			square:AddWorldInventoryItem(scrapDef.unusableItem, ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
		end
	end
	return added
end

function CrawlerDozer.winchSecurityScreenOnSquare(sq)
	if not sq or not sq.getObjects then
		return nil
	end
	local objs = sq:getObjects()
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if CrawlerDozer.winchIsSecurityScreen(obj) then
			return obj
		end
	end
	return nil
end

function CrawlerDozer.winchScreenWindow(sq)
	if not sq then
		return nil
	end
	if sq.getWindow then
		local window = sq:getWindow()
		if window then
			return window
		end
	end
	if not sq.getObjects then
		return nil
	end
	local objs = sq:getObjects()
	for i = 0, objs:size() - 1 do
		local obj = objs:get(i)
		if obj and instanceof(obj, "IsoWindow") then
			return obj
		end
	end
	return nil
end

function CrawlerDozer.winchScreenGlassSmashed(sq)
	local window = CrawlerDozer.winchScreenWindow(sq)
	if not window then
		-- No IsoWindow on the square: treat as open for hook (bars-only tiles).
		return true
	end
	if window.isSmashed and window:isSmashed() then
		return true
	end
	if window.isDestroyed and window:isDestroyed() then
		return true
	end
	return false
end

-- Sidewalk / outdoor stand tile for a screened window (never the room interior).
-- Optional towardX/towardY (usually the dozer): pick the wall-axis neighbor closer to
-- that point so a fixed N/W default cannot step into the room.
function CrawlerDozer.winchScreenExteriorSquare(sq, towardX, towardY)
	if not sq then
		return nil
	end
	local window = CrawlerDozer.winchScreenWindow(sq)
	local screen = CrawlerDozer.winchSecurityScreenOnSquare(sq)
	local north = nil
	if window and window.isNorth then
		north = window:isNorth()
	elseif screen then
		local props = winchObjProps(screen)
		if props then
			if props:has(IsoFlagType.WallNTrans) or props:has(IsoFlagType.collideN) or props:has(IsoFlagType.cutN) then
				north = true
			elseif props:has(IsoFlagType.WallWTrans) or props:has(IsoFlagType.collideW) or props:has(IsoFlagType.cutW) then
				north = false
			end
		end
	end
	if north == nil then
		return nil
	end
	local a, b
	if north then
		a = sq:getAdjacentSquare(IsoDirections.N)
		b = sq:getAdjacentSquare(IsoDirections.S)
	else
		a = sq:getAdjacentSquare(IsoDirections.W)
		b = sq:getAdjacentSquare(IsoDirections.E)
	end
	if towardX and towardY and a and b then
		local ax, ay = a:getX() + 0.5, a:getY() + 0.5
		local bx, by = b:getX() + 0.5, b:getY() + 0.5
		local da = (ax - towardX) * (ax - towardX) + (ay - towardY) * (ay - towardY)
		local db = (bx - towardX) * (bx - towardX) + (by - towardY) * (by - towardY)
		if da <= db then
			return a
		end
		return b
	end
	if north then
		return a
	end
	return a
end

-- Bust-out landing: a short hop toward the dozer on the outdoor side of the wall.
function CrawlerDozer.winchScreenRipLandSquare(sq, vehicle)
	if not sq then
		return nil
	end
	local vx = vehicle and vehicle.getX and vehicle:getX() or nil
	local vy = vehicle and vehicle.getY and vehicle:getY() or nil
	local exterior = CrawlerDozer.winchScreenExteriorSquare(sq, vx, vy)
	if not vx or not vy then
		return exterior or sq
	end
	local sx, sy = sq:getX() + 0.5, sq:getY() + 0.5
	local dx, dy = vx - sx, vy - sy
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.05 then
		return exterior or sq
	end
	dx, dy = dx / len, dy / len
	-- ~2 tiles toward the fairlead so the fly reads as a pull, not a one-tile nudge.
	local hop = 2.0
	if hop > len - 0.5 then
		hop = math.max(1.0, len - 0.5)
	end
	local cell = sq.getCell and sq:getCell() or getCell()
	local land = cell and cell:getGridSquare(
		math.floor(sx + dx * hop),
		math.floor(sy + dy * hop),
		sq:getZ()
	) or nil
	if land and exterior then
		-- Keep the landing on the outdoor half-plane of the wall.
		local ex = exterior:getX() + 0.5 - sx
		local ey = exterior:getY() + 0.5 - sy
		local lx = land:getX() + 0.5 - sx
		local ly = land:getY() + 0.5 - sy
		if lx * ex + ly * ey < 0 then
			return exterior
		end
	end
	return land or exterior or sq
end

-- Adj tiles that are not the exterior stand tile (exclude so walkAdj never paths inside).
function CrawlerDozer.winchScreenInteriorWalkExclude(sq, excludeList)
	excludeList = excludeList or {}
	if not sq then
		return excludeList
	end
	local exterior = CrawlerDozer.winchScreenExteriorSquare(sq)
	local cell = sq.getCell and sq:getCell() or getCell()
	if not cell then
		return excludeList
	end
	local ax, ay, az = sq:getX(), sq:getY(), sq:getZ()
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local adj = cell:getGridSquare(ax + dx, ay + dy, az)
				if adj and adj ~= exterior then
					excludeList[#excludeList + 1] = adj
				end
			end
		end
	end
	-- Standing on the window square itself is also inside for commercial screens.
	excludeList[#excludeList + 1] = sq
	return excludeList
end

function CrawlerDozer.winchAnchorOnSquare(sq, north)
	if not sq then
		return nil, nil
	end
	local screen = CrawlerDozer.winchSecurityScreenOnSquare(sq)
	if screen then
		return "screen", screen
	end
	local garage = CrawlerDozer.winchGarageDoorOnSquare(sq, north)
	if garage then
		return "garage", garage
	end
	local tree = sq.getTree and sq:getTree() or nil
	if tree then
		return "tree", tree
	end
	local boulder = CrawlerDozer.winchOreBoulderOnSquare(sq)
	if boulder then
		return "boulder", boulder
	end
	return nil, nil
end

function CrawlerDozer.winchAnchor(w)
	if not w or not w.targetAnchor then
		return false, nil, nil, nil, nil, nil
	end
	local a = w.targetAnchor
	local cell = getCell()
	if not cell then
		return false, nil, nil, nil, nil, nil
	end
	local sq = cell:getGridSquare(a.x, a.y, a.z)
	if not sq then
		return false, nil, nil, nil, nil, nil
	end
	-- Garage hooks store north + bottom-center (ax, ay); resolve with that preference.
	if a.north ~= nil then
		local door = CrawlerDozer.winchGarageDoorOnSquare(sq, a.north)
		local ax = a.ax or (a.x + 0.5)
		local ay = a.ay or (a.y + 0.5)
		local tz = a.z + CrawlerDozer.WINCH_GARAGE_Z_OFFSET
		return true, "garage", door, ax, ay, tz
	end
	local kind, obj = CrawlerDozer.winchAnchorOnSquare(sq)
	local zOff = CrawlerDozer.WINCH_TREE_Z_OFFSET
	if kind == "boulder" then
		zOff = CrawlerDozer.WINCH_BOULDER_Z_OFFSET
	elseif kind == "screen" then
		-- Dead center of the panel tile; height from WINCH_SCREEN_Z_OFFSET.
		zOff = CrawlerDozer.WINCH_SCREEN_Z_OFFSET
	elseif kind == "garage" then
		local _, ax, ay = CrawlerDozer.winchGarageDoorCenter(obj)
		if ax and ay then
			return true, kind, obj, ax, ay, a.z + CrawlerDozer.WINCH_GARAGE_Z_OFFSET
		end
		zOff = CrawlerDozer.WINCH_GARAGE_Z_OFFSET
	end
	return true, kind, obj, a.x + 0.5, a.y + 0.5, a.z + zOff
end

function CrawlerDozer.findHookedDozerForAnchor(sq)
	if not sq then
		return nil
	end
	local sx, sy, sz = sq:getX(), sq:getY(), sq:getZ()
	local cell = sq.getCell and sq:getCell() or getCell()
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
			local a = w and w.targetAnchor
			if a and a.z == sz then
				if a.x == sx and a.y == sy then
					return vehicle
				end
				-- Garage: Unhook from any tile of the hooked multi-tile door.
				if a.north ~= nil then
					local hookedSq = cell:getGridSquare(a.x, a.y, a.z)
					local hookedDoor = hookedSq and CrawlerDozer.winchGarageDoorOnSquare(hookedSq, a.north) or nil
					if hookedDoor then
						local segs = CrawlerDozer.winchGarageDoorObjects(hookedDoor)
						for i = 1, #segs do
							local ssq = segs[i]:getSquare()
							if ssq and ssq:getX() == sx and ssq:getY() == sy and ssq:getZ() == sz then
								return vehicle
							end
						end
					end
				end
			end
		end
	end
	return nil
end

function CrawlerDozer.winchAnchorWalkTiles(dozer, anchorSq)
	local excludeList = {}
	local anyInRange = false
	if not dozer or not anchorSq then
		return excludeList, false
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, winchFairleadScratch)
	if not fair then
		return excludeList, false
	end
	local ax, ay, az = anchorSq:getX(), anchorSq:getY(), anchorSq:getZ()
	local cell = anchorSq.getCell and anchorSq:getCell() or getCell()
	if not cell then
		return excludeList, false
	end
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local adj = cell:getGridSquare(ax + dx, ay + dy, az)
				if adj then
					local cableDist = CrawlerDozer.winchCableDist(dozer, fair, adj:getX() + 0.5, adj:getY() + 0.5)
					if cableDist > CrawlerDozer.WINCH_MAX_DIST then
						excludeList[#excludeList + 1] = adj
					else
						anyInRange = true
					end
				end
			end
		end
	end
	return excludeList, anyInRange
end

function CrawlerDozer.winchTreeAnchorable(dozer, tree)
	if not dozer or not tree then
		return false, "range"
	end
	local size = tree.getSize and tree:getSize() or 0
	if size < CrawlerDozer.WINCH_TREE_MIN_SIZE then
		return false, "small"
	end
	local sq = tree.getSquare and tree:getSquare() or nil
	if not sq then
		return false, "range"
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, winchFairleadScratch)
	if not fair then
		return false, "range"
	end
	local tx, ty = sq:getX() + 0.5, sq:getY() + 0.5
	local cableDist = CrawlerDozer.winchCableDist(dozer, fair, tx, ty)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return false, "range"
	end
	local _, anyInRange = CrawlerDozer.winchAnchorWalkTiles(dozer, sq)
	if not anyInRange then
		return false, "range"
	end
	return true, nil
end

function CrawlerDozer.winchBoulderAnchorable(dozer, boulder)
	if not dozer or not boulder then
		return false, "range"
	end
	local sq = boulder.getSquare and boulder:getSquare() or nil
	if not sq then
		return false, "range"
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, winchFairleadScratch)
	if not fair then
		return false, "range"
	end
	local tx, ty = sq:getX() + 0.5, sq:getY() + 0.5
	local cableDist = CrawlerDozer.winchCableDist(dozer, fair, tx, ty)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return false, "range"
	end
	local _, anyInRange = CrawlerDozer.winchAnchorWalkTiles(dozer, sq)
	if not anyInRange then
		return false, "range"
	end
	return true, nil
end

function CrawlerDozer.winchScreenInCableRange(dozer, screen)
	if not dozer or not screen then
		return false
	end
	local sq = screen.getSquare and screen:getSquare() or nil
	if not sq then
		return false
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, winchFairleadScratch)
	if not fair then
		return false
	end
	local tx, ty = sq:getX() + 0.5, sq:getY() + 0.5
	local cableDist = CrawlerDozer.winchCableDist(dozer, fair, tx, ty)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return false
	end
	local _, anyInRange = CrawlerDozer.winchAnchorWalkTiles(dozer, sq)
	return anyInRange
end

function CrawlerDozer.winchScreenAnchorable(dozer, screen)
	if not dozer or not screen then
		return false, "range"
	end
	local sq = screen.getSquare and screen:getSquare() or nil
	if not sq then
		return false, "range"
	end
	if not CrawlerDozer.winchScreenInCableRange(dozer, screen) then
		return false, "range"
	end
	if not CrawlerDozer.winchScreenGlassSmashed(sq) then
		return false, "glass"
	end
	return true, nil
end

function CrawlerDozer.winchGarageInCableRange(dozer, door)
	if not dozer or not door then
		return false
	end
	local center, ax, ay = CrawlerDozer.winchGarageDoorCenter(door)
	if not center or ax == nil or ay == nil then
		return false
	end
	local fair = CrawlerDozer.winchFairleadWorld(dozer, winchFairleadScratch)
	if not fair then
		return false
	end
	local cableDist = CrawlerDozer.winchCableDist(dozer, fair, ax, ay)
	if cableDist > CrawlerDozer.WINCH_MAX_DIST then
		return false
	end
	local pull = CrawlerDozer.winchGarageDoorPullSideSquare(center, dozer:getX(), dozer:getY())
	if not pull then
		return false
	end
	local _, anyInRange = CrawlerDozer.winchAnchorWalkTiles(dozer, center:getSquare())
	return anyInRange
end

function CrawlerDozer.winchGarageAnchorable(dozer, door)
	if not dozer or not door then
		return false, "range"
	end
	if not CrawlerDozer.winchIsGarageDoor(door) then
		return false, "range"
	end
	if not CrawlerDozer.winchGarageInCableRange(dozer, door) then
		return false, "range"
	end
	return true, nil
end

function CrawlerDozer.winchAnchorable(dozer, kind, obj)
	if kind == "tree" then
		return CrawlerDozer.winchTreeAnchorable(dozer, obj)
	end
	if kind == "boulder" then
		return CrawlerDozer.winchBoulderAnchorable(dozer, obj)
	end
	if kind == "screen" then
		return CrawlerDozer.winchScreenAnchorable(dozer, obj)
	end
	if kind == "garage" then
		return CrawlerDozer.winchGarageAnchorable(dozer, obj)
	end
	return false, "range"
end

function CrawlerDozer.findNearestWinchAnchor(dozer, player)
	if not dozer or not player then
		return nil, nil, nil
	end
	local cell = player:getCell()
	if not cell then
		return nil, nil, nil
	end
	local pz = math.floor(player:getZ())
	local px, py = player:getX(), player:getY()
	local hookDist = CrawlerDozer.WINCH_HOOK_DIST
	local bestKind, bestObj, bestD
	local failKind, failObj, failReason, failD
	local sawCandidate = false
	local sawLargeOrBoulder = false
	local sawSmallOnly = false
	local ix0 = math.floor(px - hookDist)
	local ix1 = math.ceil(px + hookDist)
	local iy0 = math.floor(py - hookDist)
	local iy1 = math.ceil(py + hookDist)
	for x = ix0, ix1 do
		for y = iy0, iy1 do
			local cx, cy = x + 0.5, y + 0.5
			local d = CrawlerDozer.winchDistXY(px, py, cx, cy)
			if d <= hookDist then
				local sq = cell:getGridSquare(x, y, pz)
				if sq then
					local kind, obj = CrawlerDozer.winchAnchorOnSquare(sq)
					if kind and obj then
						sawCandidate = true
						local largeEnough = true
						if kind == "tree" then
							local size = obj.getSize and obj:getSize() or 0
							if size >= CrawlerDozer.WINCH_TREE_MIN_SIZE then
								sawLargeOrBoulder = true
							else
								sawSmallOnly = true
								largeEnough = false
							end
						else
							sawLargeOrBoulder = true
						end
						local ok, reason = CrawlerDozer.winchAnchorable(dozer, kind, obj)
						if ok then
							if not bestD or d < bestD then
								bestKind, bestObj, bestD = kind, obj, d
							end
						elseif largeEnough and (not failD or d < failD) then
							failKind, failObj, failReason, failD = kind, obj, reason or "range", d
						end
					end
				end
			end
		end
	end
	if bestKind then
		return bestKind, bestObj, nil
	end
	if not sawCandidate then
		return nil, nil, nil
	end
	if failReason == "glass" and failObj then
		return failKind, failObj, "glass"
	end
	if sawLargeOrBoulder then
		return failKind, nil, failReason or "range"
	end
	if sawSmallOnly then
		return "tree", nil, "small"
	end
	return failKind, nil, failReason or "range"
end

-- Nearest security screen in range (glass may still be intact). Used for Smash / Hook offers.
-- maxDist defaults to hook distance; radial discovery may pass a wider search so the option
-- appears while standing at the dozer, then walkAdj closes to hook range.
function CrawlerDozer.findNearestWinchScreen(dozer, player, maxDist)
	if not dozer or not player then
		return nil, nil
	end
	local cell = player:getCell()
	if not cell then
		return nil, nil
	end
	local pz = math.floor(player:getZ())
	local px, py = player:getX(), player:getY()
	local hookDist = maxDist or CrawlerDozer.WINCH_HOOK_DIST
	local bestObj, bestD, bestSmashed
	local ix0 = math.floor(px - hookDist)
	local ix1 = math.ceil(px + hookDist)
	local iy0 = math.floor(py - hookDist)
	local iy1 = math.ceil(py + hookDist)
	for x = ix0, ix1 do
		for y = iy0, iy1 do
			local cx, cy = x + 0.5, y + 0.5
			local d = CrawlerDozer.winchDistXY(px, py, cx, cy)
			if d <= hookDist then
				local sq = cell:getGridSquare(x, y, pz)
				local screen = sq and CrawlerDozer.winchSecurityScreenOnSquare(sq) or nil
				if screen and CrawlerDozer.winchScreenInCableRange(dozer, screen) then
					local smashed = CrawlerDozer.winchScreenGlassSmashed(sq)
					if not bestD or d < bestD then
						bestObj, bestD, bestSmashed = screen, d, smashed
					end
				end
			end
		end
	end
	return bestObj, bestSmashed
end

-- Nearest closed garage door in cable range (any tile of a multi-tile door).
-- Returns the center segment so hooks always attach at bottom center.
-- maxDist defaults to hook distance; radial discovery may pass a wider search.
function CrawlerDozer.findNearestWinchGarageDoor(dozer, player, maxDist)
	if not dozer or not player then
		return nil, nil
	end
	local cell = player:getCell()
	if not cell then
		return nil, nil
	end
	local pz = math.floor(player:getZ())
	local px, py = player:getX(), player:getY()
	local hookDist = maxDist or CrawlerDozer.WINCH_HOOK_DIST
	local bestDoor, bestD, bestInRange
	local seen = {}
	local ix0 = math.floor(px - hookDist)
	local ix1 = math.ceil(px + hookDist)
	local iy0 = math.floor(py - hookDist)
	local iy1 = math.ceil(py + hookDist)
	for x = ix0, ix1 do
		for y = iy0, iy1 do
			local cx, cy = x + 0.5, y + 0.5
			local d = CrawlerDozer.winchDistXY(px, py, cx, cy)
			if d <= hookDist then
				local sq = cell:getGridSquare(x, y, pz)
				local door = sq and CrawlerDozer.winchGarageDoorOnSquare(sq) or nil
				if door then
					local center = CrawlerDozer.winchGarageDoorCenter(door)
					local csq = center and center:getSquare() or nil
					local key = csq and (csq:getX() .. "," .. csq:getY() .. "," .. tostring(CrawlerDozer.winchGarageDoorNorth(door))) or nil
					if key and not seen[key] then
						seen[key] = true
						local inRange = CrawlerDozer.winchGarageInCableRange(dozer, door)
						if not bestD or d < bestD then
							bestDoor, bestD, bestInRange = center or door, d, inRange
						end
					end
				end
			end
		end
	end
	return bestDoor, bestInRange
end

function CrawlerDozer.findAnchoredNear(player)
	if not player then
		return nil, nil
	end
	local cell = player:getCell()
	if not cell then
		return nil, nil
	end
	local px, py = player:getX(), player:getY()
	local hookDist = CrawlerDozer.WINCH_HOOK_DIST
	local vehicles = cell:getVehicles()
	if not vehicles then
		return nil, nil
	end
	local it = vehicles:iterator()
	while it:hasNext() do
		local vehicle = it:next()
		if CrawlerDozer.isDozer(vehicle) and CrawlerDozer.winchState(vehicle) == CrawlerDozer.WINCH_STATE_HOOKED then
			local w = CrawlerDozer.winchMod(vehicle)
			local a = w and w.targetAnchor
			if a then
				local hx = a.ax or (a.x + 0.5)
				local hy = a.ay or (a.y + 0.5)
				local d = CrawlerDozer.winchDistXY(px, py, hx, hy)
				if d <= hookDist and math.floor(player:getZ()) == a.z then
					local sq = cell:getGridSquare(a.x, a.y, a.z)
					if sq then
						return vehicle, sq
					end
				end
			end
		end
	end
	return nil, nil
end

function CrawlerDozer.winchHullClearance(vehicle, wx, wy)
	if not vehicle then
		return 999
	end
	local loc = vehicle:getLocalPos(wx, wy, 0, winchHullLocalScratch)
	local lx, lz = loc:x(), loc:z()
	local hx = CrawlerDozer.WINCH_WRAP_HX
	local zRear = CrawlerDozer.WINCH_WRAP_Z_REAR
	local zFront = CrawlerDozer.WINCH_WRAP_Z_FRONT
	local dx = 0
	if lx > hx then
		dx = lx - hx
	elseif lx < -hx then
		dx = -hx - lx
	end
	local dz = 0
	if lz > zFront then
		dz = lz - zFront
	elseif lz < zRear then
		dz = zRear - lz
	end
	if dx == 0 and dz == 0 then
		return 0
	end
	return math.sqrt(dx * dx + dz * dz)
end
