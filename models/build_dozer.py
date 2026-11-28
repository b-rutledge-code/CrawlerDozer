"""Build the Caterpillar D4H OROPS crawler dozer mesh for Project Zomboid.

Run inside Blender (Scripting tab > open this file > Run Script), or:
  blender -b --python models/build_dozer.py
Then repaint: python3 scripts/paint_textures.py

The script:
  1. builds CrawlerDozer_Body (shell + track frames) and CrawlerDozer_Wheel,
  2. builds per-side skinned track FBXs (unparented straight-rest shoes +
     armature-space Track_Run onto the high-drive oval),
  3. writes models/atlas.json (the UV chart layout that scripts/paint_textures.py paints),
  4. exports FBX files into the mod's media/models_X/vehicles folder.

Dimensions are metres on the real machine (D4H Series II spec sheet: 4.26 m long
with blade, 2.13 m over the tracks, 2.97 m to the top of the ROPS, 1.68 m gauge,
460 mm shoes, 2.23 m of track on the ground, 0.376 m ground clearance).
Axes while building: +X = vehicle left, +Y = forward, +Z = up, Z = 0 on the ground.
"""
import bpy
import bmesh
import json
import math
import os
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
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
GAUGE = 1.68
SHOE = 0.46
BELT_T = 0.09                 # shoe + link thickness
RECESS = 0.07                 # how far the undercarriage sits inside the belt edge
IDLER_Y = 1.115               # idler centres; 2.23 m of track on the ground
IDLER_R = 0.36
SPROCKET = (-0.60, 0.98, 0.36)   # y, z, radius (elevated final drive)
CLEARANCE = 0.376
BODY_REAR = -1.80
NOSE_FRONT = 1.62             # 3.42 m without blade
BLADE_W = 2.90
BLADE_FRONT = 2.46            # 4.26 m with blade
WINCH_REAR = -2.10
ROPS_TOP = 2.97
EXHAUST_TOP = 2.78
BELT_U = 0.6                  # belt chart is compressed along its length

WHEEL_R = 0.12                # hidden roller model that stands in for the game wheel
WHEEL_W = 0.16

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
SHOE_COUNT = 29
PITCH = PERIM / SHOE_COUNT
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
    B.planar("canopy_top", "z+", -1.00, 1.00, -1.62, 0.32)
    B.planar("screen", "y-", -0.80, 0.80, 1.95, 2.87)
    B.planar("screen_side", "x", -1.32, -0.75, 2.15, 2.87)
    B.planar("lamp_fl", "y+", -0.75, -0.55, 2.73, 2.87)
    B.planar("lamp_fr", "y+", 0.55, 0.75, 2.73, 2.87)
    B.planar("lamp_rl", "y-", 0.55, 0.75, 2.73, 2.87)
    B.planar("lamp_rr", "y-", -0.75, -0.55, 2.73, 2.87)
    for name in ("yellow", "yellow_dark", "black", "dark", "steel"):
        B.swatch(name)


def build_track_frame(B, sign):
    """Undercarriage that stays on the body: roller frame, idler hubs, sprocket hub."""
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xr_o = xo - sign * RECESS
    B.box(xr_o, xr_o + sign * 0.06, -0.95, 0.95, 0.15, 0.43, "yellow",
          faces={"x+" if sign > 0 else "x-": "track_side"}, skip="x-" if sign > 0 else "x+")
    for cy, cz, r in ((IDLER_Y, IDLER_R, 0.20), (-IDLER_Y, IDLER_R, 0.20), (SPROCKET[0], SPROCKET[1], 0.22)):
        B.cyl((xr_o, cy, cz), (xr_o + sign * 0.05, cy, cz), r, 10, "yellow", cap1="track_side")


def build_belt_faces(B, sign):
    """Belt shoe geometry for one side. Faces are tagged with shoe index in B.shoe_faces."""
    B.shoe_faces = []  # parallel to B.faces: shoe index or None
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xi = cx - sign * SHOE / 2
    xr_o = xo - sign * RECESS
    xr_i = xi + sign * RECESS
    segs_per_shoe = 2
    for shoe in range(SHOE_COUNT):
        s0 = shoe * PITCH
        for seg in range(segs_per_shoe):
            sa = s0 + seg * PITCH / segs_per_shoe
            sb = s0 + (seg + 1) * PITCH / segs_per_shoe
            (py, pz), _ = path_sample(OUTER, sa)
            (qy, qz), _ = path_sample(OUTER, sb)
            (piy, piz), _ = path_sample(INNER, sa)
            (qiy, qiz), _ = path_sample(INNER, sb)
            d = sb - sa
            out = (qz - pz, -(qy - py))
            ol = math.hypot(out[0], out[1]) or 1.0
            out = (out[0] / ol, out[1] / ol)
            before = len(B.faces)
            B.add([(xi, py, pz), (xo, py, pz), (xo, qy, qz), (xi, qy, qz)],
                  "track_belt", (0, out[0], out[1]),
                  uv=[(sa * BELT_U, 0), (sa * BELT_U, SHOE),
                      (sb * BELT_U, SHOE), (sb * BELT_U, 0)])
            for x, xr, side in ((xo, xr_o, sign), (xi, xr_i, -sign)):
                B.add([(x, py, pz), (x, qy, qz), (x, qiy, qiz), (x, piy, piz)],
                      "track_side", (side, 0, 0))
                B.add([(x, piy, piz), (x, qiy, qiz), (xr, qiy, qiz), (xr, piy, piz)],
                      "dark", (0, -out[0], -out[1]))
            for _ in range(len(B.faces) - before):
                B.shoe_faces.append(shoe)
    # Inner closed face stays put: weight to Vehicle_bone (shoe_faces None), not a crawl shoe.
    before = len(B.faces)
    for xr, side in ((xr_o, sign), (xr_i, -sign)):
        B.add([(xr, p[0], p[1]) for p in INNER], "track_side", (side, 0, 0))
    for _ in range(len(B.faces) - before):
        B.shoe_faces.append(None)


