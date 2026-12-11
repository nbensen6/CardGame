extends SceneTree
## Turn the two Meshy fire paintings into the fireball's game textures.
##
##   godot --headless --path game --script res://tools/fire_vfx_prep.gd
##
## fire_core.png   the swirling fireball (Meshy removed its background); the
##                 stray specks it left in the corners are cut to nothing
##                 outside a soft circle.
## fire_flames.png rising flame tongues on black, made to tile both ways (each
##                 edge cross-faded with the half-shifted copy) so a shader can
##                 wrap it round a hunter and scroll it upward with no seam.
##                 Alpha is the flame's own brightness: black is see-through.
## fire_puff.png   a soft round patch of those flames, for flame particles.
const SRC := "res://../design/files/meshy/vfx/"
const OUT := "res://assets/fx/"
const SIZE := 512


func _init() -> void:
	var core := Image.load_from_file(ProjectSettings.globalize_path(SRC + "fireball_core/image_0.png"))
	core.convert(Image.FORMAT_RGBA8)
	core.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5 - SIZE * 0.5, y + 0.5 - SIZE * 0.5).length() / (SIZE * 0.5)
			var c := core.get_pixel(x, y)
			c.a *= 1.0 - smoothstep(0.88, 0.98, d)
			core.set_pixel(x, y, c)
	core.save_png(ProjectSettings.globalize_path(OUT + "fire_core.png"))

	var fl := Image.load_from_file(ProjectSettings.globalize_path(SRC + "fireball_flames/image_0.png"))
	fl.convert(Image.FORMAT_RGBA8)
	fl.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	var tiled := _tile(_tile(fl, true), false)
	for y in SIZE:
		for x in SIZE:
			var c := tiled.get_pixel(x, y)
			c.a = clampf(maxf(c.r, maxf(c.g, c.b)) * 1.15, 0.0, 1.0)
			tiled.set_pixel(x, y, c)
	tiled.save_png(ProjectSettings.globalize_path(OUT + "fire_flames.png"))

	# fire_puff.png: one patch of those tongues faded to a soft round edge,
	# for the flame particles (the swirl, used there, read as a chain of discs).
	var n := 128
	var puff := tiled.get_region(Rect2i(SIZE / 2 - n, SIZE / 2 - n, n * 2, n * 2))
	puff.resize(n, n, Image.INTERPOLATE_LANCZOS)
	for y in n:
		for x in n:
			var d := Vector2((x + 0.5) / n - 0.5, ((y + 0.5) / n - 0.5) * 0.85).length() * 2.0
			var c := puff.get_pixel(x, y)
			c.a *= pow(clampf(1.0 - d, 0.0, 1.0), 0.8)
			puff.set_pixel(x, y, c)
	puff.save_png(ProjectSettings.globalize_path(OUT + "fire_puff.png"))
	print("FIRE VFX written: fire_core.png, fire_flames.png, fire_puff.png")
	quit()


## Cross-fade an image with itself shifted by half, weighted toward the
## shifted copy near the edges, so opposite edges meet.
static func _tile(src: Image, horizontal: bool) -> Image:
	var n := src.get_width()
	var out := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var t := float(x if horizontal else y) / float(n - 1)
			var w := smoothstep(0.3, 0.5, absf(t - 0.5))
			var sx := (x + n / 2) % n if horizontal else x
			var sy := y if horizontal else (y + n / 2) % n
			out.set_pixel(x, y, src.get_pixel(x, y).lerp(src.get_pixel(sx, sy), w))
	return out
