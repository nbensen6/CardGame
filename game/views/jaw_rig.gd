## A jaw for a model that was rigged without one (Nick, 2026-12-09: "the attack
## should be an animation of the jackal opening its mouth and shooting out the
## fireball"). Meshy's humanoid rig stops at Head, so the chin cannot move on
## its own. build() adds a Jaw bone under Head at the mouth's hinge and hands
## it the chin's vertices, all at load: the .glb is untouched.
##
## The chin is every vertex below the mouth line (`below`), within `half` of the
## snout's middle (`mid_x`) and down to `depth` under the line, weighted 1 in
## front of the hinge and fading to 0 over `fall` behind it, so the cheeks bend
## rather than tear. The numbers are the model's own space (Y up, the snout
## toward +Z), found in Blender on the raw .glb (design/JACKAL-ANIMATION.md).
##
## While it runs it also rears the head: `rear` pitches the neck back (-) or
## forward (+), on top of whatever clip is playing.
class_name JawRig
extends SkeletonModifier3D

var jaw := -1
var head := -1
var neck := -1
var open_axis := Vector3.RIGHT
var max_open := deg_to_rad(24.0)
## 0 shut, 1 wide open.
var open := 0.0
## Radians the neck pitches, + toward the hunters.
var rear := 0.0
var mouth_in_head := Vector3.ZERO
var _mouth := Vector3.ZERO
var _mouth_set := false


static func build(model: Node, cfg: Dictionary) -> JawRig:
	var sk: Skeleton3D = null
	for n in model.find_children("*", "Skeleton3D", true, false):
		sk = n
		break
	if sk == null:
		return null
	var head := sk.find_bone(String(cfg.get("head", "Head")))
	if head < 0:
		return null
	var mi: MeshInstance3D = null
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.skin != null and m.mesh is ArrayMesh and (mi == null or m.mesh.get_faces().size() > mi.mesh.get_faces().size()):
			mi = m
	if mi == null:
		return null
	var skin := mi.skin.duplicate() as Skin
	var hb := -1
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == sk.get_bone_name(head) or skin.get_bind_bone(i) == head:
			hb = i
	if hb < 0:
		return null
	var head_bind := skin.get_bind_pose(hb)
	var hinge: Vector3 = cfg["hinge"]
	var jaw := sk.get_bone_count()
	sk.add_bone("Jaw")
	sk.set_bone_parent(jaw, head)
	sk.set_bone_rest(jaw, head_bind * Transform3D(Basis(), hinge))
	sk.reset_bone_pose(jaw)
	var ji := skin.get_bind_count()
	skin.add_named_bind("Jaw", Transform3D(Basis(), -hinge))
	mi.skin = skin
	mi.mesh = _rebind(mi.mesh as ArrayMesh, ji, cfg)
	var rig := JawRig.new()
	rig.name = "JawRig"
	rig.jaw = jaw
	rig.head = head
	rig.neck = sk.find_bone(String(cfg.get("neck", "neck")))
	rig.max_open = deg_to_rad(float(cfg.get("open_deg", 24.0)))
	rig.open_axis = cfg.get("axis", Vector3.RIGHT)
	rig.mouth_in_head = head_bind * (cfg["mouth"] as Vector3)
	sk.add_child(rig)
	return rig


## How much of a vertex at `p` the jaw takes (0 none, 1 all).
static func jaw_weight(p: Vector3, cfg: Dictionary) -> float:
	var below := float(cfg["below"])
	if p.y >= below or p.y < below - float(cfg.get("depth", 0.25)):
		return 0.0
	if absf(p.x - float(cfg.get("mid_x", 0.0))) > float(cfg.get("half", 0.2)):
		return 0.0
	var hinge: Vector3 = cfg["hinge"]
	return clampf((p.z - hinge.z) / float(cfg.get("fall", 0.08)), 0.0, 1.0)


static func _rebind(src: ArrayMesh, ji: int, cfg: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var fmt := src.surface_get_format(s)
		var per := 8 if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		if bones.size() == verts.size() * per:
			for v in verts.size():
				var w := jaw_weight(verts[v], cfg)
				if w <= 0.0:
					continue
				var o := v * per
				var low := 0
				for k in per:
					if wts[o + k] < wts[o + low]:
						low = k
				var rest := 0.0
				for k in per:
					if k != low:
						rest += wts[o + k]
				for k in per:
					if k != low:
						wts[o + k] = wts[o + k] * (1.0 - w) / rest if rest > 0.0 else 0.0
				bones[o + low] = ji
				wts[o + low] = w
			arr[Mesh.ARRAY_BONES] = bones
			arr[Mesh.ARRAY_WEIGHTS] = wts
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arr, [], {},
			fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	return out


## The mouth, in world space, wherever the head is now. Read after this
## modifier has posed the head (outside it, the head is where the clip left it).
func mouth_point() -> Vector3:
	if _mouth_set:
		return _mouth
	var sk := get_skeleton()
	if sk == null or head < 0:
		return Vector3.ZERO
	return sk.global_transform * (sk.get_bone_global_pose(head) * mouth_in_head)


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if jaw >= 0:
		sk.set_bone_pose_rotation(jaw, sk.get_bone_rest(jaw).basis.get_rotation_quaternion()
			* Quaternion(open_axis, max_open * clampf(open, 0.0, 1.0)))
	if neck >= 0 and not is_zero_approx(rear):
		# Pitch about the skeleton's own X, whichever way the neck's axes lie.
		var g := sk.get_bone_global_pose(neck).basis.orthonormalized()
		var axis := (g.inverse() * Vector3.RIGHT).normalized()
		sk.set_bone_pose_rotation(neck, sk.get_bone_pose_rotation(neck) * Quaternion(axis, rear))
	if head >= 0:
		_mouth = sk.global_transform * (sk.get_bone_global_pose(head) * mouth_in_head)
		_mouth_set = true
