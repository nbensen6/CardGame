extends SceneTree
## Measures what the fight's light does to a drawn beast's colours and writes
## the table that undoes it: assets/3d/drawn_sprite_lut3d.tres.
##
##   godot --path game --script res://tools/drawn_lut3d.gd [-- env=res://arenas/cinder_jackal.tscn]
##
## (Not headless: it has to render.) The GDScript port of tools/drawn_lut3d.py,
## which needs Python and screenshots. This one measures inside the engine:
##
## 1. A SubViewport with the fight's Environment (the arena's own Lighting
##    when it has one, else views/combat_3d.tscn's) draws N^3 flat cells, each
##    the emission the drawn sprite would give for one u on an N-grid
##    (emission = E0 + (EMAX - E0) * u^GAMMA, as drawn_sprite.gdshader emits).
##    Glow and anti-aliasing are off, so each cell shows its own colour.
## 2. Reading the cells back gives the forward map F: u -> screen sRGB.
## 3. For every screen colour on an N-grid it solves F(u) = colour (Gauss-
##    Newton on F's trilinear interpolant, u clamped to 0..1 where the scene
##    can't show a colour) and writes those u as the table.
##
## Re-run whenever the renderer or the fight's Environment (tonemap, exposure,
## colour adjustments) changes. Measured last: see the .gdshaderinc header.

const N := 17
var E0 := 0.12
var EMAX := 2.4
const GAMMA := 1.7
const CELL := 4
const LUT_TEX := "res://assets/3d/drawn_sprite_lut3d.tres"
const LUT_INC := "res://assets/3d/drawn_sprite_lut3d.gdshaderinc"

