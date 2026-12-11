## The dev console's commands that change the game itself: the hand, the beast,
## HP, Height, energy, powers, the deck, and jumping into a fight.
##
## Pulled out of ui/console.gd so the online room server can run them too
## (Nick, 2026-12-10: "can we make me a host on the server somehow so i can do a
## console command?"). Online, nobody's PC holds the game: the server does. So
## the console sends the line to the server ("console" command, GameHost), the
## server runs it here against that room's host, and the answer comes back.
## Solo and home-hosting run it here directly, the same code either way.
##
## Edits the host's live Run, then broadcasts, so every player sees the change.
class_name HostConsole
extends RefCounted

const COMMANDS := {
	"fight": "fight cinder_jackal — from the map, walk into the next fight and make it this beast",
	"beast": "beast thrasher — swap the thing you are fighting",
	"hand": "hand crescendo,leap — REPLACE the hand you are holding",
	"deal": "deal crescendo — add one card to the hand you are holding",
	"add": "add crescendo — add a card to your DECK, permanently",
	"own": "same as add (kept so older notes still work)",
	"energy": "energy 9 — set your energy this turn",
	"power": "power old_grudge 2 — put a power in play for you, N stacks",
	"climb": "climb 4 — set your Height",
	"hp": "hp 10 — set your HP; hp beast 15 — set the beast's",
	"block": "block 8 — set your Block; block beast 12 — set the beast's",
	"strength": "strength 3 — set your Strength (attacks deal that much more)",
	"dex": "dex 2 — set your Dexterity (Block cards give that much more)",
}


static func handles(name: String) -> bool:
	return COMMANDS.has(name.to_lower())


## Run one console line for hunter `slot`. Returns what to print.
static func run(host: GameHost, slot: int, text: String) -> String:
	var parts := text.split(" ", false)
	if parts.is_empty():
		return ""
	var name := String(parts[0]).to_lower()
	var a: PackedStringArray = parts.slice(1)
	if host == null or host._run == null:
		return "no game running yet (pick your hunters first)"
	var r: Run = host._run
	slot = clampi(slot, 0, maxi(r.decks.size() - 1, 0))
	if name == "fight":
		return _fight(host, a)
	if name in ["own", "add"]:
		return _own(host, slot, a)
	var c := r.combat
	if c == null or r.phase != Run.Phase.COMBAT:
		return "not in a fight (try: fight cinder_jackal)"
	var ps: PlayerState = c.players[slot]
	var said := ""
	match name:
		"hand", "deal":
			if a.is_empty():
				return "%s <id>[,<id>...]" % name
			var made := _make(" ".join(a))
			if (made["cards"] as Array).is_empty():
				return "no card matched" + String(made["warn"])
			if name == "hand":
				ps.hand = made["cards"]
			else:
				for card in made["cards"]:
					ps.hand.append(card)
			c.deal_offers(ps)
			var n_made := (made["cards"] as Array).size()
			said = ("dealt %d card(s) to hunter %d" % [n_made, slot] if name == "hand"
				else "added %d card(s)" % n_made) + String(made["warn"])
		"energy":
			if a.is_empty():
				return "energy <n>"
			ps.energy = int(String(a[0]).to_int())
			said = "energy %d" % ps.energy
		"power":
			if a.is_empty():
				return "power <card id> [stacks]"
			var card := Content.make_card(String(a[0]))
			if card.id == "" or card.type != "power":
				return "%s is not a power card" % a[0]
			var n := maxi(1, int(String(a[1]).to_int())) if a.size() > 1 else 1
			var entry: Dictionary = ps.powers.get(card.id, {"stacks": 0, "value": 0})
			entry["stacks"] = int(entry.get("stacks", 0)) + n
			entry["value"] = int(entry.get("value", 0)) + card.power_value * n
			entry["effect"] = card.power_effect
			entry["name"] = card.name
			entry["text"] = card.text
			entry["hits_all_enemies"] = card.hits_all_enemies
			ps.powers[card.id] = entry
			said = "%s x%d in play" % [card.name, int(entry["stacks"])]
		"climb":
			if a.is_empty():
				return "climb <n>"
			ps.foothold = clampi(int(String(a[0]).to_int()), 0, Combat.FOOTHOLD_MAX)
			# Every real climb calls _track_climb(); it is the only thing that
			# moves the run's "highest climb" stat (see the old console's note).
			c._track_climb()
			said = "hunter %d is at Height %d" % [slot, ps.foothold]
		"hp":
			if a.is_empty():
				return "hp <n> | hp beast <n>"
			if String(a[0]).to_lower() == "beast":
				if a.size() < 2:
					return "hp beast <n>"
				c.boss.hp = clampi(String(a[1]).to_int(), 1, c.boss.max_hp)
				said = "%s is at %d / %d" % [c.boss.name, c.boss.hp, c.boss.max_hp]
			else:
				ps.combatant.hp = clampi(String(a[0]).to_int(), 1, ps.combatant.max_hp)
				said = "hunter %d is at %d / %d" % [slot, ps.combatant.hp, ps.combatant.max_hp]
		"block":
			if a.is_empty():
				return "block <n> | block beast <n>"
			if String(a[0]).to_lower() == "beast":
				if a.size() < 2:
					return "block beast <n>"
				c.boss.block = maxi(0, String(a[1]).to_int())
				said = "%s has %d Block" % [c.boss.name, c.boss.block]
			else:
				ps.combatant.block = maxi(0, String(a[0]).to_int())
				said = "hunter %d has %d Block" % [slot, ps.combatant.block]
		"strength":
			if a.is_empty():
				return "strength <n>"
			ps.strength = String(a[0]).to_int()
			said = "hunter %d has %d Strength" % [slot, ps.strength]
		"dex":
			if a.is_empty():
				return "dex <n>"
			ps.combatant.dexterity = String(a[0]).to_int()
			said = "hunter %d has %d Dexterity" % [slot, ps.combatant.dexterity]
		"beast":
			if a.is_empty():
				return "beast <id>"
			var why := _swap_beast(c, String(a[0]).strip_edges())
			if why != "":
				return why
			said = "now fighting %s" % c.boss.name
		_:
			return "no such command: %s" % name
	host._broadcast_state()
	return said


