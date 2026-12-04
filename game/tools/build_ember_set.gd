extends SceneTree
## Builds the Cinder Jackal's set: the pieces in res://arenas/props/ember/ and,
## with apply=, lays them out in an arena scene.
##
##   godot --headless --path game --script res://tools/build_ember_set.gd
##   ... -- apply=res://arenas/cinder_jackal.tscn          lay out in that arena
##   ... -- apply=res://arenas/cinder_jackal.tscn out=res://arenas/_draft/cinder_jackal.tscn
##
## Pieces (each its own scene, drag them anywhere):
##   floor.tscn        cracked basalt plates, lava showing through the cracks
##   lava.tscn         the lava sheet under everything, and its light
##   shard_tall/mid/small.tscn, rubble.tscn   jagged rocks with glowing veins
##   cliffs_near/mid/far.tscn                  layered walls round the back
##   column.tscn       the twisted column under a climb stone (arena.gd uses it)
## Materials (*.tres) hold the colours and glow; change them in the Inspector.
## The parts list comes from design/concepts/arena/BRIEF.md (arena-05).
##
## Coordinates are the arena's: floor top at y 0, hunters start near z +32,
## the jackal stands in the lava near z -42.

const OUT := "res://arenas/props/ember/"
const BASALT := preload("res://arenas/props/ember/basalt.gdshader")
const LAVA := preload("res://arenas/props/ember/lava_flow.gdshader")

## Where the floor ends and the lava river starts.
const SHORE_Z := 4.0
const LAVA_Y := -0.35

var rng := RandomNumberGenerator.new()
var mats := {}


class Faceted:
	var st := SurfaceTool.new()
	var tris := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	## One flat triangle. `out` is roughly where its front faces; the winding is
	## fixed to match (Godot draws clockwise faces).
	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			return
		if n.dot(out) < 0.0:
			var t := b
			b = c
			c = t
			n = -n
		n = n.normalized()
		for v in [a, c, b]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(v)
		tris += 1

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, out: Vector3) -> void:
		tri(a, b, c, col, out)
		tri(a, c, d, col, out)

	func commit(mat: Material) -> ArrayMesh:
		var m := st.commit()
		m.surface_set_material(0, mat)
		return m


func _initialize() -> void:
	rng.seed = 20261204
	DirAccess.make_dir_recursive_absolute(OUT)
	_make_materials()
	_save_mesh_scene("floor", _floor_mesh(), mats["floor"])
	_save_lava()
	_save_mesh_scene("shard_tall", _cluster(30.0, 4.6, 3, 4), mats["rock"])
	_save_mesh_scene("shard_mid", _cluster(17.0, 3.2, 2, 3), mats["rock"])
	_save_mesh_scene("shard_small", _cluster(8.0, 2.0, 2, 2), mats["rock"])
	_save_mesh_scene("rubble", _rubble(), mats["rock"])
	_save_mesh_scene("cliffs_near", _cliffs(118.0, 22.0, 40.0, 112.0, 3), mats["cliff"])
	_save_mesh_scene("cliffs_mid", _cliffs(175.0, 38.0, 66.0, 118.0, 3), mats["cliff_far"])
	_save_mesh_scene("cliffs_far", _cliffs(250.0, 60.0, 105.0, 124.0, 2), mats["cliff_far"])
	_save_mesh_scene("column", _column(), mats["rock"])
	var apply := ""
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("apply="):
			apply = a.substr(6)
		elif a.begins_with("out="):
			out = a.substr(4)
	if apply != "":
		_apply(apply, out if out != "" else apply)
	quit()


# --- materials ---------------------------------------------------------------

