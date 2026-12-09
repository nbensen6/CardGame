@tool
class_name PropBrush
extends Node3D
## Paint copies of a prop onto the map (Nick, 2026-12-09: "could we do this
## for multiple assets? like mountains and rocks?").
##
## Add a PropBrush node, drop a scene into `scene` (a rock, a cliff, a pillar),
## select the node, and with "Paint" on in the 3D toolbar:
## - drag on the ground to paint copies,
## - Shift-drag to erase them,
## - Ctrl + mouse wheel to resize the brush,
## - Ctrl+Z undoes a whole stroke.
## Each copy gets a random turn, size and lean. Only where they are is saved
## (`items`); the copies are rebuilt when the scene loads. A scene made only of
## meshes is drawn as one batch per mesh (MultiMesh), so hundreds cost little;
## one with lights, particles or scripts is placed as real copies instead.
##
## The painting itself is addons/prop_brush/plugin.gd.

## The prop to paint.
@export var scene: PackedScene:
	set(v):
		scene = v
		_parts_for = null
		_queue()
## Brush size, metres.
@export var brush_radius := 8.0
## Closest two copies may stand, metres.
@export var spacing := 4.0
## Copies tried per dab of the brush.
@export_range(1, 20) var per_dab := 2
## Random size, as a multiple of the prop's own.
@export var scale_range := Vector2(1.0, 1.0)
## Random turn either way, degrees.
@export_range(0.0, 180.0) var turn := 180.0
## Random lean, degrees.
@export_range(0.0, 30.0) var lean := 3.0
## How far each copy is pushed into the ground, metres (times its scale).
@export var sink := 0.0
## 0 stands every copy upright; 1 tips it to the slope under it.
@export_range(0.0, 1.0) var follow_slope := 0.0
## Where the copies are, in this node's space. Written by the brush.
@export var items: Array[Transform3D] = []:
	set(v):
		items = v
		_queue()

var _queued := false
var _parts_for: PackedScene
var _parts: Array = []      # [mesh, transform, material_override, cast_shadow]
var _mesh_only := true


func _ready() -> void:
	_rebuild()


func _queue() -> void:
	if _queued or not is_inside_tree():
		return
	_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_queued = false
	if not is_inside_tree():
		return
	for c in get_children():
		if c.has_meta("prop_brush"):
			c.free()
	if scene == null or items.is_empty():
		return
	_load_parts()
	if _mesh_only:
		for part in _parts:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = items.size()
			for i in items.size():
				mm.set_instance_transform(i, items[i] * part[1])
			var mmi := MultiMeshInstance3D.new()
			mmi.set_meta("prop_brush", true)
			mmi.multimesh = mm
			mmi.material_override = part[2]
			mmi.cast_shadow = part[3]
			add_child(mmi)
	else:
		for t in items:
			var n := scene.instantiate()
			n.set_meta("prop_brush", true)
			if n is Node3D:
				n.transform = t
			add_child(n)


## The meshes inside `scene`, each with its place in the scene, found once.
func _load_parts() -> void:
	if _parts_for == scene:
		return
	_parts_for = scene
	_parts.clear()
	_mesh_only = true
	var root := scene.instantiate()
	_walk(root, Transform3D.IDENTITY, root)
	root.free()


func _walk(n: Node, parent: Transform3D, root: Node) -> void:
	var t := parent
	if n is Node3D:
		t = parent * (n as Node3D).transform if n != root else Transform3D.IDENTITY
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var mesh := mi.mesh
		# Per-surface overrides move into a copy of the mesh, so the batch keeps them.
		var has_surface := false
		for s in mi.get_surface_override_material_count():
			if mi.get_surface_override_material(s) != null:
				has_surface = true
		if has_surface and mesh is ArrayMesh:
			mesh = mesh.duplicate()
			for s in mi.get_surface_override_material_count():
				var m := mi.get_surface_override_material(s)
				if m != null:
					mesh.surface_set_material(s, m)
		_parts.append([mesh, t, mi.material_override, mi.cast_shadow])
	elif n != root and (n is Light3D or n is GPUParticles3D or n is CPUParticles3D or n.get_script() != null):
		_mesh_only = false
	for c in n.get_children():
		_walk(c, t, root)


# --- The prop brush plugin calls these. ------------------------------------

## The properties a stroke changes, for undo.
func brush_properties() -> Array[StringName]:
	return [&"items"]


## One dab at a world position. probe(Vector3) -> Dictionary finds the ground
## under a world point: {"position", "normal"}, or {} for none.
func brush_dab(world: Vector3, _normal: Vector3, erase: bool, probe: Callable = Callable()) -> void:
	var c := to_local(world)
	var r := brush_radius
	if erase:
		var kept: Array[Transform3D] = []
		for t in items:
			if Vector2(t.origin.x - c.x, t.origin.z - c.z).length() > r:
				kept.append(t)
		items = kept
		return
	if scene == null:
		return
	var out: Array[Transform3D] = items.duplicate()
	var inv := global_transform.affine_inverse()
	for k in per_dab:
		var a := randf() * TAU
		var gp := world + Vector3(cos(a), 0.0, sin(a)) * sqrt(randf()) * r
		var hit := {"position": gp, "normal": Vector3.UP}
		if probe.is_valid():
			var h: Dictionary = probe.call(gp)
			if h.is_empty():
				continue
			hit = h
		var lp: Vector3 = inv * (hit["position"] as Vector3)
		var ok := true
		for t in out:
			if Vector2(t.origin.x - lp.x, t.origin.z - lp.z).length() < spacing:
				ok = false
				break
		if not ok:
			continue
		var up := Vector3.UP.slerp((hit["normal"] as Vector3).normalized(), follow_slope).normalized()
		var s := randf_range(scale_range.x, scale_range.y)
		var b := Basis(Quaternion(Vector3.UP, up))
		b = b * Basis(Vector3.UP, deg_to_rad(randf_range(-turn, turn)))
		var lean_axis := Vector3(cos(randf() * TAU), 0.0, sin(randf() * TAU)).normalized()
		b = b * Basis(lean_axis, deg_to_rad(randf_range(0.0, lean)))
		b = b.scaled(Vector3(s, s, s))
		var g := Transform3D(b, (hit["position"] as Vector3) - up * sink * s)
		out.append(inv * g)
	items = out
