"""Build a single CR4358/LGP track shoe and orthographic preview PNGs.

Run:
  blender -b --python models/build_shoe_ref.py
Or via Blender MCP / Scripting tab.
"""
import bpy
import bmesh
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from shoe_dims import (
    PLATE_LEN, GROUSER_H, PLATE_T, GROUSER_W, EDGE_ANGLE_DEG, SHOE, EDGE_RUN,
    BOLT_A, BOLT_B, BOLT_C, BOLT_D, BOLT_E, CHAIN_PITCH, BELT_T,
)

PREVIEW = os.path.join(HERE, "_preview")


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights, bpy.data.materials):
        for datablock in list(block):
            block.remove(datablock)


def steel_mat(name="ShoeSteel"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.45, 0.43, 0.40, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.45
    return mat


def build_shoe_mesh():
    """Plate U×W×Z with I° lead/trail chamfers + centered grouser H×X×W."""
    u, w, z, x, h = PLATE_LEN, SHOE, PLATE_T, GROUSER_H, GROUSER_W
    er = EDGE_RUN
    # y along belt, x across width, z up (ground contact at z=0)
    y0, y1 = -0.5 * u, 0.5 * u
    # top plate y inset by EDGE_RUN at each end
    yt0, yt1 = y0 + er, y1 - er
    xi, xo = -0.5 * w, 0.5 * w

    bm = bmesh.new()
    # Plate: bottom quad, top quad (shorter), four sides (lead/trail tilted)
    def v(px, py, pz):
        return bm.verts.new((px, py, pz))

    # bottom corners (full U)
    b00, b10, b11, b01 = v(xi, y0, 0), v(xo, y0, 0), v(xo, y1, 0), v(xi, y1, 0)
    # top corners (chamfered U)
    t00, t10, t11, t01 = v(xi, yt0, z), v(xo, yt0, z), v(xo, yt1, z), v(xi, yt1, z)
    bm.faces.new([b00, b01, b11, b10])   # bottom
    bm.faces.new([t00, t10, t11, t01])   # top
    bm.faces.new([b00, b10, t10, t00])   # lead (angled)
    bm.faces.new([b11, b01, t01, t11])   # trail (angled)
    bm.faces.new([b10, b11, t11, t10])   # +x side
    bm.faces.new([b01, b00, t00, t01])   # -x side

    # Grouser bar on top of plate, centered
    gy0, gy1 = -0.5 * h, 0.5 * h
    g00, g10 = v(xi, gy0, z), v(xo, gy0, z)
    g01, g11 = v(xi, gy1, z), v(xo, gy1, z)
    gt00, gt10 = v(xi, gy0, z + x), v(xo, gy0, z + x)
    gt01, gt11 = v(xi, gy1, z + x), v(xo, gy1, z + x)
    bm.faces.new([gt00, gt10, gt11, gt01])  # top
    bm.faces.new([g00, g10, gt10, gt00])    # lead face
    bm.faces.new([g11, g01, gt01, gt11])    # trail face
    bm.faces.new([g10, g11, gt11, gt10])    # +x
    bm.faces.new([g01, g00, gt00, gt01])    # -x

    # Bolt-hole guide cylinders (visual only) — two rows along width
    # Pattern: A lengthwise span of holes, B cross spacing, C half-width of pair
    for sy in (-0.5 * BOLT_A, 0.5 * BOLT_A):
        for sx in (-0.5 * BOLT_B, 0.5 * BOLT_B):
            bmesh.ops.create_cone(
                bm,
                cap_ends=True,
                segments=12,
                radius1=0.5 * BOLT_D,
                radius2=0.5 * BOLT_D,
                depth=z * 1.05,
                matrix=_hole_matrix(sx, sy, 0.5 * z),
            )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("CR4358_LGP_Shoe")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("CR4358_LGP_Shoe", mesh)
    bpy.context.collection.objects.link(obj)
    mat = steel_mat()
    mesh.materials.append(mat)
    return obj


def _hole_matrix(x, y, z):
    from mathutils import Matrix
    return Matrix.Translation((x, y, z))


def add_lights():
    key = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "AREA"))
    key.data.energy = 250
    key.data.size = 1.2
    key.location = (1.2, -1.0, 1.0)
    key.rotation_euler = (math.radians(50), 0, math.radians(40))
    bpy.context.collection.objects.link(key)
    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "AREA"))
    fill.data.energy = 80
    fill.data.size = 1.5
    fill.location = (-1.0, 0.8, 0.8)
    bpy.context.collection.objects.link(fill)
    bpy.context.scene.world = bpy.data.worlds.new("ShoeWorld")
    bpy.context.scene.world.use_nodes = True
    bg = bpy.context.scene.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.85, 0.85, 0.88, 1.0)
    bg.inputs[1].default_value = 0.6


def ortho_camera(name, location, rotation_euler, ortho_scale):
    cam_data = bpy.data.cameras.new(name)
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new(name, cam_data)
    cam.location = location
    cam.rotation_euler = rotation_euler
    bpy.context.collection.objects.link(cam)
    return cam


def render_views(obj):
    os.makedirs(PREVIEW, exist_ok=True)
    scene = bpy.context.scene
    engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
        if eng in engines:
            scene.render.engine = eng
            break
    scene.render.resolution_x = 1024
    scene.render.resolution_y = 768
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False

    zc = 0.5 * BELT_T
    pad = 1.35
    # Default cam looks −Z; set Euler so +Z stays world-up in the frame.
    views = [
        # +X → image shows U (Y) × height (Z)
        ("shoe_side", (1.5, 0.0, zc), (math.pi / 2, 0.0, math.pi / 2),
         max(PLATE_LEN, BELT_T) * pad * 2.5),
        # −Y → image shows width (X) × height (Z)
        ("shoe_end", (0.0, -1.5, zc), (math.pi / 2, 0.0, 0.0),
         max(SHOE, BELT_T) * pad * 1.2),
        # +Z → image shows U (Y) × width (X); rotate so Y is horizontal
        ("shoe_top", (0.0, 0.0, 1.5), (0.0, 0.0, math.pi / 2),
         max(PLATE_LEN, SHOE) * pad),
    ]
    paths = []
    for name, loc, rot, scale in views:
        cam = ortho_camera(name + "_cam", loc, rot, scale)
        scene.camera = cam
        out = os.path.join(PREVIEW, name + ".png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        paths.append(out)
        print("wrote", out)
    return paths


def main():
    clear_scene()
    obj = build_shoe_mesh()
    add_lights()
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Frame in viewport
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == "VIEW_3D":
            with bpy.context.temp_override(area=area, region=next(r for r in area.regions if r.type == "WINDOW")):
                bpy.ops.view3d.view_selected()
            break
    paths = render_views(obj)
    print("CR4358 LGP shoe: U=%.4f W=%.3f Z=%.3f X=%.3f H=%.3f I=%.1f° pitch=%.4f" % (
        PLATE_LEN, SHOE, PLATE_T, GROUSER_H, GROUSER_W, EDGE_ANGLE_DEG, CHAIN_PITCH))
    print("EDGE_RUN=%.5f BELT_T=%.3f bolts A/B/C/D=%.4f/%.4f/%.4f/%.4f E=%.4f" % (
        EDGE_RUN, BELT_T, BOLT_A, BOLT_B, BOLT_C, BOLT_D, BOLT_E))
    return obj, paths


if __name__ == "__main__":
    main()