func _mat(name: String, shader: Shader, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	var path := OUT + name + ".tres"
	# Keep a material Nick has already tuned: only write it the first time.
	if ResourceLoader.exists(path):
		m = load(path) as ShaderMaterial
	else:
		ResourceSaver.save(m, path)
		m = load(path) as ShaderMaterial
	mats[name] = m
	return m


func _make_materials() -> void:
	_mat("floor", BASALT, {
		"top_color": Color(0.21, 0.19, 0.20), "side_color": Color(0.09, 0.08, 0.08),
		"vein_cover": 0.0, "heat_floor": -0.1, "heat_depth": 0.6, "heat_gain": 3.2})
	_mat("rock", BASALT, {
		"top_color": Color(0.38, 0.36, 0.40), "side_color": Color(0.25, 0.24, 0.28),
		"vein_cover": 0.34, "vein_scale": 0.22, "vein_width": 0.045, "vein_gain": 1.5,
		"heat_floor": 1.2, "heat_depth": 3.0, "heat_gain": 2.0})
	_mat("cliff", BASALT, {
		"top_color": Color(0.34, 0.33, 0.39), "side_color": Color(0.19, 0.19, 0.24),
		"vein_cover": 0.1, "vein_scale": 0.09, "vein_width": 0.035, "vein_gain": 1.2,
		"heat_floor": 1.0, "heat_depth": 4.0, "heat_gain": 1.6})
	_mat("cliff_far", BASALT, {
		"top_color": Color(0.32, 0.32, 0.39), "side_color": Color(0.20, 0.20, 0.27),
		"vein_cover": 0.0, "heat_floor": -1.0, "heat_depth": 4.0, "heat_gain": 1.0})
	_mat("lava", LAVA, {})


func _save_mesh_scene(name: String, mesh: ArrayMesh, mat: Material) -> void:
	# Next piece gets its own fixed seed: changing one never reshuffles another.
	rng.seed = hash(name + "_next")
	mesh.surface_set_material(0, mat)
	ResourceSaver.save(mesh, OUT + name + "_mesh.res")
	var root := MeshInstance3D.new()
	root.name = name.capitalize().replace(" ", "")
	root.mesh = load(OUT + name + "_mesh.res")
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + name + ".tscn")
	root.free()
	print("BUILT %s: %d verts" % [name, mesh.surface_get_array_len(0)])


# --- floor -------------------------------------------------------------------

