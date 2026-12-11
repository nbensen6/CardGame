## Per-player combat state (CLAUDE.md §2: each player has their own private hand,
## energy, and piles; the boss and board are shared). Pure /core data — no
## rendering/input/net. One of these per player in a Combat.
class_name PlayerState
extends RefCounted

var combatant: Combatant       # hp / block / name — the public bit shown on the board
var draw_pile: Array = []      # face-down; drawn from the back
var hand: Array = []           # PRIVATE — only this player (and the host) sees the cards
var discard_pile: Array = []
var exhaust_pile: Array = []   # cards burned/sacrificed this fight — never reshuffled back
var cost_reductions: Dictionary = {}  # card id -> permanent cost cut this fight (Burn Coal)
var energy: int = 0
var strength: int = 0          # added to this hunter's attack damage (buffs last the fight)
var foothold: int = 0          # how high THIS hunter has climbed (per-player — SotC)
var weak_point_damage: int = 0 # sigil damage dealt this visit; at the threshold the beast bucks you off
var ended_turn: bool = false   # this player has passed; others may still act this round
var prepared: String = ""      # a delayed effect armed this fight (e.g. "jetpack"), fires next turn
var rhythm: int = 0            # combo counter — +1 per timed card you LAND this turn (Frog); resets each turn
var play_counts: Dictionary = {}  # card id -> times played this fight (for scaling cards like Build Mech)
var powers: Dictionary = {}    # power card id -> stacks played this fight (backlog #57 — cards that stay played)
var discard_pending: int = 0    # cards Quick Purge still wants discarded, picked after its draw (Combat.resolve_discard)
var scry_pending: Array = []   # cards revealed off the top of draw_pile, awaiting Combat.resolve_scry
                                # (backlog #59); index 0 is the next card that would be drawn
var scry_floor: int = -1       # draw_pile.size() right after the first peek of the CURRENT
                                # pending batch (backlog #86 duty 2) — where resolve_scry() must
                                # reinsert kept cards so a topdeck/shuffle_in played while the
                                # scry is still open lands ABOVE them instead of being buried
                                # under a batch that was already "next to draw" before it was
                                # played. -1 = no batch open (see Combat.resolve_scry's own comment).
var sigil_rounds: int = 0      # consecutive enemy turns spent at/above the sigil (a "sigil_fatigue" limiter)
var light: int = 0             # the Lightbearer's own resource (backlog #47) — banks across turns, unlike energy
var cards_played_this_turn: int = 0  # resets each round (backlog #67 — a card's "nth_card"
                                # condition reads this); counts only cards that actually resolved,
                                # same "earlier plays only" idiom play_counts already uses
# Character signature passives (set from the chosen character; constant for the run)
var character: String = ""     # character id, for display
var climb_bonus: int = 0       # extra Height per climb card (Frog)
var char_attack_bonus: int = 0 # extra attack damage (Goblin Mech)
var ally_climb: int = 0        # when this hunter climbs, the ally also gains this Height (Mountain Climbers)
var poison_lift: int = 0       # when this hunter applies Wound, the ally climbs this much (Vine-Weaver)
var rhythm_bonus: bool = false # builds Rhythm from landed timed cards; each Rhythm adds 1 to its cards (Frog)

