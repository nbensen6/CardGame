extends SceneTree
## Scratch layer tool. Args after --:
##   key <in> <out> [clear_below_frac] [yellow|-] [contain]   magenta -> alpha (global, with despill), fit 620x870
##   stack <out> <flat> <l1> <l2> ...    composite the layers; out = [flat | stack | diff]
##   cut <in> <out> y n                 waterline: clear below row y, soft over n rows
##   move <in> <out> dx dy scale         shift/scale an RGBA layer about its centre (pixels at 620x870)
##   pool <obj> <src> <out> x0 y0 x1 y1 n   a soft patch of src (the water) slid under obj
func fit(im: Image) -> Image:
	var h := im.get_height(); var w := int(round(h * 620.0 / 870.0))
	im = im.get_region(Rect2i((im.get_width() - w) / 2, 0, w, h))
	im.resize(620, 870, Image.INTERPOLATE_LANCZOS)
	return im
## Fit inside 620x870 without cropping, transparent where it does not reach.
func contain(im: Image) -> Image:
	var k := minf(620.0 / im.get_width(), 870.0 / im.get_height())
	var w := int(round(im.get_width() * k)); var h := int(round(im.get_height() * k))
	im.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var out := Image.create(620, 870, false, Image.FORMAT_RGBA8)
	out.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((620 - w) / 2, (870 - h) / 2))
	return out

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "key":
		var im := Image.load_from_file(a[1]); im.convert(Image.FORMAT_RGBA8)
		var W := im.get_width(); var H := im.get_height()
		var cut := int(H * float(a[3])) if a.size() > 3 else H
		var key := Vector3(1, 0, 1)
		for y in H:
			for x in W:
				if y >= cut:
					im.set_pixel(x, y, Color(0, 0, 0, 0)); continue
				var c := im.get_pixel(x, y)
				# How much magenta is mixed in: magenta has r=b=1, g=0, and nothing in
				# the art has red AND blue well above green. Unmix it as a blend.
				var m := minf(c.r, c.b) - c.g
				var t := 1.0 - clampf((m - 0.03) / 0.67, 0.0, 1.0)
				if t <= 0.02:
					im.set_pixel(x, y, Color(0, 0, 0, 0)); continue
				if t < 1.0:
					var v := (Vector3(c.r, c.g, c.b) - key * (1.0 - t)) / t
					c = Color(clampf(v.x, 0, 1), clampf(v.y, 0, 1), clampf(v.z, 0, 1), t)
				if a.size() > 4 and a[4] == "yellow":
					c.r = minf(c.r, c.g + 0.06); c.b = minf(c.b, c.g)
				im.set_pixel(x, y, c)
		if a.size() > 5 and a[5] == "contain":
			contain(im).save_png(a[2])
		else:
			fit(im).save_png(a[2])
	elif a[0] == "move":
		var im := Image.load_from_file(a[1]); im.convert(Image.FORMAT_RGBA8)
		var dx := float(a[3]); var dy := float(a[4]); var s := float(a[5])
		var big := im.duplicate() as Image
		big.resize(int(620 * s), int(870 * s), Image.INTERPOLATE_LANCZOS)
		var out := Image.create(620, 870, false, Image.FORMAT_RGBA8)
		out.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(int(310 - 310 * s + dx), int(435 - 435 * s + dy)))
		out.save_png(a[2])
	elif a[0] == "fade":
		# fade alpha to 0 over the last n pixels before column x1 (right side)
		var im := Image.load_from_file(a[1]); im.convert(Image.FORMAT_RGBA8)
		var x1 := int(a[3]); var n := int(a[4])
		for y in 870:
			for x in range(maxi(0, x1 - n), 620):
				var c := im.get_pixel(x, y)
				c.a *= clampf(float(x1 - x) / n, 0.0, 1.0)
				im.set_pixel(x, y, c)
		im.save_png(a[2])
	elif a[0] == "cut":
		# a waterline: clear everything below row y, softened over n rows above it
		var im := Image.load_from_file(a[1]); im.convert(Image.FORMAT_RGBA8)
		var y0 := int(a[3]); var n := int(a[4])
		for y in range(maxi(0, y0 - n), 870):
			for x in 620:
				var c := im.get_pixel(x, y)
				c.a *= clampf(float(y0 - y) / n, 0.0, 1.0)
				im.set_pixel(x, y, c)
		im.save_png(a[2])
	elif a[0] == "pool":
		# A patch of the far layer's water slid under an object, so the object
		# sits in water at its own depth instead of floating over the far pond.
		#   pool <obj> <src> <out> x0 y0 x1 y1 n   (soft over n px on every side)
		var ob := Image.load_from_file(a[1]); ob.convert(Image.FORMAT_RGBA8)
		var src := Image.load_from_file(a[2]); src.convert(Image.FORMAT_RGBA8)
		var x0 := int(a[4]); var y0 := int(a[5]); var x1 := int(a[6]); var y1 := int(a[7])
		var n := float(a[8])
		for y in range(maxi(0, y0), mini(870, y1)):
			for x in range(maxi(0, x0), mini(620, x1)):
				var e := minf(minf(x - x0, x1 - 1 - x), minf(y - y0, y1 - 1 - y))
				var w := clampf(e / n, 0.0, 1.0)
				w = w * w * (3.0 - 2.0 * w)
				var s := src.get_pixel(x, y)
				# water only: the pond is blue well above red; rocks, moss and mist are not
				var sa := s.a * w * clampf((s.b - s.r - 0.12) / 0.15, 0.0, 1.0)
				var o := ob.get_pixel(x, y)
				var a2 := o.a + sa * (1.0 - o.a)
				if a2 <= 0.0:
					continue
				var k := sa * (1.0 - o.a)
				ob.set_pixel(x, y, Color((o.r * o.a + s.r * k) / a2, (o.g * o.a + s.g * k) / a2, (o.b * o.a + s.b * k) / a2, a2))
		ob.save_png(a[3])
	elif a[0] == "stack":
		var flat := Image.load_from_file(a[2]); flat.convert(Image.FORMAT_RGBA8)
		var acc := Image.load_from_file(a[3]); acc.convert(Image.FORMAT_RGBA8)
		for i in range(4, a.size()):
			var l := Image.load_from_file(a[i]); l.convert(Image.FORMAT_RGBA8)
			acc.blend_rect(l, Rect2i(0, 0, 620, 870), Vector2i.ZERO)
		var out := Image.create(620 * 3 + 20, 870, false, Image.FORMAT_RGBA8)
		out.fill(Color(0.1, 0.1, 0.1))
		out.blit_rect(flat, Rect2i(0, 0, 620, 870), Vector2i.ZERO)
		out.blit_rect(acc, Rect2i(0, 0, 620, 870), Vector2i(630, 0))
		# ghost: flat at 50% over the stack, to see misalignment
		var g := acc.duplicate() as Image
		for y in 870:
			for x in 620:
				g.set_pixel(x, y, acc.get_pixel(x, y).lerp(flat.get_pixel(x, y), 0.5))
		out.blit_rect(g, Rect2i(0, 0, 620, 870), Vector2i(1260, 0))
		out.save_png(a[1])
	quit()
