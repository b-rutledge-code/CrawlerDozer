"""Build the Caterpillar D4H LGP forestry OROPS (winch) crawler dozer mesh for Project Zomboid.

Run inside Blender (Scripting tab > open this file > Run Script), or:
  blender -b --python models/build_dozer.py
Then repaint: python3 scripts/paint_textures.py

The script:
  1. builds CrawlerDozer_Body (shell + track frames) and CrawlerDozer_Wheel,
  2. builds CrawlerDozer_Blade as its own static mesh (C-frame + moldboard),
  3. builds per-side skinned track FBXs (unparented straight-rest shoes +
     armature-space Track_Run onto the high-drive oval),
  4. builds per-side skinned peak sprocket FBXs (Track_Run spins PERIM/(2πR) turns),
  5. writes models/atlas.json (the UV chart layout that scripts/paint_textures.py paints),
  6. exports FBX files into the mod's media/models_X/vehicles folder.

Dimensions are metres on the real machine (D4H Series II / LGP: 4.26 m long
with blade, 2.97 m to the top of the ROPS, 1.68 m gauge, 760 mm LGP shoes from
CR4358 letter map, 2.23 m of track on the ground, 0.376 m ground clearance).
Axes while building: +X = vehicle left, +Y = forward, +Z = up, Z = 0 on the ground.
"""
import bpy
import bmesh
import json
import math
import os
import sys
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from shoe_dims import (
    SHOE, PLATE_T, GROUSER_H, GROUSER_W, BELT_T, PLATE_LEN, CHAIN_PITCH,
    SHOE_STEP, EDGE_ANGLE_DEG, EDGE_RUN,
)
MOD = os.path.dirname(HERE)
MEDIA = os.path.join(MOD, "Contents", "mods", "CrawlerDozer", "42.20", "media")
FBX_DIR = os.path.join(MEDIA, "models_X", "vehicles")
TEX_DIR = os.path.join(MEDIA, "textures", "Vehicles")
ATLAS_JSON = os.path.join(HERE, "atlas.json")

# --- Game scale -------------------------------------------------------------
# Vanilla pickup: 0.868 script units wide for a 2.0 m truck => 0.42 units per metre.
SCRIPT_UNITS_PER_M = 0.42
MODEL_SCALE = 0.59            # `scale` on the model blocks in vehicle_crawlerdozer.txt
K = SCRIPT_UNITS_PER_M / MODEL_SCALE   # raw mesh units per metre
ORIGIN_H = 0.50               # mesh origin sits this many metres above the ground
TEX = 1024
PAD = 4

# Mesh object Euler under VehicleSkeleton.
TRACK_MESH_EULER_DEG = (0.0, 0.0, 0.0)
# Baked into belt verts/bones so VehicleSkeleton object scale is 1.0 (Papa / SportsCar).
# Body mesh object scale stays 0.01.
TRACK_SKELETON_DATA_SCALE = 0.01
# Frozen durable plant (2026-11-27): Assimp + script rotate 90 180 180.
# Axes Y/Z; measured bake under that rotate (peak up / high-drive rear).
# Same pair on static and skinned belt exports.
TRACK_STATIC_AXIS_FORWARD = "Y"
TRACK_STATIC_AXIS_UP = "Z"
TRACK_STATIC_PLANT_BAKE_DEG = (0.0, 180.0, 180.0)
def track_mesh_euler():
    rx, ry, rz = TRACK_MESH_EULER_DEG
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")


def plant_bake_matrix(euler_deg=None):
    """4x4 for TRACK_STATIC_PLANT_BAKE_DEG (or override). Identity if bake is 0."""
    if euler_deg is None:
        euler_deg = TRACK_STATIC_PLANT_BAKE_DEG
    rx, ry, rz = euler_deg
    if rx == 0.0 and ry == 0.0 and rz == 0.0:
        return None
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix().to_4x4()


def plant_bake_vec(v, euler_deg=None):
    """Apply plant bake to a vector; no-op if bake is 0."""
    R = plant_bake_matrix(euler_deg)
    if R is None:
        return Vector(v)
    return R @ Vector(v)


def apply_mesh_plant_bake(obj, euler_deg):
    """Bake XYZ Euler into mesh verts (object rotation stays 0 for export)."""
    R = plant_bake_matrix(euler_deg)
    if R is None:
        return
    obj.data.transform(R)
    obj.data.update()


def track_data_vec(v):
    """mesh_xyz / shoe-rest point → skeleton data space (scale 1 armature)."""
    return Vector(v) * TRACK_SKELETON_DATA_SCALE

# --- Machine dimensions (metres) ---------------------------------------------
# Shoe envelope (SHOE, PLATE_*, GROUSER_*, BELT_T, SHOE_STEP, EDGE_*) from shoe_dims.py
GAUGE = 1.68
RECESS = 0.07                 # how far the undercarriage sits inside the belt edge
IDLER_Y = 1.115               # idler centres; 2.23 m of track on the ground
IDLER_R = 0.36
SPROCKET = (-0.60, 0.98, 0.36)   # y, z, radius (elevated final drive)
CLEARANCE = 0.376
BODY_REAR = -1.80
NOSE_FRONT = 1.62             # 3.42 m without blade
BLADE_W = 2.584               # D4H Series II standard blade (8.5 ft)
BLADE_FRONT = 2.46            # 4.26 m with blade
WINCH_REAR = -2.18            # drawbar clevis tip (furthest rear); case throat at -2.10
ROPS_TOP = 2.97
EXHAUST_TOP = 2.78
BELT_U = 0.6                  # belt chart is compressed along its length

WHEEL_R = 0.12                # hidden roller model that stands in for the game wheel
WHEEL_W = 0.16

# Forestry OROPS screens: flat 3D lattice (vehicle_multiuv has no alpha cutout).
SCREEN_BAR = 0.012             # roof mesh strand width (in-plane)
SCREEN_THICK = 0.008           # roof mesh strand thickness (out of plane)
SCREEN_FRAME = 0.04            # roof / header rail size
SCREEN_PITCH = 0.12            # cell size (readable at PZ iso; denser reads solid)
SCREEN_Z0 = 1.72              # console / tank top
SCREEN_Z1 = 2.87              # canopy underside
CAB_SCREEN_BAR = 0.009         # cab wire strand width (lighter so yellow frames lead)
CAB_SCREEN_THICK = 0.007       # cab wire strand thickness (out of plane)

assert abs(PLATE_T + GROUSER_H - BELT_T) < 1e-9, "PLATE_T + GROUSER_H must equal BELT_T"

def newell(pts):
    n = Vector((0.0, 0.0, 0.0))
    for i, p in enumerate(pts):
        q = pts[(i + 1) % len(pts)]
        n.x += (p[1] - q[1]) * (p[2] + q[2])
        n.y += (p[2] - q[2]) * (p[0] + q[0])
        n.z += (p[0] - q[0]) * (p[1] + q[1])
    return n.normalized() if n.length > 1e-12 else n


def project(axis, p):
    """2D chart coordinates (right, up) of a point seen from outside along `axis`."""
    x, y, z = p
    if axis in ("x", "x+"):
        return (y, z)
    if axis == "x-":
        return (-y, z)
    if axis == "y+":
        return (-x, z)
    if axis == "y-":
        return (x, z)
    return (x, y)  # z+


class Builder:
    def __init__(self):
        self.faces = []    # (points, chart name, chart uvs, normal)
        self.charts = {}

    # -- charts --
    def planar(self, name, axis, a0, a1, b0, b1):
        self.charts[name] = dict(kind="planar", axis=axis, a0=a0, b0=b0, w=a1 - a0, h=b1 - b0)

    def strip(self, name, w, h):
        self.charts[name] = dict(kind="strip", w=w, h=h)

    def swatch(self, name, px=40):
        self.charts[name] = dict(kind="swatch", px=px)

    # -- geometry --
    def add(self, pts, tex, hint=None, uv=None):
        pts = [tuple(float(c) for c in p) for p in pts]
        n = newell(pts)
        if hint is not None and n.dot(Vector(hint)) < 0:
            pts = pts[::-1]
            uv = uv[::-1] if uv else None
            n = -n
        c = self.charts[tex]
        if c["kind"] == "planar":
            uvs = [(a - c["a0"], b - c["b0"]) for a, b in (project(c["axis"], p) for p in pts)]
        elif c["kind"] == "strip":
            uvs = list(uv)
        else:
            ax = max(range(3), key=lambda i: abs(n[i]))
            i, j = [(1, 2), (0, 2), (0, 1)][ax]
            aa = [p[i] for p in pts]
            bb = [p[j] for p in pts]
            ext = max(max(aa) - min(aa), max(bb) - min(bb), 1e-6)
            uvs = [((p[i] - min(aa)) / ext, (p[j] - min(bb)) / ext) for p in pts]
        self.faces.append((pts, tex, uvs, n))

    def box(self, x0, x1, y0, y1, z0, z1, tex, faces=None, skip=""):
        if x0 > x1:
            x0, x1 = x1, x0
        quads = {
            "x+": ([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], (1, 0, 0)),
            "x-": ([(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)], (-1, 0, 0)),
            "y+": ([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], (0, 1, 0)),
            "y-": ([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], (0, -1, 0)),
            "z+": ([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], (0, 0, 1)),
            "z-": ([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)], (0, 0, -1)),
        }
        skipped = skip.split()
        for side, (pts, hint) in quads.items():
            if side not in skipped:
                self.add(pts, (faces or {}).get(side, tex), hint)

    def tube(self, path, size, tex):
        """Square-section tube along a polyline, open at both ends."""
        h = size / 2
        rings = []
        for i, p in enumerate(path):
            p = Vector(p)
            t = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
            side = Vector((1, 0, 0)) - t * t.x
            if side.length < 1e-4:
                side = Vector((0, 1, 0)) - t * t.y
            side.normalize()
            up = t.cross(side).normalized()
            rings.append([p + side * h + up * h, p - side * h + up * h,
                          p - side * h - up * h, p + side * h - up * h])
        for a, b in zip(rings, rings[1:]):
            ctr = (sum(a, Vector()) + sum(b, Vector())) / 8
            for k in range(4):
                pts = [a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]]
                mid = sum(pts, Vector()) / 4
                self.add(pts, tex, tuple(mid - ctr))

    def cyl(self, c0, c1, r, n, tex, cap1=None, cap0=None):
        c0, c1 = Vector(c0), Vector(c1)
        ax = (c1 - c0).normalized()
        ref = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
        u = ax.cross(ref).normalized()
        v = ax.cross(u)
        rot = math.pi / n

        def ring(c):
            return [c + (u * math.cos(rot + 2 * math.pi * k / n) + v * math.sin(rot + 2 * math.pi * k / n)) * r
                    for k in range(n)]

        r0, r1 = ring(c0), ring(c1)
        mid_axis = (c0 + c1) / 2
        for k in range(n):
            pts = [r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]]
            d = sum(pts, Vector()) / 4 - mid_axis
            self.add(pts, tex, tuple(d - ax * d.dot(ax)))
        if cap1:
            self.add(r1, cap1, tuple(ax))
        if cap0:
            self.add(r0, cap0, tuple(-ax))


# --- Track profile ------------------------------------------------------------
def convex_hull(points):
    pts = sorted(points, key=lambda p: (p[0], p[1]))

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower = []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 1e-9:
            lower.pop()
        lower.append(p)
    upper = []
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 1e-9:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


TRACK_CIRCLES = [(IDLER_Y, IDLER_R, IDLER_R), (-IDLER_Y, IDLER_R, IDLER_R), SPROCKET]


def track_profiles():
    """Outer belt outline (counter-clockwise seen from +X) and the matching inner outline."""
    samples = []
    for ci, (cy, cz, r) in enumerate(TRACK_CIRCLES):
        for k in range(16):
            a = 2 * math.pi * k / 16
            samples.append((cy + r * math.cos(a), cz + r * math.sin(a), ci, a))
    hull = convex_hull(samples)
    outer = [(p[0], p[1]) for p in hull]
    inner = []
    for _, _, ci, a in hull:
        cy, cz, r = TRACK_CIRCLES[ci]
        inner.append((cy + (r - BELT_T) * math.cos(a), cz + (r - BELT_T) * math.sin(a)))
    return outer, inner


