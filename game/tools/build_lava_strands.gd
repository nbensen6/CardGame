## Builds the molten strands that run down a lava pillar (Nick, 2026-12-06:
## "build some assets for the lava dripping from the pillars").
##
##   godot --headless --path game --script res://tools/build_lava_strands.gd
##
## Reads arenas/props/ember/rock_pillar_mesh.res and writes
## arenas/props/ember/lava_strands_<n>.res, one per VARIANTS entry: one mesh, one draw call, holding
## every strand on the pillar and the bead hanging off each tip. A strand starts
## on the cap's top, spills over the lip and runs down the rock, hugging it by
## casting rays at the real surface every few centimetres. Some stop at the
## cap's lower edge and drip from there; the rest run on down the taper onto the
## column. The mesh carries its bead centres as meta "tips", which
## lava_drips.gd drops the falling drops from.
##
## The vertex data lava_strand.gdshader reads:
##   UV     x across the strand 0..1, y along it 0 (source) .. 1 (tip)
##   UV2    x the strand's phase 0..1 (its own pulse and drip timing)
##          y the strand's length in metres, or -radius on a bead vertex
## Seeded, so a rebuild makes the same strands.
extends SceneTree

const SRC := "res://arenas/props/ember/rock_pillar_mesh.res"
## One mesh per variant; lava_drips.gd gives each pillar one of them, so the
## pillars don't all pour alike (Nick, 2026-12-06: "add variation on how the
## lava looks per pillar").
const DST := "res://arenas/props/ember/lava_strands_%d.res"
const VARIANTS := [
	{"strands": 7, "width": [0.2, 0.36], "reach": [1.2, 7.0]},    # the first cut
	{"strands": 4, "width": [0.3, 0.46], "reach": [2.5, 7.0]},    # a few thick pours
	{"strands": 10, "width": [0.12, 0.24], "reach": [0.6, 4.0]},  # many thin trickles
	{"strands": 5, "width": [0.16, 0.3], "reach": [0.5, 1.6]},    # crusting over: short runs off the lip
]
const STEP := 0.06
const ACROSS := 5            # vertices across a strand          # metres between samples down the rock
const LIFT := 0.05          # how far a strand floats off the rock
const SEED := 20261206

var _tris: Array = []       # [a, b, c, normal, ymin, ymax]
var _slabs := {}            # int(y / SLAB) -> [tri index]
const SLAB := 0.25


