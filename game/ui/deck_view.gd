## Your whole deck, and one card at a time — the Slay the Spire deck screen.
##
## Nick, 2026-09-01: "a menu similar to in sts II where you can look at your
## whole deck. then select a single card to look at it and what it looks like
## upgraded. Then in that menu we are going to add the ability to rotate the
## card. that way we can use the full effect."
##
## Three screens' worth of job, in one overlay:
##
##   GRID     every card you own, at a size you can actually read
##   DETAIL   one card, most of the screen tall, with a View Upgrades toggle
##   TURN     drag that card and it turns, which is the only place the 3D
##            window on a rare has ever had the room to be looked at properly
##
## The turn is the reason the other two exist. The window effect follows the
## pointer in a fight, but a card in the fan is 162px wide, half-tucked, and
## you are busy — so the parallax reads as a shimmer rather than as depth.
## Here it is one card at four times the size, and you are holding it.
##
## WHERE THE DECK COMES FROM. The private state's `deck`, which is a list of
## face dicts, not Cards. Each entry carries its own `upgrade` — the SAME dict
## shape, built host-side from the real Card's upgraded_copy(), because a client
## cannot work out what a campfire would do to a card it only has a picture of.
class_name DeckView
extends CanvasLayer

## Fires once, synchronously, whenever this screen shuts itself -- Cancel/Close
## or top-level Escape, never the successful-pick path (that one tells its own
## caller directly, via `on_pick`, and already resets its own flag before
## freeing). The opener needs this for the two-copies-of-one-truth bug #86
## duty 2 found: `location_3d.gd` tracked "a picker is open" in BOTH a string/
## int flag (`_deck_pick` / `_shop_pick`) AND this node's own existence, and
## only the flag's owner (a successful pick, or the `_controls` "Back" button
## that a full-screen DeckView on top of it makes unreachable) ever cleared
## it. Cancelling out of "Thin the deck" left `_deck_pick == "remove"` on the
## opener; the next unrelated `state_updated` (an ally acting, a periodic
## sync) re-ran `_render_campfire`, saw the stale flag, and popped the picker
## back open with nobody having clicked anything. `tree_exiting` looked like
## the natural signal for this but doesn't work here: it only fires once the
## queued free is actually processed at a frame boundary, and this project's
## own test harness (see run_tests.gd's DeckView tests) runs with no frame
## boundary to wait on. Emitting explicitly, before queue_free(), makes the
## opener's cleanup happen in the same call and lets it be proven without one.
signal closed

## Pixels of horizontal drag per FULL revolution.
##
## Nick: "when you rotate the card, it doesn't really rotate. It just kind of
## goes slightly on an axis. So you should be able to do a three sixty view."
## Right - the first pass clamped to 38 degrees, which is all the rendered
## window sheet actually covers, so the card wobbled and never turned. The card
## now spins the whole way and the WINDOW is simply along for the ride, at
## whatever view its 24 frames can offer, until the card edges out of sight.
const SPIN_SPAN := 620.0
## Never let the card reach a true zero width - a card exactly edge-on vanishes
## for one frame and reads as a flicker rather than as an edge.
const EDGE_ON := 0.015

var _deck: Array = []
var _dim: ColorRect
var _grid_root: Control
var _detail: Control = null
## The one card in the detail pane, its back, the node carrying the scale, and
## the plain Control both sit in.
var _card: CardView = null
var _back: Control = null
var _scaler: Control = null
var _holder: Control = null
var _scale := 1.0
var _toggle: CheckBox = null
## The button bar the toggle (and Confirm/hint) live in — kept so step() can
## add a toggle _open_detail() didn't need to build yet (see step()'s comment).
var _bar: VBoxContainer = null
## Which deck entry the pane is showing, so the arrows can step through it.
var _entry: Dictionary = {}
var _at := -1
var _upgraded := false
## The card's yaw, in radians. 0 is face-on; PI is showing you its back.
var _angle := 0.0
var _dragging := false
## Pick mode: what to ask, what the confirm button says, and who to tell.
var _prompt := ""
var _action := ""
var _on_pick: Callable = Callable()