OUTER, INNER = track_profiles()
PERIM = sum(math.dist(OUTER[i], OUTER[(i + 1) % len(OUTER)]) for i in range(len(OUTER)))
INNER_PERIM = sum(math.dist(INNER[i], INNER[(i + 1) % len(INNER)]) for i in range(len(INNER)))
TRACK_Y0 = min(p[0] for p in OUTER)
TRACK_Y1 = max(p[0] for p in OUTER)
TRACK_Z1 = max(p[1] for p in OUTER)
# AnimationTrack.pose is hard-capped at 60 bones (PZ AnimationTrack.java).
# Per-side FBX: Vehicle_bone + SHOE_COUNT must stay under 60.
SHOE_COUNT = max(1, int(round(PERIM / CHAIN_PITCH)))
PITCH = PERIM / SHOE_COUNT
SHOE_OVERLAP = PLATE_LEN - PITCH   # U − pitch ≈ 13 mm/side overhang
assert SHOE_OVERLAP > 0.0, "PLATE_LEN must exceed PITCH for nested shoes"
assert 1 + SHOE_COUNT < 60, "shoe count exceeds AnimationTrack bone cap"
TRACK_FPS = 24
TRACK_FRAMES = 150  # one full belt circuit at rate 1.0 (Papa M113 density)


def path_sample(path, s):
    """Point (y, z) and unit tangent along a closed (y, z) path at arc length s."""
    total = sum(math.dist(path[i], path[(i + 1) % len(path)]) for i in range(len(path)))
    s = s % total
    acc = 0.0
    for i in range(len(path)):
        a, b = path[i], path[(i + 1) % len(path)]
        d = math.dist(a, b)
        if acc + d >= s - 1e-9 or i == len(path) - 1:
            t = 0.0 if d < 1e-12 else (s - acc) / d
            y = a[0] + t * (b[0] - a[0])
            z = a[1] + t * (b[1] - a[1])
            ty, tz = b[0] - a[0], b[1] - a[1]
            length = math.hypot(ty, tz) or 1.0
            return (y, z), (ty / length, tz / length)
        acc += d
    return path[0], (1.0, 0.0)


def path_pair_at_outer_s(s):
    """OUTER point/tangent at arc s, INNER at the same fraction of INNER_PERIM.

    Sampling INNER with OUTER arc length phases the loops apart (INNER is
    shorter) and flips outward at the front tip — one shoe spikes forward.
    """
    s_out = s % PERIM
    (oy, oz), tangent = path_sample(OUTER, s_out)
    (iy, iz), _ = path_sample(INNER, (s_out / PERIM) * INNER_PERIM)
    return (oy, oz), (iy, iz), tangent


def mesh_xyz(x, y, z, origin_h=ORIGIN_H):
    return (x * K, y * K, (z - origin_h) * K)

# Blade moldboard profile (y, z), cutting edge first.
BLADE_PROFILE = [(2.46, 0.02), (2.38, 0.16), (2.31, 0.36), (2.29, 0.56),
                 (2.32, 0.76), (2.39, 0.92), (2.46, 0.985)]
BLADE_T = 0.07
BLADE_ARC = sum(math.dist(BLADE_PROFILE[i], BLADE_PROFILE[i + 1]) for i in range(len(BLADE_PROFILE) - 1))


def declare_charts(B):
    B.planar("track_side", "x", TRACK_Y0, TRACK_Y1, 0.0, TRACK_Z1)
    B.strip("track_belt", PERIM * BELT_U, SHOE)
    B.strip("blade_front", BLADE_W, BLADE_ARC)
    B.strip("blade_back", BLADE_W, BLADE_ARC)
    B.planar("hood_side", "x", 0.20, 1.50, 0.95, 1.62)
    B.planar("hood_top", "z+", -0.42, 0.42, 0.20, 1.50)
    B.planar("grill", "y+", -0.46, 0.46, 0.70, 1.70)
    B.planar("dash", "y-", -0.50, 0.50, 1.00, 1.80)
    B.planar("console_l", "x+", -1.55, 0.02, 1.36, 1.72)
    B.planar("console_r", "x-", -0.02, 1.55, 1.36, 1.72)
    B.planar("rear", "y-", -0.50, 0.50, 0.95, 1.55)
    B.planar("winch", "y-", -0.36, 0.36, 0.50, 0.98)
    # Spooled cable pack: width across flanges; half-circ height (maps once around = 2 visual tiles).
    B.strip("winch_drum", 0.44, math.pi * 0.15)
    B.planar("canopy_top", "z+", -1.00, 1.00, -1.62, 0.32)
    B.planar("lamp_fl", "y+", -0.75, -0.55, 2.73, 2.87)
    B.planar("lamp_fr", "y+", 0.55, 0.75, 2.73, 2.87)
    B.planar("lamp_rl", "y-", 0.55, 0.75, 2.73, 2.87)
    B.planar("lamp_rr", "y-", -0.75, -0.55, 2.73, 2.87)
    for name in ("yellow", "yellow_dark", "black", "dark", "steel", "fairlead_roll"):
        B.swatch(name)


def build_track_frame(B, sign):
    """Undercarriage that stays on the body: roller frame and idler hubs.

    Peak drive sprockets are separate spinning parts (see make_sprocket_object).
    """
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xr_o = xo - sign * RECESS
    B.box(xr_o, xr_o + sign * 0.06, -0.95, 0.95, 0.15, 0.43, "yellow",
          faces={"x+" if sign > 0 else "x-": "track_side"}, skip="x-" if sign > 0 else "x+")
    for cy, cz, r in ((IDLER_Y, IDLER_R, 0.20), (-IDLER_Y, IDLER_R, 0.20)):
        B.cyl((xr_o, cy, cz), (xr_o + sign * 0.05, cy, cz), r, 10, "yellow", cap1="track_side")


def sprocket_hub_x(sign):
    """Outer face X of the undercarriage recess (sprocket sits here)."""
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    return xo - sign * RECESS


def build_sprocket_faces(B, sign):
    """Toothed drive sprocket at the high-drive peak (readable spin)."""
    xr = sprocket_hub_x(sign)
    thick = 0.05
    x0, x1 = xr, xr + sign * thick
    cy, cz, r = SPROCKET
    hub_r = 0.14
    tooth_n = max(8, int(round(2.0 * math.pi * r / CHAIN_PITCH)))
    # Hub cylinder + outer rim with triangular teeth on the pitch circle.
    B.cyl((x0, cy, cz), (x1, cy, cz), hub_r, 12, "yellow", cap1="track_side", cap0="yellow")
    B.cyl((x0, cy, cz), (x1, cy, cz), r * 0.78, 16, "yellow",
          cap1="track_side", cap0="yellow")
    for k in range(tooth_n):
        a0 = 2.0 * math.pi * k / tooth_n
        a1 = 2.0 * math.pi * (k + 0.45) / tooth_n
        a_mid = 0.5 * (a0 + a1)
        y0, z0 = cy + r * 0.72 * math.cos(a0), cz + r * 0.72 * math.sin(a0)
        y1, z1 = cy + r * 0.72 * math.cos(a1), cz + r * 0.72 * math.sin(a1)
        yt, zt = cy + r * math.cos(a_mid), cz + r * math.sin(a_mid)
        # Side faces (thickness) + outer cap tooth.
        B.add([(x0, y0, z0), (x0, y1, z1), (x0, yt, zt)], "track_side",
              hint=(sign, 0, 0) if sign > 0 else (-sign, 0, 0))
        B.add([(x1, y0, z0), (x1, yt, zt), (x1, y1, z1)], "track_side",
              hint=(sign, 0, 0))
        B.add([(x0, y0, z0), (x1, y0, z0), (x1, yt, zt), (x0, yt, zt)], "yellow")
        B.add([(x0, y1, z1), (x0, yt, zt), (x1, yt, zt), (x1, y1, z1)], "yellow")


def _belt_outward(s):
    """OUTER/INNER pair at arc s plus unit outward (y, z) and unit tangent (y, z)."""
    (oy, oz), (iy, iz), (ty, tz) = path_pair_at_outer_s(s)
    oy_i, oz_i = oy - iy, oz - iz
    ol = math.hypot(oy_i, oz_i) or 1.0
    return (oy, oz), (iy, iz), (oy_i / ol, oz_i / ol), (ty, tz)


def _plate_outer_yz(s, step):
    """Shingled plate outer (y, z) at arc s. step in [-SHOE_STEP, +SHOE_STEP]."""
    (oy, oz), _inner, out, _tan = _belt_outward(s)
    inset = GROUSER_H - step
    return (oy - out[0] * inset, oz - out[1] * inset), out


def _shoe_belt_uv(s0, s):
    """Map absolute arc s into the shoe's bounded track_belt UV u."""
    return s0 * BELT_U + ((s - s0) / PITCH) * (PITCH * BELT_U)


def build_belt_faces(B, sign):
    """Oval belt: overlapping shingled shoes + grouser + I° lead/trail chamfer."""
    B.shoe_faces = []
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xi = cx - sign * SHOE / 2
    xr_o = xo - sign * RECESS
    xr_i = xi + sign * RECESS
    for shoe in range(SHOE_COUNT):
        s0 = shoe * PITCH
        sa = s0 - 0.5 * SHOE_OVERLAP
        sb = s0 + PITCH + 0.5 * SHOE_OVERLAP
        # Plate outer ends inset by EDGE_RUN (I° chamfer on lead/trail)
        sao = sa + EDGE_RUN
        sbo = sb - EDGE_RUN
        (py, pz), out_a = _plate_outer_yz(sao, -SHOE_STEP)
        (qy, qz), out_b = _plate_outer_yz(sbo, SHOE_STEP)
        _outer_a, (piy, piz), _out_a, tan_a = _belt_outward(sa)
        _outer_b, (qiy, qiz), _out_b, tan_b = _belt_outward(sb)
        out_mid = (0.5 * (out_a[0] + out_b[0]), 0.5 * (out_a[1] + out_b[1]))
        ol = math.hypot(out_mid[0], out_mid[1]) or 1.0
        out_mid = (out_mid[0] / ol, out_mid[1] / ol)
        u0 = _shoe_belt_uv(s0, s0)
        u1 = _shoe_belt_uv(s0, s0 + PITCH)
        before = len(B.faces)
        B.add([(xi, py, pz), (xo, py, pz), (xo, qy, qz), (xi, qy, qz)],
              "track_belt", (0, out_mid[0], out_mid[1]),
              uv=[(u0, 0), (u0, SHOE), (u1, SHOE), (u1, 0)])
        B.add([(xo, piy, piz), (xi, piy, piz), (xi, qiy, qiz), (xo, qiy, qiz)],
              "dark", (0, -out_mid[0], -out_mid[1]))
        B.add([(xi, piy, piz), (xo, piy, piz), (xo, py, pz), (xi, py, pz)],
              "steel", (0, -tan_a[0], -tan_a[1]))
        B.add([(xo, qiy, qiz), (xi, qiy, qiz), (xi, qy, qz), (xo, qy, qz)],
              "steel", (0, tan_b[0], tan_b[1]))
        for x, xr, side in ((xo, xr_o, sign), (xi, xr_i, -sign)):
            B.add([(x, py, pz), (x, qy, qz), (x, qiy, qiz), (x, piy, piz)],
                  "steel", (side, 0, 0))
            B.add([(x, piy, piz), (x, qiy, qiz), (xr, qiy, qiz), (xr, piy, piz)],
                  "dark", (0, -out_mid[0], -out_mid[1]))
        gc = s0 + 0.5 * PITCH
        ga = gc - 0.5 * GROUSER_W
        gb = gc + 0.5 * GROUSER_W
        step_a = -SHOE_STEP + (ga - sao) / (sbo - sao) * (2 * SHOE_STEP)
        step_b = -SHOE_STEP + (gb - sao) / (sbo - sao) * (2 * SHOE_STEP)
        (gay, gaz), _ = _plate_outer_yz(ga, step_a)
        (gby, gbz), _ = _plate_outer_yz(gb, step_b)
        (go_ay, go_az), _i0, _og0, tan_g0 = _belt_outward(ga)
        (go_by, go_bz), _i1, _og1, tan_g1 = _belt_outward(gb)
        uga = _shoe_belt_uv(s0, ga)
        ugb = _shoe_belt_uv(s0, gb)
        B.add([(xi, go_ay, go_az), (xo, go_ay, go_az), (xo, go_by, go_bz), (xi, go_by, go_bz)],
              "track_belt", (0, out_mid[0], out_mid[1]),
              uv=[(uga, 0), (uga, SHOE), (ugb, SHOE), (ugb, 0)])
        B.add([(xi, gay, gaz), (xo, gay, gaz), (xo, go_ay, go_az), (xi, go_ay, go_az)],
              "steel", (0, -tan_g0[0], -tan_g0[1]))
        B.add([(xo, gby, gbz), (xi, gby, gbz), (xi, go_by, go_bz), (xo, go_by, go_bz)],
              "steel", (0, tan_g1[0], tan_g1[1]))
        for x, side in ((xo, sign), (xi, -sign)):
            B.add([(x, gay, gaz), (x, gby, gbz), (x, go_by, go_bz), (x, go_ay, go_az)],
                  "steel", (side, 0, 0))
        for _ in range(len(B.faces) - before):
            B.shoe_faces.append(shoe)
    before = len(B.faces)
    for xr, side in ((xr_o, sign), (xr_i, -sign)):
        B.add([(xr, p[0], p[1]) for p in INNER], "dark", (side, 0, 0))
    for _ in range(len(B.faces) - before):
        B.shoe_faces.append(None)


