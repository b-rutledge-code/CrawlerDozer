# Track orientation (skinned belts)

**Plant (definition):** belts fit the frames — peak up, high-drive rear, on the undercarriage under force Static. **Durable fit (definition):** that plant still holds after rebuild + redeploy with the same rotate + bake + axes. **Crawl (definition):** under Fwd3, shoes stay on the oval; plant still holds.

## Target (finish line)

Skinned belts **plant and crawl at script rotate `0 0 0`**. Full plant orientation is baked into the FBX (verts + shoe heads + crawl keys in one consistent space; shoe bones stay axis-aligned for `pose.location`). Axes chosen so Assimp + rotate `0` matches the body attach.

Do not freeze a compensator script rotate as “plant done” while crawl is open. A Static-only fit under a non-zero rotate is a sample, not the finish line, when location-keyed `Track_Run` must also survive Assimp under that same rotate.

## Proven (API / plumbing)

1. Per-side skinned FBX + `VehicleSkeleton` + `playPartAnim` + speed→band Lua loads and switches bands.
2. Per-vehicle debug force is `CrawlerDozer._forceTrackBandById` in `dev/` EnterDebug, applied by wrapping `CrawlerDozer.trackBands`.
3. Non-wheel part script Y/Z are negated at render (`BaseVehicle` `rotateYZ = -1`).
4. `animate = FALSE` on a part anim keeps the clip from driving shoe motion (rest / plant check).
5. AnimationTrack bone cap is 60 per part; CR4358 pitch (~41 shoes/side + `Vehicle_bone`) fits a per-side FBX.
6. **Inner closed belt face** must weight to `Vehicle_bone` (not a crawl shoe). Weighted to shoe 0 it slides as a dark “card” under Fwd/Rev; with `Vehicle_bone` it stays put (confirmed 2026-11-27).
7. **Shoe bone tips stay armature-aligned** after plant bake. Baking rotated tips while keying armature-space `pose.location` breaks the oval on Blender reimport; axis-aligned tips + baked heads/verts keep Blender scrub on the ring.
8. **Vehicle_bone closed side faces = INNER oval, `dark`.** Closes the belt interior. Body `track_frame` keeps `track_side` carved art.
9. **CR4358 / LGP shoe envelope** (`models/shoe_dims.py`): `PLATE_LEN` U=0.1996, `PLATE_T` Z=0.012, `GROUSER_H` X=0.050, `GROUSER_W` H=0.035, `EDGE_ANGLE_DEG` I°=13, `SHOE`=0.76, `CHAIN_PITCH`=0.1715 → `SHOE_COUNT = round(PERIM/CHAIN_PITCH)`, `SHOE_OVERLAP = PLATE_LEN − PITCH`, `SHOE_STEP = 0.0015`. Lit orthographics: `models/_preview/shoe_{side,end,top}.png` from `build_shoe_ref.py`.
10. **Path-relative shoe frame:** each shoe uses belt tangent (+Y) and OUTER−INNER outward (+Z) at its arc so pads follow the oval (ground flat, wraps at idlers/sprocket).

## Observed (sample — not causal laws)

1. **Body at script rotate `0` sits correctly; belt FBXs from this `build_dozer` line at `0` have often missed** in attaches (vertical / misoriented) when plant was not fully baked for rotate `0`.
2. **Compensator Static sample (2026-11-27):** script `90 180 180` + FBX axes `Y`/`Z` + bake `(0, 180, 180)` — durable Static plant (user + rebuild). Same pair on skinned passes Static. Under **Fwd3 in PZ**, shoes fragment / spike near the machine (funky crawl). Blender reimport of that skinned FBX (axes `Y`/`Z`) keeps the oval after the axis-aligned-bone fix.
3. **Measurement that produced that Static sample:** under `90 180 180`, bake `(0, 180, 0)` → peak up, high-drive front; same FBX at script `0` → no fit; +Z yaw → bake `(0, 180, 180)` → Static fit. That bake is a **residual under the compensator**, not a full rotate-`0` plant bake.
4. **Guessed flips** (script Euler, FBX axes, mesh bake 180s without measuring the error) have revisited the same miss shapes on this line.
5. **Parked + spinning belts** have often been leftover `_forceTrackBandById` Fwd/Rev from the dev overlay — check that map first.
6. **Method B A/B (2026-11-27):** same skinned FBX, live script rotate `0 0 0`, force Fwd3. Plant wrong as expected (vertical / skewed). **Crawl still shredded** (detached / spiked shoes — no coherent oval). Clearing compensator rotate alone does not fix shoe deltas on this FBX.

