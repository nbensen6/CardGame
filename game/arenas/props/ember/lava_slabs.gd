@tool
extends Node3D
## Real 3D crust slabs floating in the lava lake near the shore (Nick,
## 2026-12-09: "do all of these", after the reference
## design/reference/lava/lava-lake-wide.png). The lake shader paints slabs on
## a flat sheet; up close a flat sheet can't stand up or cast a shadow, so the
## nearest slabs are real meshes.
##
## Then (Nick, 2026-12-09: "they just look like flat slices ... i only see the
## outlines of them"): the tops were wound backwards, so they were culled and
## only the inside of the walls showed. Now they are packed like the
## reference: the patch is cut into Voronoi cells, each cell a thick slab with
## a chipped rim and columnar sides, a thin crack of melt between neighbours,
## and the odd cell left out as an open pool.
##
## Built when the scene loads (also in the editor), so nothing big is saved.
## Two ways to say where the slabs go:
## - painted: select this node and paint on the lake with the prop brush
##   (addons/prop_brush; Shift erases). Each painted point is one slab.
## - use_painted off: a jittered grid fills `size`, with pools left open.
##   The first brush stroke copies that grid into the painted list.
## `cell` is the slab size, `seed` a different look.

@export var size := Vector2(90.0, 56.0):
	set(v):
		size = v
		_queue()
## Average slab width, metres.
@export var cell := 3.6:
	set(v):
		cell = v
		_queue()
@export var seed := 7:
	set(v):
		seed = v
		_queue()
## Width of the melt crack between neighbouring slabs, metres.
@export var crack := 0.45:
	set(v):
		crack = v
		_queue()
## How much of the patch is open melt instead of slabs (0..1).
@export var open := 0.22:
	set(v):
		open = v
		_queue()
## How far a slab's top stands above the lava surface (this node's y = 0),
## min and max, metres.
@export var freeboard := Vector2(0.55, 1.15):
	set(v):
		freeboard = v
		_queue()

## Circles left free of slabs (x, z, radius in this node's space): the
## hunters' rocks.
@export var keep_clear := PackedVector3Array([Vector3(-6.5, 22.3, 5.0), Vector3(13.5, 21.0, 5.0)]):
	set(v):
		keep_clear = v
		_queue()

## On once the brush has touched this field: the slabs are `painted`, not
## the grid.
@export var use_painted := false:
	set(v):
		use_painted = v
		_queue()
## Slab centres in this node's x/z, set by the prop brush.
@export var painted := PackedVector2Array():
	set(v):
		painted = v
		_queue()
## Brush size for the prop brush, metres.
@export var brush_radius := 6.0
## The brush paints on this node's flat plane (the lake), not on colliders.
var brush_flat := true

const SHADER := preload("res://arenas/props/ember/lava_slab.gdshader")
const DEPTH := 1.4   # how far the walls go down under the melt

var _mat: ShaderMaterial


func _ready() -> void:
	_rebuild()


var _queued := false


## Rebuild once at the end of the frame, however many settings changed.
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
		if c.has_meta("lava_slab"):
			c.free()
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	var pts := points()
	# No slab reaches past this, so a missing neighbour leaves a pool.
	var reach := cell * 0.68
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var rng := RandomNumberGenerator.new()
	# Neighbours by grid square, so a ring of two thousand slabs does not test
	# every slab against every other one.
	var grid := {}
	var g := cell * 3.0
	for i in pts.size():
		var key := Vector2i(floori(pts[i].x / g), floori(pts[i].y / g))
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		(grid[key] as PackedInt32Array).append(i)
	for i in pts.size():
		var p := pts[i]
		var near := PackedInt32Array()
		var home := Vector2i(floori(p.x / g), floori(p.y / g))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				near.append_array(grid.get(home + Vector2i(dx, dz), PackedInt32Array()))
		# Each slab its own dice, so painting one never reshuffles the rest.
		rng.seed = hash(Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))) ^ seed
		var poly := _cell(pts, i, near, reach, rng)
		if poly.size() < 3:
			continue
		poly = _inset(poly, p, crack * rng.randf_range(0.35, 0.65))
		if poly.size() < 3:
			continue
		var top := rng.randf_range(freeboard.x, freeboard.y)
		_slab(st, rng, poly, p, top)
		any = true
	if not any:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.set_meta("lava_slab", true)
	mi.mesh = st.commit()
	mi.material_override = _mat
	add_child(mi)


