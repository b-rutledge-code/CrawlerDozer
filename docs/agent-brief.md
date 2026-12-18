# Crawler Dozer – Agent Brief

## What It Does

Adds a Caterpillar **D4H LGP** forestry OROPS with Cat 54 winch crawler dozer (`Base.CrawlerDozer`) that the player can find in world vehicle zones (or spawn via admin/debug), enter, and drive on B42.20. Slow, high-mass, thirsty (5× fuel), tank-like handling. Dig blade pushes trees, scrapes dirt/small rocks, and (Ground/Dig) smashes allowlisted fences; raising the blade under an unoccupied car tips its near end up; belts animate with speed; living/corpse plow + under-hull crush + left-cab dwell meter; rear winch recovers vehicles, self-recovers to size-4+ trees / ore boulders, rips metal security screens (smash glass first), and rips closed garage doors (bottom-center hook, whole multi-tile door, Disassemble scrap) out to 15 tiles. Custom diesel / track / blade / scrape / winch / tree-push audio.

## Build Support

- **42.20:** `Contents/mods/CrawlerDozer/42.20/` – Active development. Mesh, textures, and vehicle script live here.

## Key Flow

1. Enable the mod and load a save.
2. Find a dozer in world zones (`mccoy` / `trades` / `ranger` / `carpenter` / `farm` / `junkyard`), or spawn with pz-dev `spawn_vehicle` (`Base.CrawlerDozer`) / debug menu.
3. For debug spawns, give the player a fresh vehicle key (`CrawlerDozer.enter_debug` `giveKey`, or `createVehicleKey` on that vehicle).
4. Enter, start engine, drive, exit.

## Key Code & APIs

- **Vehicle script:** `media/scripts/vehicle_crawlerdozer.txt` — `Base.CrawlerDozer`
- **World spawns:** `media/lua/shared/CrawlerDozer/VehicleZoneDistribution_CrawlerDozer.lua`
- **Mesh:** `media/models_X/vehicles/vehicle_CrawlerDozer.fbx`, `vehicles_WheelCrawlerDozer.fbx`, `vehicle_CrawlerDozer_Track_{L,R}.fbx`
- **Textures:** `media/textures/Vehicles/vehicle_crawlerdozer_{shell,mask,lights,wheel}.png`
- **Track driver:** `media/lua/client/CrawlerDozer/TrackAnim.lua` (per-side bands from `trackRatesKmh`)
- **Blade hinge:** `media/lua/client/CrawlerDozer/BladeAnim.lua` + `BladeControl.lua` — Dig↔Ground↔Up raise/lower via keys / dashboard Raise+Lower / `V` radial; DumpTruckBed sticky pool (`Blade01`–`Blade32` claimed at first seen; `PoseUp`/`Default`/`PoseDig` rest overflow); mesh `vehicle_CrawlerDozer_Blade.fbx`
- **Blade vehicle lift:** `media/lua/client/CrawlerDozer/BladeLift.lua` + `media/lua/server/CrawlerDozer/BladeLiftServer.lua` — tip-rising pitch couple from `BladeAnim.updateDozer` (`applyImpulseGeneric` up at rising tip / down behind car; Raise while tip under/against; MP `bladeLiftGrant` / `bladeLiftRelease`)
- **Vehicle V radial:** `media/lua/client/CrawlerDozer/VehicleRadial.lua` — shared hot-reload-safe `ISVehicleMenu.showRadialMenu` registry (`blade` then `winch` slice builders)
- **Dig drag:** `media/lua/client/CrawlerDozer/BladeDrag.lua` + `DozerImpulse.lua` — Dig closed-loop crawl clamp near 1.0 km/h; shared impulse slot with steer assist / winch
- **Tree push / dirt scrape / blade smash:** `media/lua/client/CrawlerDozer/TreeKnocker.lua` + `media/lua/server/CrawlerDozer/TreeKnockerServer.lua` — Dig trunk push→knock; Dig forward scrape on soft earth (`GetDirtGravelSand` dirt/gravel/sand/clay: shovel veg predicate + stumps/grassLike/small rocks → dirt floor); Ground/Dig `smashBlade` for allowlisted fences and street props on the blade ± 1 strip (~200 ms); tip FX in `FallingTreeFx.lua`
- **Steer assist:** `media/lua/client/CrawlerDozer/SteerAssist.lua` — low-speed yaw via `addImpulse`
- **Grounded crush:** `media/lua/client/CrawlerDozer/ZombieCrush.lua` + `media/lua/server/CrawlerDozer/ZombieCrushServer.lua` — prone + ragdoll settle under the hull; `corpseSize` on corpses from the shared `getNearbyCorpses` scan
- **Blade living plow:** `media/lua/client/CrawlerDozer/BladePush.lua` + `media/lua/server/CrawlerDozer/BladePushServer.lua` — Ground/Dig local-space blade-face projection for living zombies; shared `getNearbyZombies` with crush/dwell
- **Blade corpse plow:** same `BladePush` / `BladePushServer` path — forward Ground/Dig `IsoDeadBody` face push (no lateral spill) with soft square transfer + `invalidateRenderChunkLevel` 130/66 (`computeBladeCorpsePushTarget` / `applyBladeCorpsePush`; never `removeCorpse`/`addCorpse`); corpses come from `getNearbyCorpses` in `CrawlerDozerConfig.lua`, a 100 ms shared `IsoDeadBody` scan that crush also reads
- **Cab dwell meter:** `media/lua/client/CrawlerDozer/CabDwell.lua` + `media/lua/server/CrawlerDozer/CabDwellServer.lua` + shared `CabDwell.lua` — upright zeds at left-side `SeatFrontLeft` fill pressure; breach clears `DoorFrontLeft` inventory item for vanilla left-side seated bites and spikes driver panic/`HeartBeat`; raise blade + >3 km/h clears
- **Open cab enter:** `media/lua/client/CrawlerDozer/OpenCabEnter.lua` — left-step boarding; door stays closed/unlocked
- **Operator HUD:** `media/lua/client/CrawlerDozer/OperatorDashboard.lua` + `docs/operator-hud.md` — vanilla-faithful dozer dash (RPM / fuel / MPH, Raise/Lower blade buttons, hooked winch REEL rocker); textures via `scripts/build_hud_textures.py`
- **Recovery winch:** `media/lua/client/CrawlerDozer/WinchControl.lua` + `media/lua/server/CrawlerDozer/WinchServer.lua` — Cat 54 mesh + `attachment winchfairlead` / drawbar `trailer`; 15-tile grab→hook→reel via shared `V` radial / right-click (vehicles + size-4+ trees / ore boulders + MetalBars security screens: smash glass → hook → taut rip → loud break + driver-local fly/land/fade overlay + closed garage doors: bottom-center hook → planted taut rip → whole door + Disassemble scrap); cable ribbon occludes against dozer / vehicles / walls / windows / trees / solid props along the path; MetalBars cable occlusion is Lua-only (no Java); tip-tile depth silhouette / hard tuck interim — true through-bar gaps need engine tile-depth and are out of scope; after `WinchControl` occlusion edits prefer client restart (`reload_lua_file` stacks `OnPostRender`); screen hook dead-center ~⅔ up; bust-out in `FallingTreeFx.lua`; constants in `CrawlerDozerConfig.lua`
- **Winch mesh:** `docs/fairlead-redesign.md` — open yellow case, compact fairlead + 4-roller throat (Allied Fig 4/5 / D4H TSK)
- **Audio:** `media/scripts/sounds_crawlerdozer.txt` + `media/lua/client/CrawlerDozer/CrawlerDozerSound.lua` — zoom × Vehicle Engine Volume gain; each client owns local `playSoundImpl` loops (diesel RPM pitch, track rumble, surface grit, scrape, blade, winch) and stops by handle; tree-push one-shots in `TreeKnocker.lua`. Masters in `audio/`; rebuild with `python3 scripts/build_audio.py` → `media/sound/*.ogg`
- **Vehicle parts:** `media/lua/server/Vehicles/CrawlerDozerVehicles.lua` — `Init.Track`, open-cab `Door` create/init (dwell restore), `Update.GasTank` at `FUEL_CONSUMPTION_MUL` 5×
- **Deploy:** `./scripts/deploy.sh` → `~/Zomboid/mods/CrawlerDozer/` (overlays `dev/media/lua/` MCP hooks for local; Contents/Workshop tree has no EnterDebug). Nosteam dedicated: `./scripts/deploy_server.sh` → server `/opt/projectzomboid/data/mods/CrawlerDozer` + restart.


