"""Diagnose shoe bone rotations at Track_Run frame 1."""
import os
import sys
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.chdir(os.path.dirname(HERE))

# Import builder without running main
import importlib.util
spec = importlib.util.spec_from_file_location("build_dozer", os.path.join(HERE, "build_dozer.py"))
bd = importlib.util.module_from_spec(spec)
# prevent main
sys.modules["build_dozer"] = bd
spec.loader.exec_module(bd)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for block in (bpy.data.actions, bpy.data.armatures, bpy.data.meshes):
    for datablock in list(block):
        block.remove(datablock)

body = bd.Builder()
bd.declare_charts(body)
bd.build_track_frame(body, 1)
bd.build_track_frame(body, -1)
bd.build_body(body)
bd.build_blade(body)
density, rects = bd.best_pack(body.charts)
shell = os.path.join(bd.TEX_DIR, "vehicle_crawlerdozer_shell.png")
arm, mesh = bd.make_track_object("CrawlerDozer_Track_L", 1, body.charts, rects, density, shell)

bpy.context.scene.frame_set(1)
sc = bd.SHOE_COUNT
print("SHOE_COUNT", sc, "action", arm.animation_data.action.name if arm.animation_data else None)
for i in (0, sc // 4, sc // 2, 3 * sc // 4):
    pb = arm.pose.bones["Bone_Shoe.%03d" % i]
    q = pb.rotation_quaternion
    my = pb.matrix.col[1]
    print(
        "shoe %d quat=(%.3f %.3f %.3f %.3f) matY=(%.3f %.3f %.3f)"
        % (i, q.w, q.x, q.y, q.z, my.x, my.y, my.z)
    )

# Count rotation fcurves
action = arm.animation_data.action
n_rot = 0
fcurves = list(getattr(action, "fcurves", []) or [])
for layer in getattr(action, "layers", []) or []:
    for strip in getattr(layer, "strips", []) or []:
        bags = list(getattr(strip, "channelbags", []) or [])
        bag = getattr(strip, "channelbag", None)
        if bag is not None:
            bags.append(bag)
        for bag in bags:
            fcurves.extend(list(getattr(bag, "fcurves", []) or []))
for fc in fcurves:
    if "rotation" in fc.data_path:
        n_rot += 1
print("rotation_fcurves", n_rot, "total_fcurves", len(fcurves))
