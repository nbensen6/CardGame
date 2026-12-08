class_name ScryPick
extends ColorRect
## A Scry's choice (Read The Climb, Peer Ahead): the top cards of your draw
## pile, face up, in the order you will draw them. Tap a card to bin it (it
## goes to the discard pile), tap it again to keep it; Done puts the rest back
## on top. Nick, 2026-12-07: "the card read the climb doesnt do anything" --
## the rules already revealed the cards, but no screen ever asked, so end of
## turn put them all back untouched.
##
## Presentation only: it is handed card faces and emits `done(bin)` once, the
## positions to bin. The host decides what is legal (Combat.resolve_scry).
## No backing out: the card is already played, and keeping all of them is
## just Done with nothing marked.

signal done(bin: Array)

const CARD := Vector2(162, 227)
const CARD_SHARE := 0.46      # of the screen's height, per card
const BINNED := Color(0.55, 0.42, 0.40, 0.55)

var _faces: Array = []
var _bin := {}
var _cards: Array[Control] = []
var _row: BoxContainer
var _head: Label
var _count: Label
var _ok: Button
var _built := false


static func open(host: Node, faces: Array) -> ScryPick:
	var p := ScryPick.new()
	p._faces = faces
	host.add_child(p)
	p._build()
	return p


func _ready() -> void:
	_build()
	if not get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.connect(_fit)
	_fit()


func _build() -> void:
	if _built:
		return
	_built = true
	name = "ScryPick"
	color = Color(0, 0, 0, 0.74)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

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
	_head = GlassHud.label("Scry  ·  the top of your draw pile", 22, GlassHud.EMBER_TEXT, 700)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(_head)

	_row = BoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_row)
	for i in range(_faces.size()):
		_row.add_child(_card(i))

	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 16)
	col.add_child(foot)
	var hint_plate := GlassHud.glass(GlassHud.GLASS_RADIUS, 16, 6)
	foot.add_child(hint_plate)
	_count = GlassHud.label("", 14, Color(GlassHud.TEXT, 0.75), 400)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_plate.add_child(_count)
	_ok = Button.new()
	_ok.name = "Done"
	_ok.text = "DONE"
	_ok.focus_mode = Control.FOCUS_NONE
	_ok.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	GlassHud.dress_end_turn(_ok)
	_ok.pressed.connect(finish)
	foot.add_child(_ok)
	_update()
	_fit()


## One revealed card: its real face under a catcher that takes the tap, and a
## BIN stamp shown while it is marked.
func _card(i: int) -> Control:
	var holder := Control.new()
	holder.name = "Scry_%d" % i
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d: Dictionary = (_faces[i] as Dictionary).duplicate()
	d["index"] = i
	d["playable"] = true
	var cv := CardView.new()
	holder.add_child(cv)
	cv.setup(d, true, false)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stamp := GlassHud.label("BIN", 30, Color("#ff6a4a"), 800)
	stamp.name = "Stamp"
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stamp.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	stamp.add_theme_constant_override("outline_size", 8)
	stamp.visible = false
	holder.add_child(stamp)
	var hit := Button.new()
	hit.name = "Toggle"
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(1, 1, 1, 0.06)
	glow.set_corner_radius_all(10)
	glow.border_color = Color(GlassHud.EMBER_TEXT, 0.9)
	glow.set_border_width_all(3)
	hit.add_theme_stylebox_override("hover", glow)
	hit.add_theme_stylebox_override("pressed", glow)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hit.pressed.connect(func() -> void: toggle(i))
	holder.add_child(hit)
	holder.set_meta("card", cv)
	_cards.append(holder)
	return holder


func toggle(i: int) -> void:
	if i < 0 or i >= _faces.size():
		return
	if _bin.has(i):
		_bin.erase(i)
	else:
		_bin[i] = true
	Sfx.play("card")
	_update()


func binned() -> Array:
	var out: Array = _bin.keys()
	out.sort()
	return out


func finish() -> void:
	if is_queued_for_deletion():
		return
	done.emit(binned())
	queue_free()


func _update() -> void:
	for i in range(_cards.size()):
		var on := _bin.has(i)
		var cv := _cards[i].get_meta("card") as Control
		cv.modulate = BINNED if on else Color.WHITE
		(_cards[i].get_node("Stamp") as Control).visible = on
	var n := _bin.size()
	if _count:
		_count.text = ("Tap a card to bin it  ·  the rest stay on top, left first" if n == 0
			else "Binning %d  ·  keeping %d on top" % [n, _faces.size() - n])
	if _ok:
		_ok.text = "KEEP ALL" if n == 0 else "BIN %d" % n


func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k != null and k.pressed and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		finish()


## Cards side by side, sized from the screen; on a narrow screen they shrink
## to fit across rather than wrapping.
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
