class_name GlassHud
extends Control
## The Ember Glass HUD (Nick, 2026-12-06), drawn to match mockup A in
## design/concepts/hud/hud-mockups.html; the plan and its scores are in
## design/progress/hud-glass.md.
##
## Presentation only: it is handed plain values (set_boss, set_intent,
## set_party, set_energy, set_piles, set_climb) and never reads the game.
## Pieces sit where the mockup puts them, written in its 1280x720 basis and
## kept to the screen edge each belongs to, scaled by the smaller of the
## window's width and height against that basis.
##
## The buttons (End Turn, Switch, Log, Menu) stay the view's own Buttons;
## dress_end_turn / dress_glass_button give them this look.

## The Draw or Discard pill was tapped: "draw" or "discard" (Nick, 2026-12-06:
## each pill shows its own pile).
signal pile_pressed(pile: String)
signal intent_pressed
## A power chip on the party panel was tapped: {name, text, stacks}.
signal power_pressed(info: Dictionary)
## Right-click on a power chip: show the whole card (Nick, 2026-12-07).
signal power_inspected(info: Dictionary)
## The third pile pill, when it counts a keyword (set_piles' counter), was tapped.
signal counter_pressed(key: String)
## A tap on a hunter's portrait in the party panel (Nick, 2026-12-09).
signal hunter_pressed(slot: int)

const BASIS := Vector2(1280, 720)

# --- the mockup's numbers (CSS px in the 1280x720 basis) --------------------
const GLASS_FACE := Color(22.0 / 255.0, 14.0 / 255.0, 18.0 / 255.0, 0.55)
const GLASS_EDGE := Color(1.0, 150.0 / 255.0, 80.0 / 255.0, 0.28)
const GLASS_SHADOW := Color(0, 0, 0, 0.35)
const GLASS_RADIUS := 14
const TEXT := Color(0.933, 0.933, 0.933)
const EMBER_TEXT := Color(1.0, 176.0 / 255.0, 112.0 / 255.0)       # #ffb070
const EMBER_GLOW := Color(1.0, 120.0 / 255.0, 40.0 / 255.0, 0.3)
const INTENT_TEXT := Color(1.0, 138.0 / 255.0, 90.0 / 255.0)      # #ff8a5a
const CALM_TEXT := Color(0.72, 0.86, 0.62)

const BANNER_W := 520.0
const BANNER_TOP := 16.0
const INTENT_SIZE := Vector2(72, 54)
const PARTY_POS := Vector2(16, 16)
const PARTY_W := 230.0
const CLIMB_RECT := Rect2(1280 - 24 - 56, 180, 56, 300)
const ENERGY_SIZE := Vector2(132, 112)
const ENERGY_LEFT := 16.0
const ENERGY_BOTTOM := 30.0
const PILES_LEFT := 160.0
const PILES_BOTTOM := 30.0
const PILE_W := 120.0

const FONT_DIR := "res://assets/fonts/barlow/"
const ICON_DIR := "res://assets/ui/hud/"
const BLUR := preload("res://ui/glass/glass_blur.gdshader")
const SHAPE := preload("res://ui/glass/hud_shape.gdshader")

static var _fonts := {}

var _banner: PanelContainer
var _boss_name: Label
var _boss_hp: Label
## The beast's Block, a shield and a number beside its HP; hidden at 0.
var _boss_block: HBoxContainer
var _boss_block_num: Label
const BLOCK_TEXT := Color(0.62, 0.80, 1.0)
var _boss_fill: ColorRect
var _boss_bar: Control
var _chips: HBoxContainer
var _intent: PanelContainer
var _intent_icon: TextureRect
var _intent_value: Label
var _intent_word: Label
var _intent_knock: PanelContainer   # "KNOCKDOWN" under the move tile (set_intent_knock)
var _climb_buck := -1               # damage left before the sigil throws you (set_climb)
var _party: PanelContainer
var _party_rows: VBoxContainer
var _climb: PanelContainer
var _climb_area: Control
var _climb_fill: ColorRect
var _climb_dots: Array = []
var _climb_label: Label
var _climb_data := {}
var _energy: PanelContainer
var _energy_num: Label
var _energy_max: Label
var _pips: HBoxContainer
var _piles: VBoxContainer
var _pile_counts: Array = []


# --- fonts and small makers ---------------------------------------------------

## Barlow at `weight` (400, 500, 600, 700); `condensed` is the Semi Condensed
## cut the mockup uses for numbers. `spacing` is extra px between letters.
static func font(weight: int = 400, condensed: bool = false, spacing: int = 0) -> Font:
	var key := "%d|%s|%d" % [weight, condensed, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var names := {400: "Regular", 500: "Medium", 600: "SemiBold", 700: "Bold"}
	var w := String(names.get(weight, "Regular"))
	if condensed and w == "Regular":
		w = "Medium"              # the Semi Condensed cut we ship starts at Medium
	var path := FONT_DIR + ("BarlowSemiCondensed-" if condensed else "Barlow-") + w + ".ttf"
	var base: Font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	var f: Font = base
	if spacing != 0:
		var v := FontVariation.new()
		v.base_font = base
		v.spacing_glyph = spacing
		f = v
	_fonts[key] = f
	return f


static func label(txt: String, size: int, color: Color = TEXT, weight: int = 400,
		condensed: bool = false, spacing: int = 0) -> Label:
	if size <= 16 and weight < 600:
		weight += 100         # Godot draws thinner than the browser; one step up reads the same
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(weight, condensed, spacing))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("line_spacing", 0)
	return l


