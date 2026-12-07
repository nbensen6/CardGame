"""Make the goblin's jetpack and wrench rigid.

Meshy's auto-rig skins every vertex to its nearest bones, so the jetpack tank
followed the spine and both shoulders and sagged and twisted in every pose,
worst mid-swing (Nick, 2026-12-06: "the backpack still looks distorted").
This ties every tank vertex to the one chest bone and every wrench vertex
(and the hand holding it) to the right hand, so they move as solid objects.

    blender --background --python tools/blender/ai/goblin_rigid_gear.py -- IN.glb OUT.glb

Selection is by position in the rest pose (Blender space: +Y is the goblin's
back, Z up, 1 m tall), since the remeshed body is hundreds of loose pieces.
"""
import bpy, sys

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]

# The tank: behind the back, from the nozzles up to the shoulder line, not
# out where the arms hang.
PACK = dict(y_min=0.075, z_min=0.26, z_max=0.68, x_abs=0.13, bone="Spine")
# The wrench and the hand round it: the right side, below the forearm.
WRENCH = dict(x_max=-0.20, z_max=0.42, bone="RightHand")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and o.parent is None:   # the importer's stray Icosphere
        bpy.data.objects.remove(o)
me = [o for o in bpy.data.objects if o.type == 'MESH'][0]
M = me.matrix_world
groups = {g.name: g for g in me.vertex_groups}


def bind(verts, bone):
    keep = groups[bone]
    for v in verts:
        for g in list(v.groups):
            vg = me.vertex_groups[g.group]
            if vg != keep:
                vg.remove([v.index])
        keep.add([v.index], 1.0, 'REPLACE')


pack, wrench = [], []
for v in me.data.vertices:
    p = M @ v.co
    if p.y > PACK["y_min"] and PACK["z_min"] < p.z < PACK["z_max"] and abs(p.x) < PACK["x_abs"]:
        pack.append(v)
    elif p.x < WRENCH["x_max"] and p.z < WRENCH["z_max"]:
        wrench.append(v)
bind(pack, PACK["bone"])
bind(wrench, WRENCH["bone"])
print("RIGID pack=%d -> %s, wrench=%d -> %s" % (len(pack), PACK["bone"], len(wrench), WRENCH["bone"]))

bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=True,
                          export_animation_mode='ACTIONS', export_skins=True)
print("WROTE", dst)
