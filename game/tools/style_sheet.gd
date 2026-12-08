extends SceneTree
## Composes design/art/style-sheet/style-sheet.png (design/guide/style-sheet.md):
## the jackal as anchor, the rules that never change, one recoloured mock per
## level. Windowed, so check game/override.cfg exists first:
##   godot --path game --script res://tools/style_sheet.gd -- ../design/art/style-sheet/anchor-jackal.webp ../design/art/style-sheet/style-sheet.png

const LEVELS := [
	# name, biome, base material, base tint, energy, sky top, sky horizon
	["Ember", "quarry_ember", "basalt", Color(0.36, 0.34, 0.37), Color(1.0, 0.45, 0.1), Color(0.055, 0.045, 0.055), Color(0.30, 0.15, 0.12)],
	["Crag", "crag", "slate", Color(0.40, 0.44, 0.52), Color(0.62, 0.86, 1.0), Color(0.34, 0.44, 0.62), Color(0.70, 0.71, 0.68)],
	["Quarry", "quarry", "sandstone", Color(0.58, 0.48, 0.36), Color(1.0, 0.74, 0.22), Color(0.44, 0.50, 0.62), Color(0.82, 0.72, 0.55)],
	["Forest", "forest", "mossy bark-stone", Color(0.38, 0.42, 0.30), Color(0.55, 1.0, 0.35), Color(0.26, 0.40, 0.30), Color(0.62, 0.70, 0.48)],
	["Marsh", "marsh", "peat and mud-stone", Color(0.40, 0.38, 0.28), Color(0.85, 1.0, 0.2), Color(0.40, 0.46, 0.40), Color(0.70, 0.70, 0.52)],
	["Ice", "ice", "glacier stone", Color(0.62, 0.70, 0.80), Color(0.3, 0.9, 1.0), Color(0.42, 0.58, 0.78), Color(0.86, 0.91, 0.96)],
	["Ruin", "ruin", "carved sandstone", Color(0.55, 0.50, 0.42), Color(1.0, 0.82, 0.32), Color(0.38, 0.42, 0.52), Color(0.78, 0.70, 0.58)],
	["Drowned", "drowned", "barnacled sea-stone", Color(0.32, 0.42, 0.44), Color(0.2, 1.0, 0.82), Color(0.16, 0.34, 0.42), Color(0.40, 0.62, 0.64)],
	["Rift", "rift", "void obsidian", Color(0.30, 0.26, 0.38), Color(0.85, 0.35, 1.0), Color(0.22, 0.18, 0.36), Color(0.58, 0.42, 0.68)],
]

const SAME := [
	["Chunky, heroic build", "Oversized shoulders, forearms, hands and feet; small head; simplified anatomy. Readable as one shape at fight distance."],
	["Big smooth plates", "Forms are a few large stone-like masses with soft bevels. No fine detail, no surface noise, nothing smaller than a fist reads."],
	["Matte, hand-painted", "Soft painted value gradients inside each plate. No photo texture, no grit, no gloss on the body."],
	["One base, one energy", "A muted mid-dark body (value 25-45 %, saturation under 20 %) and a single glowing energy colour. The energy is the brightest thing in frame."],
	["Energy in a crack network", "Branching fissures, never stripes or spots: a hub on the chest, one charged limb, glowing eyes. Most of the body stays dark."],
	["A silhouette breaker", "One crest of dark shards (spikes, horns, fins, crystals) along the back or head."],
	["Same finish in engine", "Every beast wears the painted finish (beast_painted) with its outline in the level's energy colour; props share the plates and cracks at a third of the glow."],
	["Hunters never recolour", "Frog and Goblin keep their own bright colours in every level, so they always pop against it."],
]

const CHANGES := [
	["Base material", "basalt, slate, moss-stone, ice, sea-stone, obsidian..."],
	["Energy colour", "lava orange, frost cyan, spore green, rift violet..."],
	["Light and sky", "combat_3d BIOME: key, ambient, fog, sky. Costs no rebuild."],
	["Shard material", "the crest is the level's own: obsidian, ice, coral, crystal"],
	["Particles", "embers, snow, spores, bubbles, motes"],
]

