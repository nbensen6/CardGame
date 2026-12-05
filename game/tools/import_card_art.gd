extends SceneTree
## Brings the card paintings from design/concepts/cards/deck/ into the game:
## each <id>.png is centre-cropped to the card's 62:87 shape and scaled to
## CardView.CARD_ART_SIZE (620x870), then saved as assets/cardart/<id>.png.
## Files that aren't a card (goblin_design) are skipped.
##   --headless --path game --script res://tools/import_card_art.gd [-- only=a,b]

const SRC := "res://../design/concepts/cards/deck/"
const DST := "res://assets/cardart/"
const SIZE := Vector2i(620, 870)
const SKIP := ["goblin_design"]

func _initialize() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	var src := ProjectSettings.globalize_path("res://") + "../design/concepts/cards/deck/"
	var n := 0
	for f in DirAccess.get_files_at(src):
		if not f.ends_with(".png"):
			continue
		var id := f.get_basename()
		if id in SKIP or (not only.is_empty() and not id in only):
			continue
		var img := Image.load_from_file(src + f)
		if img == null:
			push_error("could not read " + f)
			continue
		var want := float(SIZE.x) / SIZE.y
		var w := img.get_width()
		var h := img.get_height()
		var r := Rect2i(0, 0, w, h)
		if float(w) / h > want:
			r.size.x = int(round(h * want))
			r.position.x = (w - r.size.x) / 2
		else:
			r.size.y = int(round(w / want))
			r.position.y = (h - r.size.y) / 2
		var out := img.get_region(r)
		out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		out.save_png(ProjectSettings.globalize_path(DST) + id + ".png")
		n += 1
	print("imported %d card paintings" % n)
	quit()
