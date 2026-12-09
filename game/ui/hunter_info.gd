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


## "Slash ×3, Brace" from a sorted list of names.
static func pile_line(names: Array) -> String:
	var counts := {}
	var order: Array = []
	for n in names:
		if not counts.has(n):
			order.append(n)
			counts[n] = 0
		counts[n] += 1
	var bits: PackedStringArray = []
	for n in order:
		bits.append(String(n) if int(counts[n]) == 1 else "%s ×%d" % [n, int(counts[n])])
	return ", ".join(bits) if not bits.is_empty() else "empty"


static func panel(p: Dictionary, you: bool, vp: Vector2) -> PanelContainer:
	var u := minf(vp.x / GlassHud.BASIS.x, vp.y / GlassHud.BASIS.y)
	var w := minf(480.0 * u, vp.x * 0.92)
	var px := func(s: float) -> int: return maxi(11, roundi(s * u))
	var box := GlassHud.glass(GlassHud.GLASS_RADIUS, 24.0 * u, 18.0 * u)
	box.name = "HunterInfo"
	box.custom_minimum_size = Vector2(w, 0)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", int(6 * u))
	box.add_child(col)
	var wrap := func(t: String, size: float, tint: Color, weight: int = 400) -> Label:
		var l := GlassHud.label(t, px.call(size), tint, weight)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(w - 48.0 * u, 0)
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
		wrap.call("Draw pile: " + pile_line(draw), 13, Color(GlassHud.TEXT, 0.75))
		wrap.call("Discard: " + pile_line(discard), 13, Color(GlassHud.TEXT, 0.75))
		if not burned.is_empty():
			wrap.call("Burned: " + pile_line(burned), 13, Color(GlassHud.TEXT, 0.75))

	col.add_child(GlassHud.spacer(2.0 * u))
	wrap.call("Tap anywhere to close", 12, Color(GlassHud.TEXT, 0.45))
	return box
