# Crawler Dozer – Requirements (v0.1.0)

## Real-world target

Caterpillar **D4H OROPS** crawler dozer. High-drive triangular track profile, open ROPS cage with mesh screens and canopy, tall hood with black grill, concave 6-way blade, rear winch block.

## v1 behavior

1. **Driveable vehicle** – Script name `Base.CrawlerDozer`. Two seats (vanilla scaffold), full drivetrain parts (engine, battery, gas tank, tires, brakes, suspension, doors, windows, windshield).
2. **Handling** – `maxSpeed = 20`, high mass, high wheel friction, low `steeringClamp` for tank-like turns at speed.
3. **Mesh** – Custom Blender body (`CrawlerDozer_Body`) matching D4H OROPS silhouette; hidden roller wheels inside track frames.
4. **Textures** – Construction-yellow shell, mask, lights, wheel (two UV channels for `vehicle_multiuv`).
5. **Spawn** – Debug / pz-dev only. No world spawn tables.
6. **Blade** – Keybind while driving toggles blade up / blade down, stored on the vehicle as `modData.bladeDown`.
7. **Tree push** – Blade down, gas held, crawl or jammed at 0 km/h at or under 5 km/h, with the blade attachment square on an IsoTree trunk starts a push. Each tick applies a plant-hit impulse so crawl speed bleeds and the pedal has to stay down. Hold time is `max(1000, size * 500)` ms from `IsoTree:getSize()` (1–8). While locked, proximity cutaway translucency is forced opaque on that trunk. The push continues while contact on that trunk holds and forward speed stays at or under 5. Raising the blade or leaving the seat clears the push.
8. **Tree knock** – When the push completes, the standing tree is removed, the driver sees a tip-over with the `FallingTree` sound, then the vanilla chop mix of logs and a stump when that tree defines one.
9. **High-speed trees** – Blade down above 5 km/h uses vanilla vehicle/tree collision.
10. **Dirt scrape** – Blade down and moving forward clears bushes, grass/plants, and small pickable stones on the scoop squares (blade ± 1 sideways), then turns those squares into dirt floor `blends_natural_01_64` / `pouredFloor = dirt`. Squares that already wear that dirt sprite stay dirt after clutter is cleared. Ore boulders (`boulders_*`, `crafting_ore_*`) and trees are left for the knocker / untouched.
11. **Animated tracks** – Left and right belt parts (`TrackLeft` / `TrackRight`) play the skinned clip `Track_Run` through `playPartAnim`. A client driver maps vehicle speed to Static / Fwd1–5 / Rev1–5 for every dozer in the local player's cell. Physics wheels stay as hidden rollers.

## Out of scope

- Ore boulder, fence, wall, zombie clearing
- Stone loot from scrape
- Axe-style multi-hit tree health
- Full blade mesh raise/lower animation
- Fall FX on other clients
- Gravel and sand scrape
- World loot / spawn distribution
- Single-seat cab script (mesh shows one operator seat)
- Custom mechanic overlay art
- Track damage / repair / break-off belts
- Per-side track speed while turning
- Pivot-turn tank transmission
- Track rumble sounds