def _inset_convex_poly(pts, widths):
    """Exact inward mitered polygon for a CCW convex 2D polygon and per-edge widths."""
    n = len(pts)
    lines = []
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        du, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(du, dz)
        assert length > 1e-9, "degenerate screen edge"
        nx, nz = -dz / length, du / length
        c = nx * a[0] + nz * a[1] + widths[i]
        lines.append((nx, nz, c))
    inner = []
    for i in range(n):
        nx0, nz0, c0 = lines[i - 1]
        nx1, nz1, c1 = lines[i]
        det = nx0 * nz1 - nz0 * nx1
        assert abs(det) > 1e-9, "parallel adjacent screen edges"
        inner.append(((c0 * nz1 - nz0 * c1) / det, (nx0 * c1 - c0 * nx1) / det))
    for i in range(n):
        oa, ob = pts[i], pts[(i + 1) % n]
        ia, ib = inner[i], inner[(i + 1) % n]
        assert (ob[0] - oa[0]) * (ib[0] - ia[0]) + (ob[1] - oa[1]) * (ib[1] - ia[1]) > 1e-6, (
            "screen frame width inverts inner edge %d" % i
        )
    return inner


def _clip_seg_convex(ua, za, ub, zb, poly, embed=0.008):
    """Cyrus-Beck clip of segment (ua,za)->(ub,zb) against CCW convex polygon."""
    t0, t1 = 0.0, 1.0
    du, dz = ub - ua, zb - za
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        eu, ez = b[0] - a[0], b[1] - a[1]
        length = math.hypot(eu, ez)
        nx, nz = -ez / length, eu / length
        num = nx * (ua - a[0]) + nz * (za - a[1]) + embed
        den = nx * du + nz * dz
        if abs(den) < 1e-12:
            if num < 0.0:
                return None
        else:
            t = -num / den
            if den > 0.0:
                t0 = max(t0, t)
            else:
                t1 = min(t1, t)
            if t0 > t1:
                return None
    ca, cb = (ua + du * t0, za + dz * t0), (ua + du * t1, za + dz * t1)
    if math.hypot(cb[0] - ca[0], cb[1] - ca[1]) < 1e-4:
        return None
    return (ca[0], ca[1], cb[0], cb[1])


def _flat_strand_y(B, x0, z0, x1, z1, y, width, thick, tex):
    """Flat ribbon in the XZ plane (panel faces ±Y)."""
    dx, dz = x1 - x0, z1 - z0
    length = math.hypot(dx, dz)
    if length < 1e-9:
        return
    px, pz = -dz / length * (width / 2), dx / length * (width / 2)
    y0, y1 = y - thick / 2, y + thick / 2
    B.add([(x0 + px, y1, z0 + pz), (x1 + px, y1, z1 + pz),
           (x1 - px, y1, z1 - pz), (x0 - px, y1, z0 - pz)], tex, (0, 1, 0))
    B.add([(x0 + px, y0, z0 + pz), (x0 - px, y0, z0 - pz),
           (x1 - px, y0, z1 - pz), (x1 + px, y0, z1 + pz)], tex, (0, -1, 0))


def _flat_strand_x(B, y0, z0, y1, z1, x, width, thick, tex):
    """Flat ribbon in the YZ plane (panel faces ±X)."""
    dy, dz = y1 - y0, z1 - z0
    length = math.hypot(dy, dz)
    if length < 1e-9:
        return
    py, pz = -dz / length * (width / 2), dy / length * (width / 2)
    x0, x1 = x - thick / 2, x + thick / 2
    B.add([(x1, y0 + py, z0 + pz), (x1, y1 + py, z1 + pz),
           (x1, y1 - py, z1 - pz), (x1, y0 - py, z0 - pz)], tex, (1, 0, 0))
    B.add([(x0, y0 + py, z0 + pz), (x0, y0 - py, z0 - pz),
           (x0, y1 - py, z1 - pz), (x0, y1 + py, z1 + pz)], tex, (-1, 0, 0))


def _flat_strand_z(B, x0, y0, x1, y1, z, width, thick, tex):
    """Flat ribbon in the XY plane (panel faces ±Z) — roof / sweep mesh."""
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)
    if length < 1e-9:
        return
    px, py = -dy / length * (width / 2), dx / length * (width / 2)
    z0, z1 = z - thick / 2, z + thick / 2
    B.add([(x0 + px, y0 + py, z1), (x1 + px, y1 + py, z1),
           (x1 - px, y1 - py, z1), (x0 - px, y0 - py, z1)], tex, (0, 0, 1))
    B.add([(x0 + px, y0 + py, z0), (x0 - px, y0 - py, z0),
           (x1 - px, y1 - py, z0), (x1 + px, y1 + py, z0)], tex, (0, 0, -1))


def screen_polygon_panel(B, plane, outer_pts, depth, frame_w, frame_depth=0.06,
                         mesh_depth=None, pattern="diamond", pitch=SCREEN_PITCH,
                         mesh_tex="dark", frame_tex="yellow", inner_tex="yellow_dark",
                         bar=CAB_SCREEN_BAR, thick=CAB_SCREEN_THICK):
    """Mitered convex-polygon forestry screen with recessed clipped lattice.

    plane: 'y' (panel in XZ, u=X) or 'x' (panel in YZ, u=Y).
    outer_pts: CCW 2D convex polygon [(u, z), ...].
    frame_w: float or per-edge list matching outer_pts.
    """
    n = len(outer_pts)
    area = sum(outer_pts[i][0] * outer_pts[(i + 1) % n][1]
               - outer_pts[(i + 1) % n][0] * outer_pts[i][1] for i in range(n))
    assert area > 0.0, "outer_pts must be CCW in (u, z)"
    widths = [frame_w] * n if isinstance(frame_w, (int, float)) else list(frame_w)
    assert len(widths) == n
    inner_pts = _inset_convex_poly(outer_pts, widths)

    d0, d1 = depth - frame_depth / 2, depth + frame_depth / 2
    m_depth = depth if mesh_depth is None else mesh_depth

    def pt3(p, d):
        return (p[0], d, p[1]) if plane == "y" else (d, p[0], p[1])

    def vec3(nu, nz, nd):
        return (nu, nd, nz) if plane == "y" else (nd, nu, nz)

    for i in range(n):
        pa, pb = outer_pts[i], outer_pts[(i + 1) % n]
        qa, qb = inner_pts[i], inner_pts[(i + 1) % n]
        du, dz = pb[0] - pa[0], pb[1] - pa[1]
        length = math.hypot(du, dz)
        n_in = (-dz / length, du / length)
        n_out = (dz / length, -du / length)
        # Front/back yellow frame faces.
        B.add([pt3(pa, d1), pt3(pb, d1), pt3(qb, d1), pt3(qa, d1)], frame_tex, vec3(0, 0, 1))
        B.add([pt3(pa, d0), pt3(qa, d0), pt3(qb, d0), pt3(pb, d0)], frame_tex, vec3(0, 0, -1))
        # Outer rim (underside uses darker yellow for grounded bezel read).
        rim_tex = inner_tex if n_out[1] < -0.5 else frame_tex
        B.add([pt3(pa, d0), pt3(pb, d0), pt3(pb, d1), pt3(pa, d1)], rim_tex, vec3(n_out[0], n_out[1], 0))
        # Inner bore (darker yellow creates crisp 3D recess around the lattice).
        B.add([pt3(qa, d0), pt3(qa, d1), pt3(qb, d1), pt3(qb, d0)], inner_tex, vec3(n_in[0], n_in[1], 0))

    def strand(ua, za, ub, zb):
        clipped = _clip_seg_convex(ua, za, ub, zb, inner_pts)
        if clipped is None:
            return
        x0, z0, x1, z1 = clipped
        if plane == "y":
            _flat_strand_y(B, x0, z0, x1, z1, m_depth, bar, thick, mesh_tex)
        else:
            _flat_strand_x(B, x0, z0, x1, z1, m_depth, bar, thick, mesh_tex)

    us = [p[0] for p in inner_pts]
    zs = [p[1] for p in inner_pts]
    iu0, iu1 = min(us), max(us)
    iz0, iz1 = min(zs), max(zs)
    span_u, span_z = iu1 - iu0, iz1 - iz0
    if span_u < 0.02 or span_z < 0.02:
        return

    if pattern == "grid":
        # Symmetric axis-aligned welded square wire.
        u_mid = (iu0 + iu1) / 2
        n_half = int(span_u / (2 * pitch)) + 1
        for k in range(-n_half, n_half + 1):
            u = u_mid + k * pitch
            if iu0 + 0.015 < u < iu1 - 0.015:
                strand(u, iz0 - 0.05, u, iz1 + 0.05)
        z = iz0 + pitch * 0.5
        while z < iz1 - 0.015:
            strand(iu0 - 0.05, z, iu1 + 0.05, z)
            z += pitch
        return

    # Continuous diagonal expanded-metal diamond strands clipped to the inner polygon.
    hx = pitch * 0.5
    hz = pitch * 0.32
    slope = hz / hx
    pad = max(span_u, span_z) + 0.1
    c_min = iz0 - slope * span_u - hz
    c_max = iz1 + hz
    k0 = int(math.floor(c_min / hz))
    k1 = int(math.ceil(c_max / hz))
    for k in range(k0, k1 + 1):
        c = k * hz
        strand(iu0 - pad, c - slope * pad, iu1 + pad, c + slope * (span_u + pad))
    c2_min = iz0 - hz
    c2_max = iz1 + slope * span_u + hz
    k0 = int(math.floor(c2_min / hz))
    k1 = int(math.ceil(c2_max / hz))
    for k in range(k0, k1 + 1):
        c = k * hz
        strand(iu0 - pad, c + slope * pad, iu1 + pad, c - slope * (span_u + pad))


def screen_panel_horizontal(B, x0, x1, y0, y1, z, pitch=SCREEN_PITCH,
                            mesh_tex="yellow", frame_tex="yellow"):
    """Horizontal yellow diamond mesh (roof / sweep deck), frame in XY at height z."""
    if x0 > x1:
        x0, x1 = x1, x0
    if y0 > y1:
        y0, y1 = y1, y0
    f = SCREEN_FRAME
    half = f / 2
    z0, z1 = z - half, z + half
    B.box(x0, x1, y0, y0 + f, z0, z1, frame_tex)
    B.box(x0, x1, y1 - f, y1, z0, z1, frame_tex)
    B.box(x0, x0 + f, y0, y1, z0, z1, frame_tex)
    B.box(x1 - f, x1, y0, y1, z0, z1, frame_tex)
    ix0, ix1 = x0 + f, x1 - f
    iy0, iy1 = y0 + f, y1 - f
    if ix1 - ix0 < pitch or iy1 - iy0 < pitch * 0.4:
        return
    hx = pitch * 0.5
    hy = pitch * 0.32
    cols = max(1, int(round((ix1 - ix0) / hx)))
    rows = max(1, int(round((iy1 - iy0) / hy)))
    hx = (ix1 - ix0) / cols
    hy = (iy1 - iy0) / rows
    w, t = SCREEN_BAR, SCREEN_THICK
    for i in range(cols):
        for j in range(rows):
            xa, ya = ix0 + i * hx, iy0 + j * hy
            xb, yb = ix0 + (i + 1) * hx, iy0 + (j + 1) * hy
            _flat_strand_z(B, xa, ya, xb, yb, z, w, t, mesh_tex)
            _flat_strand_z(B, xa, yb, xb, ya, z, w, t, mesh_tex)