static func icon(name: String, size: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(ICON_DIR + name + ".svg")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return t


static func spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## The glass panel's face: the mockup's .glass (dark see-through, ember edge,
## a soft drop shadow).
static func glass_style(radius: int = GLASS_RADIUS, pad_x: float = 0.0, pad_y: float = 0.0,
		pad_bottom: float = -1.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = GLASS_FACE
	st.border_color = GLASS_EDGE
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.anti_aliasing = true
	# The drop shadow is drawn by the blur behind the panel (add_blur), outside
	# the rectangle only; a StyleBox shadow would show through the 55% face.
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y if pad_bottom < 0.0 else pad_bottom
	return st


## Put the frosted blur behind `host` (any Control), clipped to its rounded
## rectangle and kept to its size.
static func add_blur(host: Control, radius: float = GLASS_RADIUS) -> ColorRect:
	var holder := Control.new()
	holder.name = "GlassBlur"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.show_behind_parent = true
	host.add_child(holder, false, Node.INTERNAL_MODE_FRONT)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BLUR
	m.set_shader_parameter("radius_px", radius)
	r.material = m
	holder.add_child(r)
	const MARGIN := 32.0          # room for the shadow: 8 down, 24 soft
	m.set_shader_parameter("margin_px", MARGIN)
	m.set_shader_parameter("shadow_color", GLASS_SHADOW)
	var pin := func() -> void:
		holder.position = Vector2.ZERO
		holder.size = host.size
		r.position = -Vector2(MARGIN, MARGIN)
		r.size = host.size + Vector2(MARGIN, MARGIN) * 2.0
		m.set_shader_parameter("size_px", host.size)
	if host is Container:
		(host as Container).sort_children.connect(pin)
	host.resized.connect(pin)
	pin.call()
	return r


static func glass(radius: int = GLASS_RADIUS, pad_x: float = 0.0, pad_y: float = 0.0,
		pad_bottom: float = -1.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", glass_style(radius, pad_x, pad_y, pad_bottom))
	add_blur(p, radius)
	return p


## A rounded gradient shape (hud_shape.gdshader), kept to its own size.
static func shape(a: Color, b: Color, c: Color, mid: float = 0.5, direction: int = 0,
		radius: float = 999.0) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SHAPE
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("color_c", c)
	m.set_shader_parameter("mid", mid)
	m.set_shader_parameter("direction", direction)
	m.set_shader_parameter("radius_px", radius)
	r.material = m
	r.resized.connect(func() -> void: m.set_shader_parameter("size_px", r.size))
	return r


static func fill_to(rect: ColorRect, host: Control) -> void:
	var pin := func() -> void:
		rect.position = Vector2.ZERO
		rect.size = host.size
		(rect.material as ShaderMaterial).set_shader_parameter("size_px", host.size)
	host.resized.connect(pin)
	pin.call()


## A portrait cut to a rounded tile, the face filling it (the mockup's
## object-fit: cover, zoomed 1.8x about its centre).
## `zoom` 1.0 shows a face-framed icon whole.
static func face_tile(tex: Texture2D, side: float, radius: int, glassy: bool = true,
		zoom: float = 1.8) -> Panel:
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(side, side)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := glass_style(radius) if glassy else StyleBoxFlat.new()
	if not glassy:
		st.set_corner_radius_all(radius)
		st.bg_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 0
	tile.add_theme_stylebox_override("panel", st)
	var mask := Panel.new()
	mask.name = "Mask"
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color.WHITE
	mst.set_corner_radius_all(radius)
	mst.anti_aliasing = true
	mask.add_theme_stylebox_override("panel", mst)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.size = Vector2(side, side)
	tile.add_child(mask)
	var t := TextureRect.new()
	t.name = "Face"
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.size = Vector2(side, side) * zoom
	t.position = Vector2(side * (1.0 - zoom) * 0.5, side * (1.0 - zoom) * 0.5)
	mask.add_child(t)
	return tile


## Re-zoom a face_tile's picture about its centre: 1.0 shows a face-framed
## icon whole, 1.8 crops an old portrait onto the face.
static func set_face_zoom(tile: Control, zoom: float) -> void:
	var t := tile.get_node_or_null("Mask/Face") as TextureRect
	if t == null:
		return
	var side := tile.custom_minimum_size.x
	t.size = Vector2(side, side) * zoom
	t.position = Vector2(side * (1.0 - zoom) * 0.5, side * (1.0 - zoom) * 0.5)


# --- build --------------------------------------------------------------------

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_banner()
	_build_intent()
	_build_party()
	_build_climb()
	_build_energy()
	_build_piles()
	resized.connect(_layout)
	_layout.call_deferred()


func _build_banner() -> void:
	_banner = glass(GLASS_RADIUS, 16.0, 10.0, 12.0)
	_banner.name = "Banner"
	_banner.custom_minimum_size = Vector2(BANNER_W, 0)
	add_child(_banner)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	_banner.add_child(col)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_boss_name = label("", 13, Color(TEXT, 0.9), 400, false, 2)
	_boss_name.uppercase = true
	_boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_boss_name)
	# Nick, 2026-12-11: "add the ability to tell how much the beast is blocking
	# in the hud". Right beside the HP it protects, in the shield's cool blue
	# so it never reads as damage.
	_boss_block = HBoxContainer.new()
	_boss_block.name = "BossBlock"
	_boss_block.mouse_filter = Control.MOUSE_FILTER_STOP
	_boss_block.tooltip_text = "Block: soaks this much of your damage before its HP. Lasts until its next turn."
	_boss_block.add_theme_constant_override("separation", 4)
	var sh := icon("shield", 15)
	sh.modulate = BLOCK_TEXT
	_boss_block.add_child(sh)
	_boss_block_num = label("", 15, BLOCK_TEXT, 600, true)
	_boss_block.add_child(_boss_block_num)
	var gap := spacer(0)
	gap.custom_minimum_size = Vector2(14, 0)
	_boss_block.add_child(gap)
	_boss_block.visible = false
	row.add_child(_boss_block)
	_boss_hp = label("", 15, TEXT, 600, true)
	row.add_child(_boss_hp)
	col.add_child(spacer(8))
	_boss_bar = Control.new()
	_boss_bar.custom_minimum_size = Vector2(0, 12)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_boss_bar)
	var track := shape(Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.08))
	_boss_bar.add_child(track)
	fill_to(track, _boss_bar)
	# The glow round the fill: box-shadow 0 0 12px rgba(255,100,40,.6).
	var glow := Panel.new()
	glow.name = "Glow"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gst := StyleBoxFlat.new()
	gst.bg_color = Color(1, 0.39, 0.16, 0.0)
	gst.set_corner_radius_all(6)
	gst.shadow_color = Color(1, 100.0 / 255.0, 40.0 / 255.0, 0.6)
	gst.shadow_size = 5
	glow.add_theme_stylebox_override("panel", gst)
	_boss_bar.add_child(glow)
	_boss_fill = shape(Color("#c2271b"), Color("#ff6a2b"), Color("#ffb15c"), 0.7, 0)
	_boss_bar.add_child(_boss_fill)
	fill_to(_boss_fill, _boss_bar)
	for k in range(1, 4):
		var n := ColorRect.new()
		n.name = "Notch%d" % k
		n.color = Color(0, 0, 0, 0.35)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_bar.add_child(n)
	_boss_bar.resized.connect(_place_boss_bar_bits)
	col.add_child(spacer(8))
	_chips = HBoxContainer.new()
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_theme_constant_override("separation", 8)
	col.add_child(_chips)


