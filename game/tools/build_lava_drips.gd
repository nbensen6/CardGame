extends SceneTree
## Builds arenas/props/ember/lava_drips.tscn: molten drops that fall from the
## pillar's glowing seams (Nick, 2026-12-05: "can we make the pillars have an
## animation of dripping lava? it looks like there is just dropping rock").
##
## The drops start where the paint is lava (the same orange-and-bright test the
## painted_rock shader glows by) on faces that look sideways or down, so they
## leave the seams and the hanging rock tips rather than the cap.
##
##   Godot --headless --path game --script res://tools/build_lava_drips.gd

const MESH := "res://arenas/props/ember/rock_pillar_mesh.res"
const ALBEDO := "res://assets/3d/env/ember/pillar_ancient_albedo.png"
const OUT := "res://arenas/props/ember/lava_drips.tscn"
const SHADER := "res://arenas/props/ember/lava_drop.gdshader"
## How many places a drop can fall from, spread over the pillar.
const SPOTS := 48


func _init() -> void:
	# RETIRED 2026-12-06: lava_drips.tscn is hand-kept now (strands, beads,
	# blob drops, splashes; see design/progress/lava_drips.md), and this would
	# overwrite all of it with the old scattered drops. The strands are built by
	# tools/build_lava_strands.gd.
	if not OS.get_cmdline_user_args().has("--really"):
		print("build_lava_drips.gd is retired: it would overwrite lava_drips.tscn. See tools/build_lava_strands.gd.")
		quit()
		return
	var mesh := load(MESH) as Mesh
	var img := (load(ALBEDO) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var cands: Array = []
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var n := idx.size() if idx.size() > 0 else v.size()
		for t in range(0, n, 3):
			var a := idx[t] if idx.size() > 0 else t
			var b := idx[t + 1] if idx.size() > 0 else t + 1
			var c := idx[t + 2] if idx.size() > 0 else t + 2
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nrm := nn[a] + nn[b] + nn[c]
			if nrm.length() < 1e-6:
				continue
			nrm = nrm.normalized()
			if nrm.y > 0.35:
				continue  # the cap and ledges: lava pools there, it does not fall
			var p := (v[a] + v[b] + v[c]) / 3.0
			if p.y > -0.3 or p.y < -9.0:
				continue  # not the walkable top, not down in the lava
			var u := (uv[a] + uv[b] + uv[c]) / 3.0
			var col := img.get_pixel(clampi(int(fposmod(u.x, 1.0) * img.get_width()), 0, img.get_width() - 1),
				clampi(int(fposmod(u.y, 1.0) * img.get_height()), 0, img.get_height() - 1))
			if col.r - col.b < 0.3 or col.g < 0.3:
				continue
			# Undersides first: a drop hangs from a tip before it falls.
			cands.append([p + nrm * 0.05, -nrm.y])
	cands.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
	# Spread them: never two spots closer than this.
	var spots := PackedVector3Array()
	for gap in [0.9, 0.6, 0.35]:
		for cnd in cands:
			if spots.size() >= SPOTS:
				break
			var p: Vector3 = cnd[0]
			var ok := true
			for q in spots:
				if q.distance_to(p) < gap:
					ok = false
					break
			if ok:
				spots.append(p)
	print("lava faces %d, drip spots %d" % [cands.size(), spots.size()])
	if spots.is_empty():
		push_error("no lava on the pillar to drip from")
		quit(1)
		return

	var drops := CPUParticles3D.new()
	drops.name = "LavaDrips"
	drops.amount = 22
	drops.lifetime = 1.8
	drops.randomness = 0.6
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	drops.emission_points = spots
	drops.direction = Vector3.DOWN
	drops.spread = 6.0
	# Never quite still: align_y needs a velocity to point the drop down.
	drops.initial_velocity_min = 0.15
	drops.initial_velocity_max = 0.4
	drops.gravity = Vector3(0, -7.5, 0)
	drops.particle_flag_align_y = true
	# Swells on the tip as a round bead, then thins and stretches as it falls
	# (the teardrop in lava_drop.gdshader is drawn along the fall axis).
	drops.split_scale = true
	var wide := Curve.new()
	wide.add_point(Vector2(0.0, 0.35))
	wide.add_point(Vector2(0.14, 1.0))
	wide.add_point(Vector2(0.3, 0.8))
	wide.add_point(Vector2(1.0, 0.55))
	var long := Curve.new()
	long.max_value = 3.0
	long.add_point(Vector2(0.0, 0.3))
	long.add_point(Vector2(0.14, 0.45))
	long.add_point(Vector2(0.35, 1.3))
	long.add_point(Vector2(1.0, 2.6))
	drops.scale_curve_x = wide
	drops.scale_curve_y = long
	drops.scale_curve_z = wide
	drops.scale_amount_min = 0.7
	drops.scale_amount_max = 1.3
	# White-hot leaving the seam, cooling to deep red by the lava.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.72, 0.3, 0.0))
	ramp.set_color(1, Color(0.6, 0.08, 0.02, 0.0))
	ramp.add_point(0.06, Color(1.0, 0.7, 0.28, 1.0))
	ramp.add_point(0.4, Color(1.0, 0.4, 0.07, 0.95))
	ramp.add_point(0.85, Color(0.8, 0.16, 0.03, 0.7))
	drops.color_ramp = ramp
	# One camera-facing quad per drop; the shader draws the teardrop on it.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.36, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	quad.material = mat
	drops.mesh = quad
	drops.preprocess = 2.0
	var root := Node3D.new()
	root.name = "LavaDripSet"
	root.add_child(drops)
	drops.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT)
	print("BUILT ", OUT)
	root.free()
	quit()
