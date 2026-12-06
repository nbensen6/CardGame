## Animation lab for a rigged beast: poses every clip frame by frame, the way
## the fight builds it (combat_3d.gd's graft_beast_clips: slowed, calmed,
## breathing, the walk home), and reports what a player would see go wrong.
##
## Windowed (it renders), so run it through the project's override.cfg like
## every agent run: second monitor, no focus.
##
##   Godot_v4.7.1-stable_win64_console.exe --path game --script res://tools/anim_lab.gd -- out=C:/lab
##   ... model=cinder_jackal_v3 raw   (raw: Meshy's clips untouched, for comparison)
##
## Out (in out=): <clip>_front.png and <clip>_side.png, contact sheets of the
## clip at even steps; report.txt with the numbers per clip:
##   - root drift: how far the hips end from where they started
##   - foot slide: a foot moving sideways while it is down on the ground
##   - floor: the lowest a foot goes against its rest height (sinking / floating)
##   - loop seam: the pose jump from a looping clip's last frame to its first
##   - hand-offs: the pose jump between clips at each crossfade the fight plays
##   - the blow: when the striking hand is furthest forward vs the clip's "hit"
##   - rigid head: the snout moving against the head
##   - jitter: frame-to-frame direction flips on a bone (shake, not motion)
extends SceneTree

const FIGHT := "res://views/combat_3d.gd"
const TILE := 256
const COLS := 8
const STEPS := 24

var _out := "user://anim_lab"
var _model := "cinder_jackal_v3"
var _raw := false
var _lines: PackedStringArray = []


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
		elif a.begins_with("model="):
			_model = a.substr(6)
		elif a == "raw":
			_raw = true
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _say(s: String) -> void:
	print(s)
	_lines.append(s)