func _place_boss_bar_bits() -> void:
	var w := _boss_bar.size.x
	var h := _boss_bar.size.y
	var f := float((_boss_fill.material as ShaderMaterial).get_shader_parameter("fill"))
	var glow := _boss_bar.get_node("Glow") as Control
	glow.position = Vector2.ZERO
	glow.size = Vector2(w * f, h)
	for k in range(1, 4):
		var n := _boss_bar.get_node("Notch%d" % k) as ColorRect
		n.position = Vector2(roundf(w * 0.25 * k), 0)
		n.size = Vector2(1, h)


func _build_intent() -> void:
	_intent = glass(GLASS_RADIUS)
	_intent.name = "Intent"
	_intent.custom_minimum_size = INTENT_SIZE
	_intent.mouse_filter = Control.MOUSE_FILTER_STOP
	_intent.tooltip_text = "What the beast does next. Tap for the rules."
	_intent.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_intent.accept_event()
			intent_pressed.emit())
	add_child(_intent)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 3)
	_intent.add_child(col)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 5)
	col.add_child(row)
	_intent_icon = icon("sword", 20)
	row.add_child(_intent_icon)
	_intent_value = label("", 22, INTENT_TEXT, 600, true)
	row.add_child(_intent_value)
	_intent_word = label("NEXT", 10, Color(TEXT, 0.7), 400, false, 1)
	_intent_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_intent_word)
	# The warning that this move throws you to the bottom (Nick, 2026-12-11:
	# "make it more clear when the beast is going to knock you back down").
	_intent_knock = glass(GLASS_RADIUS * 0.6)
	_intent_knock.name = "IntentKnock"
	_intent_knock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intent_knock.self_modulate = Color(1.0, 0.55, 0.45)
	var kl := label("▼ KNOCKDOWN", 9, INTENT_TEXT, 700, true, 1)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intent_knock.add_child(kl)
	_intent_knock.visible = false
	add_child(_intent_knock)


func _build_party() -> void:
	_party = glass(GLASS_RADIUS, 10.0, 10.0)
	_party.name = "Party"
	_party.custom_minimum_size = Vector2(PARTY_W, 0)
	add_child(_party)
	_party_rows = VBoxContainer.new()
	_party_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_rows.add_theme_constant_override("separation", 8)
	_party.add_child(_party_rows)


func _build_climb() -> void:
	_climb = glass(GLASS_RADIUS, 0.0, 10.0)
	_climb.name = "Climb"
	_climb.custom_minimum_size = CLIMB_RECT.size
	add_child(_climb)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	_climb.add_child(col)
	var top := label("SIGIL", 10, Color(TEXT, 0.75), 400, false, 1)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(top)
	col.add_child(spacer(10))
	_climb_area = Control.new()
	_climb_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_climb_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_climb_area)
	col.add_child(spacer(10))
	_climb_label = label("", 10, Color(TEXT, 0.75), 600, true, 1)
	_climb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_climb_label)
	var track := shape(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.1))
	track.name = "Track"
	_climb_area.add_child(track)
	_climb_fill = shape(Color("#3fbf6a"), Color("#9fb863"), Color("#ffb15c"), 0.5, 2)
	_climb_fill.name = "Fill"
	_climb_area.add_child(_climb_fill)
	_climb_area.resized.connect(_place_climb)


func _build_energy() -> void:
	_energy = glass(GLASS_RADIUS, 14.0, 12.0)
	_energy.name = "Energy"
	_energy.custom_minimum_size = ENERGY_SIZE
	add_child(_energy)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	_energy.add_child(col)
	col.add_child(label("ENERGY", 10, Color(TEXT, 0.75), 400, false, 2))
	col.add_child(_grow())
	# CSS: font-size 50, line-height .9: a 45 px line box, the glyphs centred
	# in it, the "/3" sitting on the same baseline.
	var row := Control.new()
	row.name = "NumBox"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, 45)
	col.add_child(row)
	_energy_num = label("0", 50, EMBER_TEXT, 600, true)
	_energy_num.add_theme_color_override("font_shadow_color", EMBER_GLOW)
	_energy_num.add_theme_constant_override("shadow_outline_size", 5)   # Godot strokes, CSS blurs: a thin, faint stroke reads as the 14 px glow
	_energy_num.add_theme_constant_override("shadow_offset_x", 0)
	_energy_num.add_theme_constant_override("shadow_offset_y", 0)
	row.add_child(_energy_num)
	_energy_max = label("/0", 16, Color(EMBER_TEXT, 0.5), 400, true)
	row.add_child(_energy_max)
	_place_energy_num()
	col.add_child(_grow())
	_pips = HBoxContainer.new()
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips.add_theme_constant_override("separation", 8)
	col.add_child(_pips)


