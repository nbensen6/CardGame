class_name HunterInfo
## Everything about one hunter this fight, opened by tapping their portrait in
## the party panel (Nick, 2026-12-09: "a display of information if you click on
## the portrait on the top left to show that hunters cards/perks/powers and any
## other information about that hunter in that game").
##
## Presentation only: built from the shared board's player dict (GameHost
## _players_public), in the same HUD glass as the card popup.

const STATUS := [["strength", "Strength"], ["dexterity", "Dexterity"], ["rhythm", "Rhythm"],
	["light", "Light"], ["thorns", "Thorns"], ["plated_armour", "Plated Armour"],
	["artifact", "Artifact"], ["buffer", "Buffer"], ["intangible", "Intangible"],
	["frail", "Frail"]]


## The perk a hunter brings to every fight, in plain words.
static func perk_lines(character: String) -> PackedStringArray:
	var p := Content.character_passive(character)
	var v := int(p.get("value", 0))
	var out: PackedStringArray = []
	match String(p.get("type", "")):
		"climb_bonus":
			out.append("+%d Climb on every card that Climbs." % v)
		"attack_bonus":
			out.append("+%d damage on every attack." % v)
		"ally_climb":
			out.append("Roped: when you Climb, your ally Climbs %d with you." % v)
		"poison_lift":
			out.append("Poison you apply lifts your ally %d Height." % v)
	if bool(p.get("rhythm", false)):
		out.append("Rhythm: each Rhythm adds 1 to damage, Block and Climb.")
	return out


## "Slash ×3, Brace" from a sorted pile (card faces or plain names).
static func pile_line(names: Array) -> String:
	var counts := {}
	var order: Array = []
	for n_v in names:
		var n := String((n_v as Dictionary).get("name", "")) if n_v is Dictionary else String(n_v)
		if not counts.has(n):
			order.append(n)
			counts[n] = 0
		counts[n] += 1
	var bits: PackedStringArray = []
	for n in order:
		bits.append(String(n) if int(counts[n]) == 1 else "%s ×%d" % [n, int(counts[n])])
	return ", ".join(bits) if not bits.is_empty() else "empty"


## What clicking a card in a pile does; the fight sets it to open the card popup.
static var on_card: Callable

static func panel(p: Dictionary, you: bool, vp: Vector2) -> PanelContainer:
	var u := minf(vp.x / GlassHud.BASIS.x, vp.y / GlassHud.BASIS.y)
	var w := minf(480.0 * u, vp.x * 0.92)
	var px := func(s: float) -> int: return maxi(11, roundi(s * u))
	var box := GlassHud.glass(GlassHud.GLASS_RADIUS, 24.0 * u, 18.0 * u)
	box.name = "HunterInfo"
	box.custom_minimum_size = Vector2(w, 0)
	# Clicks on the panel itself stay here (a pile header, a card); only the
	# dimmed backdrop closes it.
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	# Scrolls once it would pass 85% of the screen (Nick, 2026-12-09: "make the
	# hunter panel scrollable if it gets too tall"); shorter, it fits its content.
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(6 * u))
	scroll.add_child(col)
	var max_h := vp.y * 0.85 - 36.0 * u
	col.resized.connect(func() -> void:
		scroll.custom_minimum_size = Vector2(0, minf(col.size.y, max_h)))
	var wrap := func(t: String, size: float, tint: Color, weight: int = 400) -> Label:
		var l := GlassHud.label(t, px.call(size), tint, weight)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(w - 64.0 * u, 0)   # room for the scrollbar
		col.add_child(l)
		return l
	var head := func(t: String) -> void:
		col.add_child(CardInspect._rule())
		wrap.call(t, 16, GlassHud.EMBER_TEXT, 700)

	var character := String(p.get("character", ""))
	wrap.call(String(p.get("name", "")), 26, GlassHud.TEXT, 700)
	var sub: PackedStringArray = ["You" if you else "Your ally", "%d energy" % int(p.get("energy", 0))]
	if bool(p.get("ended", false)):
		sub.append("turn ended")
	wrap.call("  ·  ".join(sub), 14, GlassHud.EMBER_TEXT, 600)
	var desc := Content.character_desc(character)
	if desc != "":
		wrap.call(desc, 14, Color(GlassHud.TEXT, 0.7))

	var vitals: PackedStringArray = ["HP %d/%d" % [maxi(int(p.get("hp", 0)), 0), int(p.get("max_hp", 1))]]
	if int(p.get("block", 0)) > 0:
		vitals.append("Block %d" % int(p["block"]))
	var wp := int(p.get("weak_point_height", 0))
	vitals.append("Height %d%s" % [int(p.get("foothold", 0)), (" of %d" % wp) if wp > 0 else ""])
	if bool(p.get("reached", false)):
		vitals.append("at the weak point")
	wrap.call("  ·  ".join(vitals), 16, GlassHud.TEXT, 500)

	var perks := perk_lines(character)
	if not perks.is_empty():
		head.call("Perks")
		for line in perks:
			wrap.call(line, 14, Color(GlassHud.TEXT, 0.85))

	head.call("Powers")
	var powers: Array = p.get("powers", [])
	if powers.is_empty():
		wrap.call("None in play.", 14, Color(GlassHud.TEXT, 0.55))
	for pw_v in powers:
		var pw: Dictionary = pw_v
		var stacks := int(pw.get("stacks", 1))
		wrap.call("%s%s: %s" % [String(pw.get("name", "")), (" ×%d" % stacks) if stacks > 1 else "",
			String(pw.get("text", ""))], 14, Color(GlassHud.TEXT, 0.85))

	var status: PackedStringArray = []
	for s in STATUS:
		var n := int(p.get(s[0], 0))
		if n != 0:
			status.append("%s %d" % [s[1], n])
	if String(p.get("prepared", "")) != "":
		status.append("Primed: %s" % String(p["prepared"]).capitalize())
	if not status.is_empty():
		head.call("Status")
		wrap.call("  ·  ".join(status), 14, Color(GlassHud.TEXT, 0.85))

	var piles: Dictionary = p.get("piles", {})
	if not piles.is_empty():
		head.call("Cards this fight")
		var draw: Array = piles.get("draw", [])
		var discard: Array = piles.get("discard", [])
		var burned: Array = piles.get("burned", [])
		wrap.call("Hand %d  ·  Draw %d  ·  Discard %d  ·  Burned %d" % [int(piles.get("hand", 0)),
			draw.size(), discard.size(), burned.size()], 14, GlassHud.TEXT, 500)
		for pile in [["Draw pile", draw], ["Discard", discard], ["Burned", burned]]:
			col.add_child(pile_section(String(pile[0]), pile[1] as Array, w - 64.0 * u, u))

	col.add_child(GlassHud.spacer(2.0 * u))
	wrap.call("Tap outside to close", 12, Color(GlassHud.TEXT, 0.45))
	return box


