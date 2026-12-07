extends SceneTree
## full_art.gd -- <painting> <out> <scale> <top>
## The borderless composition of a painting: the whole picture drawn `scale`
## of the card's size with its top at `top` (fractions of 870), the rest of the
## 620 x 870 filled by mirroring the painting at its edges. A borderless card
## shows this lifted by CardView.BORDERLESS_LIFT, so the subject must sit above
## the rules text there.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var src := Image.load_from_file(a[0]); src.convert(Image.FORMAT_RGBA8)
	var s := float(a[2]); var top := float(a[3]) * 870.0
	var w := 620.0 * s; var h := 870.0 * s
	src.resize(int(round(w)), int(round(h)), Image.INTERPOLATE_LANCZOS)
	var sw := src.get_width(); var sh := src.get_height()
	var x0 := (620.0 - w) * 0.5
	var out := Image.create(620, 870, false, Image.FORMAT_RGBA8)
	for y in 870:
		for x in 620:
			var u := int(floor(x - x0)); var v := int(floor(y - top))
			u = _mirror(u, sw); v = _mirror(v, sh)
			out.set_pixel(x, y, src.get_pixel(u, v))
	out.save_png(a[1])
	quit()

func _mirror(i: int, n: int) -> int:
	var p := posmod(i, 2 * n)
	return p if p < n else 2 * n - 1 - p