func _place_energy_num() -> void:
	var f1: Font = _energy_num.get_theme_font("font")
	var f2: Font = _energy_max.get_theme_font("font")
	var top := (45.0 - f1.get_height(50)) * 0.5
	_energy_num.position = Vector2(0, top)
	var base := top + f1.get_ascent(50)
	var w := f1.get_string_size(_energy_num.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
	_energy_max.position = Vector2(w + 2.0, base - f2.get_ascent(16))


func _grow() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


var _counter_key := ""


func _build_piles() -> void:
	_piles = VBoxContainer.new()
	_piles.name = "Piles"
	_piles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_piles.add_theme_constant_override("separation", 6)
	add_child(_piles)
	var names := ["Draw", "Discard", "Burn"]
	var icons := ["draw", "discard", "burn"]
	for k in range(3):
		var pill := glass(GLASS_RADIUS, 10.0, 6.0)
		pill.name = ["DrawPill", "DiscardPill", "ThirdPill"][k]
		pill.custom_minimum_size = Vector2(PILE_W, 0)
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		pill.tooltip_text = ["See your draw pile", "See your discard pile", "See your burned cards"][k]
		pill.gui_input.connect(func(e: InputEvent) -> void:
			var mb := e as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				if k == 2 and _counter_key != "":
					counter_pressed.emit(_counter_key)
				else:
					pile_pressed.emit(["draw", "discard", "burned"][k])
			# Right-click the third pill for what its word means: Rhythm for
			# the Frog, Burn for the Goblin (Nick, 2026-12-08: "when you right
			# click the effect per character it gives a description").
			elif mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and k == 2:
				pill.accept_event()
				counter_pressed.emit(third_pill_keyword()))
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		pill.add_child(row)
		var ic := icon(icons[k], 16)
		ic.name = "Icon"
		row.add_child(ic)
		var n := label(names[k], 13)
		n.name = "Name"
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		var c := label("0", 16, TEXT, 700, true)
		row.add_child(c)
		_pile_counts.append(c)
		_piles.add_child(pill)


# --- layout -------------------------------------------------------------------

## The basis scale for this window.
func scale_k() -> float:
	return minf(size.x / BASIS.x, size.y / BASIS.y)


func _layout() -> void:
	var k := scale_k()
	if k <= 0.0:
		return
	var put := func(c: Control, x: float, y: float) -> void:
		c.scale = Vector2.ONE * k
		c.size = c.get_combined_minimum_size()
		c.position = Vector2(x, y).round()
	# Top centre: the banner, the move tile 14 px right of it, 6 px down.
	var bw := _banner.get_combined_minimum_size().x * k
	put.call(_banner, (size.x - bw) * 0.5, BANNER_TOP * k)
	put.call(_intent, _banner.position.x + bw + 14.0 * k, _banner.position.y + 6.0 * k)
	put.call(_intent_knock, _intent.position.x, _intent.position.y + (_intent.size.y + 6.0) * k)
	# Top left: the party.
	put.call(_party, PARTY_POS.x * k, PARTY_POS.y * k)
	# Right edge: the climb.
	put.call(_climb, size.x - (BASIS.x - CLIMB_RECT.position.x) * k, CLIMB_RECT.position.y * k)
	# Bottom left: the energy card, the piles beside it.
	var eh := _energy.get_combined_minimum_size().y * k
	put.call(_energy, ENERGY_LEFT * k, size.y - ENERGY_BOTTOM * k - eh)
	var ph := _piles.get_combined_minimum_size().y * k
	put.call(_piles, PILES_LEFT * k, size.y - PILES_BOTTOM * k - ph)


func _process(_delta: float) -> void:
	# Containers settle a frame after their text changes; keep the layout true.
	_layout()


# --- feeding it -----------------------------------------------------------------

func set_boss(name_: String, hp: int, max_hp: int, chips: Array, block: int = 0) -> void:
	_boss_name.text = name_
	_boss_hp.text = "%d / %d" % [maxi(hp, 0), max_hp]
	_boss_block.visible = block > 0
	_boss_block_num.text = str(block)
	var f := clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	(_boss_fill.material as ShaderMaterial).set_shader_parameter("fill", f)
	_place_boss_bar_bits()
	for c in _chips.get_children():
		c.queue_free()
	for chip in chips:
		_chips.add_child(_chip(String((chip as Dictionary).get("icon", "")), String((chip as Dictionary).get("text", ""))))
	_chips.visible = not chips.is_empty()


func _chip(icon_name: String, txt: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 140.0 / 255.0, 60.0 / 255.0, 0.14)
	st.border_color = Color(1.0, 140.0 / 255.0, 60.0 / 255.0, 0.3)
	st.set_border_width_all(1)
	st.set_corner_radius_all(999)
	st.anti_aliasing = true
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	if icon_name != "":
		row.add_child(icon(icon_name, 12))
	row.add_child(label(txt, 11, TEXT, 500))
	return p


## `hostile` is an attack; `value` the number it carries (0 for none).
func set_intent(shown: bool, hostile: bool, value: int, word: String = "NEXT") -> void:
	_intent.visible = shown
	if not shown:
		return
	_intent_icon.texture = load(ICON_DIR + ("sword" if hostile else "shield") + ".svg") \
		if ResourceLoader.exists(ICON_DIR + ("sword" if hostile else "shield") + ".svg") else load(ICON_DIR + "sword.svg")
	_intent_value.text = str(value) if value > 0 else ""
	_intent_value.visible = value > 0
	_intent_value.add_theme_color_override("font_color", INTENT_TEXT if hostile else CALM_TEXT)
	_intent_word.text = word


## One row per hunter: {face: Texture2D, name, hp, max_hp, energy, you: bool}.
## Who the next blow lands on, in the badge's small word (Nick, 2026-12-10:
## "add an indication of which hunter it will hit"): a name, BOTH, or NEXT.
## Show or hide the KNOCKDOWN tag under the move tile.
func set_intent_knock(on: bool) -> void:
	_intent_knock.visible = on


func set_intent_word(word: String) -> void:
	_intent_word.text = word
	_intent_word.add_theme_color_override("font_color",
		Color(TEXT, 0.7) if word == "NEXT" else INTENT_TEXT)


func set_party(rows: Array) -> void:
	for c in _party_rows.get_children():
		c.queue_free()
	for r in rows:
		_party_rows.add_child(_party_row(r as Dictionary))
	_party.visible = not rows.is_empty()


func _party_row(d: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	if not bool(d.get("you", false)):
		row.modulate = Color(1, 1, 1, 0.8)
	var face := face_tile(d.get("face") as Texture2D, 40, 12, true,
		float(d.get("zoom", 1.8)))
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(face)
	# Tap the face for everything about this hunter this fight.
	var slot := int(d.get("slot", -1))
	if slot >= 0:
		face.mouse_filter = Control.MOUSE_FILTER_STOP
		face.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		face.tooltip_text = "Tap for this hunter's cards, perks and powers"
		face.gui_input.connect(func(e: InputEvent) -> void:
			var mb := e as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				hunter_pressed.emit(slot))
	var meta := VBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta.add_theme_constant_override("separation", 5)
	row.add_child(meta)
	var who := HBoxContainer.new()
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(who)
	var tail := "you" if bool(d.get("you", false)) else "%d energy" % int(d.get("energy", 0))
	var n := label("%s · %s" % [String(d.get("name", "")), tail], 12, Color(TEXT, 0.85))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(n)
	# In the beast's sights: a red sword and what it will cost after Block,
	# right where your eye already is for this hunter's HP.
	if bool(d.get("aimed", false)):
		row.modulate = Color(1, 1, 1, 1)
		n.add_theme_color_override("font_color", INTENT_TEXT)
		var mark := HBoxContainer.new()
		mark.name = "Aimed"
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.add_theme_constant_override("separation", 3)
		var sw := icon("sword", 13)
		sw.modulate = INTENT_TEXT
		mark.add_child(sw)
		var hit := int(d.get("hit", 0))
		mark.add_child(label(str(hit) if hit > 0 else "blocked", 12,
			INTENT_TEXT if hit > 0 else CALM_TEXT, 600, true))
		who.add_child(mark)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(8, 0)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		who.add_child(gap)
	who.add_child(label("%d/%d" % [maxi(int(d.get("hp", 0)), 0), int(d.get("max_hp", 1))], 12, Color(TEXT, 0.85), 500, true))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 7)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(bar)
	var track := shape(Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.08))
	bar.add_child(track)
	fill_to(track, bar)
	var fill := shape(Color("#3fbf6a"), Color("#6dd16a"), Color("#9be36a"), 0.5, 0)
	(fill.material as ShaderMaterial).set_shader_parameter("fill",
		clampf(float(d.get("hp", 0)) / float(maxi(int(d.get("max_hp", 1)), 1)), 0.0, 1.0))
	bar.add_child(fill)
	fill_to(fill, bar)
	# Strength/Dexterity tokens and the powers share one line of round icons.
	var stats := _stat_chips(int(d.get("strength", 0)), int(d.get("dexterity", 0)))
	var powers: Array = d.get("powers", [])
	if stats != null or not powers.is_empty():
		var tokens := HBoxContainer.new()
		tokens.name = "Tokens"
		tokens.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tokens.add_theme_constant_override("separation", 6)
		meta.add_child(tokens)
		if stats != null:
			tokens.add_child(stats)
		if not powers.is_empty():
			tokens.add_child(_power_chips(powers))
	return row


