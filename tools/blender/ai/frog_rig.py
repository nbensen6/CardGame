"""Rig the card-art frog and key its three clips.

Meshy's auto-rig is humanoid-only, so the frog (2026-12-06 rebuild from the
Tongue Snap / Tongue Flick / Hop cards) gets a small skeleton made here:
root, body, head, and a front and a back leg on each side. Weights come from
distance to each bone, not bone heat, because the remeshed body is many loose
pieces that heat weighting cannot solve. Clips:

  Idle    a 3 s breathing loop: two breaths, a small look up on the second
  Attack  a quick crouch, then the body and head pitch up and forward, front
          legs reaching, for the tongue flick the game draws; back to the stance
  Hit     the head and body snap back, front feet lift, and settle
  Look    a glance over one shoulder, then the other, and back
  Shift   a little hop that turns it a few degrees, then it eases back round
  Gulp    two swallows, the throat bobbing, after it eats a fly
  (Nick 2026-12-07: "occasionaly it eats a fly that comes along or it just
  moves around a bit"; the game plays these between the breaths)

    blender --background --python tools/blender/ai/frog_rig.py -- IN.glb OUT.glb [OUT.blend]

OUT.blend (optional) also saves the rigged frog for hand editing; that file is
now the frog's source (tools/blender/frog.cmd opens it, export_frog.cmd ships it),
so re-running this script would throw Nick's edits away.

The model faces glTF +Z (Blender -Y) and is grounded and centred here.
"""
import bpy, sys
from mathutils import Vector, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
blend = argv[2] if len(argv) > 2 else ""
FPS = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
me = max(meshes, key=lambda o: len(o.data.vertices))
for o in meshes:
    if o is not me:
        bpy.data.objects.remove(o)
# Bake the import transform into the mesh, then stand it on z = 0, centred.
bpy.context.view_layer.objects.active = me
me.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
vs = [v.co for v in me.data.vertices]
lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
shift = Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
for v in me.data.vertices:
    v.co += shift
lo += shift
hi += shift
W = hi.x            # half width
H = hi.z            # height
Y0, Y1 = lo.y, hi.y  # front (-Y) .. back (+Y)


def P(x, d, z):
    """x in half-widths, d 0 front .. 1 back, z in heights."""
    return Vector((x * W, Y0 + d * (Y1 - Y0), z * H))


# Joint positions, read off the side and front concept views.
BONES = {
    # name: (head, tail, parent, deform)
    "root": (P(0, 0.6, 0.0), P(0, 0.6, 0.12), None, False),
    "body": (P(0, 0.72, 0.18), P(0, 0.48, 0.6), "root", True),
    "head": (P(0, 0.45, 0.6), P(0, 0.3, 1.0), "body", True),
}
for s, n in ((1, "L"), (-1, "R")):
    BONES["arm." + n] = (P(s * 0.24, 0.42, 0.52), P(s * 0.3, 0.3, 0.12), "body", True)
    BONES["hand." + n] = (P(s * 0.3, 0.3, 0.12), P(s * 0.42, 0.12, 0.0), "arm." + n, True)
    BONES["thigh." + n] = (P(s * 0.45, 0.78, 0.32), P(s * 0.75, 0.55, 0.16), "body", True)
    BONES["shin." + n] = (P(s * 0.75, 0.55, 0.16), P(s * 0.62, 0.78, 0.04), "thigh." + n, True)
    BONES["foot." + n] = (P(s * 0.62, 0.78, 0.04), P(s * 0.6, 0.42, 0.0), "shin." + n, True)

arm_data = bpy.data.armatures.new("FrogRig")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
for name, (h, t, parent, deform) in BONES.items():
    eb = arm_data.edit_bones.new(name)
    eb.head, eb.tail = h, t
    eb.use_deform = deform
for name, (h, t, parent, deform) in BONES.items():
    if parent:
        arm_data.edit_bones[name].parent = arm_data.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


# Distance weights: inverse fourth power, top three bones, normalised. The
# head owns everything above the throat line outright, so the eyes never
# smear onto the body when it pitches.
deform = [n for n, b in BONES.items() if b[3]]
groups = {n: me.vertex_groups.new(name=n) for n in deform}
for v in me.data.vertices:
    p = v.co
    # Above the throat the head owns it all; through the throat it blends in
    # over 0.56-0.70 H, so a nod bends the neck instead of tearing it.
    head_k = min(1.0, max(0.0, (p.z / H - 0.56) / 0.14))
    if head_k >= 1.0:
        groups["head"].add([v.index], 1.0, 'REPLACE')
        continue
    ws = []
    for n in deform:
        h, t = BONES[n][0], BONES[n][1]
        d = seg_dist(p, h, t) + 0.02 * H
        ws.append((1.0 / d ** 4, n))
    ws.sort(reverse=True)
    ws = ws[:3]
    tot = sum(w for w, _ in ws)
    share = {}
    for w, n in ws:
        share[n] = (w / tot) * (1.0 - head_k)
    share["head"] = share.get("head", 0.0) + head_k
    for n, w in share.items():
        if w > 0.0:
            groups[n].add([v.index], w, 'REPLACE')

me.parent = arm
mod = me.modifiers.new("Armature", 'ARMATURE')
mod.object = arm

# ---- clips -------------------------------------------------------------
X = Vector((1, 0, 0))     # pitch axis; + tips the top toward -Y (forward)
Z = Vector((0, 0, 1))


def local(pb, axis):
    return (pb.bone.matrix_local.to_3x3().inverted() @ axis).normalized()


