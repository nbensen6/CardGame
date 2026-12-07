extends SceneTree
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var sh := Image.load_from_file(a[0])
	var out := Image.create(310 * 3 + 20, 435 + 10 + 214, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.1, 0.1, 0.1))
	var k := 0
	for i in [0, 12, 23]:
		var cell := sh.get_region(Rect2i((i % 6) * 310, (i / 6) * 435, 310, 435))
		out.blit_rect(cell, Rect2i(0, 0, 310, 435), Vector2i(k * 320, 0))
		var bh := int(310 / 1.38)
		out.blit_rect(cell, Rect2i(0, (435 - bh) / 2, 310, bh), Vector2i(k * 320, 445))
		k += 1
	out.save_png(a[1])
	quit()
