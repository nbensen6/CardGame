extends SceneTree
## Bakes the lava falls for basalt_cliff.tscn into one mesh
## (arenas/props/ember/basalt_cliff_falls.res). Nick, 2026-12-09: the flat
## strips "just hover the rock"; make it look like it comes out of the rocks,
## give it flow, add variance.
##
## Each fall starts at a crack high on the cliff and is walked down the rock:
## every step casts a ray at the cliff to find its face, so the ribbon lies on
## the stone. It drifts toward the deeper groove beside it (lava finds the
## channel), pours over a ledge when the face steps out, and falls straight
## down when the face steps back under an overhang. At the foot it spreads into
## a pool. Seven falls on all four sides; the shader shows a different few on
## every copy of the cliff.
##
## Vertex COLOR: r the fall's seed, b 1 on the pool. UV on a fall: x across
## (0..1), y distance from the crack (cliff units). UV on a pool: its disc.
##
## Run: godot --headless --path game --script res://tools/bake_lava_falls.gd

const OUT := "res://arenas/props/ember/basalt_cliff_falls.res"
const STEP := 0.015
const LIFT := 0.006   # how far off the stone the ribbon lies

# side (outward, horizontal), position along the side, start height, width
const FALLS := [
	[Vector3(0, 0, 1), -0.17, 1.72, 0.1],
	[Vector3(0, 0, 1), 0.08, 1.55, 0.085],
	[Vector3(0, 0, 1), 0.40, 1.15, 0.07],
	[Vector3(0, 0, -1), 0.05, 1.6, 0.09],
	[Vector3(0, 0, -1), -0.35, 1.25, 0.07],
	[Vector3(-1, 0, 0), 0.05, 1.4, 0.08],
	[Vector3(1, 0, 0), -0.05, 1.3, 0.08],
]

var tm: TriangleMesh


func _init() -> void:
	var sc: Node = load("res://assets/3d/env/basalt_cliff.glb").instantiate()
	var mi: MeshInstance3D = sc.find_children("*", "MeshInstance3D", true, false)[0]
	tm = mi.mesh.generate_triangle_mesh()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.frequency = 6.0
	for i in FALLS.size():
		var f: Array = FALLS[i]
		noise.seed = 11 + i
		_fall(st, f[0], f[1], f[2], f[3], (float(i) + 0.5) / FALLS.size(), noise)
	var mesh := st.commit()
	var err := ResourceSaver.save(mesh, OUT)
	print("FALLS BAKED: ", OUT, " err ", err, " verts ", mesh.surface_get_array_len(0))
	sc.free()
	quit()


## The cliff face along side d at (s along the side, height y): position and
## normal, or {} if the ray misses.
func _face(d: Vector3, s: float, y: float) -> Dictionary:
	var a := Vector3.UP.cross(d)
	var from := a * s + Vector3(0, y, 0) + d * 3.0
	var h := tm.intersect_ray(from, -d)
	return h