## Keep the part of `poly` on the near side of the line through `m` facing `n`.
static func _clip(poly: PackedVector2Array, m: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var k := poly.size()
	for i in k:
		var a := poly[i]
		var c := poly[(i + 1) % k]
		var da := (a - m).dot(n)
		var dc := (c - m).dot(n)
		if da <= 0.0:
			out.append(a)
		if (da <= 0.0) != (dc <= 0.0):
			out.append(a + (c - a) * (da / (da - dc)))
	return out


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v in poly:
		c += v
	return c / maxf(poly.size(), 1)


static func _inset(poly: PackedVector2Array, c: Vector2, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in poly:
		var d := v.distance_to(c)
		out.append(c + (v - c) * maxf(0.05, 1.0 - by / maxf(d, 1e-3)))
	return out


func _floor_mesh() -> ArrayMesh:
	var f := Faceted.new()
	var s := 4.4
	var x0 := -84.0
	var x1 := 84.0
	var z0 := SHORE_Z
	var z1 := 66.0
	var nx := int((x1 - x0) / s)
	var nz := int((z1 - z0) / s)
	var pts := {}
	for i in range(-2, nx + 2):
		for j in range(-2, nz + 2):
			pts[Vector2i(i, j)] = Vector2(x0 + (i + 0.5 + rng.randf_range(-0.42, 0.42)) * s,
				z0 + (j + 0.5 + rng.randf_range(-0.42, 0.42)) * s)
	for i in nx:
		for j in nz:
			var p: Vector2 = pts[Vector2i(i, j)]
			var poly := PackedVector2Array([p + Vector2(-2, -2) * s, p + Vector2(2, -2) * s,
				p + Vector2(2, 2) * s, p + Vector2(-2, 2) * s])
			for di in range(-2, 3):
				for dj in range(-2, 3):
					if di == 0 and dj == 0:
						continue
					var q: Vector2 = pts[Vector2i(i + di, j + dj)]
					poly = _clip(poly, (p + q) * 0.5, q - p)
			if poly.size() >= 3:
				_plate(f, poly)
	return f.commit(mats["floor"])


## One basalt plate: a flat top, a bevel that catches light, and sides down
## into the lava. Near the shore they sink, tilt and break apart.
func _plate(f: Faceted, poly: PackedVector2Array) -> void:
	var c := _centroid(poly)
	var d := c.y - SHORE_Z
	var shore := clampf(1.0 - d / 8.0, 0.0, 1.0)
	if shore > 0.6 and rng.randf() < 0.4 * shore:
		return
	# Wide seams (the concept's glow between plates reads at fight distance).
	var gap := rng.randf_range(0.45, 0.65) + shore * rng.randf_range(0.2, 0.7)
	var bevel := rng.randf_range(0.18, 0.3)
	var base := rng.randf_range(-0.05, 0.05) - shore * rng.randf_range(0.15, 0.55)
	var tilt := 0.012 + shore * 0.09
	var tx := rng.randf_range(-tilt, tilt)
	var tz := rng.randf_range(-tilt, tilt)
	var g := rng.randf_range(0.82, 1.14)
	var top_col := Color(g, g * rng.randf_range(0.97, 1.0), g * rng.randf_range(0.95, 1.02))
	var bev_col := top_col * 1.18
	var side_col := top_col * 0.75
	var at := func(v: Vector2, dy: float) -> Vector3:
		return Vector3(v.x, base + dy + tx * (v.x - c.x) + tz * (v.y - c.y), v.y)
	var top := _inset(poly, c, gap + bevel)
	var rim := _inset(poly, c, gap)
	var n := poly.size()
	# A slightly raised centre, so the top reads as a few faces, not one.
	var hub: Vector3 = at.call(c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)),
		rng.randf_range(0.03, 0.09))
	for k in n:
		var a: Vector2 = top[k]
		var b: Vector2 = top[(k + 1) % n]
		f.tri(hub, at.call(a, 0.0), at.call(b, 0.0), top_col, Vector3.UP)
		var ra: Vector2 = rim[k]
		var rb: Vector2 = rim[(k + 1) % n]
		var outward := Vector3(((ra + rb) * 0.5 - c).x, 0.0, ((ra + rb) * 0.5 - c).y).normalized()
		f.quad(at.call(a, 0.0), at.call(b, 0.0), at.call(rb, -0.16), at.call(ra, -0.16), bev_col,
			outward + Vector3.UP)
		f.quad(at.call(ra, -0.16), at.call(rb, -0.16), Vector3(rb.x, -1.3, rb.y), Vector3(ra.x, -1.3, ra.y),
			side_col, outward)


# --- lava --------------------------------------------------------------------

func _save_lava() -> void:
	var root := Node3D.new()
	root.name = "Lava"
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	var pm := PlaneMesh.new()
	pm.size = Vector2(620.0, 220.0)
	pm.material = mats["lava"]
	sheet.mesh = pm
	sheet.position = Vector3(0.0, LAVA_Y, -35.0)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sheet)
	sheet.owner = root
	# Its light on the floor's edge and the rocks' feet: a row along the shore.
	# Six, under the Compatibility renderer's eight per mesh.
	for i in 6:
		var l := OmniLight3D.new()
		l.name = "Glow%d" % (i + 1)
		l.light_color = Color(1.0, 0.45, 0.14)
		l.light_energy = 2.0
		l.omni_range = 24.0
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		l.position = Vector3(-62.5 + 25.0 * i, 1.6, SHORE_Z - 3.0)
		root.add_child(l)
		l.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + "lava.tscn")
	root.free()
	print("BUILT lava")


# --- shards ------------------------------------------------------------------