## Circles (x, z, radius in this node's space) the fight keeps free of slabs
## at runtime: where the beast's hands and feet go (combat_3d
## _clear_slabs_under_beast). Never saved; painted slabs there are skipped too.
var clear_zones := PackedVector3Array():
	set(v):
		clear_zones = v
		_queue()


## The slab centres in use: the painted ones, or the grid.
func points() -> PackedVector2Array:
	if use_painted:
		return _outside_zones(painted)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pools := FastNoiseLite.new()
	pools.seed = seed
	pools.frequency = 0.045
	var nx := maxi(1, int(size.x / cell))
	var nz := maxi(1, int(size.y / cell))
	var out := PackedVector2Array()
	for iz in nz:
		for ix in nx:
			var p := Vector2((ix + 0.5) * cell - size.x * 0.5, (iz + 0.5) * cell - size.y * 0.5)
			p += Vector2(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.42, 0.42)) * cell
			# Thin out toward the patch edge so it ends raggedly, and leave pools.
			var edge := maxf(absf(p.x) / (size.x * 0.5), absf(p.y) / (size.y * 0.5))
			var keep := 1.0 - smoothstep(0.7, 1.0, edge)
			var pool := pools.get_noise_2d(p.x, p.y) * 0.5 + 0.5
			if pool > 1.0 - open * 1.6 or rng.randf() > keep:
				continue
			var blocked := false
			for k in keep_clear:
				if p.distance_to(Vector2(k.x, k.y)) < k.z + cell * 0.5:
					blocked = true
			if not blocked:
				out.append(p)
	return _outside_zones(out)


## `pts` less any inside a clear zone. Zones by grid square, so a few hundred
## of them against two thousand slabs stays quick.
func _outside_zones(pts: PackedVector2Array) -> PackedVector2Array:
	if clear_zones.is_empty():
		return pts
	var g := cell
	for k in clear_zones:
		g = maxf(g, k.z + cell * 0.5)
	var grid := {}
	for k in clear_zones:
		var key := Vector2i(floori(k.x / g), floori(k.y / g))
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(k)
	var out := PackedVector2Array()
	for p in pts:
		var free := true
		var home := Vector2i(floori(p.x / g), floori(p.y / g))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for k in grid.get(home + Vector2i(dx, dz), []):
					if p.distance_to(Vector2(k.x, k.y)) < k.z + cell * 0.5:
						free = false
		if free:
			out.append(p)
	return out


# --- The prop brush (addons/prop_brush) calls these. -----------------------

## The properties a stroke changes, for undo.
func brush_properties() -> Array[StringName]:
	return [&"painted", &"use_painted"]


## The slab nearest a world point (within the brush), or -1.
func brush_pick(world: Vector3) -> int:
	var l := to_local(world)
	var c := Vector2(l.x, l.z)
	var pts := points()
	var best := -1
	var best_d := INF
	for i in pts.size():
		var d := pts[i].distance_to(c)
		if d < maxf(brush_radius, cell) and d < best_d:
			best = i
			best_d = d
	return best


## Move slab i under a world point. The first move copies the grid over.
func brush_move(i: int, world: Vector3, _probe: Callable = Callable()) -> void:
	var pts := points()
	if i < 0 or i >= pts.size():
		return
	var l := to_local(world)
	pts[i] = Vector2(l.x, l.z)
	painted = pts
	use_painted = true


## One dab of the brush at a world position: add slabs in the circle, or
## with erase take them out.
func brush_dab(world: Vector3, _normal: Vector3, erase: bool, _probe: Callable = Callable()) -> void:
	var l := to_local(world)
	var c := Vector2(l.x, l.z)
	var pts := points()
	if erase:
		var kept := PackedVector2Array()
		for p in pts:
			if p.distance_to(c) > brush_radius:
				kept.append(p)
		painted = kept
		use_painted = true
		return
	var tries := int(brush_radius * brush_radius / (cell * cell) * 3.0) + 4
	for t in tries:
		var a := randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * sqrt(randf()) * brush_radius
		var ok := true
		for q in pts:
			if q.distance_squared_to(p) < cell * cell * 0.72:
				ok = false
				break
		if ok:
			pts.append(p)
	painted = pts
	use_painted = true


