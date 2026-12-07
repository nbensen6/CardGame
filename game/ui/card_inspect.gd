class_name CardInspect
extends ColorRect
## Right-click (or the inspect button on touch) on a card: a big copy of the card
## in the middle of the screen, and beside it, in the HUD's glass, what it does
## and every keyword on it (Nick, 2026-12-06: "when you right click a card it
## bring up a bigger version of the card on the screen with the explanation").
##
## Presentation only: it is handed the same card dict the hand drew, so the big
## card and the small one can never disagree. Tap anywhere to close; Escape too.
##
## dress_menu() puts an existing menu panel (Settings) in the same glass ("also
## update the menu to match the new hud").

signal closed

## Card face size at scale 1 (CardView's own portrait size).
const CARD := Vector2(162, 227)
## Share of the screen's height the big card takes.
const CARD_SHARE := 0.74
const PANEL_W := 400.0        # in the HUD's 1280x720 basis
const GAP := 36.0
const DIM := Color(0.0, 0.0, 0.0, 0.62)
const OLD_GOLD := Color(1, 0.86, 0.5)

var _data: Dictionary
var _card: CardView
var _holder: Control
var _panel: PanelContainer
var _row: BoxContainer
var _built := false


## Open over `host` (the view's overlay layer). Returns the overlay; it frees
## itself when closed.
static func open(host: Node, data: Dictionary) -> CardInspect:
	var ci := CardInspect.new()
	ci._data = data
	host.add_child(ci)
	ci._build()   # now, not at _ready: a caller can look inside at once
	return ci


func _ready() -> void:
	_build()
	if not get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.connect(_fit)
	_fit()


func _build() -> void:
	if _built:
		return
	_built = true
	name = "CardInspect"
	color = DIM
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	_row = BoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_row)

	# The card is a real CardView, scaled up inside a holder sized to the result.
	# Its text is MSDF, so it stays sharp at any size.
	_holder = Control.new()
	_holder.name = "BigCard"
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_holder)
	_card = CardView.new()
	_holder.add_child(_card)
	var d := _data.duplicate()
	d["playable"] = true      # shown as it reads in the hand, never greyed
	_card.setup(d, true, false)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = _explain()
	_row.add_child(_panel)

	# Last child, over everything: one tap anywhere closes, and the big card
	# never reacts to the mouse (no hover lift, no drag, no play).
	var catch := Control.new()
	catch.name = "Catch"
	catch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catch.mouse_filter = Control.MOUSE_FILTER_STOP
	catch.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			close())
	add_child(catch)

	_fit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


## Side by side on a wide screen; card above the text on a tall one (a phone
## held upright), both sized from the screen so nothing is pinned to one size.
func _fit() -> void:
	# Out of the tree (built before the first frame) it sizes for the basis
	# screen; size_changed refits it to the real one.
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else GlassHud.BASIS
	var tall := vp.y > vp.x * 0.9
	# Held upright the basis turns too, 720 wide by 1280 tall, or a phone's
	# text would be drawn at half size.
	var basis := Vector2(GlassHud.BASIS.y, GlassHud.BASIS.x) if tall else GlassHud.BASIS
	var u := minf(vp.x / basis.x, vp.y / basis.y)
	_row.vertical = tall
	_row.add_theme_constant_override("separation", int(GAP * u * (0.5 if tall else 1.0)))
	var pw := minf(PANEL_W * u, vp.x * (0.92 if tall else 0.42))
	_panel.custom_minimum_size = Vector2(pw, 0)
	for l in _panel.find_children("*", "Control", true, false):
		if l.has_meta("wrap"):
			(l as Control).custom_minimum_size.x = pw - 44.0 * u
		if l.has_meta("size"):
			var px := maxi(11, roundi(float(l.get_meta("size")) * u))
			if l is RichTextLabel:
				for k in ["normal_font_size", "bold_font_size"]:
					l.add_theme_font_size_override(k, px)
			else:
				l.add_theme_font_size_override("font_size", px)
	var h := vp.y * CARD_SHARE
	if tall:
		h = minf(h, vp.y * 0.4)
	var k := minf(h / CARD.y, (vp.x * (0.9 if tall else 0.5)) / CARD.x)
	_card.scale = Vector2(k, k)
	_holder.custom_minimum_size = CARD * k
	var sb := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.content_margin_left = 22.0 * u
		sb.content_margin_right = 22.0 * u
		sb.content_margin_top = 18.0 * u
		sb.content_margin_bottom = 18.0 * u


