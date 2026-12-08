extends SceneTree
## pond <l1> <stone> <out> s dx dy ytop yfull cx cy rx [mist_lum mist_sat]
## The far layer's bank and water, moved (scale s about the centre, then dx,dy),
## kept from row yfull down, and between ytop and yfull only where it is rock or
## moss (not mist). The stone layer is laid on top, so the stone, the water it
## stands in and the bank behind it are one layer and never part.
func _init():
	var a = OS.get_cmdline_user_args()
	var l1 := Image.load_from_file(a[0]); l1.convert(Image.FORMAT_RGBA8)
	var st := Image.load_from_file(a[1]); st.convert(Image.FORMAT_RGBA8)
	var s := float(a[3]); var dx := float(a[4]); var dy := float(a[5])
	var yt := float(a[6]); var yf := float(a[7])
	var big := l1.duplicate() as Image
	big.resize(int(620 * s), int(870 * s), Image.INTERPOLATE_LANCZOS)
	var mv := Image.create(620, 870, false, Image.FORMAT_RGBA8)
	mv.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(int(310 - 310 * s + dx), int(435 - 435 * s + dy)))
	# The bank: flood the mist in from the top of the band; whatever the flood
	# can't reach (rock and moss, inside their dark outlines) stays solid, so a
	# rock's light top is as opaque as its dark side.
	var ML := float(a[11]) if a.size() > 11 else 0.45
	var MS := float(a[12]) if a.size() > 12 else 0.22
	var mist := PackedByteArray(); mist.resize(620 * 870)
	var q := []
	for x in 620:
		for y in range(0, int(yt)):
			mist[y * 620 + x] = 1
		q.append(Vector2i(x, int(yt) - 1))
	while not q.is_empty():
		var p: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + d
			if n.x < 0 or n.x >= 620 or n.y < int(yt) or n.y >= int(yf): continue
			if mist[n.y * 620 + n.x] == 1: continue
			var c := mv.get_pixel(n.x, n.y)
			var lum := 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
			var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			var br := c.b - c.r
			# far stuff: grey mist; teal (blue at least red, not the pond's
			# bright blue) far bushes and ferns; pale washed-out leaves. The
			# bank's own grass is yellow-green (red well above blue) and saturated.
			var grey := lum > ML and sat < MS and br < 0.22 and br > -0.01
			var teal := br > -0.02 and br < 0.2 and c.g > c.r
			var pale := lum > 0.66 and sat < 0.3
			if grey or teal or pale:
				mist[n.y * 620 + n.x] = 1
				q.append(n)
	# Keep only what is joined to the water: lone specks and far leaves the
	# flood went round are not the bank.
	var keep := PackedByteArray(); keep.resize(620 * 870)
	var q2 := []
	for x in 620:
		var i0 := (int(yf) - 1) * 620 + x
		if mist[i0] == 0:
			keep[i0] = 1
			q2.append(Vector2i(x, int(yf) - 1))
	while not q2.is_empty():
		var p: Vector2i = q2.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + d
			if n.x < 0 or n.x >= 620 or n.y < int(yt) or n.y >= int(yf): continue
			var i := n.y * 620 + n.x
			if keep[i] == 1 or mist[i] == 1: continue
			keep[i] = 1
			q2.append(n)
	for y in range(int(yt), int(yf)):
		for x in 620:
			if keep[y * 620 + x] == 0:
				mist[y * 620 + x] = 1
	# A drawn line wins over all of that (Nick, 2026-12-07: "delete anything
	# above the stone line", traced in bank-line-mark.png -> bank_line.txt):
	# above it nothing, below it everything, solid.
	for arg in a:
		if String(arg).begins_with("line="):
			var rows := FileAccess.get_file_as_string(String(arg).substr(5)).split(" ", false)
			for x in 620:
				var top := float(rows[x])
				for y in 870:
					mist[y * 620 + x] = 1 if y < top else 0
	# soften the cut by a pixel: average the solid mask over 3x3
	for y in 870:
		for x in 620:
			var c := mv.get_pixel(x, y)
			var sum := 0.0
			for j in range(-1, 2):
				for i in range(-1, 2):
					var xx := clampi(x + i, 0, 619); var yy := clampi(y + j, 0, 869)
					sum += 1.0 - mist[yy * 620 + xx]
			c.a *= sum / 9.0
			mv.set_pixel(x, y, c)
	# ripples round the stone's foot, on the water under it
	if a.size() > 8:
		var cx := float(a[8]); var cy := float(a[9]); var rx := float(a[10])
		for r in [1.0, 1.35, 1.75]:
			var ax: float = rx * r; var ay: float = rx * r * 0.17
			for y in range(int(cy - ay - 3), int(cy + ay + 3)):
				for x in range(int(cx - ax - 3), int(cx + ax + 3)):
					if x < 0 or x >= 620 or y < 0 or y >= 870: continue
					var d: float = sqrt(pow((x - cx) / ax, 2.0) + pow((y - cy) / ay, 2.0))
					var g: float = clampf(1.0 - absf(d - 1.0) * ax / 2.2, 0.0, 1.0) * (0.55 / r)
					if y < cy: g *= 0.35
					var c := mv.get_pixel(x, y)
					if c.a > 0.5:
						mv.set_pixel(x, y, c.lerp(Color(0.92, 0.98, 1.0, c.a), g))
		# sink the stone: its last rows let the water show through
		for x in 620:
			var yb := -1
			for y in range(869, 0, -1):
				if st.get_pixel(x, y).a > 0.5:
					yb = y; break
			if yb < 0: continue
			for k in 10:
				var y := yb - k
				var c := st.get_pixel(x, y)
				c.a *= lerpf(0.15, 1.0, k / 10.0)
				st.set_pixel(x, y, c)
	mv.blend_rect(st, Rect2i(0, 0, 620, 870), Vector2i.ZERO)
	mv.save_png(a[2]); quit()