func _run() -> void:
	root.size = Vector2i(TILE, TILE)
	var fight: GDScript = load(FIGHT)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.15, 0.18)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var scene: PackedScene = load(String(fight.CAST) + _model + ".glb")
	var beast := scene.instantiate() as Node3D
	world.add_child(beast)
	var anim: AnimationPlayer = fight._find_anim(beast)
	var skel := beast.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var table: Dictionary = (fight.BEAST_CLIPS as Dictionary).get(_model, {})
	var clips: Array = []
	if _raw:
		for n in anim.get_animation_list():
			clips.append(String(n))
	else:
		fight.graft_beast_clips(anim, table)
		for n in table:
			clips.append(String(n))
	_say("model %s  (%s)  bones %d  clips %s" % [_model, "raw Meshy clips" if _raw else "as the fight builds them", skel.get_bone_count(), clips])

	# Frame the rest pose by its bones (a skinned mesh reports its bind-space
	# box, which can be a hundredth of the real size), padded for the body.
	var box := AABB(skel.global_transform * skel.get_bone_global_rest(0).origin, Vector3.ZERO)
	for bi in skel.get_bone_count():
		box = box.expand(skel.global_transform * skel.get_bone_global_rest(bi).origin)
	box = box.grow(box.size.y * 0.25)
	_say("rest bounds  pos %v  size %v" % [box.position, box.size])
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	var c := box.get_center()
	var dist := box.size.length() * 1.5

	var bones := {}
	for name in ["Hips", "LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftHand", "RightHand", "Head", "headfront", "head_end", "Spine02", "neck"]:
		var i := skel.find_bone(name)
		if i >= 0:
			bones[name] = i
	var rest_feet_y := {}
	for f in ["LeftFoot", "RightFoot"]:
		if bones.has(f):
			rest_feet_y[f] = (skel.global_transform * skel.get_bone_global_rest(bones[f]).origin).y

	var first_pose := {}
	var last_pose := {}
	for clip in clips:
		if not anim.has_animation(clip):
			_say("\n[%s] missing" % clip)
			continue
		var a := anim.get_animation(clip)
		_say("\n[%s]  length %.2fs  loop %s  tracks %d" % [clip, a.length, a.loop_mode != Animation.LOOP_NONE, a.get_track_count()])
		# Sample densely for numbers, sparsely for pictures.
		var n := maxi(int(a.length * 60.0), 2)
		var track := {}
		for b in bones:
			track[b] = []
		var poses: Array = []
		var yaws: Array = []
		var chest: Array = []
		anim.play(clip, 0.0)
		for k in n + 1:
			var t := a.length * float(k) / float(n)
			anim.seek(t, true)
			anim.advance(0.0)
			for b in bones:
				(track[b] as Array).append(skel.global_transform * skel.get_bone_global_pose(bones[b]).origin)
			if bones.has("Hips"):
				yaws.append(rad_to_deg((skel.global_transform.basis * skel.get_bone_global_pose(bones["Hips"]).basis).get_euler().y))
			if bones.has("Spine02"):
				chest.append(rad_to_deg((skel.global_transform.basis * skel.get_bone_global_pose(bones["Spine02"]).basis).get_euler().y))
			if k == 0 or k == n:
				var p: Array = []
				for bi in skel.get_bone_count():
					p.append(skel.global_transform * skel.get_bone_global_pose(bi).origin)
				poses.append(p)
		first_pose[clip] = poses[0]
		last_pose[clip] = poses[poses.size() - 1]
		_measure(clip, a, track, rest_feet_y, table.get(clip, {}), n)
		if not yaws.is_empty():
			var y0: float = yaws[0]
			var off := 0.0
			for y in yaws:
				off = maxf(off, absf(wrapf(float(y), -180.0, 180.0)))
			var coff := 0.0
			for y in chest:
				coff = maxf(coff, absf(wrapf(float(y), -180.0, 180.0)))
			_say("  facing: hips turned %.0f deg at the start, up to %.0f deg off front; chest up to %.0f deg" % [wrapf(y0, -180.0, 180.0), off, coff])
		if a.loop_mode != Animation.LOOP_NONE:
			_say("  loop seam: %.3f m max bone jump last->first" % _pose_gap(poses[1], poses[0]))
		# Contact sheets, front then side.
		for view in ["front", "side"]:
			var dir := Vector3(0, 0.15, 1).normalized() if view == "front" else Vector3(1, 0.15, 0).normalized()
			cam.position = c + dir * dist
			cam.look_at(c, Vector3.UP)
			var sheet := Image.create(TILE * COLS, TILE * int(ceil(float(STEPS) / COLS)), false, Image.FORMAT_RGB8)
			for s in STEPS:
				var t := a.length * float(s) / float(STEPS - 1)
				anim.seek(t, true)
				anim.advance(0.0)
				await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.resize(TILE, TILE)
				sheet.blit_rect(img, Rect2i(0, 0, TILE, TILE), Vector2i((s % COLS) * TILE, (s / COLS) * TILE))
			sheet.save_png(_out.path_join("%s_%s.png" % [clip, view]))

	# The hand-offs the fight actually plays (BEAST_CLIP_BLEND crossfades them,
	# but a big gap still reads as a lurch through the blend).
	_say("\n[hand-offs]  max bone gap, m (crossfade %.2fs)" % float(fight.BEAST_CLIP_BLEND))
	for pair in [["idle", "attack"], ["attack", "idle"], ["idle", "slam"], ["slam", "idle"], ["idle", "taunt"], ["taunt", "idle"], ["idle", "guard"], ["guard", "idle"], ["idle", "flinch"], ["flinch", "idle"], ["idle", "hit"], ["hit", "recover"], ["recover", "idle"], ["idle", "death"]]:
		if last_pose.has(pair[0]) and first_pose.has(pair[1]):
			var from_pose: Array = last_pose[pair[0]] if pair[0] != "idle" else first_pose["idle"]
			var bl: float = fight.beast_blend(pair[0], pair[1]) if (fight as GDScript).has_method("beast_blend") else float(fight.BEAST_CLIP_BLEND)
			var gap := _pose_gap(from_pose, first_pose[pair[1]])
			_say("  %-8s -> %-8s %.3f m over %.2fs blend  (%.1f m/s)" % [pair[0], pair[1], gap, bl, gap / maxf(bl, 0.01)])
	var f := FileAccess.open(_out.path_join("report.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines))
	f.close()
	quit()


func _pose_gap(a: Array, b: Array) -> float:
	var worst := 0.0
	for i in mini(a.size(), b.size()):
		worst = maxf(worst, (a[i] as Vector3).distance_to(b[i] as Vector3))
	return worst


func _measure(clip: String, a: Animation, track: Dictionary, rest_feet_y: Dictionary, spec: Dictionary, n: int) -> void:
	var dt := a.length / float(n)
	if track.has("Hips"):
		var h: Array = track["Hips"]
		var d: Vector3 = h[h.size() - 1] - h[0]
		var far := 0.0
		for p in h:
			far = maxf(far, Vector2((p as Vector3).x - h[0].x, (p as Vector3).z - h[0].z).length())
		_say("  root: hips end %.3f m from start (dx %.3f dy %.3f dz %.3f), wander up to %.3f m" % [d.length(), d.x, d.y, d.z, far])
	for foot in ["LeftFoot", "RightFoot"]:
		if not track.has(foot):
			continue
		var fp: Array = track[foot]
		var lo := INF
		var hi := -INF
		for p in fp:
			lo = minf(lo, (p as Vector3).y)
			hi = maxf(hi, (p as Vector3).y)
		# "Down": within 2 cm of its lowest. Slide = sideways travel while down.
		var slide := 0.0
		var down_frames := 0
		for k in range(1, fp.size()):
			var p: Vector3 = fp[k]
			var q: Vector3 = fp[k - 1]
			if p.y < lo + 0.02 and q.y < lo + 0.02:
				slide += Vector2(p.x - q.x, p.z - q.z).length()
				down_frames += 1
		var rest_y: float = rest_feet_y.get(foot, lo)
		_say("  %s: lift %.3f m, lowest %+.3f m vs rest, slides %.3f m over %.2fs planted" % [foot, hi - lo, lo - rest_y, slide, down_frames * dt])
	if track.has("Head") and track.has("headfront"):
		var hd: Array = track["Head"]
		var sn: Array = track["headfront"]
		var g0 := (sn[0] as Vector3).distance_to(hd[0] as Vector3)
		var worst := 0.0
		for k in hd.size():
			worst = maxf(worst, absf((sn[k] as Vector3).distance_to(hd[k] as Vector3) - g0))
		_say("  rigid head: snout-to-head distance changes by up to %.3f m" % worst)
	# The striking hand: furthest toward the camera (+z) and when.
	for hand in ["RightHand", "LeftHand"]:
		if not track.has(hand):
			continue
		var hp: Array = track[hand]
		var best := -INF
		var at := 0
		for k in hp.size():
			if (hp[k] as Vector3).z > best:
				best = (hp[k] as Vector3).z
				at = k
		var note := ""
		if a.has_meta("hit") and spec.has("hit"):
			note = "   (the fight lands the blow at %.2f)" % float(a.get_meta("hit"))
		_say("  %s furthest forward at %.2f of the clip (%.2fs), z %.2f%s" % [hand, float(at) / float(n), at * dt, best, note])
	for hand in ["RightHand", "LeftHand"]:
		if not track.has(hand):
			continue
		var hp2: Array = track[hand]
		var low := INF
		var at2 := 0
		for k in hp2.size():
			if (hp2[k] as Vector3).y < low:
				low = (hp2[k] as Vector3).y
				at2 = k
		_say("  %s lowest at %.2f of the clip, y %.2f" % [hand, float(at2) / float(n), low])
	# Jitter: a bone whose velocity flips direction frame to frame.
	var shaky: PackedStringArray = []
	for b in track:
		var p: Array = track[b]
		var flips := 0
		for k in range(2, p.size()):
			var v1: Vector3 = (p[k - 1] as Vector3) - (p[k - 2] as Vector3)
			var v2: Vector3 = (p[k] as Vector3) - (p[k - 1] as Vector3)
			if v1.length() > 0.002 and v2.length() > 0.002 and v1.dot(v2) < -0.5 * v1.length() * v2.length():
				flips += 1
		if flips > 2:
			shaky.append("%s %d" % [b, flips])
	if not shaky.is_empty():
		_say("  jitter (direction reversals between 60 fps samples): " + ", ".join(shaky))
