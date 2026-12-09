@tool
extends Node3D
## Real 3D crust slabs floating in the lava lake near the shore (Nick,
## 2026-12-09: "do all of these", after the reference
## design/reference/lava/lava-lake-wide.png). The lake shader paints slabs on
## a flat sheet; up close a flat sheet can't stand up or cast a shadow, so the
## nearest slabs are real meshes: irregular, thick, bevelled basalt, dark on
## top and glowing orange where they sit in the melt.
##
## Built from a seed when the scene loads (also in the editor), so nothing
## big is saved. Drag the node to move the field; `size` is the patch it
## fills, `count` how many slabs, `seed` a different scatter.

@export var size := Vector2(50.0, 24.0):
	set(v):
		size = v
		_rebuild()
@export var count := 30:
	set(v):
		count = v
		_rebuild()
@export var seed := 7:
	set(v):
		seed = v
		_rebuild()
## Slab radius range and thickness range, metres.
@export var radius := Vector2(1.1, 3.2):
	set(v):
		radius = v
		_rebuild()
@export var thickness := Vector2(0.8, 1.4):
	set(v):
		thickness = v
		_rebuild()
## How far a slab's top stands above the lava surface (this node's y = 0).
@export var freeboard := 0.55:
	set(v):
		freeboard = v
		_rebuild()

const SHADER := preload("res://arenas/props/ember/lava_slab.gdshader")


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for c in get_children():
		if c.has_meta("lava_slab"):
			c.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var placed: Array[Vector3] = []   # x, z, radius
	var tries := 0
	while placed.size() < count and tries < count * 30:
		tries += 1
		var r := rng.randf_range(radius.x, radius.y)
		var p := Vector2(rng.randf_range(-size.x, size.x) * 0.5, rng.randf_range(-size.y, size.y) * 0.5)
		var clear := true
		for q in placed:
			# A crack of melt between neighbours, never overlapping.
			if p.distance_to(Vector2(q.x, q.y)) < (r + q.z) * 0.82 + 0.35:
				clear = false
				break
		if not clear:
			continue
		placed.append(Vector3(p.x, p.y, r))
		var mi := MeshInstance3D.new()
		mi.set_meta("lava_slab", true)
		mi.mesh = _slab_mesh(rng, r, rng.randf_range(thickness.x, thickness.y))
		mi.material_override = mat
		mi.position = Vector3(p.x, freeboard * rng.randf_range(0.6, 1.3), p.y)
		mi.rotation = Vector3(rng.randf_range(-0.09, 0.09), rng.randf() * TAU, rng.randf_range(-0.09, 0.09))
		add_child(mi)


## One slab: an irregular polygon, its top inset and raised a little (a
## chipped bevel), extruded down `thick`. UV.y carries height for the
## shader: 1 at the top, 0 at the bottom.
func _slab_mesh(rng: RandomNumberGenerator, r: float, thick: float) -> ArrayMesh:
	var n := rng.randi_range(7, 11)
	var ring: Array[Vector2] = []
	var a0 := rng.randf() * TAU
	for i in n:
		var a := a0 + TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(n)
		var rr := r * rng.randf_range(0.55, 1.15)
		ring.append(Vector2(cos(a), sin(a)) * rr * Vector2(1.0, rng.randf_range(0.7, 1.0)))
	var bevel := minf(0.22, r * 0.12)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_y := 0.0
	var edge_y := -bevel * 0.6
	var bot_y := -thick
	var c := Vector3(0.0, top_y + rng.randf_range(0.0, 0.05), 0.0)
	var inner: Array[Vector3] = []
	var outer: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for v in ring:
		var dir := v.normalized()
		inner.append(Vector3(v.x - dir.x * bevel, top_y + rng.randf_range(-0.12, 0.08), v.y - dir.y * bevel))
		outer.append(Vector3(v.x, edge_y + rng.randf_range(-0.18, 0.05), v.y))
		bottom.append(Vector3(v.x * 0.92, bot_y, v.y * 0.92))
	for i in n:
		var j := (i + 1) % n
		# Top fan.
		_tri(st, c, inner[j], inner[i], 1.0)
		# Bevel.
		_quad(st, inner[i], inner[j], outer[j], outer[i], 1.0, 0.9)
		# Side wall down into the melt.
		_quad(st, outer[i], outer[j], bottom[j], bottom[i], 0.9, 0.0)
	st.generate_normals()
	return st.commit()


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, h: float) -> void:
	for v in [a, b, c]:
		st.set_uv(Vector2(0.0, h))
		st.add_vertex(v)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, h_top: float, h_bot: float) -> void:
	st.set_uv(Vector2(0.0, h_top)); st.add_vertex(a)
	st.set_uv(Vector2(0.0, h_top)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, h_bot)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, h_top)); st.add_vertex(a)
	st.set_uv(Vector2(0.0, h_bot)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, h_bot)); st.add_vertex(d)
