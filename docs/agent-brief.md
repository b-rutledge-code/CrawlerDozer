# Crawler Dozer – Agent Brief

## What It Does

Adds a Caterpillar **D4H OROPS** crawler dozer (`Base.CrawlerDozer`) that the player can spawn, enter, and drive on B42.20. Slow, high-mass, tank-like handling. Admin/debug spawn only in v1. Blade push knocks trees; belts animate with speed.

## Build Support

- **42.20:** `Contents/mods/CrawlerDozer/42.20/` – Active development. Mesh, textures, and vehicle script live here.

## Key Flow

1. Enable the mod and load a save.
2. Spawn with pz-dev `spawn_vehicle` (`Base.CrawlerDozer`) or debug menu.
3. Immediately give the player a fresh vehicle key (`CrawlerDozer.enter_debug` `giveKey`, or `createVehicleKey` on that vehicle).
4. Enter, start engine, drive, exit.

## Key Code & APIs

- **Vehicle script:** `media/scripts/vehicle_crawlerdozer.txt` — `Base.CrawlerDozer`
- **Mesh:** `media/models_X/vehicles/vehicle_CrawlerDozer.fbx`, `vehicles_WheelCrawlerDozer.fbx`, `vehicle_CrawlerDozer_Track_{L,R}.fbx`
- **Textures:** `media/textures/Vehicles/vehicle_crawlerdozer_{shell,mask,lights,wheel}.png`
- **Track driver:** `media/lua/client/CrawlerDozer/TrackAnim.lua`
- **Track init:** `media/lua/server/Vehicles/CrawlerDozerVehicles.lua` — `CrawlerDozer.Init.Track`
- **Deploy:** `./scripts/deploy.sh` → `~/Zomboid/mods/CrawlerDozer/`

## Track animation

- **Orientation baseline:** `docs/track-orientation.md` — PZ crawl shreds on unparented oval-rest location keys (rotate `0` or compensator). Papa M113 = linked straight-rest chain + `0 180 0`; next is that pattern. Inner face → `Vehicle_bone`; shoe tips axis-aligned.
- **Pipeline:** `blender -b --python models/build_dozer.py` then `python3 scripts/paint_textures.py`. Body in `vehicle_CrawlerDozer.fbx`; each belt is its own skinned FBX. 29 shoes/side (AnimationTrack cap 60 per part).
- **Parts:** `TrackLeft` / `TrackRight`, `category = nodisplay`, `model Default` → those meshes (`static = FALSE`); `Init.Track` shows them; `TrackAnim` drives bands.
- **Bands (km/h → anim id):** `|v|<0.3` Static; 0.3–1.5 / 1.5–3 / 3–4.5 / 4.5–6 / >6 → Fwd1–5 or Rev1–5. Fwd* use `reverse = TRUE`. Rates `0.5 / 0.75 / 1.25 / 1.75 / 2.5`.
- **Physics freeze:** `docs/recovery-plan.md` — do not change `model.offset.y` / `mass` / wheel Y for track work.

## References

- Real-world target: Caterpillar D4H OROPS (high-drive tracks, open ROPS + canopy, 6-way blade)
- Reference listing: EquipmentFacts Cat D4H (6-way blade, OROPS, canopy, winch)
- Script structure from DumpTruck / vanilla OffRoad
- Workspace: `reference/general/pz-modding-knowledge.md`
