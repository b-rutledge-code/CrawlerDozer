# Crawler Dozer – Requirements (v0.2.0)

## Real-world target

Caterpillar **D4H LGP** forestry OROPS with **Cat 54 towing winch + short arch** (closest match to the reference photos / 1993 D4HTSK package). High-drive triangular track profile, wide LGP undercarriage, open four-post canopy with framed screens (diamond side + corner, square-grid rear), yellow sweeps with yellow roof mesh over the hood/stack, tall hood with black grill, concave 6-way blade, rear winch case with cable drum, short fairlead arch, and integral drawbar.

### Reference photos

- [Exterior 3/4](reference/d4h-forestry-exterior.jpg) — yellow sweeps, yellow roof mesh over stack, framed side/rear screens, open front
- [Cab interior](reference/d4h-forestry-cab-interior.jpg) — diamond side mesh, square-grid rear, yellow frames, rear-corner quarter panel
- [Side-rear corner](reference/d4h-forestry-side-rear.jpg) — trapezoid corner panel at rear ROPS post, thick yellow side-screen frame

## v1 behavior

1. **Driveable vehicle** – Script name `Base.CrawlerDozer`. Single operator seat (`FrontLeft`, left-side entry only), full drivetrain parts (engine, battery, gas tank, tires, brakes, suspension, left cab door).
2. **Handling** – `maxSpeed = 7`, high mass, high wheel friction, `steeringClamp = 0.40` for crawler turns at crawl speed, plus low-speed yaw assist so steer input yaws the chassis under PZ’s wheeled controller.
3. **Mesh** – Custom Blender body (`CrawlerDozer_Body`) matching D4H LGP forestry OROPS with Cat 54 rear winch (case under tank, drum in throat, short arch + fairlead rollers, drawbar clevis); hidden roller wheels inside track frames.
4. **Textures** – Construction-yellow shell, mask, lights, wheel (two UV channels for `vehicle_multiuv`).
5. **Spawn** – Debug / pz-dev only. No world spawn tables.
6. **Blade** – Remappable `Toggle Dozer Blade` while driving cycles `modData.bladeHeight` through **Up → Ground → Dig → Up**. The blade assembly is a separate static part; clients hinge it about the C-frame rear pin between Up (−28°, ~0.9 m tip rise), Ground (0°), and Dig (+10°, tip just under grade). A full Up↔Dig sweep takes 1.5 s; adjacent steps take a proportional share. While Dig is selected, client dig drag closed-loop clamps travel near 1.0 km/h.
7. **Tree push** – Blade fully digging, forward gear with gas held, crawl or jammed at 0 km/h at or under 5 km/h, with the blade attachment square on an IsoTree trunk starts a push. Each tick applies a plant-hit impulse so crawl speed bleeds and the pedal has to stay down. Hold time is `max(1000, size * 500)` ms from `IsoTree:getSize()` (1–8). While locked, proximity cutaway translucency is forced opaque on that trunk. The push continues while the blade stays near that trunk, forward throttle is held (350 ms bounce grace), gear stays forward, and speed stays at or under 5. Leaving Dig, leaving the seat, reverse/backoff, blade off the trunk, or releasing forward throttle clears the push on client and authority.
8. **Tree knock** – When the push completes, the standing tree is removed, the driver sees a tip-over with the `FallingTree` sound, then the vanilla chop mix of logs and a stump when that tree defines one.
9. **High-speed trees** – Blade fully digging above 5 km/h uses vanilla vehicle/tree collision.
10. **Dirt scrape** – Blade fully digging and moving forward clears bushes, grass/plants, and small pickable stones on the scoop squares (blade ± 1 sideways), then turns those squares into dirt floor `blends_natural_01_64` / `pouredFloor = dirt`. Squares that already wear that dirt sprite stay dirt after clutter is cleared. Ore boulders (`boulders_*`, `crafting_ore_*`) and trees are left for the knocker / untouched.
11. **Animated tracks** – Left and right belt parts (`TrackLeft` / `TrackRight`) and matching sprockets play the skinned clip `Track_Run` through `playPartAnim`. A client driver maps each side’s differential track rate (speed ± steering) to Static / Fwd1–5 / Rev1–5 for every dozer in the local player's cell. Physics wheels stay as hidden rollers.
12. **Grounded crush** – Engine running, and either `|speed| >= 0.5` km/h or the gas pedal is held at a jam (0 km/h, same as tree push): prone / crawler / on-floor zombies and active B42 ragdolls (alive or dead) in the chassis footprint. Already-grounded targets finish immediately; upright ragdolls keep simulating for at least ~1.2 s and until they hit the ground (hard cap ~2.5 s), then settle (`releaseRagdollController` + clear physic-hit / ragdoll-fall / vehicle-collision flags) and die (`Kill` / `die` attributed to the driver) with a throttled `VehicleRunOverBody` squish (~500 ms). Corpses in that footprint get `modData.corpseSize = 0.05` so vanilla wheel-squish impulse stays small. **Blade Up:** the same settle + kill + soften also covers the nose strip ahead of the chassis so tracks can roll over. Ground and Dig keep under-hull-only crush. Driver `OnPlayerUpdate` scans; authority is `crushZombies`.
13. **Cab dwell meter** – Driver in `Base.CrawlerDozer`. While `|speed|` is at or under clear (~3.0 km/h) and at least one upright (non-prone) zombie is in the left cab step (`SeatFrontLeft`, 0.4725 box flush to the left track outer), a pressure meter fills. Fill time is 12 s with one upright in-area; rate multiplier `1 + 0.5 * (count - 1)` capped at 2.5×. **Pressure:** driver stays bite-protected. Forced hull thumps (`ZombieThumpVehicle`) play while **2+** upright zombies are actively attacking the dozer (`AttackVehicleState` on the driver); interval/volume scale with meter fill. **Imminent** (meter ≥ 0.75 or ≤ 2 s to breach): climb-on scramble (`CrawlerDozerClimbOn`) retriggers; pack thumps continue under the 2+ rule. **Breach** (meter full): `DoorFrontLeft` inventory item cleared so vanilla `AttackVehicleState` seated bites apply from the left step; Zombies Drag Down can finish a pack. Door stays closed (no alarm chime). **Raise blade to clear:** blade Up and `|speed| > 3.0` drains the meter (~2–3 s full→empty) and ends breach; Ground/Dig crawl holds the meter. Once breached, the seat stays biteable from the left step through raise/accel until clear speed or exit while upright zombies remain in `SeatFrontLeft`. With zero upright zombies in that area while stopped, the meter bleeds slowly and leaves breach after a few seconds of quiet. Enter, exit, empty seat 0, and `Init.Door` restore the door item so a dozer starts protected. Boarding and exit use the left cab step (`SeatFrontLeft`).
14. **Trailer hitch** – Vanilla `attachment trailer` sits on the Cat 54 drawbar clevis so trailers hook from the winch hitch.
15. **Recovery winch** – 15-tile vehicle-to-vehicle recovery via the `V` vehicle radial only (no inventory rope). States on dozer `modData.winch`: `stowed` → `carrying` (player holds the free hook) → `hooked` (cable to another vehicle’s `trailer` / `trailerfront`). Outside at the dozer rear: Grab / Stow / Unhook. Walk while carrying is clamped at 15 tiles from `winchfairlead`; jog/sprint, entering a vehicle, or death auto-stows. Outside at a target vehicle while carrying: Hook Winch. Driver seat while hooked: Reel In / Stop Reeling / Unhook (reel needs engine running). Cable draws as a textured braided wire-rope ribbon (`crawlerdozer_winch_cable.png` via `SpriteRenderer`) from the fairlead. Reeling releases the target’s parking brake and drives a closed-loop Bullet velocity pull via `addImpulse` at the horizontal hitch offset so the hooked bumper yaws toward the cable and the car rolls through real collisions; driving past `cableLength` applies the same controller as taut-line drag. Fully reeled stops at ~1.8 tiles; breakaway unhooks past ~18 tiles. Brakes restore on stop / unhook / exit.

## Out of scope

- Ore boulder, fence, wall
- Standing / upright zombie smash
- Stone loot from scrape
- Axe-style multi-hit tree health
- Ground-level corpse scoop
- Blade angle / tilt / pitch (VPAT 6-way)
- Independent blade poses for many concurrent dozers (script model transform is shared)
- Fall FX on other clients
- Gravel and sand scrape
- World loot / spawn distribution
- Passenger seat / right-side cab entry and vulnerability
- Custom mechanic overlay art
- Track damage / repair / break-off belts
- Track rumble sounds
- Survivable yank-onto-ground eject
- Open/close door or window UI for cab exposure
- Winch targets beyond vehicles (trees, posts, corpses, world objects)
- Self-recovery (anchor to a tree/post and reel the dozer toward the anchor)
- Automatic handoff into vanilla `attachTrailer` (drawbar hitch still works normally)
- Dedicated reel keybind (controls stay on the `V` radial)
- Tall full logging A-frame / animated spinning drum / multi-segment catenary rope
