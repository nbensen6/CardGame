extends SceneTree
## line_from_mark <marked.png> <out.txt> x_off y_off scale row0
## Nick's black line, drawn on a band view of a layer, as one row per layer
## column (620 numbers): layer x = (x - x_off) / scale, row = row0 + (y - y_off) / scale.
## Topmost near-black pixel per image column; gaps filled by interpolation.
func _init():
	var a = OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0]); im.convert(Image.FORMAT_RGBA8)
	var xo := float(a[2]); var yo := float(a[3]); var s := float(a[4]); var r0 := float(a[5])
	var rows := PackedFloat32Array(); rows.resize(620); rows.fill(-1.0)
	for lx in 620:
		var acc := 0.0; var n := 0
		for ix in range(int(xo + lx * s), int(xo + (lx + 1) * s)):
			if ix < 2 or ix >= im.get_width() - 2: continue
			for iy in range(int(yo) + 2, im.get_height() - 2):
				var c := im.get_pixel(ix, iy)
				if maxf(c.r, maxf(c.g, c.b)) < 0.16:
					acc += iy; n += 1; break
		if n > 0:
			rows[lx] = r0 + (acc / n + 1.0 - yo) / s   # +1: the line's middle, not its top edge
	# fill gaps
	var last := -1
	for x in 620:
		if rows[x] >= 0.0:
			if last >= 0 and x - last > 1:
				for k in range(last + 1, x):
					rows[k] = lerpf(rows[last], rows[x], float(k - last) / (x - last))
			elif last < 0:
				for k in x: rows[k] = rows[x]
			last = x
	for k in range(last + 1, 620): rows[k] = rows[last]
	var f := FileAccess.open(a[1], FileAccess.WRITE)
	var parts := []
	for x in 620: parts.append("%.1f" % rows[x])
	f.store_string(" ".join(parts)); f.close()
	print("LINE min ", Array(rows).min(), " max ", Array(rows).max())
	quit()