func _init() -> void:
	var src := load(SRC) as ArrayMesh
	var arr := src.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var b := v[idx[i + 1]]
		var c := v[idx[i + 2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			continue
		var t := _tris.size()
		var lo := minf(a.y, minf(b.y, c.y))
		var hi := maxf(a.y, maxf(b.y, c.y))
		_tris.append([a, b, c, n.normalized(), lo, hi])
		for s in range(int(floor(lo / SLAB)), int(floor(hi / SLAB)) + 1):
			if not _slabs.has(s):
				_slabs[s] = []
			(_slabs[s] as Array).append(t)
	var top := src.get_aabb().end.y

	for vi in VARIANTS.size():
		_build(vi, top)
	quit()


## One variant: its own seed, strand count and widths.
func _build(v: int, top: float) -> void:
	var spec: Dictionary = VARIANTS[v]
	var count := int(spec.strands)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + v * 7919
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips := PackedVector3Array()
	var base := rng.randf() * TAU
	for k in count:
		var ang := base + TAU * (float(k) + rng.randf_range(-0.42, 0.42)) / count
		var phase := rng.randf()
		# Most run until the rock steps in under them (a drape's tip, the
		# cap's edge) and drip from there; some give out on the way.
		var length := rng.randf_range(float(spec.reach[0]), float(spec.reach[1]))
		var width := rng.randf_range(float(spec.width[0]), float(spec.width[1]))
		var path := _smooth(_trace(ang, top, length, rng))
		if path.size() < 4:
			continue
		var tip := _ribbon(st, path, width, phase)
		var r0 := clampf(width * 0.3, 0.055, 0.09)
		var centre: Vector3 = tip[0] + (tip[1] as Vector3) * r0 * 0.2 + Vector3(0.0, -r0 * 0.35, 0.0)
		_bead(st, centre, r0, phase)
		tips.append(centre + Vector3(0.0, -r0, 0.0))
	st.generate_tangents()
	var mesh := st.commit()
	mesh.set_meta("tips", tips)
	var dst := DST % v
	var err := ResourceSaver.save(mesh, dst)
	print("LAVA STRANDS ", tips.size(), " strands, ", mesh.surface_get_array_len(0), " verts -> ", dst, " err=", err)


## Points down the rock at angle `ang`: [position, outward normal] each.
func _trace(ang: float, top: float, length: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	# The cap's top is bumpy: find the lip at this angle, the highest height
	# a sideways ray meets the rock.
	# The cap's top is bumpy and domed: the lip is where the rock first comes
	# out near its full reach, scanning down from the top.
	var reach := 0.0
	var yy := top
	while yy > top - 1.0:
		yy -= 0.02
		var h := _hit(dir, yy)
		if not h.is_empty():
			reach = maxf(reach, (h[0] as Vector3).dot(dir))
	var y := top
	var lip: Array = []
	while y > top - 1.0:
		y -= 0.02
		lip = _hit(dir, y)
		if not lip.is_empty() and (lip[0] as Vector3).dot(dir) > reach * 0.92:
			break
	if lip.is_empty():
		return out
	var lip_r := (lip[0] as Vector3).dot(dir)
	# On the cap's top first, a little in from the lip, running out to it.
	for i in 4:
		var r := lip_r * lerpf(0.8, 0.97, float(i) / 3.0)
		var down := _hit_down(dir * r, top + 1.0)
		if down.is_empty():
			continue
		out.append([down[0] + (down[1] as Vector3) * LIFT * 0.6, down[1]])
	# Then down the side. A meander drifts it round the pillar a little.
	var travelled := 0.0
	var prev_r := lip_r
	var wander := rng.randf_range(-1.0, 1.0)
	var drift := 0.0
	while travelled < length:
		drift += wander * 0.004 + rng.randf_range(-0.003, 0.003)
		var d := dir.rotated(Vector3.UP, drift)
		var h := _hit(d, y)
		if h.is_empty():
			break
		var r := (h[0] as Vector3).dot(d)
		# The rock steps in sharper than lava can cling: it drips from here.
		if r < prev_r - 0.22:
			break
		var p: Vector3 = h[0] + (h[1] as Vector3) * LIFT
		if not out.is_empty():
			travelled += p.distance_to(out[-1][0])
		out.append([p, h[1]])
		prev_r = r
		y -= STEP
	return out


## `p` pushed out of the rock if the rock comes through it there. A strand's
## edges reach sideways over a bumpy surface and dipped into it: the rock
## showed through as a band of dashes up close (Nick, 2026-12-06: "black
## lines"). Sideways out from the axis on the pillar's sides, up on its top.
func _clear(p: Vector3, nn: Vector3) -> Vector3:
	const GAP := 0.025
	if nn.y > 0.7:
		var down := _hit_down(p, p.y + 1.0)
		if not down.is_empty() and p.y < (down[0] as Vector3).y + GAP:
			p.y = (down[0] as Vector3).y + GAP
		return p
	var flat := Vector3(p.x, 0.0, p.z)
	if flat.length() < 0.001:
		return p
	var d := flat.normalized()
	var h := _hit(d, p.y)
	if h.is_empty():
		return p
	var need := (h[0] as Vector3).dot(d) + GAP
	var have := p.dot(d)
	if have < need:
		p += d * (need - have)
	return p


## Evens out a traced path. A ray hits whichever facet is outermost, so
## neighbouring samples zig-zag in and out by a centimetre or two and the strip
## folded over itself: stair-step stripes and black hairlines up close (Nick,
## 2026-12-06). Averaged with its neighbours a few times, both the points and
## their normals; the ends stay put. Never closer to the rock than before.
func _smooth(path: Array) -> Array:
	var out := path.duplicate(true)
	for pass_i in 4:
		var prev := out.duplicate(true)
		for i in range(1, out.size() - 1):
			var p: Vector3 = (prev[i - 1][0] as Vector3) * 0.25 + (prev[i][0] as Vector3) * 0.5 + (prev[i + 1][0] as Vector3) * 0.25
			var n: Vector3 = ((prev[i - 1][1] as Vector3) + (prev[i][1] as Vector3) * 2.0 + (prev[i + 1][1] as Vector3)).normalized()
			# Keep the averaged point off the rock: no nearer the axis than the
			# sample it came from.
			var r0 := Vector2((path[i][0] as Vector3).x, (path[i][0] as Vector3).z).length()
			var flat := Vector2(p.x, p.z)
			if flat.length() < r0:
				flat = flat.normalized() * r0
				p = Vector3(flat.x, p.y, flat.y)
			out[i] = [p, n]
	return out


## The outermost point on the rock along `d` from the axis at height `y`, and
## its outward normal; [] if the ray finds nothing.
func _hit(d: Vector3, y: float) -> Array:
	var o := d * 6.0 + Vector3(0.0, y, 0.0)
	var best = null
	var best_n := Vector3.ZERO
	var best_r := -1.0
	var s := int(floor(y / SLAB))
	for t in _slabs.get(s, []):
		var tr: Array = _tris[t]
		if y < tr[4] or y > tr[5]:
			continue
		var hit = Geometry3D.ray_intersects_triangle(o, -d, tr[0], tr[1], tr[2])
		if hit == null:
			continue
		# The near side: the hit farthest out along the ray, not across the
		# axis on the pillar's far side.
		var r := (hit as Vector3).dot(d)
		if r > best_r:
			best_r = r
			best = hit
			best_n = tr[3]
	if best == null:
		return []
	# Face it out, and lean it outward so a strand on a steep facet still
	# reads from the side.
	if best_n.dot(d) < 0.0:
		best_n = -best_n
	best_n = (best_n + d * 0.35).normalized()
	return [best, best_n]


## The highest point on the rock straight under `p` (from height `from`), and
## its upward normal; [] if there is none.
func _hit_down(p: Vector3, from: float) -> Array:
	var o := Vector3(p.x, from, p.z)
	var best = null
	var best_n := Vector3.UP
	for tr in _tris:
		var a: Vector3 = tr[0]
		var b: Vector3 = tr[1]
		var c: Vector3 = tr[2]
		if o.x < minf(a.x, minf(b.x, c.x)) or o.x > maxf(a.x, maxf(b.x, c.x)):
			continue
		if o.z < minf(a.z, minf(b.z, c.z)) or o.z > maxf(a.z, maxf(b.z, c.z)):
			continue
		var hit = Geometry3D.ray_intersects_triangle(o, Vector3.DOWN, a, b, c)
		if hit != null and (best == null or (hit as Vector3).y > (best as Vector3).y):
			best = hit
			best_n = tr[3]
	if best == null:
		return []
	if best_n.y < 0.0:
		best_n = -best_n
	return [best, best_n]


## A strand three vertices across, its middle raised so it reads round; returns
## [tip position, tip normal].
func _ribbon(st: SurfaceTool, path: Array, width: float, phase: float) -> Array:
	var n := path.size()
	var total := 0.0
	var dist := [0.0]
	for i in range(1, n):
		total += (path[i][0] as Vector3).distance_to(path[i - 1][0])
		dist.append(total)
	var rows: Array = []
	for i in n:
		var p: Vector3 = path[i][0]
		var nn: Vector3 = path[i][1]
		var ahead: Vector3 = (path[mini(i + 1, n - 1)][0] as Vector3) - (path[maxi(i - 1, 0)][0] as Vector3)
		var side := nn.cross(ahead).normalized()
		var u: float = float(dist[i]) / maxf(total, 0.001)
		# Full at the lip, thinning toward the tip, with a swell or two where
		# the flow pools on a ledge.
		var w := width * lerpf(1.0, 0.5, u) * (1.0 + 0.22 * sin(u * 11.0 + phase * 20.0))
		if i < 4:
			w *= lerpf(1.25, 1.0, float(i) / 3.0)
		# A rope of melt, not a ribbon: five across, bulging out round the
		# middle, so it holds its body seen from the side.
		var row: Array = []
		for k in ACROSS:
			var a := float(k) / float(ACROSS - 1) * 2.0 - 1.0
			row.append(_clear(p + side * w * 0.5 * a + nn * w * 0.32 * (1.0 - a * a), nn))
		rows.append(row + [nn, side, u])
	for i in range(n - 1):
		for j in ACROSS - 1:
			var a0: Vector3 = rows[i][j]
			var a1: Vector3 = rows[i][j + 1]
			var b0: Vector3 = rows[i + 1][j]
			var b1: Vector3 = rows[i + 1][j + 1]
			var x0 := float(j) / float(ACROSS - 1)
			var x1 := float(j + 1) / float(ACROSS - 1)
			var u0: float = rows[i][ACROSS + 2]
			var u1: float = rows[i + 1][ACROSS + 2]
			_v(st, a0, rows[i], j, Vector2(x0, u0), phase, total)
			_v(st, b0, rows[i + 1], j, Vector2(x0, u1), phase, total)
			_v(st, a1, rows[i], j + 1, Vector2(x1, u0), phase, total)
			_v(st, a1, rows[i], j + 1, Vector2(x1, u0), phase, total)
			_v(st, b0, rows[i + 1], j, Vector2(x0, u1), phase, total)
			_v(st, b1, rows[i + 1], j + 1, Vector2(x1, u1), phase, total)
	return [path[n - 1][0], path[n - 1][1]]


func _v(st: SurfaceTool, p: Vector3, row: Array, col: int, uv: Vector2, phase: float, total: float) -> void:
	var nn: Vector3 = row[ACROSS]
	var side: Vector3 = row[ACROSS + 1]
	# The rounded profile: the normals tip out sideways toward the edges.
	var a := float(col) / float(ACROSS - 1) * 2.0 - 1.0
	st.set_normal((nn + side * a * 1.2).normalized())
	st.set_uv(uv)
	st.set_uv2(Vector2(phase, total))
	st.add_vertex(p)


## A small sphere the shader swells, stretches and lets go of.
func _bead(st: SurfaceTool, c: Vector3, r: float, phase: float) -> void:
	var rings := 6
	var segs := 8
	var pts: Array = []
	for i in rings + 1:
		var lat := PI * float(i) / rings
		var row: Array = []
		for j in segs + 1:
			var lon := TAU * float(j) / segs
			row.append(Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon)))
		pts.append(row)
	for i in rings:
		for j in segs:
			for q in [[i, j], [i + 1, j], [i, j + 1], [i, j + 1], [i + 1, j], [i + 1, j + 1]]:
				var nrm: Vector3 = pts[q[0]][q[1]]
				st.set_normal(nrm)
				st.set_uv(Vector2(float(q[1]) / segs, 1.0))
				st.set_uv2(Vector2(phase, -r))
				st.add_vertex(c + nrm * r)