## PICK MODE. Pass a prompt, a button label and a callable and the screen stops
## being a browser and becomes the chooser for "remove a card" and "sharpen a
## card" - the two places the campfire and the trader used to put a grid of text
## buttons reading "Tongue Snap  1".
##
## Choosing from names alone was always a bit thin, and for SHARPEN it was
## actively bad: the one question you are being asked is what the card becomes,
## and the answer was not on screen. This screen already draws a card beside its
## upgraded twin, so pointing the campfire at it is less code AND the better
## answer.
##
## `on_pick` receives the card's index in the deck.
static func open(on: Node, deck: Array, prompt: String = "",
		action: String = "", on_pick: Callable = Callable()) -> DeckView:
	var v := DeckView.new()
	v.name = "DeckView"
	v._deck = deck
	v._prompt = prompt
	v._action = action
	v._on_pick = on_pick
	on.add_child(v)
	return v


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.03, 0.045, 0.93)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_build_grid()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		# Escape backs out one level, not all the way. Closing the whole screen
		# when you meant to leave one card is the kind of thing you only forgive
		# a menu once.
		var ci := _dim.get_node_or_null("CardInspect") if _dim != null else null
		if ci != null:
			ci.queue_free()
		elif _detail != null:
			_close_detail()
		else:
			_shut()
		get_viewport().set_input_as_handled()


# --- the grid --------------------------------------------------------------

func _build_grid() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 24)
	_dim.add_child(pad)
	_grid_root = pad

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	pad.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = _prompt if _prompt != "" else "Your Deck  —  %d cards" % _deck.size()
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.96, 0.93, 0.85))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var hint := Label.new()
	hint.text = ("click a card to inspect it   ·   Esc to go back" if _picking()
		else "click a card to see its keywords   ·   Esc to close")
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.62, 0.66, 0.60))
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(hint)
	_picking_note(col)
	var shut := Button.new()
	shut.text = "Cancel" if _picking() else "Close"
	shut.custom_minimum_size = Vector2(90, 34)
	shut.pressed.connect(_shut)
	head.add_child(shut)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var flow := HFlowContainer.new()
	# HFlow rather than a Grid with a computed column count: the window can be
	# any width and a deck any length, and a flow re-wraps itself. A column
	# count computed once is wrong the moment anything resizes.
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(flow)

	# Cards at their NATURAL size, not shrunk to fit more in.
	#
	# The first pass scaled them to 0.72 and every card came out with its rules
	# text cut off mid-word: a CardView lays its contents out against its own
	# size, so putting one in a smaller box is not the same as drawing it
	# smaller, and the two disagreed. A deck screen whose whole job is letting
	# you read your cards must not be the place that clips them. Seven fit
	# across at 162px and the rest scrolls, which is the correct trade.
	for entry in _deck:
		var card := CardView.new()
		card.setup(entry as Dictionary, true, false)
		var e: Dictionary = entry
		card.tapped.connect(func() -> void: _inspect_or_detail(e))
		card.inspect_requested.connect(func(d: Dictionary) -> void: _inspect_or_detail(d))
		flow.add_child(card)


## A card clicked in the grid. Just looking (the pile and deck screens), it
## opens the same inspect as right-clicking a card in the hand: the card, what
## it does and every keyword on it (Nick, 2026-12-10: "make it so i can check
## keywords from the draw/discard/burn piles"). Picking one (the campfire)
## keeps the spinning detail, which holds the confirm button.
func _inspect_or_detail(entry: Dictionary) -> void:
	if _picking():
		_open_detail(entry)
		return
	if _dim.get_node_or_null("CardInspect") != null:
		return
	CardInspect.open(_dim, entry)


## The back of the card. Deliberately the same for every card of a hunter: a
## back you can tell apart from another back is a marked deck.
##
## Nick said blank white would do. It would, and this is barely more work: the
## same moulding the front wears, a dark field, and the hunter's own colour in a
## simple rune. What it must not be is white - a white rectangle appearing
## mid-spin reads as the card failing to draw, which is exactly the bug report
## this feature would otherwise generate.
func _card_back(entry: Dictionary, size: Vector2) -> Control:
	var root := Control.new()
	root.custom_minimum_size = size
	root.size = size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hue: Color = CardView.EDGE.get(String(entry.get("character", "")),
		CardView.EDGE["common"])

	var ground := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.052, 0.062)
	sb.set_corner_radius_all(13)
	ground.add_theme_stylebox_override("panel", sb)
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ground.offset_left = 1.0
	ground.offset_top = 1.0
	ground.offset_right = -1.0
	ground.offset_bottom = -1.0
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ground)

	# Three nested diamonds, dimmest outward. Rotated ColorRects rather than a
	# texture, so a new hunter colour needs no new art.
	for i in range(3):
		var d := ColorRect.new()
		var w: float = size.x * (0.44 - 0.13 * float(i))
		d.color = Color(hue, 0.16 + 0.16 * float(i))
		d.custom_minimum_size = Vector2(w, w)
		d.size = Vector2(w, w)
		d.pivot_offset = Vector2(w, w) * 0.5
		d.rotation = PI * 0.25
		d.position = (size - Vector2(w, w)) * 0.5
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(d)

	var fr := NinePatchRect.new()
	fr.texture = CardView.FRAMES.get(String(entry.get("character", "")),
		CardView.FRAMES["common"])
	fr.patch_margin_left = CardView.FRAME_MARGIN
	fr.patch_margin_right = CardView.FRAME_MARGIN
	fr.patch_margin_top = CardView.FRAME_MARGIN
	fr.patch_margin_bottom = CardView.FRAME_MARGIN
	fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fr)
	return root