## A jagged spike (or, flat_top, a boulder) standing at `base`, buried 2 deep.
func _spike(f: Faceted, base: Vector3, radius: float, height: float, lean: Vector2,
		sides: int, flat_top := false) -> void:
	var rings: Array = []
	var centres: Array = []
	var k_max := 2 if flat_top else (5 if height > radius * 3.0 else 3)
	var twist := rng.randf_range(-0.5, 0.5)
	var phase := rng.randf() * TAU
	for k in k_max + 1:
		var t := float(k) / k_max
		var off := Vector3(lean.x, 0.0, lean.y) * height * pow(t, 1.6)
		var y := -2.0 + (height + 2.0) * t
		var centre := base + off + Vector3(0.0, y, 0.0)
		centres.append(centre)
		if k == k_max and not flat_top:
			rings.append([centre + Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)) * radius])
			continue
		var r := radius * (1.0 - 0.4 * t if flat_top else pow(1.0 - t, 0.85))
		var ring: Array = []
		for i in sides:
			var a := phase + twist * t + TAU * (i + rng.randf_range(-0.22, 0.22)) / sides
			var rr := r * rng.randf_range(0.72, 1.15)
			var dy := 0.0 if k == 0 else rng.randf_range(-0.12, 0.12) * (height + 2.0) / k_max
			ring.append(centre + Vector3(cos(a) * rr, dy, sin(a) * rr))
		rings.append(ring)
	for k in k_max:
		var lo: Array = rings[k]
		var hi: Array = rings[k + 1]
		var mid: Vector3 = (centres[k] + centres[k + 1]) * 0.5
		for i in sides:
			var a0: Vector3 = lo[i]
			var a1: Vector3 = lo[(i + 1) % sides]
			var g := rng.randf_range(0.8, 1.12)
			var col := Color(g, g, g)
			if hi.size() == 1:
				var out: Vector3 = (a0 + a1 + hi[0]) / 3.0 - mid
				f.tri(a0, a1, hi[0], col, out)
			else:
				var b0: Vector3 = hi[i]
				var b1: Vector3 = hi[(i + 1) % sides]
				var face := (a0 + a1 + b0 + b1) * 0.25
				var out := face - mid
				out.y = maxf(out.y, 0.0)
				f.tri(a0, a1, b1, col, out)
				f.tri(a0, b1, b0, Color(g * 0.94, g * 0.94, g * 0.94), out)
	if flat_top:
		var top: Array = rings[k_max]
		var hub: Vector3 = centres[k_max] + Vector3(0.0, radius * 0.08, 0.0)
		for i in sides:
			f.tri(hub, top[i], top[(i + 1) % sides], Color(1.05, 1.05, 1.05), Vector3.UP)


## One main spike, a few smaller ones leaning on it, and rubble at its foot.
func _cluster(height: float, radius: float, n_side: int, n_rubble: int) -> ArrayMesh:
	var f := Faceted.new()
	_spike(f, Vector3.ZERO, radius, height, Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.08, 0.08)),
		rng.randi_range(5, 7))
	for i in n_side:
		var a := rng.randf() * TAU
		var d := radius * rng.randf_range(1.0, 1.6)
		var p := Vector3(cos(a) * d, 0.0, sin(a) * d)
		var lean := Vector2(cos(a), sin(a)) * rng.randf_range(0.06, 0.2)
		_spike(f, p, radius * rng.randf_range(0.45, 0.65), height * rng.randf_range(0.3, 0.6), lean,
			rng.randi_range(5, 6))
	for i in n_rubble:
		var a := rng.randf() * TAU
		var d := radius * rng.randf_range(1.3, 2.4)
		_spike(f, Vector3(cos(a) * d, 0.0, sin(a) * d), radius * rng.randf_range(0.25, 0.45),
			rng.randf_range(0.6, 1.8), Vector2.ZERO, rng.randi_range(5, 6), true)
	return f.commit(mats["rock"])


func _rubble() -> ArrayMesh:
	var f := Faceted.new()
	for i in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, 5.0)
		_spike(f, Vector3(cos(a) * d, 0.0, sin(a) * d), rng.randf_range(0.9, 2.2),
			rng.randf_range(0.6, 2.4), Vector2.ZERO, rng.randi_range(5, 7), rng.randf() < 0.7)
	return f.commit(mats["rock"])


