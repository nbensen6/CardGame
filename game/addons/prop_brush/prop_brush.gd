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
## Two modes:
## - Scatter: copies land at random inside the brush circle, `spacing` apart.
## - Wall: copies are laid edge to edge along the stroke, turned to follow it,
##   their fronts facing this node's origin (the arena's middle), so a drag
##   draws one unbroken wall (Nick, 2026-12-09: "are you able to make the walls
##   a continous string?").
## Each copy gets a random turn, size and lean. Only where they are is saved
## (`items`); the copies are rebuilt when the scene loads. A scene made only of
## meshes is drawn as one batch per mesh (MultiMesh), so hundreds cost little;
## one with lights, particles or scripts is placed as real copies instead.
##
## Fixing one copy (Nick, 2026-12-09: "when i paint an object can i edit its
## position?"):
## - Alt-drag moves the copy nearest the mouse; Alt + wheel turns it.
## - Tick `edit_as_nodes` to turn every copy into an ordinary node in the
##   Scene panel (move, turn, scale, duplicate or delete them with Godot's own
##   tools), then untick it to pack them back into the fast batch.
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
## Scatter: random copies in the circle. Wall: an unbroken line along the stroke.
@export_enum("Scatter", "Wall") var mode := 0
## Wall: how far along the stroke each copy is from the last, as a share of
## the prop's width (under 1 overlaps them, so no gaps show).
@export_range(0.3, 1.2) var wall_overlap := 0.62
## Wall: random turn either way off the stroke, degrees.
@export_range(0.0, 45.0) var wall_turn := 10.0
## Wall: random step in or out of the line, as a share of the prop's depth.
@export_range(0.0, 1.0) var wall_wobble := 0.12
## On: every copy is a real node under this one, to edit by hand. Off: they
## are packed back into `items` and drawn as a batch.
@export var edit_as_nodes := false:
	set(v):
		if v == edit_as_nodes:
			return
		edit_as_nodes = v
		if is_inside_tree():
			if v:
				_unpack()
			else:
				_pack()
## Where the copies are, in this node's space. Written by the brush.
@export var items: Array[Transform3D] = []:
	set(v):
		items = v
		_queue()

var _queued := false
var _parts_for: PackedScene
var _parts: Array = []      # [mesh, transform, material_override, cast_shadow]
var _mesh_only := true
var _size := Vector3.ONE    # the prop's own bounding size
var _line_last = null       # Wall: where the stroke's last copy stands (global)
var _line_first := false    # Wall: the stroke's start still wants its copy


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
	if scene == null or items.is_empty() or edit_as_nodes:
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
	var box := AABB()
	for i in _parts.size():
		var b: AABB = (_parts[i][1] as Transform3D) * ((_parts[i][0] as Mesh).get_aabb())
		box = b if i == 0 else box.merge(b)
	_size = box.size if box.size.length() > 0.0 else Vector3.ONE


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


## Edit as nodes: one real, saved node per copy.
func _unpack() -> void:
	if scene == null:
		return
	var keeper := owner if owner != null else (get_tree().edited_scene_root if Engine.is_editor_hint() else null)
	var k := 0
	for t in items:
		k += 1
		var n := scene.instantiate()
		n.name = "Copy_%d" % k
		n.set_meta("prop_brush_copy", true)
		if n is Node3D:
			(n as Node3D).transform = t
		add_child(n)
		if keeper != null:
			n.owner = keeper
	_rebuild()


## Back to the batch: every copy node's place goes into items.
func _pack() -> void:
	var out: Array[Transform3D] = []
	for c in get_children():
		if c is Node3D and (c.has_meta("prop_brush_copy") or (scene != null and c.scene_file_path == scene.resource_path)):
			out.append((c as Node3D).transform)
			remove_child(c)
			c.free()
	items = out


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
	_load_parts()
	if mode == 1:
		_wall_dab(world, probe)
		return
	var out: Array[Transform3D] = items.duplicate()
	var inv := global_transform.affine_inverse()
	for k in per_dab:
		var a := randf() * TAU
		var gp := world + Vector3(cos(a), 0.0, sin(a)) * sqrt(randf()) * r
		var hit := _ground(gp, probe)
		if hit.is_empty():
			continue
		var lp: Vector3 = inv * (hit["position"] as Vector3)
		var ok := true
		for t in out:
			if Vector2(t.origin.x - lp.x, t.origin.z - lp.z).length() < spacing:
				ok = false
				break
		if not ok:
			continue
		out.append(inv * _copy(hit, deg_to_rad(randf_range(-turn, turn))))
	items = out


