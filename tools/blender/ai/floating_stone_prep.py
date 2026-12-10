"""Make Meshy's floating stepping stone (design/files/meshy/env/floating_stone/
model.glb, 2026-12-10) fit for the climb: only its top slab, about 25 k faces, textures to 1024,
one unit wide, centred, with its walkable top at z = 0 so the origin is where a
hunter's feet stand. Nick, 2026-12-10: "generate a new stone to jump to and it
floats in the air", replacing the climb's cut-out slab pictures.

    blender --background --python tools/blender/ai/floating_stone_prep.py -- IN.glb OUT.glb
"""
import bpy, sys

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
TARGET_FACES = 25000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
me = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.polygons))
bpy.context.view_layer.objects.active = me
me.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

mod = me.modifiers.new("dec", 'DECIMATE')
mod.ratio = TARGET_FACES / max(len(me.data.polygons), 1)
bpy.ops.object.modifier_apply(modifier=mod.name)

vs = me.data.vertices
xs = [v.co.x for v in vs]
ys = [v.co.y for v in vs]
zs = [v.co.z for v in vs]
cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
z_top, z_bot = max(zs), min(zs)
# The walkable top: the middle height of the vertices in the top tenth.
band = sorted(z for z in zs if z > z_top - 0.1 * (z_top - z_bot))
z_walk = band[len(band) // 2]
width = max(max(xs) - min(xs), max(ys) - min(ys))
for v in vs:
    v.co.x = (v.co.x - cx) / width
    v.co.y = (v.co.y - cy) / width
    v.co.z = (v.co.z - z_walk) / width

# Only the top slab (Nick, 2026-12-10: "only have the top part"): cut the
# tapering underside off CUT below the walkable top and close the cut.
CUT = 0.24
import bmesh
bm = bmesh.new()
bm.from_mesh(me.data)
geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, -CUT), plane_no=(0, 0, 1), clear_inner=True)
edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
bmesh.ops.holes_fill(bm, edges=edges, sides=0)
bm.to_mesh(me.data)
bm.free()

for img in bpy.data.images:
    if img.size[0] > 1024:
        img.scale(1024, 1024)
        img.pack()

for o in bpy.data.objects:
    o.select_set(o is me)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=True)
print("STONE", len(me.data.polygons), "faces; size", tuple(round(d, 3) for d in me.dimensions))