const CAL_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform int n = 17;
uniform int cell = 4;
uniform float e0 = 0.12;
uniform float emax = 2.4;
uniform float gamma = 1.7;
void fragment() {
	ivec2 c = ivec2(FRAGCOORD.xy) / cell;
	int i = c.x + c.y * n * n;
	int r = i % n;
	int g = (i / n) % n;
	int b = i / (n * n);
	vec3 u = vec3(float(r), float(g), float(b)) / float(n - 1);
	if (b >= n) { u = vec3(0.0); }
	ALBEDO = e0 + (emax - e0) * pow(u, vec3(gamma));
}
"""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("e0="):
			E0 = float(a.substr(3))
		elif a.begins_with("emax="):
			EMAX = float(a.substr(5))
	_run.call_deferred()


func _environment() -> Environment:
	var arena := "res://arenas/cinder_jackal.tscn"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("env="):
			arena = a.substr(4)
	var env: Environment = null
	if ResourceLoader.exists(arena):
		var inst := (load(arena) as PackedScene).instantiate()
		if not bool(inst.get("keep_built_lighting")):
			var we := inst.find_child("WorldEnvironment", true, false) as WorldEnvironment
			if we != null:
				env = we.environment
		inst.free()
	if env == null:
		var fight := (load("res://views/combat_3d.tscn") as PackedScene).instantiate()
		var we := fight.find_child("WorldEnvironment", true, false) as WorldEnvironment
		env = we.environment
		fight.free()
		print("ENV combat_3d.tscn")
	else:
		print("ENV ", arena)
	env = env.duplicate()
	env.glow_enabled = false
	return env


func _run() -> void:
	var w := N * N * CELL
	var h := N * CELL
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = _environment()
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 10.0
	cam.position = Vector3(0, 0, 5)
	vp.add_child(cam)
	cam.current = true
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1000, 1000)
	quad.mesh = qm
	var sh := Shader.new()
	sh.code = CAL_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("n", N)
	mat.set_shader_parameter("cell", CELL)
	mat.set_shader_parameter("e0", E0)
	mat.set_shader_parameter("emax", EMAX)
	mat.set_shader_parameter("gamma", GAMMA)
	quad.material_override = mat
	vp.add_child(quad)
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	# F[r + N*(g + N*b)] = screen sRGB 0..255 for u = (r, g, b) / (N - 1).
	var F := PackedVector3Array()
	F.resize(N * N * N)
	for i in N * N * N:
		var cx := i % (N * N)
		var cy := i / (N * N)
		var c := img.get_pixel(cx * CELL + CELL / 2, cy * CELL + CELL / 2)
		F[i] = Vector3(c.r, c.g, c.b) * 255.0
	var ramp := []
	for k in N:
		ramp.append(int(F[k + N * (k + N * k)].x))
	print("GREY RAMP on screen: ", ramp)
	var u := _invert(F)
	_write(u)
	quit()


func _interp(F: PackedVector3Array, u: Vector3) -> Vector3:
	var f := u.clamp(Vector3.ZERO, Vector3.ONE) * float(N - 1)
	var lo := Vector3i(mini(int(f.x), N - 2), mini(int(f.y), N - 2), mini(int(f.z), N - 2))
	var t := f - Vector3(lo)
	var out := Vector3.ZERO
	for dr in 2:
		for dg in 2:
			for db in 2:
				var wt := (t.x if dr else 1.0 - t.x) * (t.y if dg else 1.0 - t.y) * (t.z if db else 1.0 - t.z)
				if wt == 0.0:
					continue
				out += F[(lo.x + dr) + N * ((lo.y + dg) + N * (lo.z + db))] * wt
	return out


func _invert(F: PackedVector3Array) -> PackedVector3Array:
	# Start from the grey ramp per channel.
	var diag := PackedFloat32Array()
	var prev := -1.0
	for k in N:
		var v := F[k + N * (k + N * k)]
		var m := maxf((v.x + v.y + v.z) / 3.0, prev + 1e-3)
		diag.append(m)
		prev = m
	var out := PackedVector3Array()
	out.resize(N * N * N)
	var worst := 0.0
	var errs := PackedFloat32Array()
	for i in N * N * N:
		var want := Vector3(i % N, (i / N) % N, i / (N * N)) * (255.0 / (N - 1))
		var u := Vector3(_ramp_inv(diag, want.x), _ramp_inv(diag, want.y), _ramp_inv(diag, want.z))
		for it in 30:
			var r := _interp(F, u) - want
			if r.length() < 0.5:
				break
			var J := Basis()
			var cols: Array[Vector3] = []
			for c in 3:
				var d := Vector3.ZERO
				d[c] = 1e-3
				var up := (u + d).clamp(Vector3.ZERO, Vector3.ONE)
				var dn := (u - d).clamp(Vector3.ZERO, Vector3.ONE)
				cols.append((_interp(F, up) - _interp(F, dn)) / maxf(up[c] - dn[c], 1e-9))
			J = Basis(cols[0], cols[1], cols[2])   # columns: d screen / d u_c
			var Jt := J.transposed()
			var JtJ := Jt * J
			JtJ.x.x += 1e-2
			JtJ.y.y += 1e-2
			JtJ.z.z += 1e-2
			var step := JtJ.inverse() * (Jt * r)
			step = step.clamp(Vector3.ONE * -0.1, Vector3.ONE * 0.1)
			u = (u - step).clamp(Vector3.ZERO, Vector3.ONE)
		var e := (_interp(F, u) - want).length()
		errs.append(e)
		worst = maxf(worst, e)
		out[i] = u
	var sorted := errs.duplicate()
	sorted.sort()
	print("FIT error (screen sRGB, inside what the scene can show or not): median %.1f, 90%% %.1f, max %.1f"
		% [sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.9)], worst])
	return out


func _ramp_inv(diag: PackedFloat32Array, v: float) -> float:
	if v <= diag[0]:
		return 0.0
	for k in range(1, N):
		if v <= diag[k]:
			return (k - 1 + (v - diag[k - 1]) / maxf(diag[k] - diag[k - 1], 1e-6)) / float(N - 1)
	return 1.0


func _write(u: PackedVector3Array) -> void:
	var data := PackedFloat32Array()
	for v in u:
		data.append(snappedf(v.x, 0.0001))
		data.append(snappedf(v.y, 0.0001))
		data.append(snappedf(v.z, 0.0001))
	var img := Image.create_from_data(N * N, N, false, Image.FORMAT_RGBF, data.to_byte_array())
	var tex := ImageTexture.create_from_image(img)
	print("SAVE ", ResourceSaver.save(tex, LUT_TEX))
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	var f := FileAccess.open(LUT_INC, FileAccess.WRITE)
	f.store_string(("// Written by tools/drawn_lut3d.gd -- do not edit by hand. Measured %s, renderer %s.\n"
		+ "// Screen sRGB (r + N*(g + N*b) on an N-grid) -> u; emit E0 + (EMAX - E0) * u^GAMMA.\n"
		+ "// The table is drawn_sprite_lut3d.tres, a float texture (texel i %% N^2, i / N^2) bound by\n"
		+ "// the drawn_lut3d shader global: NVIDIA will not compile it as an N^3 constant array.\n"
		+ "const int LUT3_N = %d;\nconst float LUT3_E0 = %.3f;\nconst float LUT3_EMAX = %.3f;\n"
		+ "const float LUT3_GAMMA = %.3f;\n"
		+ "global uniform sampler2D drawn_lut3d;\n"
		+ "vec3 LUT3(int i) {\n\treturn texelFetch(drawn_lut3d, ivec2(i %% %d, i / %d), 0).rgb;\n}\n")
		% [Time.get_date_string_from_system(), renderer, N, E0, EMAX, GAMMA, N * N, N * N])
	f.close()
	print("WROTE ", LUT_INC)
