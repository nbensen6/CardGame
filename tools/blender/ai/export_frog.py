"""Export tools/blender/ai/frog.blend to the game's frog.

    blender --background tools/blender/ai/frog.blend --python tools/blender/ai/export_frog.py -- OUT.glb

Same settings frog_rig.py used, so the game sees the same bones and clip
names (Idle, Attack, Hit, Look, Shift, Gulp). Every action in the file is
exported; a new one only plays in the game once combat_3d.HUNTER_CLIPS names it.
"""
import bpy, sys

dst = sys.argv[sys.argv.index("--") + 1]
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
if arm.animation_data and "Idle" in bpy.data.actions:
    arm.animation_data.action = bpy.data.actions["Idle"]
for o in bpy.data.objects:
    o.hide_set(False)
    o.select_set(o.type in ('ARMATURE', 'MESH'))
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=True,
                          export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_force_sampling=True)
print("WROTE", dst, "clips:", sorted(a.name for a in bpy.data.actions))