def _sweep_path(sign, n_roof=6, n_drop=7):
    """Yellow sweep: full roof rail from rear cab post forward, then curve down to radiator.

    Mesh sits on the flat roof segment; only the front arc drops to the hood.
    """
    path = []
    # Flat roof run: rear post → front of roof mesh (z stays at ROPS_TOP).
    y_rear, y_front = -1.48, 1.00
    x_rear, x_front = sign * 0.90, sign * 0.90
    for k in range(n_roof):
        t = k / (n_roof - 1)
        path.append((
            x_rear + (x_front - x_rear) * t,
            y_rear + (y_front - y_rear) * t,
            ROPS_TOP,
        ))
    # Downward curve over the hood into the radiator guard.
    for k in range(1, n_drop):
        t = math.radians(90) * k / (n_drop - 1)
        path.append((
            sign * (0.90 - 0.48 * k / (n_drop - 1)),
            y_front + 0.55 * math.sin(t),
            ROPS_TOP - 1.25 * (1.0 - math.cos(t)),
        ))
    return path


def build_body(B):
    # Main frame between the tracks; its top is the operator floor.
    B.box(-0.55, 0.55, -1.50, 1.45, CLEARANCE, 1.00, "yellow_dark", faces={"z+": "black"}, skip="z-")

    # Tapered engine hood.
    prof = [(0.42, 0.95), (0.42, 1.50), (0.32, 1.62), (-0.32, 1.62), (-0.42, 1.50), (-0.42, 0.95)]
    names = ["hood_side", "hood_top", "hood_top", "hood_top", "hood_side"]
    hints = [(1, 0, 0), (1, 0, 1), (0, 0, 1), (-1, 0, 1), (-1, 0, 0)]
    for (a, b), tex, hint in zip(zip(prof, prof[1:]), names, hints):
        B.add([(a[0], 0.20, a[1]), (a[0], 1.50, a[1]), (b[0], 1.50, b[1]), (b[0], 0.20, b[1])], tex, hint)

    # Radiator guard, cowl with the dash, exhaust stack and low air pre-cleaner.
    B.box(-0.46, 0.46, 1.50, NOSE_FRONT, 0.70, 1.70, "yellow", faces={"y+": "grill"})
    B.box(-0.50, 0.50, 0.02, 0.20, 1.00, 1.80, "yellow", faces={"y-": "dash"}, skip="z-")
    B.cyl((-0.15, 0.80, 1.60), (-0.15, 0.80, EXHAUST_TOP), 0.05, 6, "black", cap1="black")
    pc_x, pc_y = 0.02, 0.52
    B.cyl((pc_x, pc_y, 1.60), (pc_x, pc_y, 1.67), 0.050, 8, "black")
    B.cyl((pc_x, pc_y, 1.67), (pc_x, pc_y, 1.76), 0.095, 10, "steel", cap0="dark", cap1="steel")
    B.cyl((pc_x, pc_y, 1.76), (pc_x, pc_y, 1.795), 0.115, 10, "black", cap0="black", cap1="black")

    # Side consoles over the tracks, fuel tank, seat, winch.
    # Driver-side door cut (−X): opening above the black trim (chart v 0.075 → z 1.435).
    B.box(0.50, 1.05, -1.55, 0.02, 1.36, 1.72, "yellow", faces={"x+": "console_l", "z-": "yellow_dark"})
    B.box(-1.05, -0.50, -1.55, -0.58, 1.36, 1.72, "yellow", faces={"x-": "console_r", "z-": "yellow_dark"})
    B.box(-1.05, -0.50, -0.12, 0.02, 1.36, 1.72, "yellow", faces={"x-": "console_r", "z-": "yellow_dark"})
    B.box(-1.05, -0.50, -0.58, -0.12, 1.36, 1.435, "yellow",
          faces={"x-": "console_r", "z-": "yellow_dark"}, skip="y- y+")
    tank = [(-1.80, 0.95), (-1.25, 0.95), (-1.25, 1.72), (-1.80, 1.55)]   # y, z
    B.add([(-0.50, tank[0][0], tank[0][1]), (0.50, tank[0][0], tank[0][1]),
           (0.50, tank[3][0], tank[3][1]), (-0.50, tank[3][0], tank[3][1])], "rear", (0, -1, 0))
    B.add([(-0.50, tank[3][0], tank[3][1]), (0.50, tank[3][0], tank[3][1]),
           (0.50, tank[2][0], tank[2][1]), (-0.50, tank[2][0], tank[2][1])], "yellow", (0, 0, 1))
    B.add([(-0.50, tank[1][0], tank[1][1]), (0.50, tank[1][0], tank[1][1]),
           (0.50, tank[2][0], tank[2][1]), (-0.50, tank[2][0], tank[2][1])], "yellow", (0, 1, 0))
    for x in (-0.50, 0.50):
        B.add([(x, y, z) for y, z in tank], "yellow", (x, 0, 0))
    B.box(-0.27, 0.27, -1.10, -0.55, 1.00, 1.42, "black", skip="z-")
    B.box(-0.27, 0.27, -1.22, -1.10, 1.00, 2.00, "black", skip="z-")

    # Operator controls: twin Cat steering-clutch levers rising from the dash into the driver's
    # hands, plus D4H right-console blade T-handle & winch quadrant (d4h-forestry-cab-interior.jpg).
    B.box(-0.26, 0.26, -0.06, 0.02, 1.32, 1.46, "dark")   # dash lever boot housing
    for s in (1, -1):
        B.cyl((s * 0.14, -0.03, 1.42), (s * 0.18, -0.28, 1.80), 0.016, 6, "steel",
              cap0="steel", cap1="steel")
        B.cyl((s * 0.18, -0.28, 1.80), (s * 0.19, -0.35, 1.96), 0.028, 8, "black",
              cap0="black", cap1="black")
    # Right console (+X): lower blade T-handle & aux ball-knob lever (stay below window sightline).
    B.box(0.56, 0.68, -0.52, -0.38, 1.72, 1.77, "black", skip="z-")
    B.cyl((0.62, -0.45, 1.77), (0.62, -0.45, 1.94), 0.015, 6, "steel", cap1="steel")
    B.cyl((0.62, -0.52, 1.94), (0.62, -0.38, 1.96), 0.024, 8, "black", cap0="black", cap1="black")
    B.box(0.58, 0.68, -0.71, -0.61, 1.72, 1.77, "black", skip="z-")
    B.cyl((0.63, -0.66, 1.77), (0.63, -0.66, 1.93), 0.014, 6, "steel")
    B.cyl((0.63, -0.66, 1.93), (0.63, -0.66, 1.99), 0.030, 8, "black", cap0="black", cap1="black")

    # Cat 54 towing winch: open yellow case, visible drum, compact fairlead, drawbar.
    # Case envelope ±0.36, y=-2.10..-1.50, z=0.50..0.98; rear throat open for the drum.
    B.box(-0.36, -0.26, -2.10, -1.50, 0.50, 0.98, "yellow", faces={"y-": "winch"})
    B.box(0.26, 0.36, -2.10, -1.50, 0.50, 0.98, "yellow", faces={"y-": "winch"})
    B.box(-0.26, 0.26, -2.10, -1.50, 0.92, 0.98, "yellow")   # deck
    B.box(-0.26, 0.26, -2.10, -1.50, 0.50, 0.58, "yellow")   # floor
    B.box(-0.26, 0.26, -1.58, -1.50, 0.58, 0.92, "yellow")   # forward bulkhead
    B.box(-0.26, 0.26, -2.10, -2.04, 0.84, 0.92, "yellow")   # upper rear lip
    B.box(-0.26, 0.26, -2.10, -2.04, 0.58, 0.66, "yellow")   # lower rear lip
    # Cable drum (axis along X): spooled wire-rope pack + dark flanges.
    drum_y, drum_z = -1.96, 0.74
    drum_r, drum_n, drum_w = 0.15, 12, 0.44
    drum_h = math.pi * drum_r
    c0 = Vector((-0.22, drum_y, drum_z))
    c1 = Vector((0.22, drum_y, drum_z))
    ax = (c1 - c0).normalized()
    ref = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
    uu = ax.cross(ref).normalized()
    vv = ax.cross(uu)
    rot = math.pi / drum_n

    def _drum_ring(c):
        return [c + (uu * math.cos(rot + 2 * math.pi * k / drum_n)
                     + vv * math.sin(rot + 2 * math.pi * k / drum_n)) * drum_r
                for k in range(drum_n)]

    r0, r1 = _drum_ring(c0), _drum_ring(c1)
    mid_axis = (c0 + c1) / 2
    for k in range(drum_n):
        pts = [r0[k], r0[(k + 1) % drum_n], r1[(k + 1) % drum_n], r1[k]]
        d = sum(pts, Vector()) / 4 - mid_axis
        v0 = drum_h * k / drum_n
        v1 = drum_h * (k + 1) / drum_n
        B.add(pts, "winch_drum", tuple(d - ax * d.dot(ax)),
              uv=[(0.0, v0), (0.0, v1), (drum_w, v1), (drum_w, v0)])
    B.add(r1, "steel", tuple(ax))
    B.add(r0, "steel", tuple(-ax))
    B.cyl((-0.26, drum_y, drum_z), (-0.22, drum_y, drum_z), 0.17, 10, "dark",
          cap0="dark", cap1="dark")
    B.cyl((0.22, drum_y, drum_z), (0.26, drum_y, drum_z), 0.17, 10, "dark",
          cap0="dark", cap1="dark")
    # Compact fairlead over the drum throat (Allied Fig 5 / D4H TSK short arch).
    # Posts ±0.20; header/cheeks ±0.25; throat center ~(0, -2.16, 1.48).
    post_hw = 0.050  # ~0.10 m box section
    frame_y0, frame_y1 = -2.16, -2.06
    for s in (1, -1):
        px = s * 0.20
        B.box(px - post_hw, px + post_hw, -2.00, -1.88, 0.98, 1.28, "yellow")
        B.box(px - post_hw, px + post_hw, -2.14, -2.00, 1.28, 1.60, "yellow")
    B.box(-0.25, 0.25, frame_y0, frame_y1, 1.60, 1.70, "yellow")
    B.box(-0.25, 0.25, frame_y0, frame_y1, 1.26, 1.36, "yellow")
    for s in (1, -1):
        px = s * 0.20
        B.box(px - post_hw, px + post_hw, frame_y0, frame_y1, 1.36, 1.60, "yellow")
    roll_r = 0.045
    roll_y = -2.18
    B.cyl((-0.14, roll_y, 1.55), (0.14, roll_y, 1.55), roll_r, 8, "fairlead_roll",
          cap0="fairlead_roll", cap1="fairlead_roll")
    B.cyl((-0.14, roll_y, 1.41), (0.14, roll_y, 1.41), roll_r, 8, "fairlead_roll",
          cap0="fairlead_roll", cap1="fairlead_roll")
    for s in (1, -1):
        B.cyl((s * 0.16, roll_y, 1.42), (s * 0.16, roll_y, 1.54), roll_r, 8, "fairlead_roll",
              cap0="fairlead_roll", cap1="fairlead_roll")
    # Integral Cat 54 drawbar / clevis; vertical hitch pin (Allied Fig 5).
    B.box(-0.14, 0.14, WINCH_REAR, -2.08, 0.44, 0.56, "steel")
    B.cyl((0.0, -2.16, 0.44), (0.0, -2.16, 0.56), 0.035, 8, "black",
          cap0="black", cap1="black")

    # Forestry OROPS (D4H LGP photo): fat yellow posts, framed screens, yellow sweeps + roof mesh.
    side_pts = [(-1.26, 1.72), (-0.74, 1.72), (-0.62, 1.84), (-0.62, 2.75), (-1.26, 2.75)]
    corner_pts = [(-1.60, 1.72), (-1.40, 1.72), (-1.40, 2.67), (-1.51, 2.67), (-1.60, 2.32)]
    for s in (1, -1):
        # ~0.11 m square posts (tube silhouette at iso); rear posts sit ahead of the stepped-back screen.
        B.box(s * 0.815, s * 0.925, -1.40, -1.26, 1.72, 2.87, "yellow", skip="z+ z-")
        B.box(s * 0.825, s * 0.915, -0.08, 0.04, 1.72, 2.87, "yellow", skip="z+ z-")
        B.box(s * 0.55, s * 0.75, 0.20, 0.32, 2.73, 2.87, "black",
              faces={"y+": "lamp_fl" if s > 0 else "lamp_fr"}, skip="z+")
        B.box(s * 0.55, s * 0.75, -1.62, -1.50, 2.73, 2.87, "black",
              faces={"y-": "lamp_rl" if s > 0 else "lamp_rr"}, skip="z+")
        B.box(s * 0.84, s * 0.90, -1.26, -0.08, SCREEN_Z1 - SCREEN_FRAME, SCREEN_Z1, "yellow")
        # Side diamond screen (rear half, chamfered front-bottom corner, air gap under roof beam); doorway stays open.
        screen_polygon_panel(B, "x", side_pts, s * 0.87, frame_w=0.065, frame_depth=0.06,
                             mesh_depth=s * 0.855, pattern="diamond", pitch=0.15)
        B.box(s * 0.845, s * 0.895, -0.68, -0.62, 2.75, SCREEN_Z1 - SCREEN_FRAME, "yellow")
        # Rear-corner quarter: trapezoid diamond panel behind the rear post bridging to the rear screen.
        screen_polygon_panel(B, "x", corner_pts, s * 0.87, frame_w=0.04, frame_depth=0.06,
                             mesh_depth=s * 0.855, pattern="diamond", pitch=0.12)
        # Compact bottom mounting bracket under the stepped-back rear screen valance.
        B.box(s * 0.45, s * 0.51, -1.62, -1.56, 1.62, 1.74, "yellow_dark")
    # Thin FOPS canopy over the seat.
    B.box(-1.00, 1.00, -1.62, 0.32, 2.87, ROPS_TOP, "yellow", faces={"z+": "canopy_top", "z-": "yellow_dark"})
    B.box(-0.82, 0.82, -0.04, 0.04, SCREEN_Z1 - SCREEN_FRAME, SCREEN_Z1, "yellow")
    # Rear square-grid screen (stepped aft, 45° clipped top corners, air gap under canopy & lamps).
    rear_pts = [(-0.87, 1.74), (0.87, 1.74), (0.87, 2.32), (0.52, 2.67), (-0.52, 2.67), (-0.87, 2.32)]
    screen_polygon_panel(B, "y", rear_pts, -1.60, frame_w=[0.11, 0.08, 0.08, 0.08, 0.08, 0.08],
                         frame_depth=0.06, mesh_depth=-1.585, pattern="grid", pitch=0.12)

    # Yellow sweeps run the full cab roof (rear post → front), then curve down to the radiator.
    # Flat yellow diamond mesh sits on top of the roof rails (photo).
    for s in (1, -1):
        B.tube(_sweep_path(s), 0.08, "yellow")
    screen_panel_horizontal(B, -0.90, 0.90, -1.50, 1.00, ROPS_TOP + 0.04, mesh_tex="yellow")


