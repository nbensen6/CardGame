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
# Meshy's mesh is split at every texture seam, so the cut made hundreds of
# open scraps that would not fill and the slab read hollow from below (Nick,
# 2026-12-10: "currently they look hollow"). Weld it first; the face corners
# keep their own texture coordinates.
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, -CUT), plane_no=(0, 0, 1), clear_inner=True)
# Meshy's mesh has too many holes for the cut to close into loops, so the
# bottom is built from the cut's outline instead: a fan from the middle out
# to the furthest cut point in each of N directions.
import math
N = 160
ring = [v for v in bm.verts if abs(v.co.z + CUT) < 1e-4]
cx = sum(v.co.x for v in ring) / len(ring)
cy = sum(v.co.y for v in ring) / len(ring)
far = [None] * N
for v in ring:
    a = math.atan2(v.co.y - cy, v.co.x - cx)
    k = int((a + math.pi) / (2 * math.pi) * N) % N
    r = math.hypot(v.co.x - cx, v.co.y - cy)
    if far[k] is None or r > far[k][0]:
        far[k] = (r, v)
known = [k for k in range(N) if far[k] is not None]
uv = bm.loops.layers.uv.active
def uv_of(v):
    for l in v.link_loops:
        return l[uv].uv.copy()
    return None
# The rock texture under each point: the top face's, straight above, so the
# bottom carries the same hex cracks and stone colour (borrowing the rim's
# drew the glowing seams out into an orange smear).
from mathutils import kdtree
tops = [v for v in bm.verts if v.co.z > -0.03 and v.link_loops]
tree = kdtree.KDTree(len(tops))
for i, v in enumerate(tops):
    tree.insert((v.co.x, v.co.y, 0.0), i)
tree.balance()
def top_uv(x, y):
    return tops[tree.find((x, y, 0.0))[1]].link_loops[0][uv].uv.copy()
RINGS = 14
radius = []
for k in range(N):
    if far[k] is None:
        near = min(known, key=lambda j: min((j - k) % N, (k - j) % N))
        radius.append(far[near][0])
    else:
        radius.append(far[k][0])
rows = []
for j in range(1, RINGS + 1):
    t = j / RINGS
    row = []
    for k in range(N):
        a = (k + 0.5) / N * 2 * math.pi - math.pi
        x, y = cx + math.cos(a) * radius[k] * t, cy + math.sin(a) * radius[k] * t
        row.append(bm.verts.new((x, y, -CUT)))
    rows.append(row)
mid = bm.verts.new((cx, cy, -CUT))
caps = []
def face(vs):
    f = bm.faces.new(vs)
    if f.normal.z > 0:
        f.normal_flip()
    for l in f.loops:
        l[uv].uv = top_uv(l.vert.co.x, l.vert.co.y)
    caps.append(f)
for k in range(N):
    face((mid, rows[0][(k + 1) % N], rows[0][k]))
for j in range(RINGS - 1):
    for k in range(N):
        k2 = (k + 1) % N
        face((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]))
# Its own plain dark basalt: Meshy's texture glows along every seam, and
# any patch of it copied underneath came out a smeared orange.
under = bpy.data.materials.new("Underside")
under.use_nodes = True
bsdf = under.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (0.075, 0.062, 0.055, 1.0)
bsdf.inputs["Roughness"].default_value = 0.92
me.data.materials.append(under)
slot = len(me.data.materials) - 1
for f in caps:
    f.material_index = slot
print("CAP", len(caps), "faces")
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