# --- one card, filling the screen -------------------------------------------
#
# Nick sent Slay the Spire's own card view for reference: ONE card, most of the
# screen tall, arrows either side to step through the deck, and a "View
# Upgrades" toggle at the bottom that swaps the card IN PLACE - Strike becomes
# Strike+ and "Deal 6" becomes "Deal 9" with the 9 in green.
#
# That is better than what I built first, which put the card and its upgrade
# side by side at 1.75x. Side by side makes you compare two objects; swapping in
# place makes the DIFFERENCE jump, because everything that did not change stays
# exactly where your eye already was. It also frees the whole screen for one
# card, which is the only size at which turning it is worth doing.


## Open the detail pane on the Nth card. Public so the dev console can say
## `card 3` and so the screenshot harness can photograph a pane that otherwise
## only opens on a click it has no way to perform.
func inspect(i: int) -> bool:
	if i < 0 or i >= _deck.size():
		return false
	_at = i
	_open_detail(_deck[i] as Dictionary)
	return true


func _open_detail(entry: Dictionary) -> void:
	_close_detail()
	_angle = 0.0
	_upgraded = false
	_entry = entry
	_at = _deck.find(entry)

	var d := ColorRect.new()
	d.color = Color(0.02, 0.02, 0.03, 0.90)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	d.gui_input.connect(_detail_input)
	add_child(d)
	_detail = d

	# The card sits in a plain full-rect Control and is centred BY HAND rather
	# than by a CenterContainer. A container lays out its children and resets
	# their scale doing it - the bug that made the first "big" card come out
	# hand-sized - and here the scale changes every frame of a spin, so it would
	# fight continuously rather than only once.
	_holder = Control.new()
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(_holder)

	if _deck.size() > 1:
		d.add_child(_arrow(false))
		d.add_child(_arrow(true))

	var bar := VBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -92.0
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(bar)
	_bar = bar

	if _wants_toggle(entry):
		_toggle = _build_toggle()
		bar.add_child(_toggle)

	if _picking():
		# The confirm lives HERE, and that is the point of routing the campfire
		# through this screen: you commit to sharpening a card while looking at
		# what it becomes, one View Upgrades click away.
		var go := Button.new()
		go.text = _action
		go.custom_minimum_size = Vector2(260, 40)
		go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		go.pressed.connect(func() -> void:
			var idx := int(_entry.get("index", -1))
			if idx >= 0 and _on_pick.is_valid():
				_on_pick.call(idx)
			queue_free())
		bar.add_child(go)

	var hint := Label.new()
	hint.text = "drag to turn the card   ·   arrows for the next card   ·   Esc to go back"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.62, 0.66, 0.60))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(hint)

	_rebuild_card()


## One of the two arrows either side of the card.
func _arrow(forward: bool) -> Control:
	var b := Button.new()
	b.text = "▶" if forward else "◀"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_color_override("font_color", Color(0.90, 0.74, 0.30))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.45))
	b.set_anchors_preset(Control.PRESET_CENTER_RIGHT if forward
		else Control.PRESET_CENTER_LEFT)
	b.offset_top = -37.0
	b.offset_bottom = 37.0
	if forward:
		b.offset_left = -120.0
		b.offset_right = -46.0
	else:
		b.offset_left = 46.0
		b.offset_right = 120.0
	b.pressed.connect(func() -> void: step(1 if forward else -1))
	return b


