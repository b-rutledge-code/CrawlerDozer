# Winch mesh (fairlead + case)

Cat 54 rear winch on the dozer: open yellow case with visible drum, compact short-arch fairlead, cable exit through the roller throat.

## Refs

- [Allied Fig 4 — W3C winch case](reference/allied-w3c-fig-19.png)
- [Allied Fig 5 — Fairlead Assembly](reference/allied-w3c-fig-20.png)
- [D4H TSK arch + winch side shot](reference/d4h-tsk-arch-winch-listing.jpg)

## Target geometry (`models/build_dozer.py`)

### Case / drum

- Envelope `±0.36`, `y = -2.10..-1.50`, `z = 0.50..0.98`
- Side cheeks + deck + floor + forward bulkhead; **open rear throat** so the 3D drum reads
- Drum at `(-1.96, 0.74)`: **spooled** cable pack radius `0.15 m` (`"winch_drum"` strip chart), dark flanges `0.17 m`
- Materials: case `"yellow"`; cheek rear faces use `"winch"` UV chart

### Fairlead (compact)

On the case deck (`z ≈ 0.98`), over the drum throat:

1. Thick **box posts** (~0.10 m section) at `±0.20`, slight aft lean
2. Solid **header** and **bottom rail** spanning ~`±0.25`
3. Side cheeks closing the roller window
4. **4-roller throat**: top + bottom horizontals (~`±0.14`), left + right verticals (~`±0.16`)
5. Throat center ≈ `(0, -2.16, 1.48)` — cable exits through the slot
6. Arch head ~1.60–1.70 m (short package)

Fairlead structure `"yellow"`; mouth rollers `"fairlead_roll"` (grained greasy steel swatch).

### Drawbar

Steel clevis under the case rear; **vertical** hitch pin.

## Attachment

Cable origin (`winchFairleadWorld`): drawbar `trailer` attachment XY + `WINCH_FAIRLEAD_ABOVE_TRAILER` (0.12 world Z) into the case throat. Keeps the line on the rear winch station; high script Y at that XY iso-projects into the ROPS screen.

## Paid-out cable

Braided round wire-rope ribbon in `WinchControl.lua`: `crawlerdozer_winch_cable.png` tiled via `getRenderer():render` along the screen-space perpendicular (stress tint past 10 tiles).

## Rebuild → deploy → verify

```bash
blender -b --python models/build_dozer.py -- --body-only
python3 scripts/paint_textures.py
./scripts/deploy.sh
```

In-game rear 3/4 and side: yellow case with visible spooled drum, narrow fairlead, four rollers, braided cable from the throat slot.

## Out of scope

- Tall grapple / cab-height A-frame
- Gameplay / WinchServer changes
- Older versioned folders