## Track animation

- **Orientation baseline:** `docs/track-orientation.md` — PZ crawl shreds on unparented oval-rest location keys (rotate `0` or compensator). Papa M113 = linked straight-rest chain + `0 180 0`; next is that pattern. Inner face → `Vehicle_bone`; shoe tips axis-aligned.
- **Pipeline:** `blender -b --python models/build_shoe_ref.py` (lit shoe PNGs); `blender -b --python models/build_dozer.py` then `python3 scripts/paint_textures.py`. Body in `vehicle_CrawlerDozer.fbx`; each belt is its own skinned FBX. ~41 shoes/side from CR4358 pitch (AnimationTrack cap 60 per part).
- **Parts:** `TrackLeft` / `TrackRight`, `category = nodisplay`, `model Default` → those meshes (`static = FALSE`); `Init.Track` shows them; `TrackAnim` drives bands.
- **Bands (km/h → anim id):** per side from `trackRatesKmh` (speed ± steering). `|v|<0.3` Static; 0.3–1.5 / 1.5–3 / 3–4.5 / 4.5–6 / >6 → Fwd1–5 or Rev1–5. Fwd* use `reverse = TRUE`. Rates `0.5 / 0.75 / 1.25 / 1.75 / 2.5`.
- **Handling knobs:** `steeringClamp = 0.40`, `wheelFriction = 1.9`, `brakingForce = 180`; yaw assist constants in `CrawlerDozerConfig.lua`.
- **Physics baseline:** `docs/recovery-plan.md` — frozen `model.offset.y` / `mass` / wheel Y while iterating tracks.

## References

- Real-world target: Caterpillar D4H LGP forestry OROPS with Cat 54 winch + short arch (wide LGP tracks, framed screens + yellow sweeps + roof mesh, 6-way blade, rear drawbar)
- Photo refs: `docs/reference/` (also linked from `docs/requirements.md`)
- Script structure from DumpTruck / vanilla OffRoad
- Workspace: `reference/general/pz-modding-knowledge.md`