def build_blade(B):
    hw = BLADE_W / 2
    # Yellow C-frame arms, crossmember, and mount (photo: no black hydraulic rams).
    for s in (1, -1):
        B.box(s * 0.42, s * 0.56, 0.70, 2.00, 0.42, 0.60, "yellow", skip="y-")
    B.box(-0.56, 0.56, 1.90, 2.06, 0.38, 0.70, "yellow")
    B.box(-0.18, 0.18, 2.06, 2.24, 0.30, 0.90, "yellow", skip="y+")

    front = BLADE_PROFILE
    back = [(y - BLADE_T, z) for y, z in front]
    v = 0.0
    for i in range(len(front) - 1):
        d = math.dist(front[i], front[i + 1])
        uv = [(0, v), (BLADE_W, v), (BLADE_W, v + d), (0, v + d)]
        for prof, tex, hint in ((front, "blade_front", (0, 1, 0)), (back, "blade_back", (0, -1, 0))):
            a, b = prof[i], prof[i + 1]
            B.add([(-hw, a[0], a[1]), (hw, a[0], a[1]), (hw, b[0], b[1]), (-hw, b[0], b[1])], tex, hint, uv=uv)
        for x in (-hw, hw):
            B.add([(x, front[i][0], front[i][1]), (x, front[i + 1][0], front[i + 1][1]),
                   (x, back[i + 1][0], back[i + 1][1]), (x, back[i][0], back[i][1])], "steel", (x, 0, 0))
        v += d
    for i, hint in ((0, (0, 0, -1)), (len(front) - 1, (0, 0, 1))):
        B.add([(-hw, front[i][0], front[i][1]), (hw, front[i][0], front[i][1]),
               (hw, back[i][0], back[i][1]), (-hw, back[i][0], back[i][1])], "steel", hint)


# --- Atlas packing ---------------------------------------------------------------
def pack(charts, density):
    """Shelf-pack every chart at `density` px per metre. Returns rects or None if it overflows."""
    items = []
    for name, c in charts.items():
        if c["kind"] == "swatch":
            w = h = c["px"]
        else:
            w = math.ceil(c["w"] * density)
            h = math.ceil(c["h"] * density)
        items.append((name, w, h))
    items.sort(key=lambda it: (-it[2], -it[1]))
    rects = {}
    x = y = PAD
    row_h = 0
    for name, w, h in items:
        if w + 2 * PAD > TEX:
            return None
        if x + w + PAD > TEX:
            x = PAD
            y += row_h + PAD
            row_h = 0
        if y + h + PAD > TEX:
            return None
        rects[name] = dict(x=x, y=y, w=w, h=h)
        x += w + PAD
        row_h = max(row_h, h)
    return rects


def best_pack(charts):
    for density in range(260, 40, -2):
        rects = pack(charts, density)
        if rects:
            return density, rects
    raise RuntimeError("charts do not fit the atlas")


# --- UV1: where the vanilla rust / damage / blood overlays land -------------------
BOUNDS = dict(x=BLADE_W / 2, y0=WINCH_REAR, y1=BLADE_FRONT, z=ROPS_TOP)
RUST_BAND = (0.04, 0.70, 0.865, 0.985)     # sides sit on the rust strip, low edge in the rust
FRONT_PATCH = (0.31, 0.50, 0.43, 0.67)     # front and top faces sit on the chipped-paint patch
REAR_PATCH = (0.56, 0.84, 0.35, 0.43)      # rear faces sit on the scratch decals
CLEAN_PATCH = (0.88, 0.92, 0.58, 0.62)     # undersides sit on an empty area


def overlay_uv(p, n):
    fx = (p[0] + BOUNDS["x"]) / (2 * BOUNDS["x"])
    fy = (p[1] - BOUNDS["y0"]) / (BOUNDS["y1"] - BOUNDS["y0"])
    fz = p[2] / BOUNDS["z"]
    ax = max(range(3), key=lambda i: abs(n[i]))
    if ax == 0:
        r, u, v = RUST_BAND, fy, fz
    elif ax == 1:
        r, u, v = (FRONT_PATCH if n[1] > 0 else REAR_PATCH), fx, fz
    elif n[2] > 0:
        r, u, v = FRONT_PATCH, fx, fy
    else:
        r, u, v = CLEAN_PATCH, fx, fy
    return (r[0] + (r[1] - r[0]) * u, r[2] + (r[3] - r[2]) * v)


# --- Blender objects ---------------------------------------------------------------
def make_object(name, B, rects, density, origin_h, image_path):
    verts, faces, uv0, uv1 = [], [], [], []
    for pts, tex, uvs, n in B.faces:
        base = len(verts)
        verts.extend((p[0] * K, p[1] * K, (p[2] - origin_h) * K) for p in pts)
        faces.append(list(range(base, base + len(pts))))
        r, c = rects[tex], B.charts[tex]
        for u, v in uvs:
            if c["kind"] == "swatch":
                px = r["x"] + 3 + u * (r["w"] - 6)
                py = r["y"] + 3 + (1 - v) * (r["h"] - 6)
            else:
                px = r["x"] + u * density
                py = r["y"] + r["h"] - v * density
            uv0.append((px / TEX, 1 - py / TEX))
        uv1.extend(overlay_uv(p, n) for p in pts)

    old = bpy.data.objects.get(name)
    if old:
        old_mesh = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for layer_name, data in (("UVMap", uv0), ("UVMap.001", uv1)):
        layer = me.uv_layers.new(name=layer_name)
        for i, uv in enumerate(data):
            layer.data[i].uv = uv
    me.uv_layers.active = me.uv_layers["UVMap"]
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()

    mat = bpy.data.materials.get(name + "_Mat") or bpy.data.materials.new(name + "_Mat")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next((nd for nd in nodes if nd.type == "BSDF_PRINCIPLED"), None)
    if bsdf and os.path.exists(image_path):
        tex_node = next((nd for nd in nodes if nd.type == "TEX_IMAGE"), None) or nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        img.reload()
        tex_node.image = img
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.9
    me.materials.append(mat)

    obj = bpy.data.objects.new(name, me)
    obj.scale = (0.01, 0.01, 0.01)      # same convention as the FE6 dump truck meshes
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export_mesh(obj, filename):
    export_meshes([obj], filename)


