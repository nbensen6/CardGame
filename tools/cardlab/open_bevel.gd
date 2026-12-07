extends SceneTree
## Opens a painted card frame's window past its dark inner bevel, with a soft
## edge (Nick, 2026-12-07: "look at the edges of the card there is black
## lines"). The Meshy frames shade the rim dark green for a few pixels before
## the opening; on a big inspected card that band reads as a black line, and
## its hard cut goes jagged when the card turns in 3D.
##
##   godot --headless --script tools/cardlab/open_bevel.gd -- <in.png> <out.png> x y w h
##
## x y w h is the window rect (CardView.PAINTED_FRAMES "window"). Within BAND px
## OUTSIDE it, dark rim pixels fade to clear by how dark they are; the light
## moulding stays. Inside the window only the outermost EDGE px are cleared: the
## cut left a dashed row of opaque pixels there. Ornaments that dip further in stay.
## CardView grows the art by ART_BLEED so it reaches under the wider opening.

const BAND := 9
const EDGE := 3
const DARK := 0.52    # luma at or below this: cleared
const LIGHT := 0.70   # luma at or above this: kept


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var img := Image.load_from_file(a[0])
	img.convert(Image.FORMAT_RGBA8)
	var r := Rect2i(int(a[2]), int(a[3]), int(a[4]), int(a[5]))
	var n := 0
	for y in range(r.position.y - BAND, r.end.y + BAND):
		for x in range(r.position.x - BAND, r.end.x + BAND):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if r.has_point(Vector2i(x, y)):
				var inset := mini(mini(x - r.position.x, r.end.x - 1 - x), mini(y - r.position.y, r.end.y - 1 - y))
				if inset < EDGE and img.get_pixel(x, y).a > 0.0:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
					n += 1
				continue
			var dx := maxi(r.position.x - x, x - (r.end.x - 1))
			var dy := maxi(r.position.y - y, y - (r.end.y - 1))
			var d := maxi(dx, dy)
			if d > BAND:
				continue
			var c := img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var luma := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			var keep := clampf((luma - DARK) / (LIGHT - DARK), 0.0, 1.0)
			# Once a light pixel is met going outward the rim has begun: the
			# outer part of the band fades the rule out so it cannot eat into
			# the moulding's own shading further out.
			keep = maxf(keep, float(d) / float(BAND) * 0.6)
			if keep < 1.0:
				img.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * keep))
				n += 1
	img.save_png(a[1])
	print("OPENED %d px  %s -> %s" % [n, a[0], a[1]])
	quit()