## Strength and Dexterity under a hunter's health bar (Nick, 2026-12-11: "add
## your strength / dex to the hud"). Only the ones that are not 0; null when
## neither is. Each is just its icon in a round token with the number in a
## small badge (Nick, 2026-12-11: "make the Dex on the hud just be the shield
## and then you can click it for more information"); a click explains it.
func _stat_chips(strength: int, dexterity: int) -> HBoxContainer:
	if strength == 0 and dexterity == 0:
		return null
	var row := HBoxContainer.new()
	row.name = "Stats"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	if strength != 0:
		row.add_child(_stat_token("Strength", "strength", strength,
			"Strength %+d: each attack deals %d %s damage this fight." % [
			strength, absi(strength), "more" if strength > 0 else "less"]))
	if dexterity != 0:
		row.add_child(_stat_token("Dexterity", "dexterity", dexterity,
			"Dexterity %+d: each Block card gives %d %s Block this fight." % [
			dexterity, absi(dexterity), "more" if dexterity > 0 else "less"]))
	return row


## One stat as a round token the size of a power chip: the icon, a ring, and
## a "+1" badge. Hover names it; a click opens the same popup a power does.
const STAT_ICON := 21.0
func _stat_token(stat: String, icon_name: String, value: int, text: String) -> Control:
	var tok := Control.new()
	tok.name = stat
	tok.custom_minimum_size = Vector2(POWER_CHIP, POWER_CHIP)
	tok.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tok.tooltip_text = text
	var r := int(POWER_CHIP * 0.5)
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	var warm := EMBER_TEXT if value > 0 else INTENT_TEXT
	# A see-through, fully round, anti-aliased fill shows a faint cross where
	# its corners meet, so the fill is drawn plain and a smooth ring rims it.
	st.bg_color = Color(warm, 0.16)
	st.set_corner_radius_all(r)
	st.anti_aliasing = false
	bg.add_theme_stylebox_override("panel", st)
	bg.size = Vector2(POWER_CHIP, POWER_CHIP)
	tok.add_child(bg)
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.draw_center = false
	rs.border_color = Color(warm, 0.75)
	rs.set_border_width_all(1)
	rs.set_corner_radius_all(r)
	rs.anti_aliasing = true
	ring.add_theme_stylebox_override("panel", rs)
	ring.size = Vector2(POWER_CHIP, POWER_CHIP)
	tok.add_child(ring)
	var ic := icon(icon_name, STAT_ICON)
	ic.position = Vector2((POWER_CHIP - STAT_ICON) * 0.5, (POWER_CHIP - STAT_ICON) * 0.5 - 1.0)
	tok.add_child(ic)
	var badge := PanelContainer.new()
	badge.name = "Value"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.12, 0.06, 0.05, 0.92)
	bs.border_color = Color(warm, 0.75)
	bs.set_border_width_all(1)
	bs.set_corner_radius_all(7)
	bs.anti_aliasing = true
	bs.content_margin_left = 3
	bs.content_margin_right = 3
	badge.add_theme_stylebox_override("panel", bs)
	badge.add_child(label("%+d" % value, 10, warm, 700))
	badge.position = Vector2(POWER_CHIP - 13, POWER_CHIP - 12)
	tok.add_child(badge)
	var b := Button.new()
	b.name = "Open"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s %+d" % [stat, value]
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var none := StyleBoxEmpty.new()
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, none)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.offset_left = -4
	b.offset_top = -4
	b.offset_right = 4
	b.offset_bottom = 4
	tok.add_child(b)
	var info := {"id": stat.to_lower(), "name": "%s %+d" % [stat, value], "text": text, "stacks": 1}
	b.pressed.connect(func() -> void: power_pressed.emit(info))
	return tok


