extends SceneTree
## Lists a baked arena ghost's pieces: name, marker, and position.
##   godot --headless --path game --script res://tools/ghost_list.gd -- cinder_jackal


func _init() -> void:
	var id := "cinder_jackal"
	for a in OS.get_cmdline_user_args():
		id = a
	var ps := load("res://arenas/%s_ghost.scn" % id) as PackedScene
	var g := ps.instantiate()
	for c in g.get_children():
		var line := "%s (%s)" % [c.name, c.get_class()]
		if c is Node3D:
			line += " at %s" % (c as Node3D).position
			line += " visible" if (c as Node3D).visible else " hidden"
		if c.has_meta("marker"):
			line += " marker=%s" % c.get_meta("marker")
		print(line)
	g.free()
	quit()
