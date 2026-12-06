## Stand a generated model on y = 0 and centre it on x/z, the convention every
## cast/*.glb follows (feet on the ground, face toward +Z). Meshy's
## image-to-3d hands back a model centred on its bounding box instead.
##
##   godot --headless --path game --script res://tools/glb_ground.gd -- IN.glb OUT.glb
extends SceneTree

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(a[0], st) != OK:
		push_error("cannot read " + a[0])
		quit(1)
		return
	var root := doc.generate_scene(st)
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var b := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb() \
			if (mi as MeshInstance3D).is_inside_tree() else (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var shift := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	for c in root.get_children():
		(c as Node3D).position += shift
	print("shifted by ", shift, " from ", box)
	var out := GLTFDocument.new()
	var ost := GLTFState.new()
	out.append_from_scene(root, ost)
	if out.write_to_filesystem(ost, a[1]) != OK:
		push_error("cannot write " + a[1])
		quit(1)
		return
	quit()
