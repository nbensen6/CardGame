extends SceneTree
## Small WebP copies of every card picture, for the standalone Card Lab
## (build.js --standalone), which has to carry its images inside one file so
## it opens on a phone with no server. Godot does the resizing because this
## machine has no Python.
##
##   godot --headless --script "G:/Co Op Game/tools/cardlab/thumbs.gd" -- <root> <out>
##
## Writes <out>/concept/<id>.webp, <out>/art/<id>.webp and <out>/icon/<name>.webp.

const WIDTH := 300


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var root: String = args[0] if args.size() > 0 else "G:/Co Op Game"
	var out: String = args[1] if args.size() > 1 else root + "/tools/cardlab/thumbs"
	var n := 0
	n += _shrink(root + "/design/concepts/cards/deck", out + "/concept", WIDTH)
	n += _shrink(root + "/game/assets/cardart", out + "/art", WIDTH)
	n += _shrink(root + "/game/assets/icons", out + "/icon", 128)
	print("THUMBS %d written to %s" % [n, out])
	quit()


func _shrink(src: String, dst: String, w: int) -> int:
	var d := DirAccess.open(src)
	if d == null:
		return 0
	DirAccess.make_dir_recursive_absolute(dst)
	var n := 0
	for f in d.get_files():
		if not f.ends_with(".png"):
			continue
		var img := Image.load_from_file(src + "/" + f)
		if img == null or img.is_empty():
			continue
		if img.get_width() > w:
			img.resize(w, int(round(float(img.get_height()) * w / img.get_width())), Image.INTERPOLATE_LANCZOS)
		img.save_webp(dst + "/" + f.get_basename() + ".webp", true, 0.8)
		n += 1
	return n
