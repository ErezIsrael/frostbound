"""Rescale Mixamo-derived rig GLBs from centimeter to meter space.

The rig GLBs (converted from Mixamo FBX) carry cm-scale skeleton bones; the
game's normalize_model3d measures the mesh BIND aabb (meter-ish) and scales
the root to hit the target height, which compounds with the cm bones and
renders the hero ~200x too big. Baking a 0.01 object scale into every object
fixes bone rest positions + mesh bind space to meters.

Usage: blender --background --python fix_rig_scale.py -- in.glb out.glb
"""
import sys
import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

for ob in bpy.data.objects:
    ob.select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects[0]
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB")
print("RIG RESCALED ->", dst)