extends SceneTree
## Load a scene the way the editor does, pack it again and save a copy, so a
## test can see what an editor save would keep.
##   godot --headless --path game --script res://tools/resave_check.gd -- res://arenas/cinder_jackal.tscn C:/out.tscn


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := args[0] if args.size() > 0 else "res://arenas/cinder_jackal.tscn"
	var out := args[1] if args.size() > 1 else "user://resave_check.tscn"
	var root := (load(src) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	var ps := PackedScene.new()
	print("pack ", ps.pack(root))
	print("save ", ResourceSaver.save(ps, out))
	root.free()
	quit()
