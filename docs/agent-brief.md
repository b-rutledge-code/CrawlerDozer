# Crawler Dozer – Agent Brief

## What It Does

Adds a Caterpillar **D4H OROPS** crawler dozer (`Base.CrawlerDozer`) that the player can spawn, enter, and drive on B42.20. Slow, high-mass, tank-like handling. Admin/debug spawn only in v1.

## Build Support

- **42.20:** `Contents/mods/CrawlerDozer/42.20/` – Active development. Mesh, textures, and vehicle script live here.

## Key Flow

1. Enable the mod and load a save.
2. Spawn with pz-dev `spawn_vehicle` (`Base.CrawlerDozer`) or debug menu.
3. Enter, start engine, drive, exit.

## Key Code & APIs

- **Vehicle script:** `media/scripts/vehicle_crawlerdozer.txt` — `Base.CrawlerDozer`
- **Mesh:** `media/models_X/vehicles/vehicle_CrawlerDozer.fbx`, `vehicles_WheelCrawlerDozer.fbx`
- **Textures:** `media/textures/Vehicles/vehicle_crawlerdozer_{shell,mask,lights,wheel}.png`
- **Deploy:** `./scripts/deploy.sh` → `~/Zomboid/mods/CrawlerDozer/`

## References

- Real-world target: Caterpillar D4H OROPS (high-drive tracks, open ROPS + canopy, 6-way blade)
- Reference listing: EquipmentFacts Cat D4H (6-way blade, OROPS, canopy, winch)
- Script structure from DumpTruck / vanilla OffRoad
- Workspace: `reference/general/pz-modding-knowledge.md`