## Working hypotheses (unproven)

1. Body and belt meshes take **different Assimp remaps** even with similar FBX axis flags.
2. **Full plant bake + script `0`** (re-authored anim space for rotate `0`, not just clearing script rotate on the compensator FBX) yields Static plant and Fwd3 on oval.
3. **Papa M113 crawl authoring** (workshop `M113_Tracks_1.fbx`) survives Assimp: linked shoe chain (depth ~34), **straight-line rest** heads, dense `Armature_TrackAction` (~150 frames), part rotate `0 180 0`. Our track-like compensator sample is **unparented** straight-rest + armature-space oval `Track_Run`.

## Papa vs ours (measured 2026-11-27)

| | Papa `M113_Tracks_1` | CrawlerDozer skinned (this line) |
|--|--|--|
| Hierarchy | Linked chain (parented) | Unparented shoe roots |
| Rest layout | Straight line along −Y | Straight strip (mesh + heads) |
| Clip | `Armature_TrackAction` ~150f | `Track_Run` 150f (armature-space keys) |
| Script rotate | `0 180 0` | Compensator sample `90 180 180` |
| Gate | Shipping crawl | User: track-like shape under compensator |

## Method

### A — Finish line (rotate `0` plant + crawl)

1. Author skinned export so Assimp + script `0` plants (measure Static error; bake/axes cancel it; one change per cycle).
2. Keep shoe bones axis-aligned; key crawl in the same space as baked heads; inner face → `Vehicle_bone`.
3. Rebuild → deploy → reload → fresh spawn → Static gate → Fwd3 gate.
4. On both gates: durability rebuild; freeze constants here and in `build_dozer.py`.

### B — Isolating crawl vs compensator (optional A/B)

1. Hold FBX fixed. Script rotate `0` → Fwd3. Then `90 180 180` → Fwd3.
2. Record whether shoes stay on an oval at `0` even if plant is wrong.
3. Use result to choose Method A bake/axes; do not treat compensator Static fit as the freeze.

## Two problems

| Step | Problem | Done when |
|------|---------|-----------|
| 1 | Durable plant at **script rotate `0`** | Fit + durability under `0` |
| 2 | Crawl | Fwd3 on path; step 1 still passes |

## Working baseline (in progress)

- **Body:** `vehicle_CrawlerDozer.fbx`; rotate `0`.
- **Belts:** unparented straight-rest shoes; `Track_Run` armature-space onto oval; script `90 180 180`; `TRACK_STATIC_AXIS_FORWARD/UP = Y/Z`; `TRACK_STATIC_PLANT_BAKE_DEG = (0, 180, 180)`; `Vehicle_bone` closed sides = INNER oval + `dark`; shoe tips axis-aligned.
- **Physics:** baseline knobs in `docs/recovery-plan.md`.

Build space: `+X` left, `+Y` forward, `+Z` up (`models/build_dozer.py`).

## Next step

Finish-line plant at script `0` after crawl quality settles. Shoe frame: `path_pair_at_outer_s` + `shoe_axes` (outward kept when fixing side).

## Open problems

1. Finish-line plant at script `0` after crawl lands.

## Out of scope

- Treating observations as Assimp or mesh universal laws
- Guessed 180° / axis / Euler roulette as plant restore
- Freezing compensator rotate `90 180 180` as done while crawl fails
- Crawl while Static does not fit
- SportsCar door Euler on belts; global `_forceTrackBand`; physics knobs while tuning tracks
- Linked shoe-chain reparent on this mesh (PZ shred on 2026-11-27 attempt)
- Oval-rest bind for shoes (regressed track look 2026-11-27); closed sides use INNER oval on Vehicle_bone instead
