# Crawler Dozer – Physics baseline

Frozen ride/drive knobs in `42.20/media/scripts/vehicle_crawlerdozer.txt` while doing track or mesh work:

| Knob | Value |
|------|-------|
| `model.offset.y` | `0.12` |
| `mass` | `1600` |
| wheel Y (all four) | `-0.0800` |

Skinned `TrackLeft` / `TrackRight` (and sprockets) animate via `TrackAnim` (`_skipTrackAnim = false`). Part rotate stays at the shipping compensator `90 180 180` until a rotate-`0` plant is finished (see `docs/track-orientation.md`).

## Out of scope

- Changing `model.offset.y`, `mass`, or wheel Y during track-orientation iteration