func _fall(st: SurfaceTool, d: Vector3, s0: float, y0: float, w0: float, seed: float, noise: FastNoiseLite) -> void:
	var a := Vector3.UP.cross(d)
	var s := s0
	var y := y0
	var prev_dep := -INF
	var rows: Array = []   # [middle, normal, width]
	while y > 0.0:
		# Find the groove: step toward whichever side sits deeper in the rock.
		var hl := _face(d, s - 0.02, y)
		var hr := _face(d, s + 0.02, y)
		if not hl.is_empty() and not hr.is_empty():
			var dl: float = (hl["position"] as Vector3).dot(d)
			var dr: float = (hr["position"] as Vector3).dot(d)
			s += clampf((dr - dl) * 0.6, -0.006, 0.006)
		s += noise.get_noise_1d(y * 0.5) * 0.004
		var h := _face(d, s, y)
		if h.is_empty():
			break
		var dep: float = (h["position"] as Vector3).dot(d)
		# Under an overhang the melt falls free instead of tucking in.
		var free := prev_dep > -INF and dep < prev_dep - 0.01
		if free:
			dep = prev_dep - 0.003
		prev_dep = dep
		var t := y0 - y
		var w := w0 * (0.35 + 0.65 * smoothstep(0.0, 0.08, t)) * (1.0 + 0.25 * noise.get_noise_1d(y * 2.0 + 40.0))
		w *= 1.0 + 0.7 * smoothstep(0.12, 0.0, y)
		# One sample down the middle; the cross-section is built after smoothing.
		var pos := a * s + Vector3(0, y, 0) + d * (dep + LIFT)
		var nrm: Vector3 = d if free else (h["normal"] as Vector3)
		rows.append([pos, nrm, w])
		y -= STEP
	if rows.size() < 4:
		return
	# Smooth the path, its facing and its width, so it flows instead of
	# stepping from one basalt column to the next.
	for pass_i in 4:
		var sm: Array = []
		for r in rows.size():
			var acc_p := Vector3.ZERO
			var acc_n := Vector3.ZERO
			var acc_w := 0.0
			var cnt := 0.0
			for o in range(-3, 4):
				var q: Array = rows[clampi(r + o, 0, rows.size() - 1)]
				acc_p += q[0]
				acc_n += q[1]
				acc_w += q[2]
				cnt += 1.0
			sm.append([acc_p / cnt, (acc_n / cnt).normalized(), acc_w / cnt])
		# Keep the crack where it is.
		sm[0] = rows[0]
		rows = sm
		# Smoothing cuts corners into the stone: put the path back outside.
		for r in rows.size():
			rows[r][0] = (rows[r][0] as Vector3) + d * _out(rows[r][0], d)
	# A rounded stream: five strands across, the middle standing proud.
	const KS := [-1.0, -0.5, 0.0, 0.5, 1.0]
	var col := Color(seed, 0.0, 0.0, 1.0)
	var grid: Array = []   # per row: [points, normals, dist]
	var dist_acc := 0.0
	for r in rows.size():
		var pr: Vector3 = rows[r][0]
		var nr: Vector3 = rows[r][1]
		var wr: float = rows[r][2]
		var fwd: Vector3 = (rows[mini(r + 1, rows.size() - 1)][0] as Vector3) - (rows[maxi(r - 1, 0)][0] as Vector3)
		var across := fwd.cross(nr).normalized()
		if across.dot(a) < 0.0:
			across = -across
		if r > 0:
			dist_acc += pr.distance_to(rows[r - 1][0])
		var pts: Array = []
		var nrs: Array = []
		for k in KS:
			var bulge: float = wr * 0.3 * (1.0 - k * k)
			pts.append(pr + across * k * wr * 0.5 + nr * bulge)
			nrs.append((nr + across * k * 1.1).normalized())
		grid.append([pts, nrs, dist_acc])
	# Nothing of the stream may sit inside the rock (Nick, 2026-12-09: "my
	# main goal is to have the lava not go inside the rocks"). Each strand is
	# pushed out along the side's facing by as much as any point near it
	# needs, so the push is smooth and also covers the span between rows.
	for k in KS.size():
		var need: Array[float] = []
		for r in grid.size():
			need.append(_out(grid[r][0][k], d))
		for r in grid.size():
			var m := 0.0
			for o in range(-3, 4):
				m = maxf(m, need[clampi(r + o, 0, grid.size() - 1)])
			grid[r][0][k] = (grid[r][0][k] as Vector3) + d * m
	for r in grid.size() - 1:
		var A: Array = grid[r]
		var B: Array = grid[r + 1]
		for k in KS.size() - 1:
			var u0: float = float(k) / (KS.size() - 1)
			var u1: float = float(k + 1) / (KS.size() - 1)
			_v(st, A[0][k], Vector2(u0, A[2]), col, A[1][k])
			_v(st, A[0][k + 1], Vector2(u1, A[2]), col, A[1][k + 1])
			_v(st, B[0][k + 1], Vector2(u1, B[2]), col, B[1][k + 1])
			_v(st, A[0][k], Vector2(u0, A[2]), col, A[1][k])
			_v(st, B[0][k + 1], Vector2(u1, B[2]), col, B[1][k + 1])
			_v(st, B[0][k], Vector2(u0, B[2]), col, B[1][k])
	# The pool at the foot.
	var foot: Vector3 = rows[rows.size() - 1][0]
	var c := Vector3(foot.x, 0.004, foot.z) + d * 0.05
	var r0 := w0 * 2.4
	var pc := Color(seed, 0.0, 1.0, 1.0)
	var n := 18
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var q0 := Vector2(cos(a0), sin(a0))
		var q1 := Vector2(cos(a1), sin(a1))
		_v(st, c, Vector2(0.5, 0.5), pc)
		_v(st, c + Vector3(q0.x, 0, q0.y) * r0, q0 * 0.5 + Vector2(0.5, 0.5), pc)
		_v(st, c + Vector3(q1.x, 0, q1.y) * r0, q1 * 0.5 + Vector2(0.5, 0.5), pc)


## How far p must move along d to stand clear of the rock: a ray from well
## outside, back along -d at p's own height, finds the face in front of p; if
## that face is at or past p, p is in the stone.
func _out(p: Vector3, d: Vector3) -> float:
	var from := p + d * 3.0
	var h := tm.intersect_ray(from, -d)
	if h.is_empty():
		return 0.0
	var ahead: float = ((h["position"] as Vector3) - p).dot(d)
	return maxf(0.0, ahead + LIFT * 2.0)


func _v(st: SurfaceTool, p: Vector3, uv: Vector2, c: Color, n := Vector3.UP) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(p)