## The Voronoi cell of pts[i], clipped from a ragged octagon of radius r
## round it by the bisectors of its near neighbours.
func _cell(pts: PackedVector2Array, i: int, near: PackedInt32Array, r: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var p := pts[i]
	var poly := PackedVector2Array()
	var a0 := rng.randf() * TAU
	for k in 8:
		var a := a0 - TAU * float(k) / 8.0
		poly.append(p + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.85, 1.1))
	for j in near:
		if j == i:
			continue
		var q := pts[j]
		if p.distance_squared_to(q) > (cell * 3.0) * (cell * 3.0):
			continue
		poly = _clip(poly, (p + q) * 0.5, (q - p).normalized())
		if poly.size() < 3:
			break
	return poly


## Keep the part of poly on the side of the line (through o, normal n) that
## n points away from.
func _clip(poly: PackedVector2Array, o: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var da := (a - o).dot(n)
		var db := (b - o).dot(n)
		if da <= 0.0:
			out.append(a)
		if (da < 0.0) != (db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## Pull every corner in toward the centre by d metres.
func _inset(poly: PackedVector2Array, c: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in poly:
		var l := v.distance_to(c)
		if l > d + 0.3:
			out.append(c + (v - c) * (1.0 - d / l))
	return out


## One slab into st: the rim subdivided and chipped, a bevel, a slightly
## tilted top, and columnar walls down into the melt.
## UV.y: 1 the top, 0.9 the bevel, 0.85..0 the wall. UV.x: height in metres
## above the melt, for the glow at the foot.
func _slab(st: SurfaceTool, rng: RandomNumberGenerator, poly: PackedVector2Array, c: Vector2, top: float) -> void:
	# Split each edge so the rim can chip, jittering the new corners.
	var ring: Array[Vector2] = []
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var parts := clampi(int(a.distance_to(b) / 0.9), 1, 4)
		for s in parts:
			var v := a.lerp(b, float(s) / float(parts))
			if s > 0:
				v += (c - v).normalized() * rng.randf_range(-0.05, 0.22)
			ring.append(v)
	var n := ring.size()
	var tilt := Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05))
	var bevel := rng.randf_range(0.14, 0.26)
	var c3 := Vector3(c.x, 0.0, c.y)
	var ctr := Vector3(c.x, top + rng.randf_range(0.02, 0.1), c.y)
	var inner: Array[Vector3] = []
	var rim: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var foot: Array[Vector3] = []
	for v in ring:
		var off := v - c
		var dir := off.normalized()
		var h := top + off.dot(tilt)
		var vi := v - dir * bevel
		inner.append(Vector3(vi.x, h + rng.randf_range(-0.06, 0.04), vi.y))
		# Chipped rim: some corners knocked lower.
		var chip := rng.randf_range(0.08, 0.2) + (0.25 if rng.randf() < 0.2 else 0.0)
		rim.append(Vector3(v.x, h - chip, v.y))
		var w := v + dir * rng.randf_range(-0.06, 0.1)
		mid.append(Vector3(w.x, h * 0.35, w.y))
		var f := v + dir * rng.randf_range(0.0, 0.2)
		foot.append(Vector3(f.x, -DEPTH, f.y))
	for i in n:
		var j := (i + 1) % n
		_tri(st, [ctr, inner[i], inner[j]], [1.0, 1.0, 1.0], Vector3.UP)
		_quad(st, inner[i], inner[j], rim[j], rim[i], 1.0, 0.9, c3)
		_quad(st, rim[i], rim[j], mid[j], mid[i], 0.85, 0.4, c3)
		_quad(st, mid[i], mid[j], foot[j], foot[i], 0.4, 0.0, c3)


## A triangle whose front faces `face` (generate_normals and culling take the
## clockwise side as the front, so the cross product must point away).
func _tri(st: SurfaceTool, v: Array, h: Array, face: Vector3) -> void:
	var order := [0, 1, 2]
	if (v[1] - v[0]).cross(v[2] - v[0]).dot(face) > 0.0:
		order = [0, 2, 1]
	for k in order:
		st.set_uv(Vector2(v[k].y, h[k]))
		st.add_vertex(v[k])


## Quad a-b (upper edge), c-d (lower edge, c under b), facing away from the
## slab centre (or up, for the bevel, which leans outward).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, h_top: float, h_bot: float, centre: Vector3) -> void:
	var m := (a + b + c + d) * 0.25
	var face := m - centre
	face.y = 0.0
	face = face.normalized()
	_tri(st, [a, b, c], [h_top, h_top, h_bot], face)
	_tri(st, [a, c, d], [h_top, h_bot, h_bot], face)
