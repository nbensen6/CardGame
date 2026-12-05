extends SceneTree
## Renders a model alone in plain light from four sides into one sheet.
##   --path game --script res://tools/_model_look.gd -- model=res://... out=C:/x.png [anim=Idle] [t=1.0]

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var size := Vector2i(800, 1000)
	var model := (load(args["model"]) as PackedScene).instantiate() as Node3D
	var sheet := Image.create(size.x * 4, size.y, false, Image.FORMAT_RGBA8)
	var i := 0
	for yaw in [0.0, 40.0, 90.0, 180.0]:
		var vp := SubViewport.new()
		vp.size = size
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var m := model.duplicate() as Node3D
		vp.add_child(m)
		m.rotation_degrees.y = yaw
		var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0] if not m.find_children("*", "AnimationPlayer", true, false).is_empty() else null
		if ap != null:
			var want := String(args.get("anim", "Idle"))
			for n in ap.get_animation_list():
				if want in String(n):
					ap.play(n)
					ap.seek(float(args.get("t", "1.0")), true)
					ap.pause()
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.32, 0.33, 0.36)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.6, 0.6, 0.65)
		env.ambient_light_energy = 0.8
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 30, 0)
		sun.light_energy = 1.6
		vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-15, -150, 0)
		fill.light_energy = 0.6
		vp.add_child(fill)
		await process_frame
		var hgt := float(args.get("h", "2.5"))
		var cam := Camera3D.new()
		cam.fov = 30.0
		vp.add_child(cam)
		var c := Vector3(0, hgt * 0.5, 0)
		cam.position = c + Vector3(0, hgt * 0.1, hgt * 2.3)
		cam.look_at(c)
		for f in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * i, 0))
		i += 1
		vp.queue_free()
	sheet.save_png(String(args["out"]))
	print("LOOK SAVED ", args["out"])
	quit()