def build_body(B):
    # Main frame between the tracks; its top is the operator floor.
    B.box(-0.55, 0.55, -1.50, 1.45, CLEARANCE, 1.00, "yellow_dark", faces={"z+": "black"}, skip="z-")

    # Tapered engine hood.
    prof = [(0.42, 0.95), (0.42, 1.50), (0.32, 1.62), (-0.32, 1.62), (-0.42, 1.50), (-0.42, 0.95)]
    names = ["hood_side", "hood_top", "hood_top", "hood_top", "hood_side"]
    hints = [(1, 0, 0), (1, 0, 1), (0, 0, 1), (-1, 0, 1), (-1, 0, 0)]
    for (a, b), tex, hint in zip(zip(prof, prof[1:]), names, hints):
        B.add([(a[0], 0.20, a[1]), (a[0], 1.50, a[1]), (b[0], 1.50, b[1]), (b[0], 0.20, b[1])], tex, hint)

    # Radiator guard, cowl with the dash, exhaust stack and air pre-cleaner.
    B.box(-0.46, 0.46, 1.50, NOSE_FRONT, 0.70, 1.70, "yellow", faces={"y+": "grill"})
    B.box(-0.50, 0.50, 0.02, 0.20, 1.00, 1.80, "yellow", faces={"y-": "dash"}, skip="z-")
    B.cyl((-0.15, 0.80, 1.60), (-0.15, 0.80, EXHAUST_TOP), 0.05, 6, "black", cap1="black")
    B.cyl((0.17, 0.55, 1.60), (0.17, 0.55, 1.90), 0.09, 8, "black", cap1="black")

    # Side consoles over the tracks, fuel tank, seat, winch.
    B.box(0.50, 1.05, -1.55, 0.02, 1.36, 1.72, "yellow", faces={"x+": "console_l", "z-": "yellow_dark"})
    B.box(-1.05, -0.50, -1.55, 0.02, 1.36, 1.72, "yellow", faces={"x-": "console_r", "z-": "yellow_dark"})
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
    B.box(-0.36, 0.36, WINCH_REAR, -1.50, 0.50, 0.98, "dark", faces={"y-": "winch"}, skip="y+")

    # Open ROPS: four posts, canopy, rear and side screens, work lamps.
    for s in (1, -1):
        B.box(s * 0.80, s * 0.94, -1.50, -1.32, 1.72, 2.87, "yellow", skip="z+ z-")
        B.box(s * 0.82, s * 0.92, -0.10, 0.02, 1.72, 2.87, "yellow", skip="z+ z-")
        B.box(s * 0.86, s * 0.88, -1.32, -0.75, 2.15, 2.87, "black",
              faces={"x+": "screen_side", "x-": "screen_side"}, skip="z+ y-")
        B.box(s * 0.55, s * 0.75, 0.20, 0.32, 2.73, 2.87, "black",
              faces={"y+": "lamp_fl" if s > 0 else "lamp_fr"}, skip="z+")
        B.box(s * 0.55, s * 0.75, -1.62, -1.50, 2.73, 2.87, "black",
              faces={"y-": "lamp_rl" if s > 0 else "lamp_rr"}, skip="z+")
    B.box(-1.00, 1.00, -1.62, 0.32, 2.87, ROPS_TOP, "yellow", faces={"z+": "canopy_top", "z-": "yellow_dark"})
    B.box(-0.80, 0.80, -1.47, -1.44, 1.95, 2.87, "black", faces={"y+": "screen", "y-": "screen"}, skip="z+ x+ x-")

    # Sweeps: tubes arching from the canopy front corners down to the radiator guard.
    for s in (1, -1):
        path = []
        for k in range(7):
            t = math.radians(90) * k / 6
            path.append((s * (0.90 - 0.48 * k / 6), 0.32 + 1.24 * math.sin(t), 1.72 + 1.20 * math.cos(t)))
        B.tube(path, 0.07, "black")