## Whether `entry` has a real, not-yet-applied upgrade worth offering a
## toggle for. Shared by _open_detail() (deciding whether to BUILD one) and
## step() (deciding whether the pane needs one it doesn't have yet).
##
## `status` is checked for the same reason `upgraded` is: Run.campfire_action()
## (run.gd) refuses "upgrade" for either (`c.upgraded or c.status`), and a
## status/curse card's `_deck_face()` upgrade preview is built by the same
## generic upgraded_copy() fallback every other card uses, so it shows a
## plausible-looking cheaper "Bruised Grip+" the server will never produce
## (#86 duty 2).
static func _wants_toggle(entry: Dictionary) -> bool:
	var up: Dictionary = entry.get("upgrade", {})
	return (not up.is_empty() and not bool(entry.get("upgraded", false))
		and not bool(entry.get("status", false)))


## Build the "View Upgrades" checkbox. Split out of _open_detail() so step()
## can build one too (see step()'s own comment below — backlog #86 duty 2).
func _build_toggle() -> CheckBox:
	var t := CheckBox.new()
	t.text = "View Upgrades"
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_color_override("font_color", Color(0.94, 0.83, 0.45))
	t.add_theme_color_override("font_pressed_color", Color(1.0, 0.90, 0.52))
	t.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.70))
	t.toggled.connect(func(on: bool) -> void:
		_upgraded = on
		_rebuild_card())
	return t


## Move to another card without closing and reopening the pane.
##
## The toggle is cleared with set_pressed_no_signal, not by assignment: setting
## `button_pressed` fires `toggled`, which rebuilds the card - so the card would
## be built twice on every arrow press, the second time from a stale _entry.
##
## backlog #86 duty 2 (first-pass hole): this used to only ever show/hide a
## toggle _open_detail() had already built — `if _toggle != null: ... .visible
## = ...` — so a pane opened on a card with no upgrade (or an already-upgraded
## one) never got a `_toggle` at all, and every later arrow-step onto a card
## that DOES have one found `_toggle` still null and silently did nothing. The
## checkbox then never appeared for the rest of that browsing session, until
## the pane was closed and reopened straight onto that card via the grid. Now
## step() builds one on demand, the same way _open_detail() does.
func step(by: int) -> void:
	if _deck.size() < 2:
		return
	_at = wrapi(_at + by, 0, _deck.size())
	_entry = _deck[_at]
	_angle = 0.0
	_upgraded = false
	if _wants_toggle(_entry):
		if _toggle == null or not is_instance_valid(_toggle):
			_toggle = _build_toggle()
			_bar.add_child(_toggle)
		_toggle.set_pressed_no_signal(false)
		_toggle.visible = true
	elif _toggle != null and is_instance_valid(_toggle):
		_toggle.set_pressed_no_signal(false)
		_toggle.visible = false
	_rebuild_card()


## Draw (or redraw) the one card, as big as the screen allows.
##
## Rebuilt rather than mutated when View Upgrades is toggled: a CardView is
## built from a snapshot dict in setup(), and there is no cheaper way to say
## "now be this other card" than to hand it the other dict.
func _rebuild_card() -> void:
	if _holder == null or not is_instance_valid(_holder):
		return
	for n in _holder.get_children():
		n.queue_free()
	var shown: Dictionary = _entry
	if _upgraded:
		var up: Dictionary = _entry.get("upgrade", {})
		if not up.is_empty():
			shown = up

	_card = CardView.new()
	_card.setup(shown, true, false)
	_card.size = _card.custom_minimum_size
	_card.disabled = true
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_back = _card_back(shown, _card.custom_minimum_size)
	_back.visible = false

	# As tall as the screen allows, which is what the reference does - their
	# card is most of the window. Computed rather than a constant so it is right
	# on a phone, in a 720p window and on a big monitor.
	var space: float = float(get_viewport().get_visible_rect().size.y)
	_scale = clampf((space - 170.0) / maxf(_card.custom_minimum_size.y, 1.0), 1.0, 4.2)

	_scaler = Control.new()
	_scaler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scaler.add_child(_card)
	_scaler.add_child(_back)
	_holder.add_child(_scaler)
	_apply_turn()


## Spin the open card to `deg` degrees of yaw. 0 is face-on, 180 is its back.
## For the dev console and the screenshot harness, neither of which can drag.
func spin_to(deg: float) -> void:
	_angle = deg_to_rad(deg)
	_apply_turn()


## Show the upgraded face, or not. Same reason as spin_to: a screenshot cannot
## click a checkbox, and this is the thing the reference screen is FOR.
func show_upgrade(on: bool) -> void:
	_upgraded = on
	if _toggle != null and is_instance_valid(_toggle):
		_toggle.set_pressed_no_signal(on)
	_rebuild_card()


