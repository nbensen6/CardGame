extends SceneTree
## dehaze <in> <out> fog_hex y_full y_none strength
## Takes the fog back out of a layer's far-painted part, so bushes lifted from
## the background to stand in front of something read as near: each colour is
## pulled away from the fog colour, fully at row y_full, not at all by y_none.
func _init():
	var a = OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0]); im.convert(Image.FORMAT_RGBA8)
	var fog := Color(a[2]); var y0 := float(a[3]); var y1 := float(a[4]); var k := float(a[5])
	for y in im.get_height():
		var f := clampf((y1 - y) / (y1 - y0), 0.0, 1.0)
		f = f * f * (3.0 - 2.0 * f)
		var t := k * f
		if t <= 0.0: continue
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a <= 0.0: continue
			var r := Color(clampf((c.r - fog.r * t) / (1.0 - t), 0, 1), clampf((c.g - fog.g * t) / (1.0 - t), 0, 1), clampf((c.b - fog.b * t) / (1.0 - t), 0, 1), c.a)
			im.set_pixel(x, y, r)
	im.save_png(a[1]); quit()