def build_blade(B):
    hw = BLADE_W / 2
    # Inside-arm C-frame, blade mount, lift and angle cylinders.
    for s in (1, -1):
        B.box(s * 0.42, s * 0.56, 0.70, 2.00, 0.42, 0.60, "yellow", skip="y-")
        B.tube([(s * 0.50, 1.25, 1.50), (s * 0.50, 1.95, 0.62)], 0.09, "black")
        B.tube([(s * 0.50, 1.80, 0.66), (s * 1.15, 2.22, 0.55)], 0.08, "black")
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
    """Armature-space shoe matrix on the oval (+Y along tangent). Includes plant bake.

    Same-fraction OUTER/INNER pair; +Z = OUTER−INNER outward.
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
    """Straight shoe strip for Papa-like rest bind (anim bends onto the oval)."""
    B.shoe_faces = []
    cx = sign * GAUGE / 2
    xo = cx + sign * SHOE / 2
    xi = cx - sign * SHOE / 2
    xr_o = xo - sign * RECESS
    xr_i = xi + sign * RECESS
    z_o = IDLER_R + BELT_T
    z_i = IDLER_R
    y0 = -0.5 * PERIM
    segs_per_shoe = 2
    for shoe in range(SHOE_COUNT):
        s0 = shoe * PITCH
        for seg in range(segs_per_shoe):
            sa = s0 + seg * PITCH / segs_per_shoe
            sb = s0 + (seg + 1) * PITCH / segs_per_shoe
            ya, yb = y0 + sa, y0 + sb
            before = len(B.faces)
            B.add([(xi, ya, z_o), (xo, ya, z_o), (xo, yb, z_o), (xi, yb, z_o)],
                  "track_belt", (0, 0, 1),
                  uv=[(sa * BELT_U, 0), (sa * BELT_U, SHOE),
                      (sb * BELT_U, SHOE), (sb * BELT_U, 0)])
            for x, xr, side in ((xo, xr_o, sign), (xi, xr_i, -sign)):
                B.add([(x, ya, z_o), (x, yb, z_o), (x, yb, z_i), (x, ya, z_i)],
                      "track_side", (side, 0, 0))
                B.add([(x, ya, z_i), (x, yb, z_i), (xr, yb, z_i), (xr, ya, z_i)],
                      "dark", (0, 0, -1))
            # Full inner plate (toward the wheel on the oval) — closes the U hollow.
            B.add([(xo, ya, z_i), (xi, ya, z_i), (xi, yb, z_i), (xo, yb, z_i)],
                  "dark", (0, 0, -1))
            for _ in range(len(B.faces) - before):
                B.shoe_faces.append(shoe)
    # Inner closed faces on Vehicle_bone (INNER oval, dark). Closes see-through
    # belt interior; dark avoids track_side yellow bars on the static panels.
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
    build_blade(body)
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
                   idler_y=IDLER_Y, idler_z=IDLER_R, sprocket=list(SPROCKET)),
        blade=dict(width=BLADE_W, arc=BLADE_ARC),
    )
    with open(ATLAS_JSON, "w") as f:
        json.dump(atlas, f, indent=1)

    shell = os.path.join(TEX_DIR, "vehicle_crawlerdozer_shell.png")
    body_obj = make_object("CrawlerDozer_Body", body, rects, density, ORIGIN_H, shell)
    wheel_obj = make_object("CrawlerDozer_Wheel", wheel, wheel_rects, 1.0, 0.0,
                            os.path.join(TEX_DIR, "vehicle_crawlerdozer_wheel.png"))

    if do_export:
        os.makedirs(FBX_DIR, exist_ok=True)
        export_mesh(body_obj, "vehicle_CrawlerDozer.fbx")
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
    else:
        arm_l, track_l = make_track_object("CrawlerDozer_Track_L", 1, body.charts, rects, density, shell)
        arm_r, track_r = make_track_object("CrawlerDozer_Track_R", -1, body.charts, rects, density, shell)

    pts = [p for f in body.faces for p in f[0]]
    size = [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]
    print("atlas density %d px/m, %d charts" % (density, len(rects)))
    print("body: %d tris, %.2f x %.2f x %.2f m (W x L x H)" % (len(body_obj.data.polygons), *size))
    print("script units: %.3f x %.3f x %.3f" % tuple(s * SCRIPT_UNITS_PER_M for s in size))
    print("wheel: %d tris" % len(wheel_obj.data.polygons))
    print("tracks: %d + %d tris, %d shoes/side, %d frames" % (
        len(track_l.data.polygons), len(track_r.data.polygons), SHOE_COUNT, TRACK_FRAMES))
    return body_obj, wheel_obj, arm_l, track_l, arm_r, track_r


if __name__ == "__main__":
    main()