func _detail_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		# A press and release that never turned the card is a click, and a click
		# on the backdrop goes back. Judged on the card having MOVED rather than
		# on how long the button was held, because a slow careful turn is still
		# a turn.
		if not mb.pressed and is_zero_approx(_angle):
			_close_detail()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		_angle += mm.relative.x / SPIN_SPAN * TAU
		_apply_turn()


## Point the card at `_angle`, and keep it centred.
##
## THREE things move together, and they are three different mechanisms:
##
##   the WIDTH   scaled by |cos(yaw)|. This IS the rotation: a card seen at an
##               angle is a card that has got narrower, and at 90 degrees it is
##               a line. Nothing else here does any turning.
##   the FACE    past 90 degrees you are behind it, so the front hides and the
##               back shows. Without this the card just gets wide again and you
##               have watched it squash rather than turn - which is exactly what
##               the first version did, and what Nick reported.
##   the WINDOW  turn_override = sin(yaw), which is how far off-axis the viewer
##               is. Real parallax, baked in Blender, riding along for the half
##               of the spin where the front is facing you.
##
## Centred here rather than by a container because the width changes every frame
## of a spin: a container would re-centre a frame late and the card would swim
## sideways as it turned.
func _apply_turn() -> void:
	if _scaler == null or not is_instance_valid(_scaler):
		return
	var facing: float = cos(_angle)
	var front := facing >= 0.0
	var width: float = maxf(absf(facing), EDGE_ON)
	if _card != null and is_instance_valid(_card):
		_card.visible = front
		_card.turn_override = clampf(sin(_angle), -1.0, 1.0)
	if _back != null and is_instance_valid(_back):
		_back.visible = not front
	_scaler.scale = Vector2(_scale * width, _scale)
	var full: Vector2 = _card.custom_minimum_size * _scale
	var mid: Vector2 = _holder.size * 0.5
	_scaler.position = Vector2(mid.x - full.x * width * 0.5, mid.y - full.y * 0.5)


func _close_detail() -> void:
	if _detail != null and is_instance_valid(_detail):
		_detail.queue_free()
	_detail = null
	_holder = null
	_scaler = null
	_card = null
	_back = null
	_toggle = null
	_bar = null
	_dragging = false
	_angle = 0.0


## Close the whole screen WITHOUT a pick -- Cancel/Close and top-level Escape
## both route here. Emits `closed` before freeing so an opener tracking "is a
## picker open" in its own flag can clear it in the same call; see the
## `closed` signal's own doc comment for the bug this exists to close.
func _shut() -> void:
	closed.emit()
	queue_free()


## Close RIGHT NOW instead of deferred -- for a caller that needs to open a
## fresh DeckView in the very same call (the dev console's `own`/`add`
## commands, which discard whatever DeckView is on screen and reopen one
## showing the card they just added). `queue_free()` cannot be used for
## that: the freed node stays resolvable via get_node_or_null("DeckView")
## until the next frame boundary, and every opener (open_deck(),
## _deck_picker()) guards against a second DeckView by checking exactly
## that name -- so the "fresh" reopen in the same call would see the dying
## node, believe one is already open, and silently do nothing.
##
## Still emits `closed` first, same as _shut(): this node can just as
## easily be a PICKER (location_3d.gd's _deck_picker, mid "Thin the deck"
## or "Sharpen") as a plain browse screen, and a bare free() with no signal
## is exactly the flag-vs-node-existence split `closed` was added to close
## -- reintroduced through this second, previously uncovered path (backlog
## #86 duty 2).
##
## detach-then-queue_free, not a bare free(): the console reaches this
## through Object.call("close_now") (a String-name dispatch, since console
## only ever holds the opened screen as a plain Node), and Godot's generic
## call dispatcher holds its own lock on the object for the whole call --
## the same lock a signal emission holds, which is the actual reason _shut()
## above has always used queue_free() rather than free(). Freeing self
## synchronously from inside that lock fails outright ("Object is locked and
## can't be freed"), caught by this function's own regression test.
## remove_child() only detaches, so it isn't blocked by that lock -- and
## detaching is all a same-call reopen actually needs, since every opener
## checks get_node_or_null("DeckView") against the PARENT, not against
## whether this object has been destructed yet.
func close_now() -> void:
	closed.emit()
	var p := get_parent()
	if p != null:
		p.remove_child(self)
	queue_free()


func _picking() -> bool:
	return _on_pick.is_valid()


## Nothing extra in the grid header; kept as a seam so a future pick mode can
## warn about something (a removal being permanent, say) without a layout edit.
func _picking_note(_col: Control) -> void:
	pass