## Nick, 2026-12-06: "add a display for powers". A played power stays in
## force all fight, so each hunter's row shows a chip per power: its card art
## and how many times it was played. Tap one to read it (CLAUDE.md 5: no
## hover-only information).
const POWER_CHIP := 28.0
func _power_chips(powers: Array) -> HBoxContainer:
	var chips := HBoxContainer.new()
	chips.name = "Powers"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override("separation", 6)
	for p in powers:
		chips.add_child(_power_chip(p as Dictionary))
	return chips


## One power in play: just its card art in a round tile, with a small "xN"
## badge when it was played more than once (Nick, 2026-12-06: "just symbols of
## the cards without text and you click it for more information"). Tapping it
## asks the view to explain the power (no hover-only info, CLAUDE.md section 5).
func _power_chip(p: Dictionary) -> Control:
	var chip := Control.new()
	chip.name = "Chip_" + String(p.get("id", ""))
	chip.custom_minimum_size = Vector2(POWER_CHIP, POWER_CHIP)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art_path := "res://assets/cardart/%s.png" % String(p.get("id", ""))
	var art: Texture2D = load(art_path) if ResourceLoader.exists(art_path) else null
	var r := int(POWER_CHIP * 0.5)
	chip.add_child(face_tile(art, POWER_CHIP, r, false, 1.5))
	# A thin warm ring so the art reads as a token, not a hole in the glass.
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.draw_center = false
	rs.border_color = Color(EMBER_TEXT, 0.75)
	rs.set_border_width_all(1)
	rs.set_corner_radius_all(r)
	rs.anti_aliasing = true
	ring.add_theme_stylebox_override("panel", rs)
	ring.size = Vector2(POWER_CHIP, POWER_CHIP)
	chip.add_child(ring)
	var stacks := int(p.get("stacks", 1))
	if stacks > 1:
		var badge := PanelContainer.new()
		badge.name = "Stacks"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.12, 0.06, 0.05, 0.92)
		bs.border_color = Color(EMBER_TEXT, 0.75)
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(7)
		bs.anti_aliasing = true
		bs.content_margin_left = 3
		bs.content_margin_right = 3
		badge.add_theme_stylebox_override("panel", bs)
		badge.add_child(label("%d" % stacks, 10, EMBER_TEXT, 700))
		badge.position = Vector2(POWER_CHIP - 11, POWER_CHIP - 12)
		chip.add_child(badge)
	var b := Button.new()
	b.name = "Power_" + String(p.get("id", ""))
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = String(p.get("name", ""))
	var none := StyleBoxEmpty.new()
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, none)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.offset_left = -4
	b.offset_top = -4
	b.offset_right = 4
	b.offset_bottom = 4
	chip.add_child(b)
	var info := p.duplicate()
	b.pressed.connect(func() -> void: power_pressed.emit(info))
	# Right-click opens the big card, the same as right-clicking a card in
	# hand (Nick, 2026-12-07: "if i have a power i can right click it to get
	# a display of information on that power"). A tap still explains it, so
	# touch loses nothing (CLAUDE.md 5).
	b.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			b.accept_event()
			power_inspected.emit(info))
	return chip


