extends SceneTree
## Turns a painted Meshy card frame into the game's frame image: the art window
## made fully clear so the card's painting shows through it cleanly.
##
##   godot --headless --script "G:/Co Op Game/tools/cardlab/cut_frame.gd" -- <in.png> <out.png> x0 y0 x1 y1
##
## x0..x1, y0..y1 is the window's inner edge (where the painted rim turns
## opaque). Meshy leaves faint smudges where the "flat magenta" window was:
## everything more than BAND px inside the edge is cleared outright; in the
## band next to the rim only the semi-transparent smudge is cleared, so the
## rim's own ornaments that dip into the window (leaf, diamond) stay.

const BAND := 16


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var img := Image.load_from_file(a[0])
	img.convert(Image.FORMAT_RGBA8)
	var x0 := int(a[2])
	var y0 := int(a[3])
	var x1 := int(a[4])
	var y1 := int(a[5])
	var clear := Color(0, 0, 0, 0)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var inner := x > x0 + BAND and x < x1 - BAND and y > y0 + BAND and y < y1 - BAND
			if inner or img.get_pixel(x, y).a < 0.97:
				img.set_pixel(x, y, clear)
	img.save_png(a[1])
	print("CUT %s -> %s" % [a[0], a[1]])
	quit()