var _hero: Image


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	_hero = Image.load_from_file(a[0])
	_hero.convert(Image.FORMAT_RGBA8)
	var out: String = a[1]
	var size := Vector2i(2400, 1560)
	get_root().size = Vector2i(64, 64)
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	get_root().add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.085, 0.1)
	bg.size = size
	vp.add_child(bg)
	_label(vp, "ASSET STYLE SHEET", Vector2(48, 30), 54, Color(1, 0.78, 0.5))
	_label(vp, "One way of making things; a new place each level.   Anchor: The Cinder Jackal, in game, 2026-12-07.", Vector2(52, 100), 24, Color(0.78, 0.74, 0.8))
	# Hero.
	var tr := TextureRect.new()
	var hero := _hero.get_region(Rect2i(0, 34, _hero.get_width(), _hero.get_height() - 34))
	hero.resize(int(hero.get_width() * 1.0), hero.get_height())
	tr.texture = ImageTexture.create_from_image(hero)
	tr.position = Vector2(48, 150)
	tr.size = Vector2(715, 765)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	vp.add_child(tr)
	_label(vp, "THE ANCHOR: every new asset is judged against this", Vector2(52, 922), 20, Color(1, 0.6, 0.3))
	# Rules that stay.
	var x := 810.0
	_label(vp, "STAYS THE SAME: every asset, every level", Vector2(x, 150), 30, Color(1, 0.78, 0.5))
	var y := 200.0
	var i := 1
	for r in SAME:
		_label(vp, "%d  %s" % [i, r[0]], Vector2(x, y), 24, Color(1, 1, 1))
		_label(vp, r[1], Vector2(x + 34, y + 32), 18, Color(0.72, 0.7, 0.75), 770)
		y += 98.0
		i += 1
	# What changes.
	var x2 := 1650.0
	_label(vp, "CHANGES PER LEVEL", Vector2(x2, 150), 30, Color(0.55, 0.85, 1.0))
	y = 200.0
	for r in CHANGES:
		_label(vp, r[0], Vector2(x2, y), 24, Color(1, 1, 1))
		_label(vp, r[1], Vector2(x2 + 4, y + 32), 18, Color(0.72, 0.7, 0.75), 680)
		y += 92.0
	_label(vp, "Below: the same jackal recoloured per level. A mock-up of the rule, not a render: a real beast for a level is a new creature built the same way.", Vector2(x2, y + 20), 18, Color(0.95, 0.85, 0.6), 640)
	# Level row.
	var ty := 1000.0
	var tw := 252.0
	var crop := _hero.get_region(Rect2i(250, 40, 465, 600))
	crop.resize(252, 325, Image.INTERPOLATE_LANCZOS)
	for li in LEVELS.size():
		var L: Array = LEVELS[li]
		var tx := 48.0 + li * (tw + 6.0)
		var img := crop.duplicate() as Image
		if li > 0:
			_recolour(img, L)
		var t := TextureRect.new()
		t.texture = ImageTexture.create_from_image(img)
		t.position = Vector2(tx, ty)
		vp.add_child(t)
		_label(vp, L[0], Vector2(tx + 4, ty + 334), 26, L[4])
		_label(vp, L[2], Vector2(tx + 4, ty + 370), 17, Color(0.75, 0.72, 0.78))
		var sw := [L[3], L[4], L[5], L[6]]
		for k in sw.size():
			var c := ColorRect.new()
			c.color = sw[k]
			c.position = Vector2(tx + 4 + k * 46, ty + 400)
			c.size = Vector2(40, 40)
			vp.add_child(c)
		_label(vp, "base  energy  sky", Vector2(tx + 4, ty + 446), 14, Color(0.6, 0.58, 0.64))
		_label(vp, "BIOME \"%s\"" % L[1], Vector2(tx + 4, ty + 466), 14, Color(0.6, 0.58, 0.64))
	for _f in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	print("WROTE ", out)
	quit()


func _label(p: Node, text: String, at: Vector2, size: int, col: Color, wrap := 0) -> void:
	var l := Label.new()
	if wrap > 0:
		# Wrap by hand: autowrap on a free-floating Label grew it instead.
		var n := int(wrap / (size * 0.5))
		var lines: Array = []
		var cur := ""
		for w in text.split(" "):
			if cur.length() + w.length() + 1 > n and cur != "":
				lines.append(cur)
				cur = w
			else:
				cur = w if cur == "" else cur + " " + w
		lines.append(cur)
		for i in lines.size():
			_label(p, lines[i], at + Vector2(0, i * size * 1.45), size, col)
		return
	l.text = text
	l.position = at
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap > 0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	if wrap > 0:
		l.custom_minimum_size = Vector2(wrap, 0)
		l.size = Vector2(wrap, 0)


## The jackal's lava to this level's energy, its stone to this level's base,
## the dusk behind it to this level's sky. The frog is left alone.
func _recolour(img: Image, L: Array) -> void:
	var base: Color = L[3]
	var energy: Color = L[4]
	var top: Color = L[5]
	var hor: Color = L[6]
	var h := img.get_height()
	for y in h:
		var sky := top.lerp(hor, float(y) / h)
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var hue := c.h
			var s := c.s
			var v := c.v
			var lum := c.get_luminance()
			var frog := hue > 0.18 and hue < 0.42 and s > 0.4
			if frog:
				continue
			var hot := s > 0.45 and v > 0.42 and (hue < 0.14 or hue > 0.97)
			var out: Color
			if hot:
				out = Color.from_hsv(energy.h, clampf(s * energy.s + 0.1 * (1.0 - v), 0.0, 1.0), v)
				# The white-hot cores stay near white.
				out = out.lerp(Color(1, 1, 1), clampf((lum - 0.8) * 2.0, 0.0, 0.6))
			elif hue > 0.75 and hue < 0.98 and s > 0.15 and v > 0.3:
				# The dusk behind: the level's sky, keeping its light and shade.
				out = sky * (0.55 + 0.9 * lum)
			else:
				# Stone: this level's base at the same value, glow-lit edges kept warm-ish.
				var warm := clampf((s - 0.25) * 2.0, 0.0, 1.0) * float(hue < 0.14 or hue > 0.97)
				out = (base * (lum * 2.1)).lerp(energy * lum * 1.6, warm * 0.6)
			out.a = 1.0
			img.set_pixel(x, y, out.clamp())