func set_energy(out: int, cap: int) -> void:
	_energy_num.text = str(out)
	_energy_num.add_theme_color_override("font_color", EMBER_TEXT if out > 0 else Color(TEXT, 0.55))
	_energy_num.add_theme_color_override("font_shadow_color", EMBER_GLOW if out > 0 else Color(0, 0, 0, 0))
	_energy_max.text = "/%d" % cap
	_place_energy_num()
	while _pips.get_child_count() < cap:
		_pips.add_child(_pip())
	for i in _pips.get_child_count():
		var holder := _pips.get_child(i) as Control
		holder.visible = i < cap
		var lit := i < out
		(holder.get_node("Glow") as CanvasItem).visible = lit
		(holder.get_node("Full") as CanvasItem).visible = lit
		(holder.get_node("Empty") as CanvasItem).visible = not lit


## A 13 px diamond (a square turned 45 degrees, corners rounded 3): lit, a
## gradient #ffd08a to #ff6a2b with an ember glow; spent, a thin ember edge.
func _pip() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(13, 13)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mk := func(n: String, c: Control) -> void:
		c.name = n
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.size = Vector2(13, 13)
		c.pivot_offset = Vector2(6.5, 6.5)
		c.rotation = PI * 0.25
		holder.add_child(c)
	var glow := Panel.new()
	var gst := StyleBoxFlat.new()
	gst.bg_color = Color(1, 0.43, 0.16, 0.0)
	gst.set_corner_radius_all(3)
	gst.shadow_color = Color(1.0, 110.0 / 255.0, 40.0 / 255.0, 0.9)
	gst.shadow_size = 4
	glow.add_theme_stylebox_override("panel", gst)
	mk.call("Glow", glow)
	var full := shape(Color("#ffd08a"), Color("#ffa05a"), Color("#ff6a2b"), 0.5, 3, 3.0)
	var fm := full.material as ShaderMaterial
	fm.set_shader_parameter("edge_color", Color("#ffc08a"))
	fm.set_shader_parameter("edge_px", 1.0)
	mk.call("Full", full)
	var empty := Panel.new()
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0, 0, 0, 0)
	est.border_color = Color(1.0, 150.0 / 255.0, 80.0 / 255.0, 0.6)
	est.set_border_width_all(1)
	est.set_corner_radius_all(3)
	est.anti_aliasing = true
	empty.add_theme_stylebox_override("panel", est)
	mk.call("Empty", empty)
	return holder


## The third pill counts Burn, unless `counter` names a keyword to count there
## instead ({key, name, value}; the Frog shows its Rhythm). Tapping that pill
## then emits counter_pressed(key), to explain it, rather than opening the deck.
func set_piles(draw: int, discard: int, burn: int, shown: bool = true,
		counter: Dictionary = {}) -> void:
	_piles.visible = shown
	var key := String(counter.get("key", ""))
	if key != _counter_key:
		_counter_key = key
		var pill := _piles.get_node("ThirdPill") as Control
		var ic := pill.find_child("Icon", true, false) as TextureRect
		var art := ICON_DIR + key + ".svg"
		ic.texture = load(art if key != "" and ResourceLoader.exists(art) else ICON_DIR + "burn.svg")
		(pill.find_child("Name", true, false) as Label).text = \
			String(counter.get("name", key)) if key != "" else "Burn"
		pill.tooltip_text = "What %s does" % String(counter.get("name", key)) if key != "" \
			else "See your burned cards"
	if key != "":
		burn = int(counter.get("value", 0))
	var n := [draw, discard, burn]
	for k in range(3):
		(_pile_counts[k] as Label).text = str(n[k])


## The keyword the third pill counts: the character's own counter, or Burn.
func third_pill_keyword() -> String:
	return _counter_key if _counter_key != "" else "burn"


## The climb: `top` is the sigil's Height (0 hides the gauge); `hunters` is
## [{face: Texture2D, height: int, you: bool}].
## `buck_left`: at the sigil, how much more damage you can deal there before
## the beast throws you to the bottom; -1 when that doesn't apply.
func set_climb(top: int, hunters: Array, buck_left: int = -1) -> void:
	_climb.visible = top > 0
	_climb_data = {"top": top, "hunters": hunters}
	_climb_buck = buck_left
	var mine := 0
	for h in hunters:
		if bool((h as Dictionary).get("you", false)):
			mine = int((h as Dictionary).get("height", 0))
	var left := maxi(top - mine, 0)
	_climb_label.text = climb_word(left, buck_left)
	_climb_label.add_theme_color_override("font_color",
		INTENT_TEXT if buck_left >= 0 else Color(TEXT, 0.75))
	while _climb_dots.size() < hunters.size():
		var dot := face_tile(null, 22, 11)
		_climb_area.add_child(dot)
		_climb_dots.append(dot)
	for i in _climb_dots.size():
		var dot := _climb_dots[i] as Control
		dot.visible = i < hunters.size()
		if i < hunters.size():
			(dot.get_node("Mask/Face") as TextureRect).texture = (hunters[i] as Dictionary).get("face") as Texture2D
			set_face_zoom(dot, float((hunters[i] as Dictionary).get("zoom", 1.8)))
	_place_climb()


## The climb gauge's caption: how far to the sigil, or, once there, how much
## damage you can still deal before you are thrown to the bottom.
static func climb_word(left: int, buck_left: int) -> String:
	if left > 0:
		return "%d UP" % left
	if buck_left >= 0:
		return "FALL IN\n%d DMG" % buck_left
	return "AT SIGIL"