# --- cliffs ------------------------------------------------------------------

## A wall of stepped, faceted cliff on an arc round the arena centre, radius
## `r`, from -span/2 to +span/2 degrees either side of straight back (-z).
## `tiers` ledges step back up its face.
func _cliffs(r: float, h_lo: float, h_hi: float, span_deg: float, tiers: int) -> ArrayMesh:
	var f := Faceted.new()
	var half := deg_to_rad(span_deg)
	var n := int(r * half * 2.0 / 7.0)
	var profiles: Array = []
	var dirs: Array = []
	var h := rng.randf_range(h_lo, h_hi)
	var run := 0
	for i in n + 1:
		var th := -half + 2.0 * half * float(i) / n
		var dir := Vector3(sin(th), 0.0, -cos(th))
		dirs.append(dir)
		# Plateaus: the height holds for a few samples, then steps.
		if run <= 0:
			h = clampf(h + rng.randf_range(-0.35, 0.35) * (h_hi - h_lo), h_lo, h_hi)
			run = rng.randi_range(2, 6)
		run -= 1
		var hh := h * rng.randf_range(0.96, 1.04)
		# The ends drop away, so the wall doesn't stop as a cut edge.
		var edge := minf(i, n - i) / 4.0
		if edge < 1.0:
			hh *= 0.35 + 0.65 * edge
		var prof: Array = [Vector2(rng.randf_range(-2.0, 0.0), -4.0)]
		var depth := 0.0
		for t in tiers:
			var y0 := hh * float(t) / tiers
			var y1 := hh * float(t + 1) / tiers * rng.randf_range(0.84, 1.08)
			# The wall rises leaning back a little...
			depth += rng.randf_range(0.6, 2.4)
			prof.append(Vector2(depth, lerpf(y0, y1, 0.45)))
			depth += rng.randf_range(0.4, 1.6)
			prof.append(Vector2(depth, y1 * 0.97))
			# ...then a ledge steps back before the next tier.
			if t < tiers - 1:
				depth += rng.randf_range(2.0, 6.0)
				prof.append(Vector2(depth, y1))
		prof.append(Vector2(depth + 40.0, hh * 1.02))
		profiles.append(prof)
	var m := 0
	for p in profiles:
		m = (p as Array).size() if m == 0 else mini(m, (p as Array).size())
	for i in n:
		var pa: Array = profiles[i]
		var pb: Array = profiles[i + 1]
		var da: Vector3 = dirs[i]
		var db: Vector3 = dirs[i + 1]
		var g := rng.randf_range(0.85, 1.1)
		for k in m - 1:
			var a0: Vector3 = da * (r + pa[k].x) + Vector3(0.0, pa[k].y, 0.0)
			var a1: Vector3 = da * (r + pa[k + 1].x) + Vector3(0.0, pa[k + 1].y, 0.0)
			var b0: Vector3 = db * (r + pb[k].x) + Vector3(0.0, pb[k].y, 0.0)
			var b1: Vector3 = db * (r + pb[k + 1].x) + Vector3(0.0, pb[k + 1].y, 0.0)
			var inward := -(da + db) * 0.5 + Vector3.UP
			var gg := g * rng.randf_range(0.92, 1.06)
			f.tri(a0, b0, b1, Color(gg, gg, gg), inward)
			f.tri(a0, b1, a1, Color(gg * 0.95, gg * 0.95, gg * 0.95), inward)
	return f.commit(mats["cliff"])


# --- column ------------------------------------------------------------------

