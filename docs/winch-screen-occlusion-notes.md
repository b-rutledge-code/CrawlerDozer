# Winch cable × MetalBars occlusion — lab notes

Working notes for security-screen cable depth. Hook attach (tile center, `WINCH_SCREEN_Z_OFFSET = 0.50`) is signed off — leave it alone.

## Target

- Cable ribbon sits **behind** MetalBars the same way zombies do (bars in front of the line where the grate is between camera and cable).
- Approach in open air stays continuous (no mid-air chop in the parking lot).
- Real walls / garage / dozer / vehicles keep solid software occlusion.
- Hook stays dead-center on the panel tile at ~⅔ up (`tx/ty = tile+0.5`, `tz = floor + 0.50`).

## Why this is hard

Cable draws in `Events.OnPostRender` via `getRenderer():render` into the player FBO (`WinchControl.lua`). That pass is **after** world tile-depth. Zombies participate in B42 `TileDepthShader` sorting; the ribbon does not, so without software clip it always paints on top of the grate.

Software clip (`visibleSpans` / `occludeInterval` / camera ray `(+3,+3,+1)`) can fake “behind bars,” but a fat AABB reads as a solid wall.

## Attempts (this session)

| # | Change | Result |
|---|--------|--------|
| 1 | Fat world face slabs on screens (`EXTERIOR`/`DEPTH`/`FACE_PAD` same as walls) + volume `clipSpansInsideBoxes` + camera-ray `T_MAX` | Tip hid; open-air approach chopped — “solid wall.” Neighbor window/WallN on the same tile made it worse. |
| 2 | Forced `appendAnchorOccluder` screen/garage slab when collection missed flags | Same solid chop; ensured a box existed, did not fix grate vs masonry. |
| 3 | Lower Z `1.20 → 0.50`, drop X nudge, tile-center XY | Hook height/aim signed off (“hook hit right spot”). Occlusion still wrong. |
| 4 | Separate `screenBoxes`: thin face + camera-ray only; skip volume clip for screens; skip fat wall volumes on screen tiles | Still read as opaque face / mid cut, or tip still over bars depending on slab size/`T_MAX`. |
| 5 | Tip-hide last ~0.16 world units of final segment only | Hard cut at outer face of grate — still “solid wall,” not mid-panel behind bars. |
| 6 | No screen software occlusion at all (full spans to tip) | Cable continuous; **drawn entirely on top of MetalBars** (current user complaint). Confirmed via debug: `kind=screen`, `spans=1`, full last segment. |
| 7 | `renderer:glDisable(2929)` / `glDepthFunc(ALWAYS)` / `glDepthMask(false)` around screen ribbon | No visible change. Queued GL state does not defeat tile-depth the way zombies use it. |
| 8 | `renderer:glClear(256)` (depth bit) before screen ribbon | No visible change. |
| 9 | Move draw to `Events.OnPostUIDraw` (UIManager depth off) with existing FBO `worldToFbo` | Path coords wrong in UI space — fragments / wrong placement. |
| 10 | `OnPostUIDraw` + raw `isoToScreenX/Y` | Placement broken (cable floated in corner). Reverted to `OnPostRender` + `worldToFbo`. |
| 11 | Nudge attach XY toward exterior / into tile / wall face (`into` 0.10–1.15) to chase iso mid-panel | Moved tip on sprite; **did not** fix on-top-of-bars. User: stop moving the target. Reverted to tile center + `Z=0.50`. |
| 12 | Thin edge-face `screenBoxes` + camera-ray only + center hook | Cable still **on top** of grate; zombies correctly behind. |
| 13 | Mid-tile thin **band** (`BAND_MID=0.50`, `BAND_HALF=0.14`) + volume clip + short camera-ray; hook unchanged | Tip inside band is hidden — cable no longer paints over mid-panel. Still a **hard cut** at the band edge (not “through gaps like zombies”). Daytime shot 2025-12-11. |
| 14 | Shift band toward outdoor face: `BAND_MID=0.32`, `BAND_HALF=0.22` (~0.10–0.54) | Cut sits nearer the outdoor face of the grate. Still a hard AABB tuck — not bar gaps. **Looks like a moved target, but tip is still 13593.5/1531.5/0.50** — only the ribbon is volume-clipped. |
| 15 | Drop AABB bands; FBO→UV + silhouette clip. **Findings:** `TileDepthTexture.getPixel` dead after GPU upload (`!keepPixels`). Atlas PNG has tile19 data; Lua sees `-1`. `ObjectRenderInfo` throws. FBO+bias tip `uv=(64,120)`. **Smoke test:** solid panel → `screenSpanDump solidSamples=16/33 spans=0.00-0.52` — clip pipeline works (last half of tip segment removed). **Interim:** procedural horizontal slats (`PERIOD=5 THICK=3`) in that UV panel. Approach still draws over bars where world points map outside panel UV (iso overlap). Real mask needs Java/`keepPixels`. EnterDebug depthProbe trimmed (Kahlua 200-local). | Gaps on tip half only. |
| 16 | **FBO-rect bar clip + pad:** sample drawn cable in FBO; sprite rect = bias + `PAD=48`; stripes. Neighbor pads filled gaps until **absolute FBO-Y phase**. Looked dashed in logs but **misaligned with MetalBars**, tip half often fully eaten, **broke on zoom out**. | Reverted. |
| 17 | **Revert procedural FBO stripes.** Restore zoom-safe world mid-tile screen band (`BAND_MID=0.32 HALF=0.22`) + short camera-ray. Cable half-width tracks zoom (`CABLE_HALF_W * zoom`). True through-gap needs Java/`keepPixels` — Lua cannot read depth atlas after GPU upload. | Stable tip tuck; no fake gaps. |
| 18 | User: tip/near-end of cable becomes visible. **Cause A:** `reload_lua_file` stacked `OnPostRender` — old #16 stripe drawer kept painting tip gaps on top of #17. **Cause B (clean restart):** tip volume-clip works (`spans=0.00-0.60`, tip half removed) but approach still draws **over the outdoor face of the MetalBars sprite** (iso: sprite covers world Y south of mid-band). “Near the end I can see it” = stub just before the hard cut sitting on top of the grate, not through-bar gaps. | Restart clears stack. Band cannot match sprite silhouette. |
| 19 | User: cable cut off **before** the target. Outdoor-shifted `#14/#17` band (`MID=0.32 HALF=0.22`) chopped short of the hook. Restore tip-centered band (`MID=0.50 HALF=0.14`, same as #13). Hook attach unchanged. Client restart (no `reload_lua_file` stack). | Still early cut — camera-ray was the remaining chop. |
| 20 | Drop screen **camera-ray** (`clipSpansByBoxes` + `SCREEN_OCCLUDE_T_MAX`). Screens = tip-centered **volume only** (`clipSpansInsideBoxes`). Ray was hiding approach ~1 tile short of the grate whenever `(+3,+3,+1)` hit the band within `tMax`. | Cable runs to band edge; tip still tucked. |
| 21 | **`keepPixels` + real `TileDepthTexture` sampling.** `tileset:setKeepPixels(true)` then `reload()` when CPU pixels were cleared after GPU upload; clip spans where `getPixel >= 0` (bar) inside the grate tile; gaps (`-1`) stay visible. Drop AABB screen band. Probe: `kept=true` but raw UV `(0,-64)` OOB — apply texel bias `U+64 V+184` → tip `~(64,120)`. | API works at tip; visual still on-top (face gate). |
| 22 | Drop `worldBehindScreenFace` gate. Iso overlap puts cable over MetalBars while world Y is still outdoor — face gate skipped depth samples on the stretch that looked wrong. Clip purely on in-bounds depth UV + `getPixel >= 0`. Probe: `solid=13/49 spans=0.00-0.49` (tip half eaten as a block). User: cut moved (not same place); still not bar-gap dashes. | Cut moved; neighbor tiles over-clipped. |
| 23 | **Tip-tile-only depth clip.** `nOcc=3` neighbor MetalBars were mapping the same cable into their depth atlases and marking false solids → hard mid-cut. Filter `screenDepths` to `floor(ax),floor(ay)` before `visibleSpans`. User: cut moved closer to tip. Probe `spans=0.00-0.74 nOcc=1`. | Still hard tip tuck, not bar dashes. |
| 24 | **Tip-relative FBO → depth UV.** Tile-origin+bias jumped into a solid atlas block. New: `UV = (64,120) + (cableFbo - tipFbo)/zoom` so the ribbon walks the MetalBars silhouette in the same FBO space it’s drawn. | Expect dashed solid/gap spans near tip. |

### Why #12 failed (geometry)

WallN face slab sits on the **north edge** (`sy`). Hook tip is tile center (`sy+0.5`). Camera ray is `(+3,+3,+1)` (toward viewer = further **south** / +Y). The north-edge slab is **not** between tip and camera, so `occludeInterval` never hides the tip — ribbon stays on top of the sprite. Edge-face camera-ray can only chop the approach (or nothing useful).

### Why GenericDrawer is deferred

`TextureDraw.GenericDrawer` is an **abstract Java** class (`render()`). Lua cannot subclass it. A render-thread `IndieGL.disableDepthTest()` drawer needs a small Java helper / companion — not a pure Lua one-liner.

## Current code state (after #24)

- **Attach:** signed off — tile center + `WINCH_SCREEN_Z_OFFSET = 0.50`. Do not nudge.
- **Walls/garage/trees/solids:** fat slabs + volume + camera-ray.
- **Screens:** tip-tile `TileDepthTexture` (`setKeepPixels` + `reload`); UV = tip `(64,120)` + FBO delta from hook; hide solid texels / keep gaps.
- **Draw:** `OnPostRender` + FBO coords; ribbon half-width `max(MIN, CABLE_HALF_W * zoom)`.
- **Constants:** `SCREEN_DEPTH_STEPS=48`, `SCREEN_DEPTH_TIP_U=64`, `SCREEN_DEPTH_TIP_V=120`.

## Verified facts

- Always `scripts/deploy.sh` + `reload_lua_file` for live Lua — but **`Events.OnPostRender.Add` stacks** on reload. After ribbon/occlusion edits, **restart client** (or `reset_lua`) so only one drawer runs.
- Edge-face camera-ray cannot hide a center tip (slab not between tip and camera).
- Mid-tile volume band tucks tip center (`spans` drop the tip half); AABB cannot punch bar gaps; outdoor sprite face still gets approach cable on top (iso).
- `TileDepthTexture.getPixel` is `-1` after GPU upload unless `TilesetDepthTexture.setKeepPixels(true)` (then `reload()` if CPU pixels already cleared).
- World-face gate skips depth samples on iso-overlapped approach; clip on in-bounds UV instead.
- Zombies behind MetalBars = engine tile-depth; ribbon is a post-world overlay (also draws over lot zombies).
- `GenericDrawer` needs Java (abstract); not doable from Lua alone.

## Decompiled finds that help

| API / asset | Where | Why it matters |
|-------------|--------|----------------|
| `TileDepthTexture` (`@UsedFromLua`) | `zombie.tileDepth.TileDepthTexture` | `getPixel(x,y)` / `getPixels()` — per-texel depth for a tile. Exposed via `LuaManager.setExposed`. |
| `TileDepthTextureManager.getInstance()` | same package | `getTextureFromTileName(name)` / `getTexture(tileset, index)`. |
| `IsoSprite.depthTexture` | `IsoSprite` (also exposed) | Live sprite on the MetalBars object already points at its depth map when assigned. |
| `DEPTH_location_shop_mall_01.png` | `media/depthmaps/` | Depth atlas for the mall MetalBars tileset we hook (`location_shop_mall_01_*`). |
| `IsoDepthHelper.calculateDepth(x,y,z)` | `zombie.iso.IsoDepthHelper` | Engine’s world→depth scalar (how characters sort vs walls). **Not** confirmed Lua-exposed; may need mirror of the formula in Lua. |
| `TileDepthShader` / `TileDepthModifier` | used by `IsoSprite.render` | How zombies end up behind bars: sprites write/test against tile depth textures during world render. Our ribbon is `OnPostRender` and skips that path. |
| `TextureDraw.GenericDrawer` | abstract Java | Render-thread hook for `IndieGL.disableDepthTest()` — needs a tiny Java class, not pure Lua. |

**Lua depth-atlas finding:** mall MetalBars mid-panel texels are a filled silhouette (`getPixel >= 0`), not empty bar gaps. Silhouette clip can hard-tuck the tip; it cannot match zombie through-gap sorting.

## Constraint

- **Lua-only Workshop mod** — no Java companion / `GenericDrawer` / custom jar. Tile-depth world-pass draw is out of scope.

## Remaining choices (Lua-only)

1. **Hard tip tuck** — keep tip-tile depth silhouette cut (cable ends into the grate).
2. **No screen occlusion** — full ribbon to tip (cable on top of MetalBars).

## Files

- `42.20/media/lua/client/CrawlerDozer/WinchControl.lua` — ribbon, `visibleSpans`, world/screen occluders
- `42.20/media/lua/shared/CrawlerDozer/CrawlerDozerConfig.lua` — `WINCH_SCREEN_Z_OFFSET`, `winchAnchor`
- `docs/agent-brief.md` — one-line winch occlusion summary