func _explain() -> PanelContainer:
	var p := GlassHud.glass(GlassHud.GLASS_RADIUS, 22, 18)
	p.name = "Explain"
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)

	col.add_child(_label(String(_data.get("name", "")), 26, GlassHud.TEXT, 700))
	var bits: PackedStringArray = []
	var cost := int(_data.get("cost", 0))
	bits.append("X energy" if cost < 0 else "%d energy" % cost)
	var t := String(_data.get("type", ""))
	if t != "":
		bits.append(t.capitalize())
	var r := String(_data.get("rarity", ""))
	if r != "":
		bits.append(r.capitalize())
	if bool(_data.get("timed", false)):
		bits.append("Timed")
	col.add_child(_label("  ·  ".join(bits), 14, GlassHud.EMBER_TEXT, 600, true))
	col.add_child(_rule())

	# What it does right now: the same sentence, from the same formatter, as the
	# card face.
	var live := RichTextLabel.new()
	live.bbcode_enabled = true
	live.text = CardView.face_text(_data, true)
	live.fit_content = true
	live.scroll_active = false
	live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live.add_theme_font_override("normal_font", GlassHud.font(500))
	live.add_theme_font_override("bold_font", GlassHud.font(700))
	live.add_theme_color_override("default_color", GlassHud.TEXT)
	live.set_meta("size", 18)
	live.set_meta("wrap", true)
	col.add_child(live)

	# The card's shape ("3 more per Rhythm"), the part a live number can't say.
	var shape := CardView.shape_text(_data)
	if shape != "":
		col.add_child(_label(shape, 14, Color(GlassHud.TEXT, 0.72), 400, false, true))

	var kws: Array = _data.get("keywords", [])
	if not kws.is_empty():
		col.add_child(_rule())
		for k in kws:
			var kd: Dictionary = k
			if String(kd.get("name", "")) == "":
				continue
			var head := _label(String(kd.get("name", "")), 16, GlassHud.EMBER_TEXT, 700)
			col.add_child(head)
			col.add_child(_label(String(kd.get("text", "")), 14, Color(GlassHud.TEXT, 0.82), 400, false, true))

	col.add_child(GlassHud.spacer(4))
	col.add_child(_label("Tap anywhere to close", 12, Color(GlassHud.TEXT, 0.45), 400))
	return p


func _label(txt: String, size: int, tint: Color, weight: int = 400, condensed: bool = false,
		wrap: bool = false) -> Label:
	var l := GlassHud.label(txt, size, tint, weight, condensed)
	l.set_meta("size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.set_meta("wrap", true)
	return l


static func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = GlassHud.GLASS_EDGE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Right-click on a keyword: its name and what it means, in the HUD glass
## (Nick, 2026-12-06: "update the hud for when you click on a key word"). Sized
## from the screen `vp` the way the HUD is; the caller centres it on its own
## dimmed backdrop (DIM) and closes it on a tap.
static func keyword_panel(kw: Dictionary, vp: Vector2) -> PanelContainer:
	var tall := vp.y > vp.x * 0.9
	var basis := Vector2(GlassHud.BASIS.y, GlassHud.BASIS.x) if tall else GlassHud.BASIS
	var u := minf(vp.x / basis.x, vp.y / basis.y)
	var w := minf(380.0 * u, vp.x * 0.9)
	var p := GlassHud.glass(GlassHud.GLASS_RADIUS, 22.0 * u, 18.0 * u)
	p.name = "KeywordPanel"
	p.custom_minimum_size = Vector2(w, 0)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", int(8 * u))
	p.add_child(col)
	var px := func(s: float) -> int: return maxi(11, roundi(s * u))
	col.add_child(GlassHud.label(String(kw.get("name", "")), px.call(24), GlassHud.EMBER_TEXT, 700))
	col.add_child(_rule())
	var body := GlassHud.label(String(kw.get("text", "")), px.call(16), Color(GlassHud.TEXT, 0.88), 400)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(w - 44.0 * u, 0)
	col.add_child(body)
	col.add_child(GlassHud.spacer(2.0 * u))
	col.add_child(GlassHud.label("Tap anywhere to close", px.call(12), Color(GlassHud.TEXT, 0.45), 400))
	return p


## Put a menu built from plain Buttons, Labels and a PanelContainer (Settings)
## into the HUD's glass: the frosted ember-edged panel, Barlow type, glass
## buttons, ember headings, ember hairlines. Walks what is already there, so the
## menu's own rows and handlers are untouched. `overlay` is the dimmed backdrop.
static func dress_menu(overlay: Control) -> void:
	if overlay is ColorRect:
		(overlay as ColorRect).color = DIM
	for n in overlay.find_children("*", "", true, false):
		if n is PanelContainer and n.get_node_or_null("GlassBlur") == null:
			var st := GlassHud.glass_style(GlassHud.GLASS_RADIUS, 22, 18)
			(n as PanelContainer).add_theme_stylebox_override("panel", st)
			GlassHud.add_blur(n as Control)
		elif n is Button:
			var b := n as Button
			var tint: Color = b.get_theme_color("font_color") if b.has_theme_color_override("font_color") else GlassHud.TEXT
			var size := b.get_theme_font_size("font_size") if b.has_theme_font_size_override("font_size") else 15
			GlassHud.dress_glass_button(b, 10, 12.0, 0.0)
			b.add_theme_font_override("font", GlassHud.font(500))
			b.add_theme_font_size_override("font_size", size)
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(c, tint)
		elif n is Label:
			var l := n as Label
			var c: Color = l.get_theme_color("font_color")
			var gold := absf(c.r - OLD_GOLD.r) < 0.06 and absf(c.g - OLD_GOLD.g) < 0.06 and c.b < 0.6
			var big := l.get_theme_font_size("font_size") >= 18
			l.add_theme_font_override("font", GlassHud.font(700 if (gold or big) else 500))
			if gold:
				l.add_theme_color_override("font_color", GlassHud.EMBER_TEXT)
			elif big:
				l.add_theme_color_override("font_color", GlassHud.TEXT)
		elif n is ColorRect and (n as ColorRect).custom_minimum_size.y <= 1.0 \
				and (n as ColorRect).material == null and n != overlay:
			(n as ColorRect).color = GlassHud.GLASS_EDGE
