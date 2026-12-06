extends SceneTree
## The HUD against its mockup (design/progress/hud-glass.md).
##
##   godot --headless --path game --script res://tools/hud_compare.gd -- mock=C:/m.png game=C:/g.png out=C:/dir
##
## Writes into `out`:
##   side.png     - the mockup left, the game right, full frames
##   regions.png  - each HUD region, mockup over game, zoomed 2x, labelled
## and prints a mean colour difference per region (0 = identical, 1 = opposite)
## as a rough number beside the eye's score; the eye's score is the one that
## counts.

## Each region in the 1280x720 basis. Keep in step with the table in
## design/progress/hud-glass.md.
const REGIONS := {
	"1 banner": Rect2i(372, 10, 536, 104),
	"2 attack": Rect2i(904, 16, 92, 72),
	"3 party": Rect2i(8, 8, 248, 126),
	"4 log-menu": Rect2i(1160, 8, 114, 58),
	"5 gauge": Rect2i(1192, 172, 78, 316),
	"6 hp-tag": Rect2i(510, 452, 110, 44),
	"7 energy": Rect2i(8, 570, 150, 130),
	"8 piles": Rect2i(152, 570, 136, 130),
	"9 switch": Rect2i(1076, 572, 196, 52),
	"10 end-turn": Rect2i(1076, 620, 196, 76),
}
const ZOOM := 2


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var i := String(a).find("=")
		if i > 0:
			args[String(a).substr(0, i)] = String(a).substr(i + 1)
	var mock := _load(String(args.get("mock", "")))
	var game := _load(String(args.get("game", "")))
	var out := String(args.get("out", "user://hud_compare"))
	if mock == null or game == null:
		printerr("COMPARE needs mock= and game= PNGs")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var side := Image.create(2560, 720, false, Image.FORMAT_RGBA8)
	side.blit_rect(mock, Rect2i(0, 0, 1280, 720), Vector2i.ZERO)
	side.blit_rect(game, Rect2i(0, 0, 1280, 720), Vector2i(1280, 0))
	side.save_png(out.path_join("side.png"))
	# Regions: two columns of pairs.
	var cells: Array = []
	for key in REGIONS:
		var r: Rect2i = REGIONS[key]
		var m := mock.get_region(r)
		var g := game.get_region(r)
		m.resize(r.size.x * ZOOM, r.size.y * ZOOM, Image.INTERPOLATE_NEAREST)
		g.resize(r.size.x * ZOOM, r.size.y * ZOOM, Image.INTERPOLATE_NEAREST)
		cells.append([key, m, g])
		print("REGION %-12s diff %.3f" % [key, _diff(mock, game, r)])
	var col_w := 0
	for c in cells:
		col_w = maxi(col_w, (c[1] as Image).get_width())
	var gap := 12
	var heights: Array = [0, 0]
	for i in cells.size():
		heights[i % 2] += (cells[i][1] as Image).get_height() * 2 + gap * 2
	var sheet := Image.create(col_w * 2 + gap * 3, maxi(heights[0], heights[1]) + gap,
		false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.07, 0.06, 0.08))
	var y := [gap, gap]
	for i in cells.size():
		var colx := gap + (i % 2) * (col_w + gap)
		var m: Image = cells[i][1]
		var g: Image = cells[i][2]
		sheet.blit_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i(colx, y[i % 2]))
		sheet.blit_rect(g, Rect2i(Vector2i.ZERO, g.get_size()), Vector2i(colx, y[i % 2] + m.get_height() + 2))
		# A thin marker between mockup (top) and game (bottom).
		sheet.fill_rect(Rect2i(colx, y[i % 2] + m.get_height(), m.get_width(), 2), Color(1, 0.55, 0.2))
		y[i % 2] += m.get_height() * 2 + gap * 2
	sheet.save_png(out.path_join("regions.png"))
	print("COMPARE wrote %s" % out)
	quit()


func _load(p: String) -> Image:
	if p == "" or not FileAccess.file_exists(p):
		return null
	var img := Image.load_from_file(p)
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	if img.get_size() != Vector2i(1280, 720):
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	return img


func _diff(a: Image, b: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			sum += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			n += 1
	return sum / maxf(1.0, float(n))