## One pile, folded: "▸ Draw pile (5)" over its card names. Tap to unfold the
## cards themselves (Nick, 2026-12-09: "add in collapseable for each pile to
## visually see the cards"); tap again to fold.
const PILE_CARD_SCALE := 0.6
static func pile_section(title: String, faces: Array, width: float, u: float) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "Pile_" + title.replace(" ", "")
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_theme_constant_override("separation", int(4 * u))
	var btn := Button.new()
	btn.name = "Toggle"
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", maxi(11, roundi(15 * u)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(k, GlassHud.TEXT if k == "font_color" else GlassHud.EMBER_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(GlassHud.TEXT, 0.45))
	btn.disabled = faces.is_empty()
	sec.add_child(btn)
	var names := GlassHud.label(pile_line(faces), maxi(11, roundi(13 * u)), Color(GlassHud.TEXT, 0.7))
	names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.custom_minimum_size = Vector2(width, 0)
	names.visible = not faces.is_empty()
	sec.add_child(names)
	var grid := HFlowContainer.new()
	grid.name = "Cards"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.custom_minimum_size = Vector2(width, 0)
	grid.add_theme_constant_override("h_separation", int(6 * u))
	grid.add_theme_constant_override("v_separation", int(6 * u))
	grid.visible = false
	sec.add_child(grid)
	var label_for := func(open: bool) -> String:
		return "%s %s (%d)" % ["▾" if open else "▸", title, faces.size()]
	btn.text = label_for.call(false)
	btn.pressed.connect(func() -> void:
		if grid.get_child_count() == 0:   # built on first open, not for every pile up front
			for f in faces:
				grid.add_child(_small_card(f as Dictionary))
		grid.visible = not grid.visible
		names.visible = not grid.visible
		btn.text = label_for.call(grid.visible))
	return sec


## A card face drawn at PILE_CARD_SCALE. Scaled, not shrunk: a CardView lays out
## against its own size, so a smaller box would clip its text (deck_view.gd).
static func _small_card(face: Dictionary) -> Control:
	var full := CardView.BOX_DESKTOP_NORMAL
	var holder := Control.new()
	# Click a card for its full description (Nick, 2026-12-09). PASS, so the
	# wheel still scrolls the panel over the cards.
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	holder.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] \
				and on_card.is_valid():
			holder.accept_event()
			on_card.call(face))
	holder.custom_minimum_size = full * PILE_CARD_SCALE
	var cv := CardView.new()
	holder.add_child(cv)
	cv.setup(face, true, false)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.scale = Vector2(PILE_CARD_SCALE, PILE_CARD_SCALE)
	return holder
