extends SceneTree
## Puts back the leaf ornaments at a painted frame's four window corners (Nick,
## 2026-12-11: "it looks like the leaf is incomplete on each corner").
## cut_frame.gd cleared the window as a plain rectangle, and the frame's
## rounded inner corners and the leaves sitting in them reach further in than
## its BAND, so each was sliced off square. This copies the uncut painting's
## opaque pixels back, only within R px of each window corner.
##
##   godot --headless --script tools/cardlab/restore_corners.gd -- <uncut.png> <frame.png> <out.png> x y w h R
##
## <uncut.png> is the Meshy frame before the window was cut
## (design/concepts/cards/frame/frame_<hunter>.png); x y w h is the window
## rect (CardView.PAINTED_FRAMES "window"). Restored pixels within OUTLINE px
## of the uncut opening fade by how dark they are, the rule open_bevel.gd uses
## on the straight edges, so the dark line it took out does not come back round
## the curve; the restore starts BAND px outside the window so the leaf joins
## the rim with no see-through seam.

const BAND := 9
const OUTLINE := 4
const FADE := 30
const DARK := 0.52
const LIGHT := 0.70

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var src := Image.load_from_file(a[0])
	src.convert(Image.FORMAT_RGBA8)
	var img := Image.load_from_file(a[1])
	img.convert(Image.FORMAT_RGBA8)
	var r := Rect2i(int(a[3]), int(a[4]), int(a[5]), int(a[6]))
	var reach := int(a[7])
	var n := 0
	var corners := [r.position, Vector2i(r.end.x - 1, r.position.y),
		Vector2i(r.position.x, r.end.y - 1), r.end - Vector2i.ONE]
	for c in corners:
		var sx := 1 if c.x == r.position.x else -1
		var sy := 1 if c.y == r.position.y else -1
		for j in range(-BAND, reach):
			for i in range(-BAND, reach):
				var x: int = c.x + i * sx
				var y: int = c.y + j * sy
				var s := src.get_pixel(x, y)
				if s.a <= 0.0:
					continue
				if _near_opening(src, x, y):
					var luma := 0.2126 * s.r + 0.7152 * s.g + 0.0722 * s.b
					s.a *= clampf((luma - DARK) / (LIGHT - DARK), 0.0, 1.0)
				var d := img.get_pixel(x, y)
				# Ease into the cut frame over the last FADE px, or the end of the
				# restored patch shows as a step along the rim.
				s.a = lerpf(s.a, minf(s.a, d.a), smoothstep(float(reach - FADE), float(reach), float(maxi(i, j))))
				if s.a > d.a + 0.02:
					img.set_pixel(x, y, s)
					n += 1
	img.save_png(a[2])
	print("RESTORED %d px  -> %s" % [n, a[2]])
	quit()


func _near_opening(src: Image, x: int, y: int) -> bool:
	for dy in range(-OUTLINE, OUTLINE + 1):
		for dx in range(-OUTLINE, OUTLINE + 1):
			if dx * dx + dy * dy <= OUTLINE * OUTLINE and src.get_pixel(x + dx, y + dy).a < 0.5:
				return true
	return false