## A twisted lava-rock column, 1 tall, its top at the origin: arena.gd scales
## it down to the floor under each climb stone.
func _column() -> ArrayMesh:
	var f := Faceted.new()
	var sides := 7
	var k_max := 8
	var rings: Array = []
	var phase := rng.randf() * TAU
	for k in k_max + 1:
		var t := float(k) / k_max
		var r := 1.05 + 0.45 * pow(1.0 - t, 5.0) + 0.5 * pow(t, 6.0) - 0.18 * sin(PI * t)
		var ring: Array = []
		for i in sides:
			var a := phase + 1.9 * t + TAU * (i + rng.randf_range(-0.12, 0.12)) / sides
			var rr := r * rng.randf_range(0.88, 1.08)
			ring.append(Vector3(cos(a) * rr, -1.0 + t, sin(a) * rr))
		rings.append(ring)
	for k in k_max:
		var lo: Array = rings[k]
		var hi: Array = rings[k + 1]
		var mid := Vector3(0.0, -1.0 + (k + 0.5) / k_max, 0.0)
		for i in sides:
			var a0: Vector3 = lo[i]
			var a1: Vector3 = lo[(i + 1) % sides]
			var b0: Vector3 = hi[i]
			var b1: Vector3 = hi[(i + 1) % sides]
			var out := (a0 + a1 + b0 + b1) * 0.25 - mid
			var g := rng.randf_range(0.85, 1.1)
			f.tri(a0, a1, b1, Color(g, g, g), out)
			f.tri(a0, b1, b0, Color(g * 0.93, g * 0.93, g * 0.93), out)
	return f.commit(mats["rock"])


# --- layout ------------------------------------------------------------------

## [piece, x, z, turn (degrees), scale] in the arena's coordinates. A first
## pass that frames the opening shot: big rocks at the edges of the frame,
## smaller ones nearer the middle, a few standing out in the lava.
const LAYOUT := [
	["shard_small", -15.0, 37.0, 20.0, 1.0],
	["shard_mid", -25.0, 22.0, 70.0, 1.0],
	["shard_tall", -38.0, 6.0, 0.0, 1.0],
	["shard_tall", -44.0, 32.0, 140.0, 1.1],
	["shard_tall", -54.0, -14.0, 200.0, 1.25],
	["rubble", -21.0, 9.0, 0.0, 1.0],
	["rubble", -30.0, -14.0, 90.0, 1.3],
	["shard_mid", -66.0, -36.0, 30.0, 1.4],
	["shard_small", -36.0, -60.0, 110.0, 1.5],
	["shard_small", 11.0, 38.0, 250.0, 0.9],
	["shard_mid", 19.0, 24.0, 160.0, 1.0],
	["shard_tall", 33.0, 6.0, 300.0, 1.05],
	["shard_tall", 38.0, 33.0, 40.0, 1.0],
	["shard_tall", 48.0, -15.0, 80.0, 1.3],
	["rubble", 15.0, 8.0, 200.0, 1.0],
	["rubble", 26.0, -15.0, 300.0, 1.3],
	["shard_mid", 60.0, -38.0, 220.0, 1.35],
	["shard_small", 34.0, -62.0, 10.0, 1.5],
	["shard_mid", -12.0, -88.0, 60.0, 1.7],
	["shard_small", 56.0, -84.0, 180.0, 1.7],
	["shard_small", -72.0, -78.0, 300.0, 1.6],
]


## The Meshy piece that stands in for each code-built rock, and how much bigger.
const SWAP := {
	"shard_tall": ["rock_spire", 1.0],
	"shard_mid": ["rock_cluster", 1.3],
	"shard_small": ["rock_cluster", 0.7],
	"rubble": ["rock_boulders", 1.0],
}


