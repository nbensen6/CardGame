## A close look at one arena prop scene in motion, standing in a lava lake:
## for judging its particles and shaders without the whole fight in the way.
## Runs windowed (headless cannot render) but parked off Nick's main screen,
## like hunter_look.gd.
##
##   godot --path game --script res://tools/prop_look.gd -- SCENE.tscn OUT_PREFIX [top_y] [times]
##
## top_y: where the prop's origin stands above the lake (default 8).
## times: comma-separated seconds to shoot at (default 0.6,1.4,2.2).
## Writes OUT_PREFIX_{cap,full}_<i>.png: the top close up, and the whole prop
## down to the lake, at each time.
extends SceneTree

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	_stay_out_of_the_way()
	var top := float(a[2]) if a.size() > 2 else 8.0
	var times: Array = []
	for t in (a[3] if a.size() > 3 else "0.6,1.4,2.2").split(","):
		times.append(float(t))
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 900)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	get_root().add_child(vp)
	# The same path an arena has, so a prop that looks for the lake finds it.
	var world := Node3D.new()
	vp.add_child(world)
	var props := Node3D.new()
	props.name = "Props"
	world.add_child(props)
	var set := Node3D.new()
	set.name = "EmberSet"
	props.add_child(set)
	var lava := Node3D.new()
	lava.name = "Lava"
	set.add_child(lava)
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	sheet.mesh = pm
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.35, 0.06, 0.02)
	lm.emission_enabled = true
	lm.emission = Color(0.9, 0.22, 0.04)
	lm.emission_energy_multiplier = 0.8
	sheet.material_override = lm
	lava.add_child(sheet)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.33, 0.2, 0.27)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.55, 0.6)
	e.ambient_light_energy = 0.5
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_bloom = 0.1
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 40, 0)
	sun.light_color = Color(1.0, 0.75, 0.65)
	sun.light_energy = 0.8
	world.add_child(sun)
	var under := OmniLight3D.new()
	under.position = Vector3(2, 1.2, 3)
	under.light_color = Color(1, 0.45, 0.14)
	under.omni_range = 14
	under.light_energy = 2.0
	world.add_child(under)

	var prop := (load(a[0]) as PackedScene).instantiate() as Node3D
	prop.position = Vector3(0, top, 0)
	world.add_child(prop)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	var shots := [
		["cap", Vector3(3.6, top + 0.4, 4.4), Vector3(0, top - 0.9, 0)],
		["full", Vector3(7.5, top * 0.55, 10.5), Vector3(0, top * 0.45, 0)],
	]
	var start := Time.get_ticks_msec()
	for i in times.size():
		while (Time.get_ticks_msec() - start) / 1000.0 < float(times[i]):
			await process_frame
		for s in shots:
			cam.position = s[1]
			cam.look_at(s[2])
			await process_frame
			await process_frame
			vp.get_texture().get_image().save_png("%s_%s_%d.png" % [a[1], s[0], i])
	print("PROP LOOK SAVED ", a[1])
	quit()


func _stay_out_of_the_way() -> void:
	var w := get_root()
	w.set_flag(Window.FLAG_NO_FOCUS, true)
	w.set_flag(Window.FLAG_MOUSE_PASSTHROUGH, true)
	w.set_flag(Window.FLAG_BORDERLESS, true)
	w.size = Vector2i(32, 32)
	var primary := DisplayServer.get_primary_screen()
	for i in DisplayServer.get_screen_count():
		if i != primary:
			var r := DisplayServer.screen_get_usable_rect(i)
			w.position = r.end - Vector2i(32, 32)
			return
