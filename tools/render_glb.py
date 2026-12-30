"""Headless GLB preview render. Usage:
blender --background --python render_glb.py -- in.glb out.png [front|side|back]
Cycles CPU, simple sun+sky so silhouette/pose/orientation are judgeable."""
import sys
import bpy
import math

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
view = argv[2] if len(argv) > 2 else "front"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

# Auto-frame: combine all object bounds.
import mathutils
mins = mathutils.Vector((1e9, 1e9, 1e9))
maxs = mathutils.Vector((-1e9, -1e9, -1e9))
for ob in bpy.data.objects:
    if ob.type != "MESH":
        continue
    for corner in ob.bound_box:
        wc = ob.matrix_world @ mathutils.Vector(corner)
        mins = mathutils.Vector(map(min, mins, wc))
        maxs = mathutils.Vector(map(max, maxs, wc))
center = (mins + maxs) / 2
size = max(maxs - mins)

# Ground plane for contact shadow reference.
bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, 0))

sun_data = bpy.data.lights.new("sun", "SUN")
sun_data.energy = 3.0
sun = bpy.data.objects.new("sun", sun_data)
sun.rotation_euler = (math.radians(50), math.radians(20), math.radians(30))
bpy.context.collection.objects.link(sun)

cam_data = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_data)
bpy.context.collection.objects.link(cam)
# Frame the model from the chosen side.
angles = {"front": (0, -8, 0), "side": (-90, -8, 0), "back": (180, -8, 0)}
az, el, _ = angles.get(view, (0, -8, 0))
dist = max(4.0, size * 2.2)
elr = math.radians(90 + el)
cam.location = (center.x + dist * math.sin(elr) * math.sin(math.radians(az)),
                center.y - dist * math.sin(elr) * math.cos(math.radians(az)),
                center.z + 1.0)
cam.rotation_euler = (math.radians(80), 0, math.radians(az))
cam_data.lens = 50
bpy.context.scene.camera = cam

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 24
sc.render.resolution_x = 640
sc.render.resolution_y = 640
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
print("RENDERED", out, "bbox_size", round(size, 2))