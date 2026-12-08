class_name Workshop
extends ColorRect
## The Goblin's Workshop (Nick, 2026-12-06: "Workshop choice"). Playing a build
## card that offers several tools shows them here, as real card faces; tapping
## one builds it. Tapping the backdrop (or Escape) backs out without playing.
##
## Presentation only: it is handed tool ids and calls `on_pick(id)` once. The
## host still decides what is legal (Combat.play_card checks the pick).

signal picked(id: String)
signal cancelled

const CARD := Vector2(162, 227)
const CARD_SHARE := 0.5       # of the screen's height, per tool card

var _tools: PackedStringArray
var _character := ""
var _title := ""
var _row: BoxContainer
var _cards: Array[Control] = []
var _head: Label
var _built := false
var _burn := false   # Build Tool (Nick, 2026-12-07): the tool it builds has Burn


static func open(host: Node, tools: PackedStringArray, character: String, card_name: String,
		burn: bool = false) -> Workshop:
	var w := Workshop.new()
	w._burn = burn
	w._tools = tools
	w._character = character
	w._title = card_name
	host.add_child(w)
	w._build()
	return w


func _ready() -> void:
	_build()
	if not get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.connect(_fit)
	_fit()


func _build() -> void:
	if _built:
		return
	_built = true
	name = "Workshop"
	color = Color(0, 0, 0, 0.74)   # a shade darker than the inspector: the hand sits right below
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_cancel())

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	centre.add_child(col)

	var plate := GlassHud.glass(GlassHud.GLASS_RADIUS, 22, 10)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(plate)
	_head = GlassHud.label("%s  ·  build one" % _title, 22, GlassHud.EMBER_TEXT, 700)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(_head)

	_row = BoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_row)
	for id in _tools:
		_row.add_child(_tool(String(id)))

	var hint := GlassHud.label("Tap a tool to build it  ·  tap outside to put the card back", 14,
		Color(GlassHud.TEXT, 0.6), 400)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var foot := GlassHud.glass(GlassHud.GLASS_RADIUS, 16, 6)
	foot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	foot.add_child(hint)
	col.add_child(foot)
	_fit()


## One tool: its real card face, scaled, under a catcher that takes the tap so
## the face itself never hovers, drags or plays.
func _tool(id: String) -> Control:
	var holder := Control.new()
	holder.name = "Tool_" + id
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d: Dictionary = Content.make_card(id).to_dict()
	d["character"] = _character
	d["index"] = 0
	d["playable"] = true
	if _burn:   # say so on the face: what you build is what you get
		d["burn"] = true
		d["text"] = (String(d.get("text", "")) + " Burn.").strip_edges()
		d["keywords"] = [{"id": "burn"}]
	var cv := CardView.new()
	holder.add_child(cv)
	cv.setup(d, true, false)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hit := Button.new()
	hit.name = "Pick"
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(1, 1, 1, 0.08)
	glow.set_corner_radius_all(10)
	glow.border_color = Color(GlassHud.EMBER_TEXT, 0.9)
	glow.set_border_width_all(3)
	hit.add_theme_stylebox_override("hover", glow)
	hit.add_theme_stylebox_override("pressed", glow)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hit.pressed.connect(func() -> void: pick(id))
	holder.add_child(hit)
	holder.set_meta("card", cv)
	_cards.append(holder)
	return holder


func pick(id: String) -> void:
	if is_queued_for_deletion():
		return
	picked.emit(id)
	queue_free()


func _cancel() -> void:
	if is_queued_for_deletion():
		return
	cancelled.emit()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel()


## Cards side by side, sized from the screen; on a tall screen they shrink to
## fit across rather than wrapping.
func _fit() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else GlassHud.BASIS
	var n := maxi(_cards.size(), 1)
	var gap := vp.x * 0.02
	var k := minf(vp.y * CARD_SHARE / CARD.y, (vp.x * 0.92 - gap * (n - 1)) / (CARD.x * n))
	_row.add_theme_constant_override("separation", int(gap))
	for h in _cards:
		(h.get_meta("card") as Control).scale = Vector2(k, k)
		h.custom_minimum_size = CARD * k
	var u := minf(vp.x / GlassHud.BASIS.x, vp.y / GlassHud.BASIS.y)
	if vp.y > vp.x * 0.9:
		u = minf(vp.x / GlassHud.BASIS.y, vp.y / GlassHud.BASIS.x)
	if _head:
		_head.add_theme_font_size_override("font_size", maxi(14, roundi(22 * u)))
