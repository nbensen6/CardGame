class_name GrappleChoice
extends ColorRect
## Grappling Arm's two ways (Nick, 2026-12-08: "give you a choice to pull
## yourself up to a teammate or bring them to you"). Two big buttons; tapping
## the backdrop (or Escape) backs out and the card stays in hand.
##
## Presentation only: it emits "self" or "ally" once. The host still decides
## what is legal (Combat.can_play / play_card check the reach).

signal picked(way: String)
signal cancelled

var _go_text := ""
var _bring_text := ""


## `mine`/`theirs` are the two Heights; `ally` the ally's short name.
static func open(host: Node, card_name: String, ally: String, mine: int, theirs: int) -> ColorRect:
	var g = load("res://ui/grapple_choice.gd").new()
	g.name = "GrappleChoice"
	g._go_text = "Go to %s\n(Height %d)" % [ally, theirs]
	g._bring_text = "Bring %s to you\n(Height %d)" % [ally, mine]
	host.add_child(g)
	g._build(card_name)
	return g


func _build(card_name: String) -> void:
	color = Color(0, 0, 0, 0.74)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed:
			_cancel())
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var head := Label.new()
	head.text = card_name
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 26)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	for way in ["self", "ally"]:
		var b := Button.new()
		b.name = "Go" if way == "self" else "Bring"
		b.text = _go_text if way == "self" else _bring_text
		b.custom_minimum_size = Vector2(240, 96)   # a thumb-sized target
		b.add_theme_font_size_override("font_size", 20)
		var w: String = way
		b.pressed.connect(func() -> void:
			if is_queued_for_deletion():
				return
			picked.emit(w)
			queue_free())
		row.add_child(b)


func _cancel() -> void:
	if is_queued_for_deletion():
		return
	cancelled.emit()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel()