func _place_climb() -> void:
	var area := _climb_area.size
	var track := _climb_area.get_node("Track") as ColorRect
	var tw := 6.0
	track.position = Vector2((area.x - tw) * 0.5, 0)
	track.size = Vector2(tw, area.y)
	var top := int(_climb_data.get("top", 0))
	var hunters: Array = _climb_data.get("hunters", [])
	var mine := 0.0
	for h in hunters:
		if bool((h as Dictionary).get("you", false)):
			mine = clampf(float((h as Dictionary).get("height", 0)) / float(maxi(top, 1)), 0.0, 1.0)
	var fh := area.y * mine
	_climb_fill.position = Vector2((area.x - tw) * 0.5, area.y - fh)
	_climb_fill.size = Vector2(tw, fh)
	_climb_fill.visible = fh > 0.5
	var you_first: Array = []
	for i in hunters.size():
		you_first.append(i)
	for i in hunters.size():
		var h: Dictionary = hunters[i]
		var dot := _climb_dots[i] as Control
		var y := 11.0 + (area.y - 22.0) * (1.0 - clampf(float(h.get("height", 0)) / float(maxi(top, 1)), 0.0, 1.0))
		# The mockup: you on the track, your ally a step right (left: 120%).
		var dx := 0.0 if bool(h.get("you", false)) else 7.0
		var dy := 0.0
		dot.size = Vector2(22, 22)
		dot.position = Vector2(area.x * 0.5 - 11.0 + dx, y - 11.0 + dy).round()
		if bool(h.get("you", false)):
			dot.z_index = 1


# --- dressing the view's own buttons ---------------------------------------------

## End Turn: the mockup's ember gradient (#ffb46a to #f0702c, top to bottom),
## a light 1 px inner ring, an ember glow under it, dark bold letters, and a
## slow pulse.
static func dress_end_turn(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(170, 58)
	b.add_theme_font_override("font", font(700, false, 1))
	b.add_theme_font_size_override("font_size", 18)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color("#2a0e02"))
	b.add_theme_color_override("font_disabled_color", Color(0.25, 0.2, 0.18))
	b.add_theme_constant_override("outline_size", 0)
	b.icon = null
	if b.get_node_or_null("EmberFace") != null:
		return
	var holder := Control.new()
	holder.name = "EmberFace"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.show_behind_parent = true
	b.add_child(holder, false, Node.INTERNAL_MODE_FRONT)
	var glow := Panel.new()
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gst := StyleBoxFlat.new()
	gst.bg_color = Color(0.94, 0.43, 0.16, 0.0)
	gst.set_corner_radius_all(16)
	gst.shadow_color = Color(240.0 / 255.0, 110.0 / 255.0, 40.0 / 255.0, 0.55)
	gst.shadow_size = 14
	gst.shadow_offset = Vector2(0, 8)
	glow.add_theme_stylebox_override("panel", gst)
	holder.add_child(glow)
	var face := shape(Color("#ffb46a"), Color("#f8924b"), Color("#f0702c"), 0.5, 1, 16.0)
	var fm := face.material as ShaderMaterial
	fm.set_shader_parameter("edge_color", Color(1.0, 220.0 / 255.0, 180.0 / 255.0, 0.4))
	fm.set_shader_parameter("edge_px", 1.0)
	holder.add_child(face)
	var pin := func() -> void:
		holder.position = Vector2.ZERO
		holder.size = b.size
		glow.position = Vector2.ZERO
		glow.size = b.size
		face.position = Vector2.ZERO
		face.size = b.size
		fm.set_shader_parameter("size_px", b.size)
	b.resized.connect(pin)
	pin.call()
	# filter: brightness(1) -> (1.18) -> (1), 2.4 s, forever.
	var tw := b.create_tween().set_loops()
	tw.tween_property(holder, "modulate", Color(1.18, 1.18, 1.18), 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(holder, "modulate", Color.WHITE, 1.2).set_trans(Tween.TRANS_SINE)
	b.mouse_entered.connect(func() -> void: holder.self_modulate = Color(1.08, 1.08, 1.08))
	b.mouse_exited.connect(func() -> void: holder.self_modulate = Color.WHITE)


## Glass on a Button: the same face, edge and blur as the panels.
static func dress_glass_button(b: Button, radius: int = GLASS_RADIUS, pad_x: float = 10.0,
		pad_y: float = 0.0) -> void:
	var rest := glass_style(radius, pad_x, pad_y)
	var hover := glass_style(radius, pad_x, pad_y)
	hover.bg_color = Color(GLASS_FACE.r * 1.6, GLASS_FACE.g * 1.4, GLASS_FACE.b * 1.4, 0.65)
	hover.border_color = Color(GLASS_EDGE, 0.5)
	var press := glass_style(radius, pad_x, pad_y)
	press.bg_color = Color(0, 0, 0, 0.6)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, rest)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("disabled", rest)
	b.flat = false
	b.add_theme_font_override("font", font(400))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, TEXT)
	b.add_theme_constant_override("outline_size", 0)
	if b.get_node_or_null("GlassBlur") == null:
		add_blur(b, radius)


## Log and Menu: 44 px glass tiles with an icon.
static func dress_icon_button(b: Button, icon_name: String) -> void:
	dress_glass_button(b, GLASS_RADIUS, 0.0, 0.0)
	b.text = ""
	b.icon = load(ICON_DIR + icon_name + ".svg")
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 22)
	b.custom_minimum_size = Vector2(44, 44)
	for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)


## Switch: glass, the other hunter's face in a 22 px tile and "Switch to <name>".
static func dress_switch(b: Button, face: Texture2D, who: String, zoom: float = 1.8) -> void:
	dress_glass_button(b, GLASS_RADIUS, 0.0, 0.0)
	b.text = ""
	b.icon = null
	b.custom_minimum_size = Vector2(170, 40)
	var row := b.get_node_or_null("SwitchRow") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "SwitchRow"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		b.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for c in row.get_children():
		c.queue_free()
	var tile := face_tile(face, 22, 6, false, zoom)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tile)
	row.add_child(label("Switch to %s" % who, 13))
