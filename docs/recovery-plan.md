# Crawler Dozer – Recovery Plan

## Goal

Stable drive and ride height first. Animated track parts second, with physics frozen.

## Phase 1 — Drive baseline (current)

Restore and verify the committed physics that already drove, stopped, and sat on the ground.

**Frozen knobs** (`42.20/media/scripts/vehicle_crawlerdozer.txt`):

| Knob | Value |
|------|-------|
| `model.offset.y` | `0.12` |
| `mass` | `1600` |
| wheel Y (all four) | `-0.0800` |

**Visuals this phase:** Belts live on the body FBX. `TrackLeft` / `TrackRight` stay in the script with `Default` hidden; `TrackAnim` stays skipped (`CrawlerDozer._skipTrackAnim = true`).

**Verify (fresh spawn after deploy + client reload of scripts):**

1. Fresh-spawn `debugZ` ≈ `0.13` (measured with these knobs on the current body mesh)
2. Engine + W → sustained crawl speed > 0
3. Release W / brake → vehicle stops (no float-coast)
4. Belts look planted with the body

Gate: all four pass before Phase 2. Phase 1 gate is met when verify 1–3 hold in-game; verify 4 is a visual check.

## Phase 2 — Track parts (after Phase 1 gate)

1. Export `CrawlerDozer_Track_L` / `_R` as sibling meshes in `vehicle_CrawlerDozer.fbx` (vanilla `SportsCar|Door` pattern). Body mesh has frames only; belts are part meshes.
2. Wire part `Default` to those models; `Init.Track` shows them. Confirm orientation matches the old body-embedded belts. Physics knobs stay frozen.
3. Shared `VehicleSkeleton` + `Track_Run` in that same FBX; track models `static = FALSE`; `TrackAnim` on (`_skipTrackAnim = false`). Confirm Static / Fwd / Rev bands while crawling.
4. Part model rotate locked at `90 180 180` (peak up, high-drive rear). Mesh object Euler `0` under `VehicleSkeleton`.

## Out of scope

- Changing `model.offset.y`, `mass`, or wheel Y while working on tracks
- Ride-height experiments for “belts look better”
- MP verification until Phase 1 is green
- Blade / scrape / tree work