## The copy nearest a world point (within the brush or the copy's own size),
## or -1.
func brush_pick(world: Vector3) -> int:
	var c := to_local(world)
	var best := -1
	var best_d := INF
	for i in items.size():
		var t := items[i]
		var reach := maxf(brush_radius, maxf(_size.x, _size.z) * t.basis.get_scale().x * 0.6)
		var d := Vector2(t.origin.x - c.x, t.origin.z - c.z).length()
		if d < reach and d < best_d:
			best = i
			best_d = d
	return best


## Move copy i to stand on the ground under a world point.
func brush_move(i: int, world: Vector3, probe: Callable = Callable()) -> void:
	if i < 0 or i >= items.size():
		return
	var hit := _ground(world, probe)
	if hit.is_empty():
		return
	var out: Array[Transform3D] = items.duplicate()
	var t := out[i]
	var up := t.basis.y.normalized()
	var s := t.basis.get_scale().x
	var g := Transform3D(global_transform.basis * t.basis, (hit["position"] as Vector3) - up * sink * s)
	out[i] = global_transform.affine_inverse() * g
	items = out


## Turn copy i about its own upright by angle radians.
func brush_turn(i: int, angle: float) -> void:
	if i < 0 or i >= items.size():
		return
	var out: Array[Transform3D] = items.duplicate()
	var t := out[i]
	t.basis = Basis(Vector3.UP, angle) * t.basis
	out[i] = t
	items = out


## The plugin calls this when a stroke starts, so a wall starts afresh.
func brush_stroke_begin() -> void:
	_line_last = null
	_line_first = false


## Wall: lay copies from the last one toward the mouse, a prop's width apart.
func _wall_dab(world: Vector3, probe: Callable) -> void:
	var out: Array[Transform3D] = items.duplicate()
	var inv := global_transform.affine_inverse()
	if _line_last == null:
		_line_last = world
		_line_first = true
		return
	var last: Vector3 = _line_last
	var flat := Vector3(world.x - last.x, 0.0, world.z - last.z)
	var s_mid := (scale_range.x + scale_range.y) * 0.5
	var step := maxf(_size.x * s_mid * wall_overlap, 0.1)
	var placed := false
	var first_step := step
	if _line_first and flat.length() >= step * 0.25:
		# The start gets its copy once the stroke shows which way it runs.
		first_step = 0.0
		_line_first = false
	while flat.length() >= maxf(first_step, 0.001):
		var dir := flat.normalized()
		var at := last + dir * first_step
		first_step = step
		# Face the arena's middle: the side of the stroke toward this node.
		var n := Vector3(-dir.z, 0.0, dir.x)
		var to_mid := global_position - at
		if n.dot(Vector3(to_mid.x, 0.0, to_mid.z)) < 0.0:
			n = -n
		var spot := at - n * randf_range(-wall_wobble, wall_wobble) * _size.z * s_mid
		var hit := _ground(spot, probe)
		if not hit.is_empty():
			var yaw := atan2(n.x, n.z) + deg_to_rad(randf_range(-wall_turn, wall_turn))
			out.append(inv * _copy(hit, yaw))
			placed = true
		last = at
		flat = Vector3(world.x - last.x, 0.0, world.z - last.z)
	_line_last = last
	if placed:
		items = out


## The ground under a world point: the probe's, else the point itself.
func _ground(gp: Vector3, probe: Callable) -> Dictionary:
	if probe.is_valid():
		return probe.call(gp)
	return {"position": gp, "normal": Vector3.UP}


## One copy standing on hit, turned yaw radians (world), with a random size
## and lean. Global transform.
func _copy(hit: Dictionary, yaw: float) -> Transform3D:
	var up := Vector3.UP.slerp((hit["normal"] as Vector3).normalized(), follow_slope).normalized()
	var s := randf_range(scale_range.x, scale_range.y)
	var b := Basis(Quaternion(Vector3.UP, up))
	b = b * Basis(Vector3.UP, yaw)
	var lean_axis := Vector3(cos(randf() * TAU), 0.0, sin(randf() * TAU)).normalized()
	b = b * Basis(lean_axis, deg_to_rad(randf_range(0.0, lean)))
	b = b.scaled(Vector3(s, s, s))
	return Transform3D(b, (hit["position"] as Vector3) - up * sink * s)
