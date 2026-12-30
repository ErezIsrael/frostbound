"""Decimate a GLB to a game budget. Usage:
blender --background --python decimate_glb.py -- in.glb out.glb ratio
(700k-tri TRELLIS2 output at 0.03 -> ~21k tris, right for RTS distance.)"""
import sys
import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst, ratio = argv[0], argv[1], float(argv[2])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
n = 0
for ob in bpy.data.objects:
    if ob.type == "MESH":
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = ratio
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.modifier_apply(modifier="dec")
        n += 1
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB")
print(f"DECIMATED {n} mesh(es) -> {dst}")