## From the map (or a fight already under way), into a fight with `id`.
static func _fight(host: GameHost, a: PackedStringArray) -> String:
	if a.is_empty():
		return "fight <beast id>\n" + ", ".join(Content.list_boss_ids())
	var id := String(a[0]).strip_edges()
	if not (id in Content.list_boss_ids()):
		return "no such beast: %s\n%s" % [id, ", ".join(Content.list_boss_ids())]
	var r: Run = host._run
	var guard := 0
	while r.phase == Run.Phase.MAP and not r.available_nodes().is_empty() and guard < 30:
		guard += 1
		r.pick_node(int(r.available_nodes()[0]))
	if r.phase != Run.Phase.COMBAT or r.combat == null:
		host._broadcast_state()
		return "could not reach a fight from here (finish what is on screen, then try again)"
	_swap_beast(r.combat, id)
	r.sync()
	host._broadcast_state()
	return "now fighting %s" % r.combat.boss.name


## build_boss AND build_boss_adds, which have to name the same beast or the
## previous one's adds keep fighting for it. Asked of the LIST first: an
## unknown id gives back a 1 HP "Titan" that looks like broken beast data.
static func _swap_beast(c: Combat, id: String) -> String:
	if not (id in Content.list_boss_ids()):
		return "no such beast: %s\n%s" % [id, ", ".join(Content.list_boss_ids())]
	c.boss = Content.build_boss(id)
	c.adds = Content.build_boss_adds(id)
	return ""


static func _own(host: GameHost, slot: int, a: PackedStringArray) -> String:
	if a.is_empty():
		return "own <id>[,<id>...]"
	var made := _make(" ".join(a))
	if (made["cards"] as Array).is_empty():
		return "no card matched" + String(made["warn"])
	var deck: Array = host._run.decks[slot]
	for card in made["cards"]:
		deck.append(card)
	host._broadcast_state()
	return "added %d card(s) to hunter %d's deck (%d cards)%s" % [
		(made["cards"] as Array).size(), slot, deck.size(), String(made["warn"])]


## Card ids from "a,b c" — commas or spaces. Unknown ids are reported, not
## turned into blank cards. Returns {cards, warn}.
static func _make(text: String) -> Dictionary:
	var out: Array = []
	var bad: PackedStringArray = []
	for raw in text.replace(",", " ").split(" ", false):
		var id := String(raw).strip_edges()
		if id == "":
			continue
		var card := Content.make_card(id)
		if card.id == "":
			bad.append(id)
			continue
		out.append(card)
	return {"cards": out, "warn": ("\nunknown card: " + ", ".join(bad)) if not bad.is_empty() else ""}
