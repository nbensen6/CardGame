"""Make Meshy's basalt cliff (design/files/meshy/env/basalt_cliff/model.glb,
2026-12-09) fit for the game: 1.3 M faces down to about 60 k, textures to
2048, stood on z = 0 and centred, then exported.

    blender --background --python tools/blender/ai/basalt_cliff_prep.py -- IN.glb OUT.glb
"""
import bpy, sys

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
TARGET_FACES = 60000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
me = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.polygons))
bpy.context.view_layer.objects.active = me
me.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

mod = me.modifiers.new("dec", 'DECIMATE')
mod.ratio = TARGET_FACES / max(len(me.data.polygons), 1)
bpy.ops.object.modifier_apply(modifier=mod.name)

# Stand it on the ground, centred over the origin.
xs = [v.co.x for v in me.data.vertices]
ys = [v.co.y for v in me.data.vertices]
zs = [v.co.z for v in me.data.vertices]
cx, cy, z0 = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)
for v in me.data.vertices:
    v.co.x -= cx
    v.co.y -= cy
    v.co.z -= z0

for img in bpy.data.images:
    if img.size[0] > 2048:
        img.scale(2048, 2048)
        img.pack()

for o in bpy.data.objects:
    o.select_set(o is me)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=True)
print("CLIFF", len(me.data.polygons), "faces; size", tuple(round(d, 2) for d in me.dimensions))