func _place(parent: Node, owner_: Node, piece: String, xf: Transform3D, name_: String) -> void:
	var inst := (load(OUT + piece + ".tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	inst.name = name_
	inst.transform = xf
	parent.add_child(inst)
	inst.owner = owner_


func _apply(src: String, dst: String) -> void:
	var a := (load(src) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	a.scene_file_path = ""
	a.set("keep_built_floor", false)
	a.set("keep_built_walls", false)
	a.set("keep_built_lava", false)
	a.set("keep_built_lighting", false)
	a.set("stone_column", load(OUT + "column.tscn"))
	var props := a.get_node("Props")
	var old := props.get_node_or_null("EmberSet")
	if old != null:
		props.remove_child(old)
		old.free()
	var set_ := Node3D.new()
	set_.name = "EmberSet"
	props.add_child(set_)
	set_.owner = a
	_place(set_, a, "floor", Transform3D.IDENTITY, "Floor")
	_place(set_, a, "lava", Transform3D.IDENTITY, "Lava")
	var meshy := ResourceLoader.exists(OUT + "rock_spire.tscn")
	if meshy:
		# The Meshy cliff, a ring of them round the back, each turned to face in.
		var n_cliff := 11
		for i in n_cliff:
			var th := deg_to_rad(-112.0 + 224.0 * (i + rng.randf_range(-0.15, 0.15)) / (n_cliff - 1))
			var dir := Vector3(sin(th), 0.0, -cos(th))
			var s := rng.randf_range(0.9, 1.25)
			var b := Basis.looking_at(dir).rotated(Vector3.UP, rng.randf_range(-0.2, 0.2)).scaled(Vector3.ONE * s)
			_place(set_, a, "rock_cliff", Transform3D(b, dir * 112.0), "Cliff_%d" % (i + 1))
		a.set("keep_built_stones", false)
		a.set("stone_column", load(OUT + "rock_stone.tscn"))
		a.set("column_stretch", false)
		a.set("column_top", 0.0)
	else:
		_place(set_, a, "cliffs_near", Transform3D.IDENTITY, "CliffsNear")
	_place(set_, a, "cliffs_mid", Transform3D(Basis(Vector3.UP, 0.05), Vector3.ZERO), "CliffsMid")
	_place(set_, a, "cliffs_far", Transform3D(Basis(Vector3.UP, -0.04), Vector3.ZERO), "CliffsFar")
	var count := {}
	for row in LAYOUT:
		var piece: String = row[0]
		var grow := 1.0
		if meshy and SWAP.has(piece):
			grow = float(SWAP[piece][1])
			piece = SWAP[piece][0]
		count[piece] = int(count.get(piece, 0)) + 1
		var b := Basis(Vector3.UP, deg_to_rad(float(row[3]))).scaled(Vector3.ONE * float(row[4]) * grow)
		_place(set_, a, piece, Transform3D(b, Vector3(float(row[1]), 0.0, float(row[2]))),
			"%s_%d" % [piece.capitalize().replace(" ", ""), count[piece]])
	_dusk(a)
	var ps := PackedScene.new()
	var err := ps.pack(a)
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	print("APPLY pack=%d save=%d -> %s" % [err, ResourceSaver.save(ps, dst), dst])
	a.free()


## The concept's light: a slate dusk with haze that swallows the far cliffs,
## warm light low down from the lava.
func _dusk(a: Node) -> void:
	var we := a.get_node_or_null("Lighting/WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env := we.environment
	env.ambient_light_color = Color(0.30, 0.27, 0.36)
	env.ambient_light_energy = 0.85
	env.adjustment_saturation = 1.04
	env.fog_light_color = Color(0.27, 0.23, 0.29)
	env.fog_depth_begin = 35.0
	env.fog_depth_end = 330.0
	env.fog_density = 0.85
	env.fog_sky_affect = 0.35
	var sky_mat := env.sky.sky_material as ShaderMaterial if env.sky != null else null
	if sky_mat != null:
		sky_mat.set_shader_parameter("top_color", Color(0.10, 0.09, 0.12))
		sky_mat.set_shader_parameter("horizon_color", Color(0.46, 0.28, 0.24))
		sky_mat.set_shader_parameter("ash_color", Color(0.21, 0.19, 0.23))
		sky_mat.set_shader_parameter("under_color", Color(0.34, 0.19, 0.15))
		sky_mat.set_shader_parameter("cover", 0.5)
	var sun := a.get_node_or_null("Lighting/Sun") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(0.78, 0.80, 0.95)
	var rim := a.get_node_or_null("Lighting/Rim") as DirectionalLight3D
	if rim != null:
		rim.light_color = Color(1.0, 0.55, 0.30)