def export_meshes(objs, filename, axis_forward="-Z", axis_up="Y"):
    """Export one or more mesh objects into a single FBX (SportsCar door pattern)."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(FBX_DIR, filename), use_selection=True, object_types={"MESH"},
        apply_scale_options="FBX_SCALE_NONE", axis_forward=axis_forward, axis_up=axis_up,
        mesh_smooth_type="FACE", use_mesh_modifiers=True, add_leaf_bones=False)


def export_static_belt(name, sign, charts, rects, density, image_path, filename=None,
                       axis_forward=None, axis_up=None, plant_bake_deg=None):
    """Unskinned belt mesh; plant bake + FBX axes so script rotate 90 180 180 plants."""
    if axis_forward is None:
        axis_forward = TRACK_STATIC_AXIS_FORWARD
    if axis_up is None:
        axis_up = TRACK_STATIC_AXIS_UP
    if plant_bake_deg is None:
        plant_bake_deg = TRACK_STATIC_PLANT_BAKE_DEG
    B = Builder()
    B.charts = charts
    build_belt_faces(B, sign)
    obj = make_object(name, B, rects, density, ORIGIN_H, image_path)
    apply_mesh_plant_bake(obj, plant_bake_deg)
    if filename:
        export_meshes([obj], filename, axis_forward=axis_forward, axis_up=axis_up)
        print("%s static: %d tris -> %s (fwd=%s up=%s bake=%s)" % (
            name, len(obj.data.polygons), filename, axis_forward, axis_up, plant_bake_deg))
    else:
        print("%s static: %d tris (in-scene bake=%s)" % (name, len(obj.data.polygons), plant_bake_deg))
    return obj


def export_skinned(arm_obj, mesh_obj, filename, axis_forward=None, axis_up=None):
    """Export armature+mesh; default axes match frozen plant pair (Y/Z)."""
    if axis_forward is None:
        axis_forward = TRACK_STATIC_AXIS_FORWARD
    if axis_up is None:
        axis_up = TRACK_STATIC_AXIS_UP
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    # use_all_actions=True names the take from the Action (Track_Run). False becomes Armature|Scene.
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(FBX_DIR, filename),
        use_selection=True,
        object_types={"ARMATURE", "MESH"},
        apply_scale_options="FBX_SCALE_NONE",
        axis_forward=axis_forward,
        axis_up=axis_up,
        mesh_smooth_type="FACE",
        use_mesh_modifiers=True,
        add_leaf_bones=False,
        bake_anim=True,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=True,
        bake_anim_force_startend_keying=True,
        bake_anim_step=1.0,
        bake_anim_simplify_factor=0.0,
        primary_bone_axis="Y",
        secondary_bone_axis="X",
    )


def shoe_rest_matrix(sign, shoe, origin_h=ORIGIN_H):
    """Rest pose of shoe bone `shoe` for side `sign` (+1 left / -1 right), mesh-local."""
    from mathutils import Matrix

    cx = sign * GAUGE / 2
    s = (shoe + 0.5) * PITCH
    (oy, oz), (iy, iz), (ty, tz) = path_pair_at_outer_s(s)
    y = 0.5 * (oy + iy)
    z = 0.5 * (oz + iz)
    loc = Vector(mesh_xyz(cx, y, z, origin_h))
    tangent = Vector((0.0, ty, tz)).normalized()
    outward = Vector((0.0, oy - iy, oz - iz))
    if outward.length < 1e-6:
        outward = Vector((0.0, 0.0, 1.0))
    else:
        outward.normalize()
    x_axis, y_axis, z_axis = shoe_axes(sign, tangent, outward)
    rot = Matrix((x_axis, y_axis, z_axis)).transposed().to_4x4()
    return Matrix.Translation(loc) @ rot


def shoe_path_point(sign, shoe_t):
    """Armature-space shoe centre along the belt. `shoe_t` may be fractional."""
    # Wrap continuously so dense keys can slide along the perimeter.
    s = (shoe_t % SHOE_COUNT) * PITCH + 0.5 * PITCH
    cx = sign * GAUGE / 2
    (oy, oz), (iy, iz), _ = path_pair_at_outer_s(s)
    y = 0.5 * (oy + iy)
    z = 0.5 * (oz + iz)
    return track_data_vec(mesh_xyz(cx, y, z))


def shoe_axes(sign, tangent, outward):
    """Orthonormal shoe frame: +Y tangent, +Z outward, +X toward side.

    Flipping only X then rebuilding Z from X×Y inverts outward — that spiked the
    front shoe. Rebuild Y from Z×X instead so outward stays put.
    """
    side = Vector((1.0 if sign > 0 else -1.0, 0.0, 0.0))
    y_axis = tangent.normalized()
    z_axis = outward.normalized()
    x_axis = y_axis.cross(z_axis)
    if x_axis.length < 1e-6:
        x_axis = side.copy()
    else:
        x_axis.normalize()
    if x_axis.dot(side) < 0:
        x_axis = -x_axis
        y_axis = z_axis.cross(x_axis).normalized()
    return x_axis, y_axis, z_axis


def shoe_path_matrix(sign, shoe_t):
    """Armature-space shoe matrix on the oval (+Y along path tangent). Includes plant bake.

    Same-fraction OUTER/INNER pair; +Z = OUTER−INNER outward at that arc.
    """
    s = (shoe_t % SHOE_COUNT) * PITCH + 0.5 * PITCH
    cx = sign * GAUGE / 2
    (oy, oz), (iy, iz), (ty, tz) = path_pair_at_outer_s(s)
    y = 0.5 * (oy + iy)
    z = 0.5 * (oz + iz)
    loc = track_data_vec(mesh_xyz(cx, y, z))
    tangent = Vector((0.0, ty, tz)).normalized()
    outward = Vector((0.0, oy - iy, oz - iz))
    if outward.length < 1e-6:
        outward = Vector((0.0, 0.0, 1.0))
    else:
        outward.normalize()
    x_axis, y_axis, z_axis = shoe_axes(sign, tangent, outward)
    M = Matrix.Translation(loc) @ Matrix((x_axis, y_axis, z_axis)).transposed().to_4x4()
    R = plant_bake_matrix()
    if R is not None:
        M = R @ M
    return M


def build_belt_faces_straight(B, sign):
    """Straight overlapping shingled shoes + I° chamfer for Papa-like rest bind."""
    B.shoe_faces = []
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xi = cx - sign * SHOE / 2
    xr_o = xo - sign * RECESS
    xr_i = xi + sign * RECESS
    z_i = IDLER_R
    z_plate = z_i + PLATE_T
    z_o = z_i + BELT_T
    y0 = -0.5 * PERIM

    def z_plate_at(s, sao, sbo):
        t = 0.0 if sbo <= sao else (s - sao) / (sbo - sao)
        return (z_plate - SHOE_STEP) + t * (2 * SHOE_STEP)

    for shoe in range(SHOE_COUNT):
        s0 = shoe * PITCH
        sa = s0 - 0.5 * SHOE_OVERLAP
        sb = s0 + PITCH + 0.5 * SHOE_OVERLAP
        sao = sa + EDGE_RUN
        sbo = sb - EDGE_RUN
        ya, yb = y0 + sa, y0 + sb
        yao, ybo = y0 + sao, y0 + sbo
        z_lead = z_plate - SHOE_STEP
        z_trail = z_plate + SHOE_STEP
        u0 = _shoe_belt_uv(s0, s0)
        u1 = _shoe_belt_uv(s0, s0 + PITCH)
        before = len(B.faces)
        B.add([(xi, yao, z_lead), (xo, yao, z_lead), (xo, ybo, z_trail), (xi, ybo, z_trail)],
              "track_belt", (0, 0, 1),
              uv=[(u0, 0), (u0, SHOE), (u1, SHOE), (u1, 0)])
        B.add([(xo, ya, z_i), (xi, ya, z_i), (xi, yb, z_i), (xo, yb, z_i)],
              "dark", (0, 0, -1))
        B.add([(xi, ya, z_i), (xo, ya, z_i), (xo, yao, z_lead), (xi, yao, z_lead)],
              "steel", (0, -1, 0))
        B.add([(xo, yb, z_i), (xi, yb, z_i), (xi, ybo, z_trail), (xo, ybo, z_trail)],
              "steel", (0, 1, 0))
        for x, xr, side in ((xo, xr_o, sign), (xi, xr_i, -sign)):
            B.add([(x, yao, z_lead), (x, ybo, z_trail), (x, yb, z_i), (x, ya, z_i)],
                  "steel", (side, 0, 0))
            B.add([(x, ya, z_i), (x, yb, z_i), (xr, yb, z_i), (xr, ya, z_i)],
                  "dark", (0, 0, -1))
        gc = s0 + 0.5 * PITCH
        ga = gc - 0.5 * GROUSER_W
        gb = gc + 0.5 * GROUSER_W
        yga, ygb = y0 + ga, y0 + gb
        zga, zgb = z_plate_at(ga, sao, sbo), z_plate_at(gb, sao, sbo)
        uga = _shoe_belt_uv(s0, ga)
        ugb = _shoe_belt_uv(s0, gb)
        B.add([(xi, yga, z_o), (xo, yga, z_o), (xo, ygb, z_o), (xi, ygb, z_o)],
              "track_belt", (0, 0, 1),
              uv=[(uga, 0), (uga, SHOE), (ugb, SHOE), (ugb, 0)])
        B.add([(xi, yga, zga), (xo, yga, zga), (xo, yga, z_o), (xi, yga, z_o)],
              "steel", (0, -1, 0))
        B.add([(xo, ygb, zgb), (xi, ygb, zgb), (xi, ygb, z_o), (xo, ygb, z_o)],
              "steel", (0, 1, 0))
        for x, side in ((xo, sign), (xi, -sign)):
            B.add([(x, yga, zga), (x, ygb, zgb), (x, ygb, z_o), (x, yga, z_o)],
                  "steel", (side, 0, 0))
        for _ in range(len(B.faces) - before):
            B.shoe_faces.append(shoe)
    # Inner closed faces on Vehicle_bone (INNER oval, dark).
    before = len(B.faces)
    for xr, side in ((xr_o, sign), (xr_i, -sign)):
        B.add([(xr, p[0], p[1]) for p in INNER], "dark", (side, 0, 0))
    for _ in range(len(B.faces) - before):
        B.shoe_faces.append(None)


def _set_fcurve_linear(action):
    """Force linear interpolation on every keyframe (Blender 4 fcurves or 5 layered)."""
    fcurves = []
    if hasattr(action, "fcurves") and action.fcurves:
        fcurves.extend(action.fcurves)
    for layer in getattr(action, "layers", []) or []:
        for strip in getattr(layer, "strips", []) or []:
            bags = list(getattr(strip, "channelbags", []) or [])
            bag = getattr(strip, "channelbag", None)
            if bag is not None:
                bags.append(bag)
            for bag in bags:
                fcurves.extend(list(getattr(bag, "fcurves", []) or []))
    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"


def make_track_object(name, sign, charts, rects, density, image_path):
    """Straight-rest shoes, unparented; Track_Run onto oval + crawl.

    Rest: unparented shoes on a straight strip (mesh + bones). Track_Run sets
    each bone's armature-space matrix onto the high-drive oval (frame 1 = plant;
    later frames crawl). Plant bake on mesh + anim matrices.
    """
    B = Builder()
    B.charts = charts
    build_belt_faces_straight(B, sign)
    assert len(B.shoe_faces) == len(B.faces)

    verts, faces, uv0, uv1, vert_shoe = [], [], [], [], []
    for face_i, (pts, tex, uvs, n) in enumerate(B.faces):
        base = len(verts)
        verts.extend(tuple(track_data_vec(mesh_xyz(*p))) for p in pts)
        faces.append(list(range(base, base + len(pts))))
        shoe = B.shoe_faces[face_i]
        vert_shoe.extend([shoe] * len(pts))
        r, c = rects[tex], charts[tex]
        for u, v in uvs:
            if c["kind"] == "swatch":
                px = r["x"] + 3 + u * (r["w"] - 6)
                py = r["y"] + 3 + (1 - v) * (r["h"] - 6)
            else:
                px = r["x"] + u * density
                py = r["y"] + r["h"] - v * density
            uv0.append((px / TEX, 1 - py / TEX))
        uv1.extend(overlay_uv(p, n) for p in pts)

    for old_name in (name, name + "_Armature", "VehicleSkeleton"):
        old = bpy.data.objects.get(old_name)
        if old:
            was_arm = old.type == "ARMATURE"
            data = old.data
            bpy.data.objects.remove(old, do_unlink=True)
            if hasattr(data, "users") and data.users == 0:
                if was_arm:
                    bpy.data.armatures.remove(data)
                else:
                    bpy.data.meshes.remove(data)

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for layer_name, data in (("UVMap", uv0), ("UVMap.001", uv1)):
        layer = me.uv_layers.new(name=layer_name)
        for i, uv in enumerate(data):
            layer.data[i].uv = uv
    me.uv_layers.active = me.uv_layers["UVMap"]
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()

    mat = bpy.data.materials.get(name + "_Mat") or bpy.data.materials.new(name + "_Mat")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next((nd for nd in nodes if nd.type == "BSDF_PRINCIPLED"), None)
    if bsdf and os.path.exists(image_path):
        tex_node = next((nd for nd in nodes if nd.type == "TEX_IMAGE"), None) or nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        img.reload()
        tex_node.image = img
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.9
    if me.materials:
        me.materials[0] = mat
    else:
        me.materials.append(mat)

    mesh_obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(mesh_obj)
    apply_mesh_plant_bake(mesh_obj, TRACK_STATIC_PLANT_BAKE_DEG)
    tip_len = 0.08 * K * TRACK_SKELETON_DATA_SCALE
    tip_offset = Vector((0.0, tip_len, 0.0))

    cx = sign * GAUGE / 2
    z_mid = IDLER_R + 0.5 * BELT_T
    y0 = -0.5 * PERIM

    arm_data = bpy.data.armatures.new(name + "_Armature")
    arm_obj = bpy.data.objects.new(name + "_Armature", arm_data)
    arm_obj.scale = (1.0, 1.0, 1.0)
    arm_obj.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    for eb in list(edit_bones):
        edit_bones.remove(eb)
    root = edit_bones.new("Vehicle_bone")
    root.head = (0.0, 0.0, 0.0)
    root.tail = tip_offset
    bone_names = []
    for i in range(SHOE_COUNT):
        bname = "Bone_Shoe.%03d" % i
        bone_names.append(bname)
        head = plant_bake_vec(track_data_vec(mesh_xyz(cx, y0 + (i + 0.5) * PITCH, z_mid)))
        eb = edit_bones.new(bname)
        eb.head = head
        eb.tail = head + tip_offset
        eb.parent = None
    bpy.ops.object.mode_set(mode="OBJECT")

    for bname in bone_names:
        mesh_obj.vertex_groups.new(name=bname)
    mesh_obj.vertex_groups.new(name="Vehicle_bone")
    for vi, shoe in enumerate(vert_shoe):
        if vi < len(me.vertices):
            gname = "Vehicle_bone" if shoe is None else bone_names[shoe]
            mesh_obj.vertex_groups[gname].add([vi], 1.0, "REPLACE")

    mesh_obj.parent = arm_obj
    mesh_obj.scale = (1.0, 1.0, 1.0)
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.rotation_euler = track_mesh_euler()
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    mod.use_deform_preserve_volume = False

    action = bpy.data.actions.new(name + "_Track_Run")
    if hasattr(action, "use_frame_range"):
        action.use_frame_range = True
    action.frame_start = 1
    action.frame_end = TRACK_FRAMES + 1

    bpy.context.scene.render.fps = TRACK_FPS
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = TRACK_FRAMES + 1

    arm_obj.animation_data_create()
    arm_obj.animation_data.action = action

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for bname in bone_names:
        arm_obj.pose.bones[bname].rotation_mode = "QUATERNION"

    # Frame 1 = oval plant; later frames crawl. Armature-space matrices on unparented shoes.
    for frame in range(1, TRACK_FRAMES + 2):
        progress = ((frame - 1) / float(TRACK_FRAMES)) * SHOE_COUNT
        bpy.context.scene.frame_set(frame)
        for i, bname in enumerate(bone_names):
            pbone = arm_obj.pose.bones[bname]
            pbone.matrix = shoe_path_matrix(sign, i + progress)
            pbone.keyframe_insert(data_path="location", frame=frame)
            pbone.keyframe_insert(data_path="rotation_quaternion", frame=frame)
    _set_fcurve_linear(action)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.frame_set(1)

    print("%s: %d tris, %d shoes, straight-rest→oval unparented, action %s %d frames (bake=%s)" % (
        name, len(mesh_obj.data.polygons), SHOE_COUNT, action.name, TRACK_FRAMES,
        TRACK_STATIC_PLANT_BAKE_DEG))
    return arm_obj, mesh_obj


def export_track(arm_obj, mesh_obj, filename):
    """Export one track FBX whose only take is named Track_Run."""
    ad = arm_obj.animation_data
    action = ad.action if ad else None
    if action is None:
        raise RuntimeError("%s has no action to export" % arm_obj.name)
    for other in list(bpy.data.actions):
        if other == action:
            continue
        bpy.data.actions.remove(other)
    action.name = "Track_Run"
    # Assimp FindNode("VehicleSkeleton") — same object name as SportsCarWithDoors.
    prev_name = arm_obj.name
    arm_obj.name = "VehicleSkeleton"
    try:
        export_skinned(arm_obj, mesh_obj, filename)
    finally:
        arm_obj.name = prev_name
    print("%s skinned -> %s (fwd=%s up=%s bake=%s; actions left: %s)" % (
        prev_name, filename, TRACK_STATIC_AXIS_FORWARD, TRACK_STATIC_AXIS_UP,
        TRACK_STATIC_PLANT_BAKE_DEG, [a.name for a in bpy.data.actions]))


SPROCKET_REVS = PERIM / (2.0 * math.pi * SPROCKET[2])  # belt circuit → pitch-circle turns


def make_sprocket_object(name, sign, charts, rects, density, image_path):
    """Skinned peak sprocket: Track_Run spins SPROCKET_REVS turns per belt circuit."""
    B = Builder()
    B.charts = charts
    build_sprocket_faces(B, sign)

    verts, faces, uv0, uv1 = [], [], [], []
    for pts, tex, uvs, n in B.faces:
        base = len(verts)
        verts.extend(tuple(track_data_vec(mesh_xyz(*p))) for p in pts)
        faces.append(list(range(base, base + len(pts))))
        r, c = rects[tex], charts[tex]
        for u, v in uvs:
            if c["kind"] == "swatch":
                px = r["x"] + 3 + u * (r["w"] - 6)
                py = r["y"] + 3 + (1 - v) * (r["h"] - 6)
            else:
                px = r["x"] + u * density
                py = r["y"] + r["h"] - v * density
            uv0.append((px / TEX, 1 - py / TEX))
        uv1.extend(overlay_uv(p, n) for p in pts)

    for old_name in (name, name + "_Armature", "VehicleSkeleton"):
        old = bpy.data.objects.get(old_name)
        if old:
            was_arm = old.type == "ARMATURE"
            data = old.data
            bpy.data.objects.remove(old, do_unlink=True)
            if hasattr(data, "users") and data.users == 0:
                if was_arm:
                    bpy.data.armatures.remove(data)
                else:
                    bpy.data.meshes.remove(data)

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for layer_name, data in (("UVMap", uv0), ("UVMap.001", uv1)):
        layer = me.uv_layers.new(name=layer_name)
        for i, uv in enumerate(data):
            layer.data[i].uv = uv
    me.uv_layers.active = me.uv_layers["UVMap"]
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()

    mat = bpy.data.materials.get(name + "_Mat") or bpy.data.materials.new(name + "_Mat")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next((nd for nd in nodes if nd.type == "BSDF_PRINCIPLED"), None)
    if bsdf and os.path.exists(image_path):
        tex_node = next((nd for nd in nodes if nd.type == "TEX_IMAGE"), None) or nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        img.reload()
        tex_node.image = img
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.9
    if me.materials:
        me.materials[0] = mat
    else:
        me.materials.append(mat)

    mesh_obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(mesh_obj)
    apply_mesh_plant_bake(mesh_obj, TRACK_STATIC_PLANT_BAKE_DEG)

    tip_len = 0.08 * K * TRACK_SKELETON_DATA_SCALE
    # Bone length along axle (+X); after plant bake (0,180,180) X stays X.
    axle_tip = plant_bake_vec(Vector((sign * tip_len, 0.0, 0.0)))
    xr = sprocket_hub_x(sign) + sign * 0.025
    center = plant_bake_vec(track_data_vec(mesh_xyz(xr, SPROCKET[0], SPROCKET[1])))

    arm_data = bpy.data.armatures.new(name + "_Armature")
    arm_obj = bpy.data.objects.new(name + "_Armature", arm_data)
    arm_obj.scale = (1.0, 1.0, 1.0)
    arm_obj.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    for eb in list(edit_bones):
        edit_bones.remove(eb)
    root = edit_bones.new("Vehicle_bone")
    root.head = (0.0, 0.0, 0.0)
    root.tail = (0.0, tip_len, 0.0)
    sp = edit_bones.new("Bone_Sprocket")
    sp.head = center
    sp.tail = center + axle_tip
    sp.parent = root
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_obj.vertex_groups.new(name="Bone_Sprocket")
    mesh_obj.vertex_groups.new(name="Vehicle_bone")
    for vi in range(len(me.vertices)):
        mesh_obj.vertex_groups["Bone_Sprocket"].add([vi], 1.0, "REPLACE")

    mesh_obj.parent = arm_obj
    mesh_obj.scale = (1.0, 1.0, 1.0)
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.rotation_euler = track_mesh_euler()
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    mod.use_deform_preserve_volume = False

    action = bpy.data.actions.new(name + "_Track_Run")
    if hasattr(action, "use_frame_range"):
        action.use_frame_range = True
    action.frame_start = 1
    action.frame_end = TRACK_FRAMES + 1

    bpy.context.scene.render.fps = TRACK_FPS
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = TRACK_FRAMES + 1

    arm_obj.animation_data_create()
    arm_obj.animation_data.action = action

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pbone = arm_obj.pose.bones["Bone_Sprocket"]
    # Local Y = bone length = axle after primary_bone_axis Y export.
    pbone.rotation_mode = "XYZ"
    for frame in range(1, TRACK_FRAMES + 2):
        progress = (frame - 1) / float(TRACK_FRAMES)
        # Positive local-Y spin; same reverse flags as belts flip direction in-game.
        angle = progress * SPROCKET_REVS * 2.0 * math.pi
        bpy.context.scene.frame_set(frame)
        pbone.rotation_euler = (0.0, angle, 0.0)
        pbone.keyframe_insert(data_path="rotation_euler", frame=frame)
    _set_fcurve_linear(action)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.frame_set(1)

    print("%s: %d tris, %.3f revs/circuit, action %s %d frames" % (
        name, len(mesh_obj.data.polygons), SPROCKET_REVS, action.name, TRACK_FRAMES))
    return arm_obj, mesh_obj


def export_sprocket(arm_obj, mesh_obj, filename):
    """Export sprocket FBX whose only take is named Track_Run."""
    export_track(arm_obj, mesh_obj, filename)


def _build_belt_mesh(name, sign, charts, rects, density, image_path):
    """Belt mesh + per-vert shoe index. Verts in skeleton data space (scale 1 armature)."""
    B = Builder()
    B.charts = charts
    build_belt_faces(B, sign)
    assert len(B.shoe_faces) == len(B.faces)

    verts, faces, uv0, uv1, vert_shoe = [], [], [], [], []
    for face_i, (pts, tex, uvs, n) in enumerate(B.faces):
        base = len(verts)
        verts.extend(tuple(track_data_vec(mesh_xyz(*p))) for p in pts)
        faces.append(list(range(base, base + len(pts))))
        shoe = B.shoe_faces[face_i]
        vert_shoe.extend([shoe] * len(pts))
        r, c = rects[tex], charts[tex]
        for u, v in uvs:
            if c["kind"] == "swatch":
                px = r["x"] + 3 + u * (r["w"] - 6)
                py = r["y"] + 3 + (1 - v) * (r["h"] - 6)
            else:
                px = r["x"] + u * density
                py = r["y"] + r["h"] - v * density
            uv0.append((px / TEX, 1 - py / TEX))
        uv1.extend(overlay_uv(p, n) for p in pts)

    old = bpy.data.objects.get(name)
    if old:
        data = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if hasattr(data, "users") and data.users == 0 and isinstance(data, bpy.types.Mesh):
            bpy.data.meshes.remove(data)

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for layer_name, data in (("UVMap", uv0), ("UVMap.001", uv1)):
        layer = me.uv_layers.new(name=layer_name)
        for i, uv in enumerate(data):
            layer.data[i].uv = uv
    me.uv_layers.active = me.uv_layers["UVMap"]
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()

    mat = bpy.data.materials.get(name + "_Mat") or bpy.data.materials.new(name + "_Mat")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next((nd for nd in nodes if nd.type == "BSDF_PRINCIPLED"), None)
    if bsdf and os.path.exists(image_path):
        tex_node = next((nd for nd in nodes if nd.type == "TEX_IMAGE"), None) or nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        img.reload()
        tex_node.image = img
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.9
    if me.materials:
        me.materials[0] = mat
    else:
        me.materials.append(mat)

    mesh_obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(mesh_obj)
    return mesh_obj, vert_shoe


def make_paired_tracks(charts, rects, density, image_path):
    """One VehicleSkeleton, both belt meshes, shared Track_Run (SportsCar door pattern)."""
    from mathutils import Matrix

    for old_name in ("CrawlerDozer_Track_L", "CrawlerDozer_Track_R",
                     "CrawlerDozer_Tracks_Armature", "VehicleSkeleton"):
        old = bpy.data.objects.get(old_name)
        if old:
            was_arm = old.type == "ARMATURE"
            data = old.data
            bpy.data.objects.remove(old, do_unlink=True)
            if hasattr(data, "users") and data.users == 0:
                if was_arm:
                    bpy.data.armatures.remove(data)
                else:
                    bpy.data.meshes.remove(data)

    mesh_l, shoes_l = _build_belt_mesh("CrawlerDozer_Track_L", 1, charts, rects, density, image_path)
    mesh_r, shoes_r = _build_belt_mesh("CrawlerDozer_Track_R", -1, charts, rects, density, image_path)

    arm_data = bpy.data.armatures.new("CrawlerDozer_Tracks_Armature")
    arm_obj = bpy.data.objects.new("CrawlerDozer_Tracks_Armature", arm_data)
    arm_obj.scale = (1.0, 1.0, 1.0)
    arm_obj.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(arm_obj)

    tip_len = 0.08 * K * TRACK_SKELETON_DATA_SCALE
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    for eb in list(edit_bones):
        edit_bones.remove(eb)
    root = edit_bones.new("Vehicle_bone")
    root.head = (0.0, 0.0, 0.0)
    root.tail = (0.0, tip_len, 0.0)
    side_bones = {}
    side_deltas = {}
    for side, sign in (("L", 1), ("R", -1)):
        names = []
        deltas = []
        for i in range(SHOE_COUNT):
            bname = "Bone_Shoe_%s.%03d" % (side, i)
            names.append(bname)
            head, tail, delta = shoe_bone_path(sign, i, tip_len)
            deltas.append(delta)
            eb = edit_bones.new(bname)
            eb.head = head
            eb.tail = tail
            eb.parent = None
        side_bones[side] = names
        side_deltas[side] = deltas
    bpy.ops.object.mode_set(mode="OBJECT")

    for mesh_obj, side, vert_shoe in ((mesh_l, "L", shoes_l), (mesh_r, "R", shoes_r)):
        bone_names = side_bones[side]
        for bname in bone_names:
            mesh_obj.vertex_groups.new(name=bname)
        if mesh_obj.vertex_groups.get("Vehicle_bone") is None:
            mesh_obj.vertex_groups.new(name="Vehicle_bone")
        for vi, shoe in enumerate(vert_shoe):
            if vi < len(mesh_obj.data.vertices):
                gname = "Vehicle_bone" if shoe is None else bone_names[shoe]
                mesh_obj.vertex_groups[gname].add([vi], 1.0, "REPLACE")
        mesh_obj.parent = arm_obj
        mesh_obj.scale = (1.0, 1.0, 1.0)
        mesh_obj.location = (0.0, 0.0, 0.0)
        mesh_obj.rotation_euler = track_mesh_euler()
        mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
        mod.use_vertex_groups = True
        mod.use_deform_preserve_volume = False

    action = bpy.data.actions.new("Track_Run")
    if hasattr(action, "use_frame_range"):
        action.use_frame_range = True
    action.frame_start = 1
    action.frame_end = TRACK_FRAMES + 1
    bpy.context.scene.render.fps = TRACK_FPS
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = TRACK_FRAMES + 1
    arm_obj.animation_data_create()
    arm_obj.animation_data.action = action

    # Axis-aligned bones: pose.location XYZ == armature-space crawl delta.
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    zero = Vector((0.0, 0.0, 0.0))
    for side in ("L", "R"):
        deltas = side_deltas[side]
        for i, bname in enumerate(side_bones[side]):
            pbone = arm_obj.pose.bones[bname]
            pbone.rotation_mode = "QUATERNION"
            for frame, loc in ((1, zero), (TRACK_FRAMES + 1, deltas[i])):
                bpy.context.scene.frame_set(frame)
                pbone.location = loc
                pbone.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
                pbone.keyframe_insert(data_path="location", frame=frame)
                pbone.keyframe_insert(data_path="rotation_quaternion", frame=frame)
    _set_fcurve_linear(action)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.frame_set(1)

    print("paired tracks: %d+%d tris, %d bones/side, Track_Run %d frames (skel scale 1, data*%s)" % (
        len(mesh_l.data.polygons), len(mesh_r.data.polygons), SHOE_COUNT, TRACK_FRAMES,
        TRACK_SKELETON_DATA_SCALE))
    return arm_obj, mesh_l, mesh_r


def export_vehicle_with_tracks(body_obj, arm_obj, mesh_l, mesh_r, filename):
    """Body + both skinned belts + VehicleSkeleton / Track_Run in one FBX."""
    for other in list(bpy.data.actions):
        if other.name != "Track_Run":
            bpy.data.actions.remove(other)
    if arm_obj.animation_data and arm_obj.animation_data.action:
        arm_obj.animation_data.action.name = "Track_Run"
    prev_name = arm_obj.name
    arm_obj.name = "VehicleSkeleton"
    try:
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        for obj in (body_obj, arm_obj, mesh_l, mesh_r):
            obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(FBX_DIR, filename),
            use_selection=True,
            object_types={"ARMATURE", "MESH"},
            apply_scale_options="FBX_SCALE_NONE",
            axis_forward="-Z",
            axis_up="Y",
            mesh_smooth_type="FACE",
            use_mesh_modifiers=True,
            add_leaf_bones=False,
            bake_anim=True,
            bake_anim_use_all_bones=True,
            bake_anim_use_nla_strips=False,
            bake_anim_use_all_actions=True,
            bake_anim_force_startend_keying=True,
            bake_anim_step=1.0,
            bake_anim_simplify_factor=0.0,
            primary_bone_axis="Y",
            secondary_bone_axis="X",
        )
    finally:
        arm_obj.name = prev_name
    print("vehicle+tracks -> %s (actions: %s)" % (filename, [a.name for a in bpy.data.actions]))


def main(do_export=True):
    # Fresh scene so leftover objects from a previous Scripting-tab run do not collide.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.actions, bpy.data.armatures, bpy.data.meshes):
        for datablock in list(block):
            block.remove(datablock)

    body = Builder()
    declare_charts(body)
    build_track_frame(body, 1)
    build_track_frame(body, -1)
    build_body(body)
    # Blade is a separate static part so Lua can hinge it up/down.
    blade = Builder()
    blade.charts = body.charts
    build_blade(blade)
    density, rects = best_pack(body.charts)

    wheel = Builder()
    wheel.swatch("steel")
    wheel.cyl((-WHEEL_W / 2, 0, 0), (WHEEL_W / 2, 0, 0), WHEEL_R, 8, "steel", cap1="steel", cap0="steel")
    wheel_rects = {"steel": dict(x=TEX * 0.1, y=TEX * 0.1, w=TEX * 0.8, h=TEX * 0.8)}

    atlas = dict(
        tex=TEX, density=density, pad=PAD,
        # x, y, pw, ph are pixels in the atlas; w, h are metres on the machine.
        charts={name: dict(body.charts[name], x=r["x"], y=r["y"], pw=r["w"], ph=r["h"]) for name, r in rects.items()},
        track=dict(outer=[[p[0] - TRACK_Y0, p[1]] for p in OUTER],
                   inner=[[p[0] - TRACK_Y0, p[1]] for p in INNER],
                   y0=TRACK_Y0, perimeter=PERIM, belt_u=BELT_U, shoe=SHOE,
                   shoe_count=SHOE_COUNT, pitch=PITCH,
                   plate_len=PLATE_LEN, plate_t=PLATE_T, grouser_h=GROUSER_H,
                   grouser_w=GROUSER_W, belt_t=BELT_T, edge_angle_deg=EDGE_ANGLE_DEG,
                   idler_y=IDLER_Y, idler_z=IDLER_R, sprocket=list(SPROCKET)),
        # C-frame rear pin (builder metres). Lua hinge uses script units = m * SCRIPT_UNITS_PER_M.
        blade=dict(width=BLADE_W, arc=BLADE_ARC, hinge_y=0.70, hinge_z=0.51),
    )
    with open(ATLAS_JSON, "w") as f:
        json.dump(atlas, f, indent=1)

    shell = os.path.join(TEX_DIR, "vehicle_crawlerdozer_shell.png")
    body_obj = make_object("CrawlerDozer_Body", body, rects, density, ORIGIN_H, shell)
    blade_obj = make_object("CrawlerDozer_Blade", blade, rects, density, ORIGIN_H, shell)
    wheel_obj = make_object("CrawlerDozer_Wheel", wheel, wheel_rects, 1.0, 0.0,
                            os.path.join(TEX_DIR, "vehicle_crawlerdozer_wheel.png"))

    if do_export:
        os.makedirs(FBX_DIR, exist_ok=True)
        export_mesh(body_obj, "vehicle_CrawlerDozer.fbx")
        export_mesh(blade_obj, "vehicle_CrawlerDozer_Blade.fbx")
        export_mesh(wheel_obj, "vehicles_WheelCrawlerDozer.fbx")
        # Plant pair on static + skinned: TRACK_STATIC_* bake/axes, script 90 180 180.
        export_static_belt(
            "CrawlerDozer_Track_L_Static", 1, body.charts, rects, density, shell,
            filename="vehicle_CrawlerDozer_Track_L_static.fbx")
        export_static_belt(
            "CrawlerDozer_Track_R_Static", -1, body.charts, rects, density, shell,
            filename="vehicle_CrawlerDozer_Track_R_static.fbx")
        # Export each side before building the next so export_track can drop foreign actions.
        arm_l, track_l = make_track_object("CrawlerDozer_Track_L", 1, body.charts, rects, density, shell)
        export_track(arm_l, track_l, "vehicle_CrawlerDozer_Track_L.fbx")
        arm_r, track_r = make_track_object("CrawlerDozer_Track_R", -1, body.charts, rects, density, shell)
        export_track(arm_r, track_r, "vehicle_CrawlerDozer_Track_R.fbx")
        sp_l_arm, sp_l = make_sprocket_object(
            "CrawlerDozer_Sprocket_L", 1, body.charts, rects, density, shell)
        export_sprocket(sp_l_arm, sp_l, "vehicle_CrawlerDozer_Sprocket_L.fbx")
        sp_r_arm, sp_r = make_sprocket_object(
            "CrawlerDozer_Sprocket_R", -1, body.charts, rects, density, shell)
        export_sprocket(sp_r_arm, sp_r, "vehicle_CrawlerDozer_Sprocket_R.fbx")
    else:
        arm_l, track_l = make_track_object("CrawlerDozer_Track_L", 1, body.charts, rects, density, shell)
        arm_r, track_r = make_track_object("CrawlerDozer_Track_R", -1, body.charts, rects, density, shell)
        sp_l_arm, sp_l = make_sprocket_object(
            "CrawlerDozer_Sprocket_L", 1, body.charts, rects, density, shell)
        sp_r_arm, sp_r = make_sprocket_object(
            "CrawlerDozer_Sprocket_R", -1, body.charts, rects, density, shell)

    pts = [p for f in body.faces for p in f[0]]
    size = [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]
    print("atlas density %d px/m, %d charts" % (density, len(rects)))
    print("body: %d tris, %.2f x %.2f x %.2f m (W x L x H)" % (len(body_obj.data.polygons), *size))
    print("blade: %d tris (separate part)" % len(blade_obj.data.polygons))
    print("script units: %.3f x %.3f x %.3f" % tuple(s * SCRIPT_UNITS_PER_M for s in size))
    print("wheel: %d tris" % len(wheel_obj.data.polygons))
    print("tracks: %d + %d tris, %d shoes/side, %d frames" % (
        len(track_l.data.polygons), len(track_r.data.polygons), SHOE_COUNT, TRACK_FRAMES))
    print("sprockets: %d + %d tris, %.3f revs/circuit" % (
        len(sp_l.data.polygons), len(sp_r.data.polygons), SPROCKET_REVS))
    return body_obj, blade_obj, wheel_obj, arm_l, track_l, arm_r, track_r


def export_body_only():
    """Rebuild + export body/blade/wheel FBX only (skip skinned tracks/sprockets)."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.actions, bpy.data.armatures, bpy.data.meshes):
        for datablock in list(block):
            block.remove(datablock)

    body = Builder()
    declare_charts(body)
    build_track_frame(body, 1)
    build_track_frame(body, -1)
    build_body(body)
    blade = Builder()
    blade.charts = body.charts
    build_blade(blade)
    density, rects = best_pack(body.charts)

    wheel = Builder()
    wheel.swatch("steel")
    wheel.cyl((-WHEEL_W / 2, 0, 0), (WHEEL_W / 2, 0, 0), WHEEL_R, 8, "steel", cap1="steel", cap0="steel")
    wheel_rects = {"steel": dict(x=TEX * 0.1, y=TEX * 0.1, w=TEX * 0.8, h=TEX * 0.8)}

    atlas = dict(
        tex=TEX, density=density, pad=PAD,
        charts={name: dict(body.charts[name], x=r["x"], y=r["y"], pw=r["w"], ph=r["h"]) for name, r in rects.items()},
        track=dict(outer=[[p[0] - TRACK_Y0, p[1]] for p in OUTER],
                   inner=[[p[0] - TRACK_Y0, p[1]] for p in INNER],
                   y0=TRACK_Y0, perimeter=PERIM, belt_u=BELT_U, shoe=SHOE,
                   shoe_count=SHOE_COUNT, pitch=PITCH,
                   plate_len=PLATE_LEN, plate_t=PLATE_T, grouser_h=GROUSER_H,
                   grouser_w=GROUSER_W, belt_t=BELT_T, edge_angle_deg=EDGE_ANGLE_DEG,
                   idler_y=IDLER_Y, idler_z=IDLER_R, sprocket=list(SPROCKET)),
        blade=dict(width=BLADE_W, arc=BLADE_ARC, hinge_y=0.70, hinge_z=0.51),
    )
    with open(ATLAS_JSON, "w") as f:
        json.dump(atlas, f, indent=1)

    shell = os.path.join(TEX_DIR, "vehicle_crawlerdozer_shell.png")
    body_obj = make_object("CrawlerDozer_Body", body, rects, density, ORIGIN_H, shell)
    blade_obj = make_object("CrawlerDozer_Blade", blade, rects, density, ORIGIN_H, shell)
    wheel_obj = make_object("CrawlerDozer_Wheel", wheel, wheel_rects, 1.0, 0.0,
                            os.path.join(TEX_DIR, "vehicle_crawlerdozer_wheel.png"))
    os.makedirs(FBX_DIR, exist_ok=True)
    export_mesh(body_obj, "vehicle_CrawlerDozer.fbx")
    export_mesh(blade_obj, "vehicle_CrawlerDozer_Blade.fbx")
    export_mesh(wheel_obj, "vehicles_WheelCrawlerDozer.fbx")
    pts = [p for f in body.faces for p in f[0]]
    size = [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]
    print("body-only export ok: %d tris, %.2f x %.2f x %.2f m, atlas %d px/m (%d charts)" % (
        len(body_obj.data.polygons), *size, density, len(rects)))


if __name__ == "__main__":
    if "--body-only" in sys.argv:
        export_body_only()
    else:
        main()