def pose(spec):
    """spec: bone -> (pitch_deg, [lift_z in heights], [forward in depth],
    [yaw_deg, + turns toward the frog's own left])."""
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    for name, s in spec.items():
        pb = arm.pose.bones[name]
        pitch = s[0]
        pb.rotation_quaternion = Quaternion(local(pb, X), -pitch * 3.14159265 / 180.0)
        yaw = s[3] if len(s) > 3 else 0.0
        if yaw:
            pb.rotation_quaternion = Quaternion(local(pb, Z), yaw * 3.14159265 / 180.0)                 @ pb.rotation_quaternion
        lift = s[1] if len(s) > 1 else 0.0
        fwd = s[2] if len(s) > 2 else 0.0
        if lift or fwd:
            world = Vector((0, -fwd * (Y1 - Y0), lift * H))
            pb.location = pb.bone.matrix_local.to_3x3().inverted() @ world


def key(frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def clip(name, frames):
    """frames: list of (frame, spec)."""
    arm.animation_data_create()
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    for f, spec in frames:
        pose(spec)
        key(f)
    act.use_fake_user = True
    return act


REST = {}
# Breathing, 3 s, first frame = last so it loops: the body swells up and
# back twice, the second breath with a small look up (Nick 2026-12-06:
# "create some idle animations").
BREATH = {"root": (0, 0.02), "body": (3,), "head": (-2,), "arm.L": (1,), "arm.R": (1,),
          "thigh.L": (-1,), "thigh.R": (-1,)}
LOOK = {"root": (0, 0.02), "body": (3,), "head": (-6,), "arm.L": (1,), "arm.R": (1,),
        "thigh.L": (-1,), "thigh.R": (-1,)}
clip("Idle", [(0, REST), (22, BREATH), (45, REST), (67, LOOK), (90, REST)])
clip("Attack", [
    (0, REST),
    # wind up: sink into the haunches, head dips
    (5, {"root": (0, -0.06), "body": (-8,), "head": (8,), "arm.L": (-6,), "arm.R": (-6,),
         "thigh.L": (6,), "thigh.R": (6,)}),
    # strike: body rises and leans in, head thrust up and out for the tongue;
    # the front feet barely leave the rock
    (10, {"root": (0, 0.05, 0.12), "body": (12,), "head": (-16,), "arm.L": (12,), "arm.R": (12,),
          "hand.L": (-6,), "hand.R": (-6,), "thigh.L": (-10,), "thigh.R": (-10,)}),
    (16, {"root": (0, 0.03, 0.08), "body": (8,), "head": (-12,), "arm.L": (8,), "arm.R": (8,),
          "hand.L": (-4,), "hand.R": (-4,), "thigh.L": (-6,), "thigh.R": (-6,)}),
    (24, REST),
])
clip("Hit", [
    (0, REST),
    # knocked back: the body rocks back onto its haunches, the head snaps up
    (4, {"root": (0, 0.0, -0.1), "body": (-12,), "head": (14,), "arm.L": (-10,), "arm.R": (-10,)}),
    (9, {"root": (0, 0.0, -0.05), "body": (-6,), "head": (6,), "arm.L": (-4,), "arm.R": (-4,)}),
    (16, REST),
])
# The fidgets. Each starts and ends on REST, so the game can cut back to the
# breathing loop from any of them.
L1 = {"root": (0, 0.01), "body": (2, 0, 0, 6), "head": (-3, 0, 0, 30), "arm.L": (1,), "arm.R": (1,)}
R1 = {"root": (0, 0.01), "body": (2, 0, 0, -6), "head": (-5, 0, 0, -32), "arm.L": (1,), "arm.R": (1,)}
clip("Look", [(0, REST), (10, L1), (30, L1), (42, R1), (64, R1), (78, REST)])
CROUCH = {"root": (0, -0.05), "body": (-6,), "head": (5,), "thigh.L": (6,), "thigh.R": (6,),
          "arm.L": (-4,), "arm.R": (-4,)}
HOP = {"root": (0, 0.14, 0.04, 14), "body": (6,), "head": (-5,), "thigh.L": (-14,), "thigh.R": (-14,),
       "shin.L": (-10,), "shin.R": (-10,), "arm.L": (10,), "arm.R": (10,)}
LAND = {"root": (0, -0.04, 0.05, 18), "body": (-4,), "head": (4,), "thigh.L": (5,), "thigh.R": (5,),
        "arm.L": (-3,), "arm.R": (-3,)}
SET = {"root": (0, 0.0, 0.05, 18)}
clip("Shift", [(0, REST), (6, CROUCH), (12, HOP), (18, LAND), (24, SET), (60, SET), (84, REST)])
SWALLOW = {"root": (0, 0.025), "body": (4,), "head": (-9,), "arm.L": (2,), "arm.R": (2,)}
DOWN = {"root": (0, -0.015), "body": (-2,), "head": (4,)}
clip("Gulp", [(0, REST), (5, SWALLOW), (10, DOWN), (16, SWALLOW), (22, DOWN), (34, REST)])
arm.animation_data.action = bpy.data.actions["Idle"]
pose(REST)

for o in bpy.data.objects:
    o.select_set(o in (arm, me))
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=True,
                          export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_force_sampling=True)
print("FROG RIG", {n: len(g.name) for n, g in groups.items()} and len(BONES), "bones; W=%.3f H=%.3f" % (W, H))
print("WROTE", dst)
if blend:
    bpy.context.scene.frame_end = 90
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("WROTE", blend)
