## Four-side capture of one model, for judging an asset without Blender:
## front, right, back, three-quarter, on a neutral grey with plain light.
## Runs windowed (headless cannot render), but out of Nick's way (2026-12-06:
## "when you take screenshots please don't use my main monitor"): it draws
## into an offscreen SubViewport, shrinks its own window to a 32 px box with
## no focus and mouse passthrough, and parks that in the far corner of a
## screen that is not the primary one. game/override.cfg already opens it
## there; this keeps it there.
##
##   godot --path game --script res://tools/hunter_look.gd -- MODEL.glb OUT_PREFIX [pose_clip] [time]
##
## pose_clip: play that AnimationPlayer clip and hold it at `time` seconds,
## to see what the rig does to the mesh. Writes OUT_PREFIX_{front,side,back,34}.png.
extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	_stay_out_of_the_way()
	var vp := SubViewport.new()
	vp.size = Vector2i(768, 768)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	get_root().add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.56, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(a[0], st)
	var m := doc.generate_scene(st) as Node3D
	world.add_child(m)
	if a.size() > 2:
		for ap in m.find_children("*", "AnimationPlayer", true, false):
			(ap as AnimationPlayer).play(a[2])
			(ap as AnimationPlayer).seek(float(a[3]) if a.size() > 3 else 0.0, true)
			(ap as AnimationPlayer).pause()
	await process_frame
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	# A skinned mesh is drawn by its skeleton, so the mesh node's own
	# transform is not where it shows (Meshy's rig nests a centimetre mesh
	# under a scaled, turned Armature; the Blender frog rig does not). Frame
	# the bones instead, from the floor up, padded for the flesh round them.
	var skels := m.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		var sk := skels[0] as Skeleton3D
		var bb := AABB(sk.global_transform * sk.get_bone_global_pose(0).origin, Vector3.ZERO)
		for i in sk.get_bone_count():
			bb = bb.expand(sk.global_transform * sk.get_bone_global_pose(i).origin)
		var hgt := maxf(bb.end.y, 0.01)
		box = AABB(Vector3(bb.position.x, 0.0, bb.position.z), Vector3(bb.size.x, hgt, bb.size.z)).grow(hgt * 0.15)
	var c := box.get_center()
	var r := box.size.length() * 0.62
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	for view in [["front", 0.0], ["side", 90.0], ["back", 180.0], ["34", 35.0]]:
		var yaw := deg_to_rad(float(view[1]))
		var d := r / tan(deg_to_rad(cam.fov * 0.5))
		cam.position = c + Vector3(sin(yaw), 0.15, cos(yaw)).normalized() * d
		cam.look_at(c, Vector3.UP)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s_%s.png" % [a[1], view[0]])
	print("LOOK SAVED ", a[1])
	quit()


## The window itself shows nothing worth seeing: make it tiny, unfocusable,
## click-through, and put it in the bottom-right corner of the first screen
## that is not the primary one. Not an off-desktop position: Godot clamps
## that back onto the primary screen (LEARNINGS, screenshot.gd 2026-09-22).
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
			print("look window on screen %d (primary %d) at %s" % [i, primary, w.position])
			return
	print("look window: only one screen, left where override.cfg put it")