## Everything a mid-fight save needs to put this hunter back exactly where they
## were: the piles (as Card dicts, same trick decks use), and every scalar
## above. Character passives round-trip too since they can differ from a fresh
## Content.character_passive() lookup once a run relic or ascension touches them.
func to_dict() -> Dictionary:
	return {
		"name": combatant.name, "max_hp": combatant.max_hp,
		"hp": combatant.hp, "block": combatant.block,
		"draw_pile": _cards_to_dicts(draw_pile), "hand": _cards_to_dicts(hand),
		"discard_pile": _cards_to_dicts(discard_pile),
		"exhaust_pile": _cards_to_dicts(exhaust_pile),
		"cost_reductions": cost_reductions, "energy": energy, "strength": strength,
		"foothold": foothold, "weak_point_damage": weak_point_damage,
		"ended_turn": ended_turn, "prepared": prepared, "rhythm": rhythm,
		"play_counts": play_counts, "sigil_rounds": sigil_rounds, "light": light,
		"cards_played_this_turn": cards_played_this_turn,
		"powers": powers, "discard_pending": discard_pending, "scry_pending": _cards_to_dicts(scry_pending), "scry_floor": scry_floor,
		"character": character, "climb_bonus": climb_bonus, "rhythm_bonus": rhythm_bonus,
		"char_attack_bonus": char_attack_bonus, "ally_climb": ally_climb,
		"poison_lift": poison_lift,
		"frail": combatant.frail, "artifact": combatant.artifact, "thorns": combatant.thorns, "dexterity": combatant.dexterity,
		"intangible": combatant.intangible, "buffer": combatant.buffer, "plated_armour": combatant.plated_armour,
	}

static func from_dict(d: Dictionary) -> PlayerState:
	var ps := PlayerState.new()
	ps.combatant = Combatant.new(String(d.get("name", "")), int(d.get("max_hp", 1)))
	ps.combatant.hp = int(d.get("hp", ps.combatant.max_hp))
	ps.combatant.block = int(d.get("block", 0))
	ps.draw_pile = _cards_from_dicts(d.get("draw_pile", []))
	ps.hand = _cards_from_dicts(d.get("hand", []))
	ps.discard_pile = _cards_from_dicts(d.get("discard_pile", []))
	ps.exhaust_pile = _cards_from_dicts(d.get("exhaust_pile", []))
	ps.cost_reductions = (d.get("cost_reductions", {}) as Dictionary).duplicate()
	ps.energy = int(d.get("energy", 0))
	ps.strength = int(d.get("strength", 0))
	ps.foothold = int(d.get("foothold", 0))
	ps.weak_point_damage = int(d.get("weak_point_damage", 0))
	ps.ended_turn = bool(d.get("ended_turn", false))
	ps.prepared = String(d.get("prepared", ""))
	ps.rhythm = int(d.get("rhythm", 0))
	ps.play_counts = (d.get("play_counts", {}) as Dictionary).duplicate()
	ps.sigil_rounds = int(d.get("sigil_rounds", 0))
	ps.cards_played_this_turn = int(d.get("cards_played_this_turn", 0))
	ps.light = int(d.get("light", 0))
	ps.powers = (d.get("powers", {}) as Dictionary).duplicate(true)  # deep — values are {stacks, value} dicts
	ps.scry_pending = _cards_from_dicts(d.get("scry_pending", []))
	ps.discard_pending = int(d.get("discard_pending", 0))
	ps.scry_floor = int(d.get("scry_floor", -1))
	ps.character = String(d.get("character", ""))
	ps.rhythm_bonus = bool(d.get("rhythm_bonus", false))
	ps.climb_bonus = int(d.get("climb_bonus", 0))
	ps.char_attack_bonus = int(d.get("char_attack_bonus", 0))
	ps.ally_climb = int(d.get("ally_climb", 0))
	ps.poison_lift = int(d.get("poison_lift", 0))
	ps.combatant.frail = int(d.get("frail", 0))
	ps.combatant.artifact = int(d.get("artifact", 0))
	ps.combatant.thorns = int(d.get("thorns", 0))
	ps.combatant.dexterity = int(d.get("dexterity", 0))
	ps.combatant.intangible = int(d.get("intangible", 0))
	ps.combatant.buffer = int(d.get("buffer", 0))
	ps.combatant.plated_armour = int(d.get("plated_armour", 0))
	return ps

static func _cards_to_dicts(pile: Array) -> Array:
	var out: Array = []
	for c in pile:
		out.append((c as Card).to_dict())
	return out

static func _cards_from_dicts(pile: Array) -> Array:
	var out: Array = []
	for cd in pile:
		out.append(Card.from_dict(cd))
	return out
