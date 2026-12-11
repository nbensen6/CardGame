## Co-op turn-based combat — the authoritative game rules (CLAUDE.md §6, §7,
## build step 3). Deterministic and unit-testable: NO rendering, input, or net.
## Supports N players (1 for the solo loop, 2 for co-op) vs a shared boss.
##
## Round structure (co-op):
##   Player phase: every player refreshes block/energy and draws a fresh hand,
##                 then plays cards and ends their turn independently. A player
##                 who has ended can't act, but the round continues until ALL
##                 players have ended.
##   Enemy phase:  the boss performs its telegraphed move against its telegraphed
##                 target, then advances its pattern.
##   Repeat until the boss dies (WIN) or ANY player dies (LOSE) — so keeping your
##   ally alive matters, which is what the ally-targeting cards are for (§6).
##
## Determinism: pass a non-zero seed for reproducible shuffles (tests do this).
class_name Combat
extends RefCounted

enum Result { ONGOING, WIN, LOSE }
enum Phase { PLAYERS, ENEMY, OVER }

const HAND_SIZE := 5
const BASE_ENERGY := 3
const VULN_BONUS := 4    # extra damage each "exposed" (vulnerable) stack adds to a hit
const SIGIL_BONUS := 0   # no extra damage at the weak point (Nick, 2026-12-09: "remove the bonus from weak point on all cards"); a relic can still add some
## Cap on each hunter's climb (Height). Was 8, which the deeper climbs of
## 2026-08-16 would have clipped — the Sunken Warden's sigil is at 13.
const FOOTHOLD_MAX := 16
const ARMORED_DIVISOR := 4  # below the weak point the hide is armored: attacks chip 1/ARMORED_DIVISOR
# Grip (Shadow-of-the-Colossus climb tension): climbing between safe holds is a
# race against a real-time grip timer that lives on the CLIENT (like a timed
# card's throw). When it runs out mid-climb the client reports a fall; the core
# just needs to know what's SAFE (the base, a ledge, or the sigil) and how to drop
# a hunter. See is_secure(), next_safe_height(), fall(), and the sweep handling.
const FALL_DAMAGE := 3   # damage taken when grip runs out and a hunter falls to the base
const RIFT_PER_GAP := 2  # extra 'rift' damage per Height between the hunters — climb together
const SIGIL_FATIGUE_DAMAGE := 4  # a "sigil_fatigue" limiter's chip damage per round camped past its allowance

# Named trigger moments (backlog #43): before this, a relic/passive that cared
# "when does this fire" was wired into its own call site — energy_handoff read
# straight out of end_turn(), block_carries out of _begin_round(), and every
# new one like them cost combat.gd another special-cased branch. These five
# names are the whole set of moments anything in a fight can care about; see
# _on()/_fire() below for how something subscribes to one.
const MOMENT_TURN_START := "turn_start"
const MOMENT_TURN_END := "turn_end"
const MOMENT_CARD_PLAYED := "card_played"
const MOMENT_DAMAGE_TAKEN := "damage_taken"
const MOMENT_HUNTER_CLIMBS := "hunter_climbs"
# backlog #70: fires once per hunter, before round 1's hand is drawn — the
# moment a relic (or a boon that granted one) or a power gets to already be
# "on" when the fight begins, instead of only Innate (#28) having an opening
# effect. Named separately from turn_start because it must fire exactly ONCE
# per fresh fight, never on a mid-fight save reload — see start() below.
const MOMENT_FIGHT_START := "fight_start"

# Graded timing (backlog #33): a timed card's throw used to be a bare hit/miss
# bool. It's now a quality tier so a hit dead-centre pays more than a hit
# scraping the edge of the same green zone. TIMING_PERFECT reproduces exactly
# what a plain "hit" always paid (preview()/play_card() both default to it,
# so every untouched caller — every existing test, and the network command
# format — keeps behaving byte-identical to before this landed). Only a
# caller that explicitly threads a lower tier through (CardView's graded
# zone, see ui/card_view.gd) ever sees the new GOOD scaling.
const TIMING_MISS := 0
const TIMING_GOOD := 1
const TIMING_PERFECT := 2
# TIMING_GOOD_SCALE now lives in Feel (game/core/feel.gd), as a static var so it can
# be changed in the running game. Readers below say Feel.TIMING_GOOD_SCALE.

# A card's optional `condition` (backlog #67) — a question about the board,
# asked in preview() so the printed card and the real play never disagree.
const COND_ABOVE_SIGIL := "above_sigil"    # this hunter's foothold >= the Titan's sigil height
const COND_ALLY_HANGING := "ally_hanging"  # the ally has climbed off the ground (foothold > 0)
const COND_NTH_CARD := "nth_card"          # this play is at least the Nth card this hunter has
                                            # played this round (value = N; counts EARLIER plays
                                            # only, same idiom play_counts already uses, so the
                                            # Nth card itself is the one that first meets it)

var players: Array = []  # Array[PlayerState], index = player slot
var boss: Boss
# backlog #63: secondary enemies alongside the boss — "adds" clinging to the
# beast (a parasite, a guardian on a hold). Real Boss instances (Boss extends
# Combatant, so take_damage/gain_block/thorns all work for free) built from
# the boss's own "adds" data (Content.build_boss_adds) — deliberately NOT
# separate bosses.json top-level entries, so they carry no art-coverage
# requirement (Content.boss_ids() only walks top-level keys) and no beast
# pool/move-pattern requirement either. Empty for every beast that doesn't
# define any, so every existing single-boss fight is unaffected.
var adds: Array = []  # Array[Boss]
var round_num: int = 1
var phase: int = Phase.PLAYERS
var log: Array = []

# Run-summary stats (backlog #39) — accumulated for THIS fight only; Run.sync()
# folds them into the run-wide totals once the fight ends, so a fight left
# mid-flight by a save isn't double-counted (see Combat's own to_dict below,
# which carries these so a reloaded fight keeps counting from the right spot).
var damage_dealt_total: int = 0
var cards_played_total: int = 0
var highest_climb: int = 0

# backlog #86 duty 2: which Combatant actually landed the killing hit, so
# Run.sync()'s "died_to" can name an add (e.g. Root Tendril) rather than
# always blaming the main boss standing next to it. Only set by _boss_hits()
# when that specific hit is what brings a hunter to 0 hp; a death from fall
# damage or a limiter's own chip (neither routes through _boss_hits) leaves
# this at "" and Run.sync() falls back to combat.boss.name for those.
var last_attacker_name: String = ""

var _rng := RandomNumberGenerator.new()
var _forced_target: int = -1  # a "taunt" this round overrides the boss's target

# Team relic modifiers (from Run) — flat bonuses applied each fight.
var _energy_bonus: int = 0
var _attack_bonus: int = 0
var _round_block: int = 0
var _mods: Dictionary = {}  # rule-changing relic totals (see Run.relic_totals)
var _hooks: Dictionary = {}  # moment name -> Array[Callable] (backlog #43)

## decks[i] and combatants[i] belong to player i. The trailing bonuses come from
## the team's relics (see Run) — 0 in a plain fight.
func _init(decks: Array, combatants: Array, p_boss: Boss, seed_value: int = 0,
		energy_bonus: int = 0, attack_bonus: int = 0, round_block: int = 0,
		start_strength: int = 0, player_passives: Array = [],
		run_mods: Dictionary = {}) -> void:
	_mods = run_mods
	# Registered unconditionally, not gated on _mod() here: from_dict() below
	# constructs with the default empty _mods and only overwrites it AFTER
	# _init returns, so a handler that checked _mod() at registration time
	# would silently stay unwired on a fight reloaded from a save. Each
	# handler reads _mod() live, at fire time, instead — same as every other
	# _mod() call in this file already does.
	_on(MOMENT_TURN_START, Callable(self, "_handle_block_carries"))
	_on(MOMENT_TURN_END, Callable(self, "_handle_energy_handoff"))
	_on(MOMENT_TURN_END, Callable(self, "_handle_power_effects"))
	_on(MOMENT_CARD_PLAYED, Callable(self, "_handle_timed_rhythm"))
	_on(MOMENT_FIGHT_START, Callable(self, "_handle_opening_relics"))
	boss = p_boss
	adds = Content.build_boss_adds(boss.id)  # backlog #63 — [] unless the beast's own data defines any
	_energy_bonus = energy_bonus
	_attack_bonus = attack_bonus
	_round_block = round_block
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	for i in range(combatants.size()):
		var ps := PlayerState.new()
		ps.combatant = combatants[i]
		ps.strength = start_strength  # relic: begin the fight with Strength
		ps.combatant.dexterity = _mod("start_dexterity")  # relic: begin the fight with Dexterity (#60)
		ps.foothold = mini(_mod("start_foothold"), FOOTHOLD_MAX)  # relic: start partway up
		if i < player_passives.size():
			_apply_passive(ps, player_passives[i])
		ps.draw_pile = (decks[i] as Array).duplicate()
		_shuffle(ps.draw_pile)
		for dc in ps.draw_pile:
			_deal_offer(dc)
		players.append(ps)

## Set a hunter's character signature passive (constant for the run).
func _apply_passive(ps: PlayerState, passive: Dictionary) -> void:
	ps.character = String(passive.get("character", ""))
	ps.rhythm_bonus = bool(passive.get("rhythm", false))   # Nick, 2026-12-08: Rhythm is the Frog's own
	var value := int(passive.get("value", 0))
	match String(passive.get("type", "")):
		"climb_bonus": ps.climb_bonus = value
		"attack_bonus": ps.char_attack_bonus = value
		"ally_climb": ps.ally_climb = value
		"poison_lift": ps.poison_lift = value

func start() -> void:
	# Fires exactly once per fresh fight (from_dict, the mid-fight-save reload
	# path, bypasses start() entirely — see its own comment) so an opener never
	# re-applies itself every time a save is loaded.
	for ps in players:
		_fire(MOMENT_FIGHT_START, {"player": ps})
	_begin_round()

# --- Queries --------------------------------------------------------------

func player_count() -> int:
	return players.size()

## The ally a player's ally-targeting cards help. 2-player: the other player.
func ally_index(pi: int) -> int:
	return (pi + 1) % players.size()

## True when `pi` actually has a distinct ally to target. False only in a
## 1-player fight, where `ally_index(pi) == pi` and "the ally" collapses back
## onto the caster (#86 duty 3) -- a stated but never-exercised mode (this
## class's own header claims "1 for the solo loop"; the shipped solo mode
## actually seats two hunters under one player, so `players.size() == 1` had
## never once run, not even in this suite, before the tests this guard ships
## with). Any effect that means "send this to your partner" must check it
## first, or a fight with no second player either double-grants a card that
## also has a self component (Canopy: block 5 + ally_block 5 would land 10
## Block on the one hunter instead of 5) or silently self-echoes a card that
## has none (Cover would hand its lone player 6 Block from nowhere).
func has_ally(pi: int) -> bool:
	return ally_index(pi) != pi

## "Roped together" (ally_climb, Mountain Climbers' passive) lifts the ally by the
## same amount whenever THIS hunter's own foothold rises, from ANY source — a played
## card, a climb potion, a fired Jetpack, or another card lifting THEM directly
## (ally_grip/sac_ally_grip/pull_ally/poison_lift). Called from `pi`'s own side after
## every foothold-raising event, whichever side of the play caused it, so it also
## catches a Mountain Climbers hunter being climbed BY their ally rather than
## climbing themselves — a card like Hoist (pure ally_grip) used to leave them
## behind because only the acting player's own climb was ever checked (#86 duty 2).
##
## Gated on has_ally(pi) (#86 duty 2): every caller so far happens to already sit
## behind its own has_ally() check EXCEPT the plain "I just climbed" call after a
## card's own grip/targets_hold resolves — that one fires unconditionally on every
## climb. In a 1-player fight ally_index(pi) collapses onto pi itself, so a lone
## Mountain Climbers hunter (ally_climb > 0 is their whole passive) would rope
## themselves: `roped` and `ps` become the SAME PlayerState, and the line below
## would add ally_climb on top of the climb that just triggered it, doubling their
## own Height gain. Guarding here, at the one shared choke point, protects every
## caller uniformly instead of relying on each call site to remember its own gate.
func _lift_roped_ally(pi: int, foothold_before: int) -> void:
	var ps: PlayerState = players[pi]
	if ps.foothold > foothold_before and ps.ally_climb > 0 and has_ally(pi):
		var roped: PlayerState = players[ally_index(pi)]
		roped.foothold = mini(roped.foothold + ps.ally_climb, FOOTHOLD_MAX)
		_log("%s is roped — %s climbs +%d." % [ps.combatant.name, roped.combatant.name, ps.ally_climb])

## True when hunter `pi` has climbed high enough to strike the beast's sigil.
func sigil_reached(pi: int) -> bool:
	if pi < 0 or pi >= players.size():
		return false
	return boss.weak_point_height > 0 and players[pi].foothold >= boss.weak_point_height

## A hunter is "secure" when resting on a safe hold — the base, a ledge, or the
## sigil. Between holds they're clinging, and the client's real-time grip timer is
## counting down. (A low-sigil Titan isn't climbed, so a hunter is always secure.)
func is_secure(pi: int) -> bool:
	if pi < 0 or pi >= players.size():
		return true
	if boss.weak_point_height <= 0:
		return true
	var fh: int = players[pi].foothold
	if fh <= 0 or fh >= boss.weak_point_height:
		return true
	for l in boss.ledges:
		if Boss.hold_height(l) == fh and Boss.hold_safe(l):
			return true
	return false

## The next safe hold strictly above a hunter — the ledge (or sigil) they're
## climbing toward. Returns their current height if there's nothing above (secure
## at the top). Drives the "reach Height N" prompt in the view. An unsafe named
## hold (#24) doesn't count as a valid rest stop, same as a bare gap in the wall.
func next_safe_height(pi: int) -> int:
	if pi < 0 or pi >= players.size() or boss.weak_point_height <= 0:
		return 0
	var fh: int = players[pi].foothold
	var best := boss.weak_point_height  # the sigil is the ultimate hold
	for l in boss.ledges:
		if not Boss.hold_safe(l):
			continue
		var lv := Boss.hold_height(l)
		if lv > fh and lv < best:
			best = lv
	return best if best > fh else fh

## True when `height` names an actual hold on this Titan — a ledge (any
## safety) or the sigil itself — rather than an arbitrary number.
func _is_named_hold(height: int) -> bool:
	if height > 0 and height == boss.weak_point_height:
		return true
	for l in boss.ledges:
		if Boss.hold_height(l) == height:
			return true
	return false

## Where a targets_hold card actually climbs to: the requested Height if it
## names a real hold above the hunter's current one, else the nearest safe
## hold above (the sensible default until item 25's drag UI supplies a
## deliberate choice — see Card.targets_hold).
func _resolve_hold_target(pi: int, requested_height: int) -> int:
	var ps: PlayerState = players[pi]
	if requested_height > ps.foothold and _is_named_hold(requested_height):
		return requested_height
	return next_safe_height(pi)

## The highest safe hold strictly below a Height (a ledge, or the base). Where a
## hunter lands when the beast shakes them down a hold.
## Where every knockdown lands a hunter: the sigil buck, the Claw Sweep and
## the Meteor all throw you to the beginning (Nick, 2026-12-11).
const KNOCKDOWN_TO := 0


func _hold_below(height: int) -> int:
	var best := 0
	for l in boss.ledges:
		if not Boss.hold_safe(l):
			continue
		var lv := Boss.hold_height(l)
		if lv < height and lv > best:
			best = lv
	return best

## The client reports a hunter lost their grip (its real-time timer emptied while
## they were between holds). Drop them to the base with a knock. Authoritative:
## if they've since reached a hold, this is a no-op (a stale/racing report).
func fall(pi: int) -> void:
	if pi < 0 or pi >= players.size() or is_secure(pi):
		return
	var ps: PlayerState = players[pi]
	var soft := _mod("soft_fall") > 0
	ps.foothold = _hold_below(ps.foothold) if soft else 0  # relic: land on the nearest hold, not the base
	ps.weak_point_damage = 0
	var fall_dmg: int = 0 if _mod("fall_safe") > 0 else FALL_DAMAGE
	if fall_dmg > 0:
		ps.combatant.take_damage(fall_dmg)
	_log("%s loses their grip and falls! (-%d, %s)" % [ps.combatant.name, fall_dmg,
		"catches a hold" if soft else "back to the base"])
	_check_end()

## The player the boss's next single-target attack will hit (telegraphed).
## A "taunt" this round overrides it; otherwise it rotates by round.
func boss_target_index() -> int:
	if _forced_target >= 0:
		return _forced_target
	return (round_num - 1) % players.size()

func can_play(pi: int, ci: int) -> bool:
	if phase != Phase.PLAYERS:
		return false
	if pi < 0 or pi >= players.size():
		return false
	var ps: PlayerState = players[pi]
	if ps.ended_turn:
		return false
	if ci < 0 or ci >= ps.hand.size():
		return false
	var card: Card = ps.hand[ci]
	if card.pull_ally > 0 and has_ally(pi):  # a grapple must have someone to pull (Nick): ally
		# below, within reach. Gated on has_ally (#86 duty 2): with no ally the gap below is
		# always exactly 0, and `gap <= 0` was written to mean "nobody in range yet" -- that
		# collapsed a pull_ally card to permanently unplayable in a 1-player fight instead of
		# playable-and-inert like every other pure-ally card (the effect itself already no-ops
		# gracefully with a "no ally in grapple range" log once it's allowed to run).
		var gap: int = ps.foothold - int(players[ally_index(pi)].foothold)
		# Out of range/level, Grappling Arm (pull_ally and nothing else) is
		# deliberately UNPLAYABLE here (Nick) -- there's genuinely nothing left
		# for it to do. But Chain Lift/Guide Rope (+ally_block) and Tongue Grab
		# (+rhythm) pair the pull with a second, position-independent effect,
		# and this same gate was blocking THAT effect too the instant the pull
		# alone fell out of range -- the whole card greyed out even though half
		# of it still had something to do. Only hard-block when the pull really
		# is the card's entire reason to exist; a card with another live effect
		# falls through, and the pull itself still no-ops gracefully below
		# ("no ally in grapple range"), same idiom every other ally field uses.
		var pull_is_whole_card: bool = card.ally_block == 0 and card.rhythm == 0
		# Two-way (pull_choice): either hunter may be the higher one, only the
		# distance counts.
		var reach_gap := absi(gap) if card.pull_choice else gap
		# Grappling Arm reaches anywhere (Nick, 2026-12-10: "no limit, let it reach them anywhere").
		if (reach_gap <= 0 or (reach_gap > card.pull_ally and not card.pull_choice)) and pull_is_whole_card:
			return false
	if card.light_cost > ps.light:  # the Lightbearer's own currency — a second cost on top of energy (backlog #47)
		return false
	# Meld does nothing but fuse two OTHER cards, so without two it is dead:
	# allowing the play sent the client into a pick it could never finish (the
	# playtester, 2026-09-22: Meld as the last card, clicks toggled the pick on
	# and off forever) and here would only eat the energy and the card.
	# Burn/cheapen cards stay playable — Detonator still deals its damage with
	# nothing to burn — and the client plays them straight when there is
	# nothing to pick.
	if card.meld and ps.hand.size() - 1 < 2:
		return false
	# Quick Purge drew and is waiting for its discards: those come first.
	if ps.discard_pending > 0:
		return false
	return effective_cost(pi, card) <= ps.energy

## The two halves' names meshed into one (Nick, 2026-12-10: "when a combined
## card is made can we have the names of the 2 cards meshed together"). Two
## names of more than one word keep the first card's lead and the second's last
## word (Sweeping Strike + Bramble Wall = Sweeping Wall); two single words are
## blended at their vowels (Slash + Hop = Slop, Hop + Slash = Hash). A blend
## that comes out too short or the same as a half falls back to both words.
static func mesh_names(a: String, b: String) -> String:
	var plus := a.ends_with("+") or b.ends_with("+")
	a = a.trim_suffix("+").strip_edges()
	b = b.trim_suffix("+").strip_edges()
	var wa := a.split(" ", false)
	var wb := b.split(" ", false)
	if wa.is_empty() or wb.is_empty():
		return (a + b) + ("+" if plus else "")
	var out := ""
	if a == b:
		out = "Twin " + a
	elif wa.size() > 1 or wb.size() > 1:
		var lead := " ".join(wa.slice(0, wa.size() - 1)) if wa.size() > 1 else wa[0]
		out = lead + " " + wb[wb.size() - 1]
		if out == a or out == b:
			out = wa[0] + " " + " ".join(wb)
	else:
		out = _blend_word(wa[0], wb[0])
		if out.length() < 3 or out.to_lower() == a.to_lower() or out.to_lower() == b.to_lower():
			out = a + " " + b
	return out + ("+" if plus else "")


const _VOWELS := "aeiouy"
## Head of `x` up to its last vowel sound (a final silent e doesn't count),
## tail of `y` from its first vowel: Slash + Hop = Sl + op.
static func _blend_word(x: String, y: String) -> String:
	var lx := x.to_lower()
	var end := lx.length()
	if end > 2 and lx.ends_with("e") and not _VOWELS.contains(lx[end - 2]):
		end -= 1
	var cut := -1
	var i := end - 1
	while i >= 0 and not _VOWELS.contains(lx[i]):
		i -= 1
	while i >= 0 and _VOWELS.contains(lx[i]):
		cut = i
		i -= 1
	if cut <= 0:
		cut = maxi(1, lx.length() / 2)
	var ly := y.to_lower()
	var start := 0
	while start < ly.length() and not _VOWELS.contains(ly[start]):
		start += 1
	if start >= ly.length():
		start = ly.length() / 2
	var s := x.substr(0, cut) + ly.substr(start)
	return s.substr(0, 1).to_upper() + s.substr(1)


## Fuse two cards into one: EVERY effect carries over (Nick's bug: goblin cards
## live on special fields — prepare/pull_ally/block_per_play/create/timed_hits —
## and the old fusion dropped them, so melds "didn't do both effects"). Numeric
## effects add; flags OR; one-of-a-kind effects (prepare/create) take whichever
## card has one. If either was timed the result is one timed card carrying both
## timed bonuses and the LONGER chain. Only `meld` itself doesn't carry (no
## recursive fuse-cards).
const _RARITY_RANK := {"common": 0, "uncommon": 1, "rare": 2}
func _meld_cards(a: Card, b: Card) -> Card:
	return Card.from_dict({
		"id": "meld_%s_%s" % [a.id, b.id],
		"name": mesh_names(a.name, b.name),
		# backlog #86 duty 2 — "power" wins over "attack"/"skill": a power card
		# melded into anything used to come out "attack" or "skill" because this
		# line only ever checked those two, so the fused card silently lost its
		# whole recurring payoff (never went to ps.powers, power_effect/value
		# weren't even copied below). Losing the attack-only strength bonus on
		# the melded damage is the smaller loss of the two.
		"type": "power" if (a.type == "power" or b.type == "power") \
			else ("attack" if (a.type == "attack" or b.type == "attack") else "skill"),
		# An X-cost card (backlog #29, sentinel -1) melded with anything stays
		# X-cost — summing -1 into an ordinary cost would corrupt the sentinel
		# into a real (wrong) number instead of "all remaining energy".
		"cost": -1 if (a.cost == -1 or b.cost == -1) else maxi(0, a.cost + b.cost - 1),
		"damage_per_x": a.damage_per_x + b.damage_per_x,
		"block_per_x": a.block_per_x + b.block_per_x,
		"damage": a.damage + b.damage,
		"block": a.block + b.block,
		"block_per_play": a.block_per_play + b.block_per_play,
		"damage_per_exhausted": a.damage_per_exhausted + b.damage_per_exhausted,
		"block_per_exhausted": a.block_per_exhausted + b.block_per_exhausted,
		"ally_block": a.ally_block + b.ally_block,
		"ally_energy": a.ally_energy + b.ally_energy,
		"vulnerable": a.vulnerable + b.vulnerable,
		"taunt": a.taunt or b.taunt,
		"grip": a.grip + b.grip, "targets_hold": a.targets_hold or b.targets_hold,
		"ally_grip": a.ally_grip + b.ally_grip,
		"ally_grip_per_rhythm": a.ally_grip_per_rhythm + b.ally_grip_per_rhythm,
		"pull_ally": maxi(a.pull_ally, b.pull_ally), "pull_choice": a.pull_choice or b.pull_choice,
		"sac_ally_grip": a.sac_ally_grip + b.sac_ally_grip,
		"exhaust_pick": a.exhaust_pick or b.exhaust_pick, "discard_pick": a.discard_pick or b.discard_pick,
		"cheapen_pick": a.cheapen_pick or b.cheapen_pick,
		"cheapen_amount": maxi(a.cheapen_amount, b.cheapen_amount),
		"prepare": a.prepare if a.prepare != "" else b.prepare,
		"create": a.create if a.create != "" else b.create,
		# Build Tool (Nick, 2026-12-07): its pool, offer and Burn travel with
		# whichever side's create won above; Burn ORs like retain/ethereal.
		"create_pool": a.create_pool if (a.create != "" or a.create_pool != "") else b.create_pool,
		"create_offer": a.create_offer if (a.create != "" or a.create_pool != "") else b.create_offer,
		"create_burn": a.create_burn if (a.create != "" or a.create_pool != "") else b.create_burn,
		"burn": a.burn or b.burn,
		"timed": a.timed or b.timed,
		"timed_hits": maxi(a.timed_hits, b.timed_hits),
		"timed_grip": a.timed_grip + b.timed_grip,
		"timed_damage": a.timed_damage + b.timed_damage,
		"timed_block": a.timed_block + b.timed_block,
		"timed_ally_block": a.timed_ally_block + b.timed_ally_block,
		"damage_per_vulnerable": a.damage_per_vulnerable + b.damage_per_vulnerable,
		"damage_per_foothold": a.damage_per_foothold + b.damage_per_foothold,
		"damage_per_ally_foothold": a.damage_per_ally_foothold + b.damage_per_ally_foothold,
		"damage_per_rhythm": a.damage_per_rhythm + b.damage_per_rhythm,
		"rhythm": a.rhythm + b.rhythm,
		"grip_per_rhythm": a.grip_per_rhythm + b.grip_per_rhythm,
		"damage_per_wound": a.damage_per_wound + b.damage_per_wound,
		"strength": a.strength + b.strength,
		"dexterity": a.dexterity + b.dexterity,
		"wound": a.wound + b.wound,
			"frail": a.frail + b.frail,
			"thorns": a.thorns + b.thorns,
			"intangible": a.intangible + b.intangible,
			"buffer": a.buffer + b.buffer,
			"plated_armour": a.plated_armour + b.plated_armour,
			"discard": a.discard + b.discard,
			"damage_per_discarded": a.damage_per_discarded + b.damage_per_discarded,
			"block_per_discarded": a.block_per_discarded + b.block_per_discarded,
		"hits": maxi(a.hits, b.hits),
		"draw": a.draw + b.draw,
		"hits_all_enemies": a.hits_all_enemies or b.hits_all_enemies,
		"icon": a.icon if a.icon != "" else b.icon,
		"target": "enemy",
		"text": "%s  +  %s" % [a.text, b.text],
		# backlog #86 duty 2 — these five (light_gain/light_cost/damage_per_light/
		# ally_heal/scry) are backlog #47/#59 fields added after this dict was
		# written and never backfilled here, same "hand-copied field list drifts"
		# bug the Card.to_dict/from_dict parity test already guards against for
		# saves — this dict has no such test, so a meld of e.g. Spark + Peer Ahead
		# silently granted neither Light nor a Scry.
		"light_gain": a.light_gain + b.light_gain,
		"light_cost": a.light_cost + b.light_cost,
		"damage_per_light": a.damage_per_light + b.damage_per_light,
		"ally_heal": a.ally_heal + b.ally_heal,
		"scry": a.scry + b.scry,
		# String/dict "single slot" effects follow the same idiom `prepare`/
		# `create` above already use: keep A's if A set one, else B's. A
		# condition_bonus is paired with whichever condition was actually kept,
		# so a bonus never rides on the wrong (dropped) condition.
		"topdeck": a.topdeck if a.topdeck != "" else b.topdeck,
		"shuffle_in": a.shuffle_in if a.shuffle_in != "" else b.shuffle_in,
		"tutor": a.tutor if a.tutor != "" else b.tutor,
		"condition": a.condition if not a.condition.is_empty() else b.condition,
		"condition_bonus": a.condition_bonus if not a.condition.is_empty() else b.condition_bonus,
		# backlog #86 duty 2 — same "hand-copied field list drifts" bug this dict
		# has now been caught missing SIX times (type, light/scry, retain/
		# ethereal, enchant, and now this): rule_upgrade (#66) is what a
		# campfire sharpen applies INSTEAD of the generic number bump, so
		# dropping it here doesn't just lose an effect, it changes what
		# sharpening a melded card does later — e.g. melding Reckless Swing
		# (rule_upgrade drops Ethereal) meant the fused card could never be
		# cured of Ethereal at a campfire; it silently fell back to a numeric
		# bump instead, same one-of-a-kind idiom as condition/prepare above.
		"rule_upgrade": a.rule_upgrade if not a.rule_upgrade.is_empty() else b.rule_upgrade,
		# backlog #86 duty 2 — power_value is paired with whichever side's
		# power_effect was actually kept (the condition/condition_bonus idiom
		# just above), not summed: a non-power card melded with a power card
		# has power_value 0 already, but two DIFFERENT power cards melded
		# together must not add a stray second effect's number onto the one
		# effect that survives the one-of-a-kind pick.
		"power_effect": a.power_effect if a.power_effect != "" else b.power_effect,
		"power_value": a.power_value if a.power_effect != "" else b.power_value,
		# backlog #86 duty 2 — same "hand-copied field list drifts" bug this dict
		# has already been caught missing twice (power_effect/type, then
		# light/scry/topdeck): retain/ethereal decide what end_turn() does with
		# the FUSED card if it's still in hand — dropping them silently turned a
		# meld of e.g. Bunker Down (retain) into an ordinary card that gets
		# discarded instead of kept. `innate` is deliberately not carried: it
		# only ever matters for a card sitting in draw_pile at the opening draw
		# (_draw_innate), and a melded card is created straight into hand, so it
		# can never reach that check either way.
		"retain": a.retain or b.retain,
		"ethereal": a.ethereal or b.ethereal,
		# backlog #86 duty 2 — same "hand-copied field list drifts" bug this dict
		# has been caught missing three times already (type, light/scry, retain/
		# ethereal): enchant is a single slot (Card.enchanted_copy() replaces
		# rather than stacks), so it follows the same "keep A's if set, else B's"
		# idiom as prepare/create/topdeck above rather than being summed.
		# Dropping it silently stripped e.g. "Cheap" (cost_cut) or "Sure"
		# (auto_nail) off an enchanted card the moment it went into a meld.
		"enchant": a.enchant if a.enchant != "" else b.enchant,
		# backlog #86 duty 2 — the SEVENTH instance of this same drift: rarity/
		# foil/borderless/upgraded/status were never in this dict at all, so
		# Card.from_dict() silently defaulted every one of them (rarity
		# "common", the rest false). Booleans OR the same way taunt/retain/
		# ethereal already do above; rarity keeps whichever side is rarer, so
		# fusing a common into a rare never reports the fused card as common.
		"rarity": a.rarity if _RARITY_RANK.get(a.rarity, 0) >= _RARITY_RANK.get(b.rarity, 0) else b.rarity,
		"foil": a.foil or b.foil,
		"borderless": a.borderless or b.borderless,
		"upgraded": a.upgraded or b.upgraded,
		"status": a.status or b.status,
	})

## A card's cost for a hunter, after any permanent Burn Coal reductions.
## `cost == -1` is the X-cost sentinel (backlog #29): it always costs exactly
## whatever energy the hunter currently has, so playing it always drains them
## to zero — permanent reductions don't apply to a cost that isn't a fixed
## number to begin with.
func effective_cost(pi: int, card: Card) -> int:
	if pi < 0 or pi >= players.size():
		return card.cost
	if card.cost == -1:
		return players[pi].energy
	var cost := maxi(0, card.cost - int(players[pi].cost_reductions.get(card.id, 0)))
	if String(card.enchant_data().get("effect", "")) == "cost_cut":  # "Cheap" (backlog #50)
		cost = maxi(0, cost - int(card.enchant_data().get("value", 0)))
	return cost

func result() -> int:
	if boss.is_dead():
		return Result.WIN
	for ps in players:
		if ps.combatant.is_dead():
			return Result.LOSE
	return Result.ONGOING

func is_over() -> bool:
	return phase == Phase.OVER

# --- Player actions -------------------------------------------------------

## Player pi plays the card at hand index ci. `timing_hit` is the result of a
## What a card will actually DO right now, for this hunter, in this board state.
##
## ONE formula with two callers: `play_card` resolves with it, and the host puts the
## same numbers on the card face so the player never does the arithmetic. That single
## source is the whole point — a second copy would drift the moment a scaling field is
## added, and the card would start lying about its own effect.
##
## `nailed` picks the timed branch: a timed card's bonus applies only on a hit, so the
## view can show both outcomes ("3 → 7"). Untimed cards ignore it.
##
## `quality` (backlog #33) grades HOW WELL a hit landed once `nailed` is true —
## TIMING_PERFECT (the default, so every caller that doesn't pass it explicitly
## behaves exactly as before this landed) pays the timed bonus in full;
## TIMING_GOOD pays Feel.TIMING_GOOD_SCALE of it. It's meaningless when `nailed` is
## false — there's no bonus to grade.
##
## `x_spent` (backlog #29) is how much energy an X-cost card drained — it feeds
## `damage_per_x`/`block_per_x`. Left at -1 (the default), it's read live off
## `ps.energy`, which is correct for a DISPLAY preview (called before the card
## is played, energy still full). `play_card` passes the captured amount
## explicitly instead, since by the time it previews the resolved play it has
## already spent that energy down to zero. Cards that aren't X-cost never set
## `damage_per_x`/`block_per_x`, so this is a no-op for them either way.
##
## `light_before` (backlog #86 duty 2) is the SAME fix, for `damage_per_light`
## (#47): left at -1, it's read live off `ps.light`, correct for a DISPLAY
## preview taken before the card is played. `play_card` spends `card.light_cost`
## off `ps.light` before it calls this for the resolved play (same "win or
## fumble" timing `x_spent`'s own energy drain uses) — without threading the
## pre-spend amount through the same way `x_spent` already does, a card
## carrying BOTH `light_cost` and `damage_per_light` (unreachable on a single
## authored card today, but real the moment two cards combine that way — see
## Combat._meld_cards, which already sums both fields independently, e.g.
## Flare + Sunburst) would scale its own bonus off the Light left AFTER paying
## for itself instead of the Light banked when the player saw the card and chose
## to play it, silently dealing less than its own live preview just promised.
##
## Which creature's Wound stack a card's `damage_per_wound` should read, and
## the same creature play_card's own Poison/Frail redirect lands on — one
## question, shared, so the two can't independently drift the way they did
## before this fix (backlog #86 duty 2: preview() always read `boss.wound`
## even when play_card's `debuff_target` was about to Poison an add instead).
## -1 (every caller before `enemy_index` existed) and a dead/out-of-range
## index both mean "the boss", exactly as before this param existed.
func _wound_target(enemy_index: int) -> Boss:
	if enemy_index >= 0 and enemy_index < adds.size() and not (adds[enemy_index] as Boss).is_dead():
		return adds[enemy_index]
	return boss

## The damage NUMBER never depends on which enemy it will land on (backlog
## #63 — same as Slay-the-Spire: a card doesn't do less to an add than to the
## boss), with one exception: `damage_per_wound` pays out on whichever
## creature the Poison itself would land on (see `_wound_target` — an add can
## carry its own Wound since the `_adds_turn()` bleed fix, backlog #86 duty 2).
## `damage_per_vulnerable` stays boss-only regardless of target — Vulnerable
## itself never redirects to an add (see play_card's own `card.vulnerable`
## branch), so there is no add-side stack to read. Who the DAMAGE actually
## lands on is decided at play time (see `enemy_index` on play_card()), not
## here — only the wound bonus's SOURCE depends on it.
func preview(pi: int, card: Card, nailed: bool = true, quality: int = TIMING_PERFECT,
		x_spent: int = -1, enemy_index: int = -1, light_before: int = -1) -> Dictionary:
	var ps: PlayerState = players[pi]
	var mate: PlayerState = players[ally_index(pi)]
	var hit := card.timed and nailed
	var scale := 0.0
	if hit:
		scale = 1.0 if quality >= TIMING_PERFECT else (Feel.TIMING_GOOD_SCALE if quality >= TIMING_GOOD else 0.0)
	# play_card() files the card in its pile BEFORE this runs, so the card being
	# played is not counted: Refuse Wall with an empty discard pile gave 3 Block,
	# not 2 (Nick, 2026-12-08: "is the card counting itself?").
	var exhausted := ps.exhaust_pile.size() - (1 if ps.exhaust_pile.has(card) else 0)
	var discarded := ps.discard_pile.size() - (1 if ps.discard_pile.has(card) else 0)  # backlog #62 — read BEFORE this play's own
	# A card that discards AND hoards discards first (Nick, 2026-12-09: "make
	# landfill have discard a card first then apply the hoard bonus"): count
	# the cards its own discard will add, as many as the rest of the hand holds.
	if card.discard > 0:
		discarded += mini(card.discard, ps.hand.size() - (1 if ps.hand.has(card) else 0))
	# effects (including its own `discard`, resolved later in play_card) touch the pile,
	# same "counts only earlier plays" idiom damage_per_exhausted already uses.
	# Hoard is a flat bonus: +1 for every 2 cards in the discard pile, rounded
	# down (Nick, 2026-12-09: "not be rounded up. just every 2 cards"). The *_per_discarded
	# fields only say whether a card has it.
	var hoard := discarded / 2
	var prior := int(ps.play_counts.get(card.id, 0))
	var x := x_spent if x_spent >= 0 else (ps.energy if card.cost == -1 else 0)
	var light := light_before if light_before >= 0 else ps.light

	var dmg := card.damage + card.damage_per_vulnerable * boss.vulnerable \
		+ card.damage_per_foothold * ps.foothold + card.damage_per_rhythm * ps.rhythm \
		+ card.damage_per_wound * _wound_target(enemy_index).wound \
		+ card.damage_per_ally_foothold * int(mate.foothold) \
		+ card.damage_per_exhausted * exhausted + card.damage_per_x * x \
		+ card.damage_per_light * light + (hoard if card.damage_per_discarded > 0 else 0)
	if hit:
		dmg += int(card.timed_damage * scale)
	if card.type == "attack":  # buffs lift real attacks, not incidental scaling
		dmg += _attack_bonus + ps.strength + ps.char_attack_bonus

	var blk := card.block + card.block_per_play * prior + card.block_per_exhausted * exhausted \
		+ card.block_per_x * x + (hoard if card.block_per_discarded > 0 else 0)
	if hit:
		blk += int(card.timed_block * scale)
	# backlog #86 duty 2: Scrap Shield ("gain 3 Block and an additional 2 per
	# card burned") is the one card that pairs ally_block with block_per_*
	# scaling, and its text says "All players" — so the ally's cut needs the
	# same per-burn term the caster's own `blk` gets above, not just the flat
	# card.ally_block. That fix (below) carried all four block_per_* terms
	# into ally_blk unconditionally, which promptly leaked them onto every
	# card that scales the CASTER's own Block but grants the ally nothing —
	# Build Mech, Bramble Wall, Pressure Valve, Refuse Wall and Landfill all
	# have `ally_block: 0` and real block_per_* fields, so their second play
	# (or first burn/discard) started handing the ally free Block their own
	# text never promised, worst in solo where ally_index(0) == 0 makes the
	# "ally" the caster and the leak double-dips the caster's own play. Gate
	# the per-* terms on an actual ally grant, the same `if X > 0` idiom the
	# climb/ally_climb split below already uses — timed_ally_block stays
	# ungated since Ripple Leap/Barbed Vine/Root Bond carry it with
	# ally_block == 0 on purpose.
	var ally_blk := card.ally_block
	if ally_blk > 0:
		ally_blk += card.block_per_exhausted * exhausted + card.block_per_play * prior \
			+ card.block_per_x * x + (hoard if card.block_per_discarded > 0 else 0)
	if hit:
		ally_blk += int(card.timed_ally_block * scale)

	var climb := card.grip + (int(card.timed_grip * scale) if hit else 0)
	if climb > 0:  # the climb bonus rides an actual climb, not a zero
		climb += ps.climb_bonus + card.grip_per_rhythm * ps.rhythm

	# backlog #86 duty 2: Hopscotch ("All players climb 1 and an additional 2
	# per Rhythm") paired grip_per_rhythm with ally_grip and only the CASTER's
	# own climb read the rhythm term -- the ally always got the flat 1 no
	# matter how much Rhythm was banked. grip_per_rhythm can't be reused for
	# both sides the way block_per_exhausted was for ally_blk below: Ripple
	# Leap carries the exact same two fields (grip_per_rhythm + ally_grip) but
	# its text is "Climb 1... per Rhythm. Ally climbs 3." -- the ally is
	# deliberately flat there. The two cards are indistinguishable from
	# grip_per_rhythm/ally_grip alone, so sharing the scaling needs its own
	# field rather than a shared one.
	var ally_climb := card.ally_grip + card.ally_grip_per_rhythm * ps.rhythm

	# backlog #67: a card's optional `condition` gates `condition_bonus` — added
	# on top of everything above, never taken away, so the printed numbers stay
	# the floor and the condition is pure upside when it holds.
	if _condition_met(card.condition, ps, mate):
		dmg += int(card.condition_bonus.get("damage", 0))
		blk += int(card.condition_bonus.get("block", 0))
		ally_blk += int(card.condition_bonus.get("ally_block", 0))
		climb += int(card.condition_bonus.get("grip", 0))

	# Rhythm (Nick, 2026-12-08: "it should be something specific to the frog
	# that is an added bonus to other cards"): each Rhythm a Rhythm hunter has
	# built adds 1 to the damage (each hit), Block and climb this card already
	# gives. It rides a number the card has; it never adds a stat the card lacks.
	var rhythm_add := ps.rhythm if ps.rhythm_bonus else 0
	if rhythm_add > 0:
		if dmg > 0:
			dmg += rhythm_add
		if blk > 0:
			blk += rhythm_add
		if climb > 0:
			climb += rhythm_add

	# backlog #86 duty 2: play_card() gates every ally-only grant on has_ally(pi)
	# (e.g. the ally_climbed/ally_blk branches below its own comments), because
	# in a 1-player fight ally_index(pi) == pi and `mate` collapses onto `ps` --
	# a pure ally-only card (Cover: ally_block 6, block 0) must do nothing there,
	# not hand the caster their own card's "ally" grant. preview() computed
	# ally_blk/ally_climb above with no such gate, so the card face kept
	# promising a solo hunter +6 Block or +3 Height that play_card() then never
	# actually gave them -- the exact "preview lies" shape this function's own
	# docstring exists to prevent, just never closed for this one gate.
	if not has_ally(pi):
		ally_blk = 0
		ally_climb = 0

	# backlog #86 duty 2: `blk`/`ally_blk` above are the raw, pre-modifier sum
	# and stay that way -- play_card() still feeds them through
	# Combatant.gain_block(), which is the one place Dexterity/Frail actually
	# apply, so changing what "block"/"ally_block" mean here would either
	# double-apply those modifiers in play_card() or silently drop them from
	# the "Bonded" enchant's echo (combat.gd's echo_block branch, which
	# deliberately re-derives the ally's OWN Dexterity/Frail from this same
	# raw number). What was missing is a way to PREDICT the real outcome
	# without touching that path: these two keys run the exact same math
	# gain_block() will run, against the stats the block is actually headed
	# for, so the card face can finally show what the hunter will end up
	# with instead of the pre-modifier number gain_block() was always going
	# to change out from under it.
	var blk_shown := Combatant.block_after_modifiers(blk, ps.combatant.dexterity, ps.combatant.frail)
	var ally_blk_shown := Combatant.block_after_modifiers(ally_blk, mate.combatant.dexterity, mate.combatant.frail)

	# backlog #86 duty 2: same "preview() lies" shape block_after_mods was fixed
	# for, this time on the OTHER half of a hit — the Titan's own armor/Exposed/
	# sigil math, which has always lived only in _damage_boss() and never once
	# been mirrored here. `dmg` above is the flat, pre-mitigation number every
	# other caller of preview() (play_card's own base_damage, _damage_add, the
	# printed "base" dict) needs to stay UNCHANGED — _damage_boss() re-derives
	# its armored/vulnerable/sigil swing FROM that same flat number, so shrinking
	# or inflating `dmg` itself here would double up. `card.hits_all_enemies`
	# (Cleave) always lands on the boss too regardless of `enemy_index`, mirroring
	# play_card's own unconditional `_damage_boss()` call for those cards.
	var hits_boss := card.hits_all_enemies or _wound_target(enemy_index) == boss
	var dmg_shown := dmg
	if dmg > 0 and hits_boss:
		var swing := dmg
		if boss.weak_point_height > 0 and not sigil_reached(pi):
			var divisor: int = maxi(2, ARMORED_DIVISOR - _mod("chip"))
			swing = maxi(1, dmg / divisor)
		else:
			if boss.vulnerable > 0:
				swing += VULN_BONUS + _mod("vuln_bonus")
			if boss.weak_point_height > 0:
				swing += SIGIL_BONUS + _mod("sigil_bonus")
		# backlog #86 duty 2: the armor/Vulnerable/sigil swing above was never
		# the last word on what actually reaches HP -- _damage_boss() feeds
		# that same swing through boss.predicted_damage() to spend Block/
		# Buffer/Intangible first, and a boss "block" move's Block persists
		# through the whole following player round (see _damage_boss()'s own
		# comment). Without this, a hunter previewing a card against a boss
		# sitting on Block saw the pre-mitigation swing -- e.g. "8 damage"
		# against a boss holding 10 Block, when the real hit deals 0 -- the
		# exact "preview lies" shape blk_shown/ally_blk_shown were already
		# fixed for above.
		# The beast's Block is left out (Nick, 2026-12-11): the card shows
		# the hit, and the hunter decides whether to spend it on the Block.
		dmg_shown = boss.predicted_damage_past_block(swing)
	else:
		# backlog #86 duty 2: the boss-Block fix above only ever taught this
		# branch to mirror _damage_boss()'s own predicted_damage() call --
		# hits_boss false means enemy_index names a living add instead (see
		# `hits_boss`'s own definition above), and _damage_add() spends that
		# add's Block/Buffer/Intangible exactly the same way, with no armor/
		# Vulnerable/sigil math of its own (that function's own doc comment:
		# "deliberately flat"). Left as `dmg_shown := dmg`, a card previewed
		# against a Block-holding add (an add's "block" move persists through
		# the whole following player round, same as the boss's) told the
		# player the raw pre-mitigation swing while the real hit landed less.
		dmg_shown = _wound_target(enemy_index).predicted_damage_past_block(dmg)

	# How each live number was reached (Nick, 2026-12-09: "a simple display of
	# how a number is calculated ... reduced by not being at the weak point but
	# increased by hoard"). A parallel tally of the sums above, read only by
	# the right-click popup. Each step is {op, n, label}: op "" for the first
	# term, then "+", "-" or "x" ("x" with n "1/4" for the armour).
	var cond_label := "Momentum" if String(card.condition.get("type", "")) == "nth_card" else "Condition"
	var dmg_steps: Array = []
	if dmg > 0:
		var terms := [[card.damage, "Base Damage"], [card.damage_per_vulnerable * boss.vulnerable, "Expose"],
			[card.damage_per_foothold * ps.foothold, "Height"], [card.damage_per_rhythm * ps.rhythm, "Rhythm"],
			[card.damage_per_wound * _wound_target(enemy_index).wound, "Poison"],
			[card.damage_per_ally_foothold * int(mate.foothold), "Ally Height"],
			[card.damage_per_exhausted * exhausted, "Burned"], [card.damage_per_x * x, "X"],
			[card.damage_per_light * light, "Light"], [hoard if card.damage_per_discarded > 0 else 0, "Hoard"],
			[int(card.timed_damage * scale) if hit else 0, "Timing"]]
		if card.type == "attack":
			terms.append([ps.strength, "Strength"])
			terms.append([ps.char_attack_bonus, "Perk"])   # the Goblin's +2 on attacks (Nick: "say perk instead of bonus")
			terms.append([_attack_bonus, "Relic bonus"])
		if _condition_met(card.condition, ps, mate):
			terms.append([int(card.condition_bonus.get("damage", 0)), cond_label])
		terms.append([rhythm_add, "Rhythm"])
		dmg_steps = _sum_steps(terms)
		if hits_boss:
			if boss.weak_point_height > 0 and not sigil_reached(pi):
				dmg_steps.append({"op": "x", "n": "1/%d" % maxi(2, ARMORED_DIVISOR - _mod("chip")),
					"label": "Below weak point"})
			else:
				if boss.vulnerable > 0:
					dmg_steps.append({"op": "+", "n": str(VULN_BONUS + _mod("vuln_bonus")), "label": "Exposed"})
				if boss.weak_point_height > 0 and SIGIL_BONUS + _mod("sigil_bonus") > 0:
					dmg_steps.append({"op": "+", "n": str(SIGIL_BONUS + _mod("sigil_bonus")), "label": "Weak point"})
	var blk_steps: Array = []
	if blk > 0:
		var bterms := [[card.block, "Base Block"], [card.block_per_play * prior, "Reinforce"],
			[card.block_per_exhausted * exhausted, "Burned"], [card.block_per_x * x, "X"],
			[hoard if card.block_per_discarded > 0 else 0, "Hoard"],
			[int(card.timed_block * scale) if hit else 0, "Timing"]]
		if _condition_met(card.condition, ps, mate):
			bterms.append([int(card.condition_bonus.get("block", 0)), cond_label])
		bterms.append([rhythm_add, "Rhythm"])
		blk_steps = _sum_steps(bterms)
		if ps.combatant.dexterity != 0:
			blk_steps.append({"op": "+" if ps.combatant.dexterity > 0 else "-",
				"n": str(absi(ps.combatant.dexterity)), "label": "Dexterity"})
		if ps.combatant.frail > 0:
			blk_steps.append({"op": "x", "n": "3/4", "label": "Frail"})

	var climb_steps: Array = []
	if climb > 0:
		var cterms := [[card.grip, "Base Climb"], [int(card.timed_grip * scale) if hit else 0, "Timing"],
			[ps.climb_bonus, "Perk"], [card.grip_per_rhythm * ps.rhythm, "Rhythm"]]
		if _condition_met(card.condition, ps, mate):
			cterms.append([int(card.condition_bonus.get("grip", 0)), cond_label])
		cterms.append([rhythm_add, "Rhythm"])
		climb_steps = _sum_steps(cterms)

	return {
		"damage": maxi(dmg, 0), "hits": maxi(card.hits, 1),
		"damage_after_mods": maxi(dmg_shown, 0), "damage_steps": dmg_steps, "block_steps": blk_steps, "climb_steps": climb_steps,
		"block": maxi(blk, 0), "ally_block": maxi(ally_blk, 0),
		"block_after_mods": blk_shown, "ally_block_after_mods": ally_blk_shown,
		"grip": maxi(climb, 0), "ally_grip": maxi(ally_climb, 0),
	}


## The terms of one preview sum as popup steps, zeros left out: the first
## {op "", n "2", label "Base Damage"}, the rest {op "+" or "-", ...}.
static func _sum_steps(terms: Array) -> Array:
	var out: Array = []
	for t in terms:
		var v := int(t[0])
		if v == 0:
			continue
		var op := "" if out.is_empty() else ("+" if v > 0 else "-")
		out.append({"op": op, "n": str(v if op == "" else absi(v)), "label": String(t[1])})
	return out


## Evaluate one card's `condition` (backlog #67) against the current board.
## {} (no condition) is never "met" — a card with no condition carries no
## bonus to gate, same as `card.condition_bonus.get(...)` defaulting to 0.
func _condition_met(cond: Dictionary, ps: PlayerState, mate: PlayerState) -> bool:
	if cond.is_empty():
		return false
	match String(cond.get("type", "")):
		COND_ABOVE_SIGIL:
			return boss.weak_point_height > 0 and ps.foothold >= boss.weak_point_height
		COND_ALLY_HANGING:
			return mate.foothold > 0
		COND_NTH_CARD:
			return ps.cards_played_this_turn + 1 >= int(cond.get("value", 1))
		_:
			return false


## Shared by incoming_for() (the damage preview) and _enemy_turn() (the real
## hit) for the "rift" move's hunter-gap, so the two can never compute it
## differently. They used to each run their own min/max search seeded with a
## different magic sentinel (9999 in incoming_for, 99 in _enemy_turn) — safe
## only because every foothold in play (FOOTHOLD_MAX = 16) stayed well below
## either number. Seeding lo/hi from the first player's own foothold instead
## of a sentinel rules the whole class of "sentinel too small" bug out, rather
## than just picking a bigger magic number.
static func _rift_gap(ps_list: Array) -> int:
	if ps_list.is_empty():
		return 0
	var lo: int = (ps_list[0] as PlayerState).foothold
	var hi: int = lo
	for other in ps_list:
		var f: int = (other as PlayerState).foothold
		lo = mini(lo, f)
		hi = maxi(hi, f)
	return maxi(0, hi - lo)


## Read-only mirror of what _apply_limiter() would chip THIS hunter for at the
## start of the boss's next turn. sigil_fatigue and height_split both call
## Combatant.take_damage() directly, spending the same Block incoming_for()'s
## move preview below is about to price -- and in the SAME order, because
## _enemy_turn() runs _apply_limiter() BEFORE resolving the telegraphed move.
## wound_decay only ever touches boss.wound, never a hunter, so it has nothing
## to predict here. Kept in lockstep with _apply_limiter() by hand, the same
## idiom incoming_for()'s own add-attack branch already uses for _adds_turn().
func _predicted_limiter_damage(pi: int) -> int:
	if boss.limiter.is_empty():
		return 0
	var value: int = int(boss.limiter.get("value", 0))
	var ps: PlayerState = players[pi]
	match String(boss.limiter.get("type", "")):
		"sigil_fatigue":
			if sigil_reached(pi) and ps.sigil_rounds + 1 > value:
				return SIGIL_FATIGUE_DAMAGE
		"height_split":
			var mate: PlayerState = players[ally_index(pi)]
			var excess: int = ps.foothold - mate.foothold - value
			if excess > 0:
				return excess
	return 0

## What the beast's telegraphed move will actually cost this hunter, after Block.
##
## The intent icon already says WHAT is coming; this says whether you survive it.
## Without it every turn ends with the player doing the same subtraction in their
## head — and for the two swipes, working out whether being ON the beast saves them
## or dooms them.
##
## Returns {raw, through}: damage aimed at this hunter, and what lands past Block.
func incoming_for(pi: int) -> Dictionary:
	var ps: PlayerState = players[pi]
	var move := boss.current_move(boss_context())
	var value := int(move.get("value", 0)) + boss.strength
	var raw := 0
	var hits: Array[int] = []  # every SEPARATE real hit this hunter is about to
	                            # take this round, in the order _enemy_turn() and
	                            # _adds_turn() actually resolve them — the main
	                            # boss move first, then each living add in turn.
	match String(move.get("type", "")):
		"attack", "leech":
			if boss_target_index() == pi:
				raw = value
				hits.append(value)
		"attack_all":
			raw = value
			hits.append(value)
		"swipe_high":  # only catches hunters off the ground
			if ps.foothold > 0:
				raw = value
				hits.append(value)
		"swipe_low":   # only catches hunters still on the ground
			if ps.foothold <= 0:
				raw = value
				hits.append(value)
		"claw_sweep":  # only the one hunter climbed closest to its face
			if claw_victim(move) == pi:
				raw = value
				hits.append(value)
		"rift":        # hits BOTH, and harder the further apart they are
			# Missing here until 2026-08-16, so the one move whose damage the
			# player controls was the one move the HUD showed nothing for.
			raw = value + _rift_gap(players) * RIFT_PER_GAP
			hits.append(raw)
	# backlog #89: _adds_turn() always sends a living add's "attack" move at
	# boss_target_index() — the same hunter the main boss is about to hit —
	# but that damage never reached this preview, so "5 incoming, I have 6
	# Block" could still eat an unseen Root Tendril hit on top. Adds only
	# ever honour "attack" and "block" (_adds_turn()), so "attack" is the
	# only move type this needs to add in.
	#
	# backlog #86 duty 2: each add's attack is a SEPARATE take_damage() call in
	# _adds_turn(), resolved after the main move — it was never one lump hit,
	# even though `raw` sums it into one number for the headline total.
	# Appending each add's damage to `hits` instead of folding it into a shared
	# amount is what lets the chain below spend a Buffer/Intangible stack
	# against whichever ONE real hit would actually spend it, rather than
	# letting one stack cancel/cap the whole round's combined total — a Buffer
	# stack previously reported 0 incoming for a boss-hit-then-add-hit round
	# where the boss's hit alone would spend the stack and the add's hit would
	# land in full with nothing left to stop it.
	#
	# backlog #86 duty 2: current_move() defaults its context to {} when
	# omitted (boss.gd), and an omitted context reads every "when" condition
	# (#40) against empty footholds/blocks -- COND_MIN_HEIGHT/MAX_HEIGHT/
	# AT_SIGIL/UNDEFENDED can then never hold, so an add with a conditional
	# move always fell back, never its reactive branch, regardless of the
	# real board state. The main boss's own two current_move() calls
	# (combat.gd:711, :1574) already thread boss_context() through; this
	# add-preview call and _adds_turn()'s own call below silently didn't.
	if boss_target_index() == pi:
		for add_v in adds:
			var add: Boss = add_v
			if add.is_dead():
				continue
			var add_move := add.current_move(boss_context())
			if String(add_move.get("type", "")) == "attack":
				var add_dmg := int(add_move.get("value", 0)) + add.strength
				raw += add_dmg
				hits.append(add_dmg)
	# predicted_damage_chain(), not a single predicted_damage_after(): a
	# sigil_fatigue or height_split limiter spends this same
	# Block/Buffer/Intangible for real BEFORE the telegraphed move ever
	# resolves (_enemy_turn() calls _apply_limiter() first), so the chip goes
	# in as the chain's own first stage — priced, but not counted into
	# "through" below, since the limiter's own damage was never part of what
	# this preview calls "incoming" (backlog #86 duty 2). Every entry in
	# `hits` then prices against whatever the chip (and each other, in order)
	# left behind, matching the real sequential order _enemy_turn() +
	# _adds_turn() resolve in.
	var limiter_chip := _predicted_limiter_damage(pi)
	var amounts: Array[int] = [limiter_chip]
	amounts.append_array(hits)
	var chain := ps.combatant.predicted_damage_chain(amounts)
	var through := 0
	for i in range(1, chain.size()):
		through += int(chain[i])
	return {"raw": raw, "through": through}


## timed card's throw (client skill) — true grants the card's timed bonus.
## `sac_index` / `target_index` name cards in the caster's hand for selection cards
## (Burn Coal: burn one, cheapen another; Catapult: burn one). They're chosen on the
## client and validated here. -1 = none.
## `timing_quality` (backlog #33) grades a landed hit — TIMING_PERFECT (the
## default) pays the timed bonus in full, same as every caller that predates
## grading; only a caller that threads CardView's graded result through (see
## ui/card_view.gd) can land at TIMING_GOOD for a scaled-down bonus. It has no
## effect on the fumble check below — `timing_hit` alone still decides that.
## `enemy_index` (backlog #63) picks a target among `adds` for the card's
## damage instead of the boss — -1 (every existing caller) keeps hitting the
## boss exactly as before this param existed. Ignored by a card whose
## `hits_all_enemies` is set, which always hits the boss AND every living add.
## This is engine-only: no card face lets a player choose one yet (the picker
## is a needs-a-screen follow-up, same split item #25 drew for hold-targeting).
func play_card(pi: int, ci: int, timing_hit: bool = true, sac_index: int = -1, target_index: int = -1,
		hold_target: int = -1, timing_quality: int = TIMING_PERFECT, enemy_index: int = -1,
		build: String = "", discards: Array = []) -> bool:
	if not can_play(pi, ci):
		return false
	var ps: PlayerState = players[pi]
	var card: Card = ps.hand[ci]
	var log_mark := log.size()   # see logged_play() below
	# Captured before ANY of this play's own effects can move it — poison_lift,
	# ally_grip and sac_ally_grip below all raise the ally's foothold as a SIDE
	# EFFECT of this same play, and pull_ally used to re-read the ally's live
	# foothold after those had already run, so a card carrying pull_ally
	# alongside any of them (reachable via meld) could shrink or close its own
	# grapple gap mid-resolution and silently whiff a pull that can_play() just
	# approved using this same pre-play value (backlog #86 duty 2).
	var ally_foothold_before_play: int = players[ally_index(pi)].foothold
	var enchant_effect := String(card.enchant_data().get("effect", ""))  # read once (backlog #50)
	# Capture selection targets by reference BEFORE any removal (indices are into the
	# current hand, and must not point at the card being played).
	var sac_card: Card = null
	if (card.exhaust_pick or card.meld) and sac_index >= 0 and sac_index < ps.hand.size() and sac_index != ci:
		sac_card = ps.hand[sac_index]
	# The cards a discard_pick card was told to toss (Quick Purge), by reference.
	var discard_cards: Array = []
	if card.discard_pick:
		for di in discards:
			var dix := int(di)
			if dix >= 0 and dix < ps.hand.size() and dix != ci and not discard_cards.has(ps.hand[dix]) \
					and discard_cards.size() < card.discard:
				discard_cards.append(ps.hand[dix])
	var cheapen_card: Card = null
	if (card.cheapen_pick or card.meld) and target_index >= 0 and target_index < ps.hand.size() \
			and target_index != ci and target_index != sac_index:
		cheapen_card = ps.hand[target_index]
	# Captured BEFORE the subtraction below — an X-cost card (backlog #29)
	# drains `ps.energy` to zero here, so `preview()` further down can't
	# read it live the way a display-only preview call does.
	var pay := effective_cost(pi, card)
	var x_spent := pay if card.cost == -1 else 0
	# Same reason, same fix, for Light (backlog #86 duty 2 — see preview()'s
	# own `light_before` doc comment): captured before this card's own
	# light_cost drains `ps.light` a few lines down, so `damage_per_light`
	# scales off what was banked when the play was made, matching the live
	# preview the player actually saw before committing to it.
	var light_before := ps.light
	ps.energy -= pay
	ps.light -= card.light_cost  # the Lightbearer's own currency — spent alongside energy, win or fumble (backlog #47)
	ps.hand.remove_at(ci)
	# A missed timed card still plays: its printed value, no timed bonus, and it
	# discards like any other card (Nick, 2026-09-29: "i dont like the idea of
	# losing a card"). It used to slip away with no effect. The "sure" enchant
	# (backlog #12) still turns a miss into a full hit, below.
	var landed := not card.timed or timing_hit or enchant_effect == "auto_nail"
	if not landed:
		timing_quality = TIMING_MISS
		_log("%s misses the timing on %s — plain value." % [ps.combatant.name, card.name])
	# "Sure" (auto_nail) carries a genuine miss up to a full hit, but
	# every real caller derives `timing_quality` from the same graded result as
	# `timing_hit` (see combat_3d.gd's play_card() calls), so a true miss also
	# sends TIMING_MISS — which `preview()` scales to a zero bonus below unless
	# forced back up here, same as "True Eye" forces GOOD up to PERFECT a few
	# lines down (backlog #86 duty 2).
	if card.timed and not timing_hit and enchant_effect == "auto_nail":
		timing_quality = TIMING_PERFECT
	if enchant_effect == "self_exhaust" or card.burn:  # "Spent" (backlog #50), or Burn (a built tool from Build Tool) — leaves the fight instead
		ps.exhaust_pile.append(card)
	elif card.type == "power":  # backlog #57 — never discarded; stays in play, stacking
		# {stacks, value, effect, name}: `value` sums the PLAYED card's own
		# power_value rather than re-deriving it later from
		# Content.make_card(id) — a campfire upgrade only lifts the copy
		# actually played (upgraded_copy() bumps power_value but keeps the same
		# id), so if a base and an upgraded copy both land here, each
		# contributes what it actually carries instead of the ongoing payout
		# silently forgetting the upgrade. `effect`/`name` are captured here
		# too (backlog #86 duty 2) rather than always re-derived by id: a
		# melded power card's id ("meld_a_b") isn't in cards.json at all, so
		# re-deriving by id doesn't just forget an upgrade, it drops the whole
		# effect and goes silent.
		var entry: Dictionary = ps.powers.get(card.id, {"stacks": 0, "value": 0})
		entry["stacks"] = int(entry.get("stacks", 0)) + 1
		entry["value"] = int(entry.get("value", 0)) + card.power_value
		entry["effect"] = card.power_effect
		entry["name"] = card.name
		entry["text"] = card.text
		# #86 duty 2: a melded power+Cleave card (e.g. Seeping Venom fused with
		# Sweeping Strike) fans its one-time damage to the boss AND every living
		# add (debuff_targets above), but _handle_power_effects()'s recurring
		# "wound" payout only ever knew about the boss — captured here so that
		# turn-end copy can apply the same fan-out instead of hard-coding it.
		entry["hits_all_enemies"] = card.hits_all_enemies
		ps.powers[card.id] = entry
		_log("%s plays %s — it stays in play." % [ps.combatant.name, card.name])
	else:
		ps.discard_pile.append(card)
	cards_played_total += 1
	var who: String = ps.combatant.name

	# "True Eye" (backlog #50): a good hit reads as a perfect one for this card,
	# ahead of the preview so the bonus it scales actually pays out perfect.
	if card.timed and timing_hit and timing_quality == TIMING_GOOD and enchant_effect == "quality_up":
		timing_quality = TIMING_PERFECT

	# Everything numeric this card does, from the one formula the card face also
	# shows. A miss previews un-nailed (plain value); a hit is scaled by how
	# well it landed (backlog #33).
	# Damage resolves first, so a card that also Exposes doesn't consume its own
	# stacks. _damage_boss gates on whether THIS hunter reached the sigil.
	#
	# Taken BEFORE play_counts is bumped and before this card's own exhaust_pick
	# fires, so Build Mech counts only EARLIER plays and Detonator doesn't secretly
	# count its own sacrifice. Threaded with enemy_index (backlog #86 duty 2) so
	# damage_per_wound reads the SAME creature's Wound this play is about to land
	# Poison on, rather than always the boss's. Threaded with light_before
	# (backlog #86 duty 2, same reasoning as x_spent above) so damage_per_light
	# reads the Light banked before THIS card's own light_cost spent it.
	var pv := preview(pi, card, landed, timing_quality, x_spent, enemy_index, light_before)
	ps.play_counts[card.id] = int(ps.play_counts.get(card.id, 0)) + 1
	ps.cards_played_this_turn += 1  # backlog #67 — bumped AFTER the preview this
	# card itself resolved with, same "counts only earlier plays" idiom as play_counts above
	# backlog #63: hits_all_enemies (Cleave) always hits the boss AND every
	# living add, ignoring enemy_index entirely — it's not a choice. A plain
	# enemy_index in range redirects the hit (and, #86 duty 2, any Poison/Frail
	# the same card also carries) to that add instead of the boss; out of range
	# (including the default -1) hits the boss, exactly as every card behaved
	# before adds existed. Vulnerable stays boss-only on purpose — _damage_add's
	# own comment says adds don't carry the sigil's Vulnerable bonus, so a stack
	# parked on an add would never be spent.
	var debuff_target: Boss = _wound_target(enemy_index)
	var valid_add := debuff_target != boss
	var base_damage: int = int(pv["damage"])
	if base_damage > 0:
		var hit_count := maxi(card.hits, 1)
		var dealt := 0
		var per_hit: Array = []
		for _h in hit_count:
			if card.hits_all_enemies:
				dealt += _damage_boss(base_damage, pi)
				for ai in range(adds.size()):
					dealt += _damage_add(ai, base_damage, pi)
			elif valid_add:
				dealt += _damage_add(enemy_index, base_damage, pi)
			else:
				var d := _damage_boss(base_damage, pi)
				per_hit.append(d)
				dealt += d
		if not per_hit.is_empty():
			hit_log = per_hit
			hit_seq += 1
		var times := "" if hit_count == 1 else " x%d" % hit_count
		# The weak-point flavour only ever describes the BOSS's own sigil — a
		# hit that (also) lands on an add would otherwise print a misleading
		# "armored" line about a target the add doesn't have.
		var flavour := ""
		if boss.weak_point_height > 0 and not valid_add:
			flavour = "  (weak point!)" if sigil_reached(pi) else "  (ARMORED — climb to the weak point!)"
		_log("%s plays %s — %d damage%s%s." % [who, card.name, dealt, times, flavour])
	if card.strength > 0:
		ps.strength += card.strength
		_log("%s plays %s — +%d Strength." % [who, card.name, card.strength])
	# backlog #86 duty 2: hits_all_enemies fans DAMAGE to the boss and every
	# living add (the loop above), but Poison/Frail below only ever knew about
	# the single `debuff_target` `enemy_index` names — so a card that both
	# cleaves and carries Poison/Frail (reachable today via `meld`: Sweeping
	# Strike, the game's only hits_all_enemies card, fused with any of the two
	# dozen Poison cards or a Frail card) hit every enemy for damage but only
	# ever poisoned/frailed one of them, the two halves of one "cleave" card
	# silently disagreeing about how wide it hits. Both now reuse the same
	# fan-out rule the damage loop above already applies, so they can't drift
	# from it again independently.
	var debuff_targets: Array = ([boss] + adds) if card.hits_all_enemies else [debuff_target]
	if card.wound > 0:
		# #86 duty 2: poison_lift used to live INSIDE this loop, so a
		# hits_all_enemies Poison card (reachable via meld: Sweeping Strike
		# fused with any Poison card) fed the Vine-Weaver's ally-lift once
		# per living enemy poisoned instead of once per card played — a card
		# poisoning the boss and one add lifted the ally's Foothold twice,
		# two adds lifted it three times, and so on. Every other per-play
		# payoff here (Strength, Thorns, ally-climb) fires exactly once no
		# matter how many enemies the card's damage/debuff fans out to;
		# poison_lift now matches that by firing once, after the loop, only
		# if at least one target actually got poisoned.
		var any_poisoned := false
		for dt in debuff_targets:
			var t: Boss = dt
			if t.is_dead():
				continue
			# Artifact (backlog #36) wards the target against a debuff before it lands —
			# same gate Expose gets below, so a warded Titan (or a warded add) shrugs
			# off Poison too. #86 duty 2: this used to always poison `boss` even when
			# enemy_index picked an add — the same disconnect Thorns had before it.
			if t.try_block_debuff():
				_log("%s plays %s — %s's Artifact wards off the Poison." % [who, card.name, t.name])
			else:
				t.wound += card.wound
				_log("%s plays %s — Poison %d on %s." % [who, card.name, t.wound, t.name])
				any_poisoned = true
		if any_poisoned and ps.poison_lift > 0 and has_ally(pi):  # Vine-Weaver: the vines feed
			# on the poison and lift the ally. Gated on has_ally (#86 duty 2): with no ally to
			# lift, ally_index(pi) collapses onto the caster themselves, and a Poison card
			# carries no grip of its own to justify a free climb -- the same self-echo shape
			# ally_block/ally_grip/ally_energy/ally_heal/sac_ally_grip were fixed for already.
			var fed_ally: PlayerState = players[ally_index(pi)]
			var fed_ally_before := fed_ally.foothold
			fed_ally.foothold = mini(fed_ally.foothold + ps.poison_lift, FOOTHOLD_MAX)
			_log("%s's vines surge — %s climbs +%d." % [who, fed_ally.combatant.name, ps.poison_lift])
			_lift_roped_ally(ally_index(pi), fed_ally_before)  # the lifted ally might themselves be roped (#86 duty 2)
	if card.frail > 0:  # Frail — reduces the Block gained (backlog #36); #86 duty 2:
		# redirected to the chosen add, same as Poison above, instead of always the boss.
		for dt in debuff_targets:
			var t: Boss = dt
			if not t.is_dead():
				_apply_frail(t, card.frail)
	if card.thorns > 0:  # Thorns on the player — reflects a landed boss attack (backlog #36)
		ps.combatant.thorns += card.thorns
		_log("%s plays %s — +%d Thorns." % [who, card.name, card.thorns])
	if card.intangible > 0:  # backlog #61 — spends a stack per hit rather than decaying by turn
		ps.combatant.intangible += card.intangible
		_log("%s plays %s — +%d Intangible." % [who, card.name, card.intangible])
	if card.buffer > 0:  # backlog #61 — cancels the next hit(s) past Block outright
		ps.combatant.buffer += card.buffer
		_log("%s plays %s — +%d Buffer." % [who, card.name, card.buffer])
	if card.plated_armour > 0:  # backlog #61 — banked here for the round reset AND gained as
		# ordinary Block right now via gain_block() (so it's subject to this play's own
		# Dexterity/Frail like any other Block gain), same split #60's Dexterity uses.
		ps.combatant.plated_armour += card.plated_armour
		ps.combatant.gain_block(card.plated_armour)
		_log("%s plays %s — +%d Plated Armour." % [who, card.name, card.plated_armour])
	# "Roped together" (ally_climb) fires once per PLAY, not once per way this card
	# raised Height. A card carrying both targets_hold AND grip (only reachable
	# today via Meld, which ORs targets_hold and sums grip from its two melded
	# halves) used to hit both branches below and lift the ally twice for a single
	# play. Sampled before either branch runs so it catches a rise from either one,
	# or both, without double-counting.
	var foothold_before_climb := ps.foothold
	if card.targets_hold:  # climbs straight TO a named hold instead of adding grip (#24)
		var dest := _resolve_hold_target(pi, hold_target)
		if dest > ps.foothold:
			ps.foothold = mini(dest, FOOTHOLD_MAX)
			_log("%s plays %s — climbs to the hold at Height %d." % [who, card.name, ps.foothold])
		else:
			_log("%s plays %s — no hold left to reach from here." % [who, card.name])
	var climbed: int = int(pv["grip"])
	if climbed > 0:
		ps.foothold = mini(ps.foothold + climbed, FOOTHOLD_MAX)
		var flair := "  (nailed it!)" if card.timed else ""
		_log("%s plays %s — climbs (+%d Height, now %d)%s." % [who, card.name, climbed, ps.foothold, flair])
	_lift_roped_ally(pi, foothold_before_climb)  # roped together — the ally climbs with you, from any climb source (#86 duty 2)
	# backlog #86 duty 2: reads pv["ally_grip"] (Combat.preview()'s already-scaled
	# figure), not the raw card.ally_grip -- Hopscotch's "an additional 2 per
	# Rhythm" is promised to BOTH players, but the ally's lift used to ignore
	# that term entirely. See preview()'s own comment for why this needed a new
	# field (ally_grip_per_rhythm) instead of reusing grip_per_rhythm outright.
	var ally_climbed: int = int(pv["ally_grip"])
	if ally_climbed > 0 and has_ally(pi):  # vines/ropes that lift the ally up the beast --
		# gated on has_ally (#86 duty 3): in a 1-player fight there's no partner
		# to lift, so a card that pairs this with its own `grip` (e.g. "climb 1,
		# ally climbs 3") must not land both amounts on the one hunter.
		var lifted: PlayerState = players[ally_index(pi)]
		var lifted_before := lifted.foothold
		lifted.foothold = mini(lifted.foothold + ally_climbed, FOOTHOLD_MAX)
		_log("%s plays %s — lifts %s (+%d Height, now %d)." % [who, card.name, lifted.combatant.name, ally_climbed, lifted.foothold])
		_lift_roped_ally(ally_index(pi), lifted_before)  # the lifted ally might themselves be roped (#86 duty 2)
	if card.create != "" or card.create_pool != "":
		# The Workshop (Nick, 2026-12-06): a card offering several tools builds
		# the one the player picked. A pick it doesn't offer, or none (a peer
		# without the screen, a test), takes the first.
		if card.create == "":
			_deal_offer(card)   # made mid-fight, never dealt
		var options := card.build_options()
		var pick := build if options.has(build) else (options[0] if not options.is_empty() else card.create)
		var built := Content.make_card(pick)
		if card.create_burn:
			# Build Tool (Nick, 2026-12-07): the tool is a one-off.
			built.burn = true
			built.text = (built.text + " Burn.").strip_edges()
		ps.hand.append(built)
		_log("%s plays %s — builds %s." % [who, card.name, built.name])
		_deal_offer(card)   # a fresh three for the next time it is drawn
	if card.exhaust_pick:  # Burn Coal / Catapult — sacrifice a chosen card
		if sac_card != null:
			ps.hand.erase(sac_card)
			ps.exhaust_pile.append(sac_card)
			_log("%s sacrifices %s." % [who, sac_card.name])
			if cheapen_card != null:  # Burn Coal: permanently cheapen another card
				var cid := cheapen_card.id
				ps.cost_reductions[cid] = int(ps.cost_reductions.get(cid, 0)) + card.cheapen_amount
				_log("%s makes %s cost %d less this fight." % [who, cheapen_card.name, card.cheapen_amount])
			if card.sac_ally_grip > 0 and has_ally(pi):  # Catapult: launch the ally up. Gated
				# on has_ally (#86 duty 2): the sacrifice above is the caster's own cost and
				# always burns, but with no ally to launch the caster must not climb from it
				# themselves -- same self-echo shape as ally_block/ally_grip.
				var launched: PlayerState = players[ally_index(pi)]
				var launched_before := launched.foothold
				launched.foothold = mini(launched.foothold + card.sac_ally_grip, FOOTHOLD_MAX)
				_log("%s catapults %s up (+%d Height, now %d)." % [who, launched.combatant.name, card.sac_ally_grip, launched.foothold])
				_lift_roped_ally(ally_index(pi), launched_before)  # the launched ally might themselves be roped (#86 duty 2)
		else:
			_log("%s plays %s — but sacrifices nothing." % [who, card.name])
	if card.meld:  # fuse two chosen cards into one combined card
		if sac_card != null and cheapen_card != null:
			ps.hand.erase(sac_card)
			ps.hand.erase(cheapen_card)
			var fused := _meld_cards(sac_card, cheapen_card)
			ps.hand.append(fused)
			_log("%s melds %s + %s into %s (cost %d)." % [who, sac_card.name, cheapen_card.name, fused.name, fused.cost])
		else:
			_log("%s plays %s — needs two cards to meld." % [who, card.name])
	if card.pull_ally > 0 and card.pull_choice and has_ally(pi):
		# Grappling Arm (Nick, 2026-12-08: "a choice to pull yourself up to a
		# teammate or bring them to you"): `build` carries the pick, "self" or
		# "ally" (a pull card never builds, so the string is free). No pick (a
		# test, a peer without the chooser) does what the old card did when it
		# can: bring a lower ally up; otherwise go up to a higher one.
		var mate_ps: PlayerState = players[ally_index(pi)]
		var gap2: int = foothold_before_climb - ally_foothold_before_play
		if gap2 == 0:
			_log("%s plays %s — no ally in grapple range." % [who, card.name])
		else:
			# Only ever upward, both ways (Nick, 2026-12-08: "Only upward";
			# 2026-12-11: "not have the option to pull a hunter down if they
			# are above you"): a higher ally is gone to, a lower one brought
			# up, whatever pick was sent.
			var go_self := gap2 < 0
			if go_self:
				var me_before := ps.foothold
				ps.foothold = mate_ps.foothold
				_log("%s grapples over to %s at Height %d." % [who, mate_ps.combatant.name, ps.foothold])
				if ps.foothold > me_before:
					_lift_roped_ally(pi, me_before)
			else:
				var them_before := mate_ps.foothold
				mate_ps.foothold = ps.foothold
				_log("%s grapples %s over to Height %d." % [who, mate_ps.combatant.name, mate_ps.foothold])
				if mate_ps.foothold > them_before:
					_lift_roped_ally(ally_index(pi), them_before)
	elif card.pull_ally > 0:  # grapple the ally UP to your Height, if they're within reach
		var yanked: PlayerState = players[ally_index(pi)]
		# Same pre-play gap can_play() already validated (foothold_before_climb /
		# ally_foothold_before_play), not the live footholds — this card's own
		# climb, or an earlier ally_grip/sac_ally_grip/poison_lift lift already
		# resolved above, must not un-approve a pull can_play() just allowed.
		var gap: int = foothold_before_climb - ally_foothold_before_play
		if gap > 0 and gap <= card.pull_ally:
			var yanked_before := yanked.foothold
			# maxi, not a bare overwrite (backlog #86 duty 2): an ally_grip/sac_ally_grip
			# lift earlier in this same play (reachable via meld, e.g. Hoist + Grappling
			# Arm) can already have put the ally ABOVE the caster's own foothold — a bare
			# `yanked.foothold = ps.foothold` would then drag them back DOWN, so two
			# effects that only ever promise to help would silently cost real Height.
			yanked.foothold = maxi(yanked.foothold, ps.foothold)
			_log("%s grapples %s up to Height %d." % [who, yanked.combatant.name, yanked.foothold])
			_lift_roped_ally(ally_index(pi), yanked_before)  # the yanked ally might themselves be roped (#86 duty 2)
		else:
			_log("%s plays %s — no ally in grapple range." % [who, card.name])
	if card.prepare != "":  # arm a delayed effect (resolves at the start of your next turn)
		ps.prepared = card.prepare
		_log("%s plays %s — armed for next turn." % [who, card.name])
	# A braced guard can be timed too: nail the window as the beast swings and the
	# guard holds. A missed brace still gives its printed Block, just not the
	# timed extra.
	var blk: int = int(pv["block"])
	if blk > 0:
		# The log must print what the combatant actually ends up with, not the
		# raw card number -- pv["block"] is deliberately pre-modifier (see the
		# comment above Combat.preview()'s blk_shown/ally_blk_shown), so a
		# Dexterity or Frail hunter's log line drifted from their real Block
		# gain the same way the card-face preview did before #86 duty 2 fixed
		# that half of this exact bug (e3da77f).
		var real_blk := Combatant.block_after_modifiers(blk, ps.combatant.dexterity, ps.combatant.frail)
		ps.combatant.gain_block(blk)
		var guard := "  (nailed it!)" if card.timed and card.timed_block > 0 else ""
		_log("%s plays %s — +%d block%s." % [who, card.name, real_blk, guard])
		if enchant_effect == "echo_block" and has_ally(pi):  # "Bonded" (backlog #50) — the
			# ally feels it too. Gated on has_ally (#86 duty 3): with no ally to echo
			# to, "Bonded" has nothing to do, not license to hand the caster their
			# own Block a second time.
			var bonded: PlayerState = players[ally_index(pi)]
			var real_bonded_blk := Combatant.block_after_modifiers(blk, bonded.combatant.dexterity, bonded.combatant.frail)
			bonded.combatant.gain_block(blk)
			_log("%s's Bonded card echoes +%d block to %s." % [who, real_bonded_blk, bonded.combatant.name])
	var ally_blk: int = int(pv["ally_block"])
	if ally_blk > 0 and has_ally(pi):  # gated on has_ally (#86 duty 3): see the comment
		# on has_ally() -- a card pairing this with its own `block` must not land
		# both amounts on a 1-player fight's one hunter.
		var ally: PlayerState = players[ally_index(pi)]
		var real_ally_blk := Combatant.block_after_modifiers(ally_blk, ally.combatant.dexterity, ally.combatant.frail)
		ally.combatant.gain_block(ally_blk)
		var anchored := "  (nailed it!)" if card.timed and card.timed_ally_block > 0 else ""
		_log("%s plays %s — +%d block to %s%s." % [who, card.name, real_ally_blk, ally.combatant.name, anchored])
	if card.dexterity > 0:  # backlog #60 — lifts Block gained for the REST of the
		# fight, same as Strength lifts damage; applied after this card's own Block
		# above so a card carrying both fields doesn't inflate its own printed number.
		ps.combatant.dexterity += card.dexterity
		_log("%s plays %s — +%d Dexterity." % [who, card.name, card.dexterity])
	if card.ally_energy > 0 and has_ally(pi):  # gated on has_ally (#86 duty 2): a pure
		# ally-only grant like Rally must not hand the lone hunter energy it never promised.
		var ally_e: PlayerState = players[ally_index(pi)]
		ally_e.energy += card.ally_energy
		_log("%s plays %s — +%d energy to %s." % [who, card.name, card.ally_energy, ally_e.combatant.name])
	if enchant_effect == "ally_energy_gift" and has_ally(pi):  # "Generous" (backlog #50) --
		# gated on has_ally (#86 duty 2), same shape as "Bonded"'s echo_block above.
		var gifted: PlayerState = players[ally_index(pi)]
		var gift: int = int(card.enchant_data().get("value", 0))
		gifted.energy += gift
		_log("%s's Generous card gives %s +%d energy." % [who, gifted.combatant.name, gift])
	if card.light_gain > 0:  # the Lightbearer's own currency — banks across turns (backlog #47)
		ps.light += card.light_gain
		_log("%s plays %s — +%d Light (now %d)." % [who, card.name, card.light_gain, ps.light])
	if card.ally_heal > 0 and has_ally(pi):  # the Lightbearer's mend — direct HP to the ally,
		# up to their max. Gated on has_ally (#86 duty 2): with no ally to mend, this must not
		# quietly heal the caster instead (light_gain above is a separate, real self effect on
		# the same card and is unaffected).
		var mended: PlayerState = players[ally_index(pi)]
		var mended_amount := mini(card.ally_heal, mended.combatant.max_hp - mended.combatant.hp)
		mended.combatant.hp += maxi(mended_amount, 0)
		_log("%s plays %s — mends %s for %d." % [who, card.name, mended.combatant.name, maxi(mended_amount, 0)])
	if card.vulnerable > 0:
		if boss.try_block_debuff():  # Artifact (backlog #36) shrugs off the Expose
			_log("%s plays %s — %s's Artifact wards off the Expose." % [who, card.name, boss.name])
		else:
			boss.vulnerable += card.vulnerable
			_log("%s plays %s — %s exposed (%d)." % [who, card.name, boss.name, boss.vulnerable])
	if card.taunt:
		_forced_target = pi
		_log("%s plays %s — draws %s's aggro." % [who, card.name, boss.name])
	if card.discard > 0:  # backlog #62 — random (no picker: this is engine-only, cloud-safe
		# work with no screen to build a hand-picker on; a targeted version is a needs-a-screen
		# follow-up the same way exhaust_pick's face waited on one). Resolved BEFORE `draw`
		# below so a card that both discards and draws (Quick Purge) doesn't risk tossing the
		# very card it just drew — discard from what you're already holding, then refill.
		var tossed := 0
		for dc in discard_cards:   # the player's own picks first
			if ps.hand.has(dc):
				ps.hand.erase(dc)
				ps.discard_pile.append(dc)
				tossed += 1
		if discard_cards.is_empty() and card.discard_pick:
			# Draw first, then pick from the new hand (Nick, 2026-12-11: "quick
			# purge isnt drawing one before discarding 2"): the card says "Draw 1.
			# Discard 2 cards.", so the draw below happens now and the hunter
			# answers with resolve_discard, the card just drawn among the choices.
			ps.discard_pending = card.discard
		elif discard_cards.is_empty():   # no picks sent (a test, an old client): random as before
			tossed = _discard_random(ps, card.discard)
		if tossed > 0:
			_log("%s plays %s — discards %d card(s)." % [who, card.name, tossed])
	if card.draw > 0:
		_draw(ps, card.draw)
		_log("%s plays %s — draw %d." % [who, card.name, card.draw])
	if ps.discard_pending > 0:
		ps.discard_pending = mini(ps.discard_pending, ps.hand.size())
	if enchant_effect == "bonus_draw":  # "Keen" (backlog #50)
		var keen_draw: int = int(card.enchant_data().get("value", 0))
		_draw(ps, keen_draw)
		_log("%s's Keen card draws %d more." % [who, keen_draw])
	if card.scry > 0:  # backlog #59 — reveal, then resolve_scry() decides what stays
		# APPEND, never overwrite: a second scry played before the first is
		# resolved used to replace ps.scry_pending outright, and the cards it
		# was pointing at were already popped off draw_pile by _peek_top() —
		# not in hand, draw, discard or exhaust, just gone for the rest of the
		# fight (#86 duty 2). Appending keeps both batches, front-to-back in
		# the same order they'd have been drawn.
		var batch_was_open := not ps.scry_pending.is_empty()
		var peeked := _peek_top(ps, card.scry)
		if not peeked.is_empty():
			ps.scry_pending.append_array(peeked)
			# backlog #86 duty 2: only the FIRST peek of a fresh batch sets the
			# floor — resolve_scry() reinserts the whole accumulated batch there
			# (see its own comment), and a second scry stacked on an already-open
			# one only peels further into a pile that's already below that floor.
			if not batch_was_open:
				ps.scry_floor = ps.draw_pile.size()
			_log("%s plays %s — scries the top %d." % [who, card.name, peeked.size()])
	if card.topdeck != "":  # backlog #68 — put a card on TOP of the draw pile: the end of
		# the array, the same end _draw()/_peek_top() pop from.
		var topped := Content.make_card(card.topdeck)
		ps.draw_pile.append(topped)
		_log("%s plays %s — puts %s on top of the draw pile." % [who, card.name, topped.name])
	if card.shuffle_in != "":  # backlog #68 — through _rng so it stays deterministic under a seed
		var shuffled := Content.make_card(card.shuffle_in)
		var shuffle_idx := _rng.randi_range(0, ps.draw_pile.size())
		ps.draw_pile.insert(shuffle_idx, shuffled)
		# backlog #86 duty 2: same shape as the tutor fix just above (and just
		# one commit before this one) — insert() re-indexes everything AT or
		# after the inserted slot, growing the true below-floor count by one
		# whenever the random index lands below an open scry's recorded
		# scry_floor. Left stale, resolve_scry() reinserts the kept cards one
		# slot too low, landing them BELOW a card that already sat above the
		# floor (see resolve_scry()'s own comment on why the floor exists) —
		# the same "next card you draw" promise the tutor fix protects, broken
		# from the other direction.
		if ps.scry_floor >= 0 and shuffle_idx < ps.scry_floor:
			ps.scry_floor += 1
		_log("%s plays %s — shuffles %s into the draw pile." % [who, card.name, shuffled.name])
	if card.tutor != "":  # backlog #68 — pull a specific card straight out of the draw pile
		# into hand; a harmless no-op if it isn't there, same fallback idiom pull_ally uses
		var found := -1
		for i in range(ps.draw_pile.size()):
			if (ps.draw_pile[i] as Card).id == card.tutor:
				found = i
				break
		if found >= 0:
			var pulled: Card = ps.draw_pile[found]
			ps.draw_pile.remove_at(found)
			# backlog #86 duty 2: remove_at() re-indexes everything above the
			# removed slot, unlike the pop_back() _draw()/_peek_top() use -- so a
			# tutor pull from BELOW an open scry's recorded scry_floor shrinks the
			# true below-floor count by one without this second copy of it
			# noticing. Left stale, resolve_scry() can insert kept cards one slot
			# too high, landing them ABOVE a topdeck/shuffle_in card played in the
			# same open batch and breaking that card's "next card you draw"
			# promise (see resolve_scry()'s own comment on why the floor exists).
			if ps.scry_floor >= 0 and found < ps.scry_floor:
				ps.scry_floor -= 1
			_deal_offer_if_new(pulled)
			ps.hand.append(pulled)
			_log("%s plays %s — pulls %s from the draw pile." % [who, card.name, pulled.name])
		else:
			_log("%s plays %s — but no %s is in the draw pile." % [who, card.name, card.tutor])
	if card.rhythm > 0:
		ps.rhythm += card.rhythm
		_log("%s plays %s — +%d Rhythm." % [who, card.name, card.rhythm])
	# Every played card gets a line in the log, even one whose effects (draw,
	# discard, a pick, a create) write none of their own (Nick, 2026-12-11:
	# "im not seeing some of my cards played in the log as i play them").
	if not logged_play(log.slice(log_mark), card.name):
		_log("%s plays %s." % [who, card.name])
	_fire(MOMENT_CARD_PLAYED, {"player": ps, "card": card, "landed": landed})  # e.g. a timed hit builds Rhythm (Frog combo payoff)
	# _track_climb() must run BEFORE _check_weakpoint_buck(): a single play can both
	# climb a hunter to a brand-new peak AND (via this same hit's damage) cross the
	# sigil's buck threshold, which drops ps.foothold right back down. _track_climb
	# only ever looks at the CURRENT foothold (same rule already applied to the roped
	# ally's own climb above, and to use_potion's "climb" effect) -- bucking first
	# (the old order) let the buck erase the peak before anything ever recorded it,
	# so highest_climb and MOMENT_HUNTER_CLIMBS silently missed a peak reached and
	# lost within one play.
	_track_climb()
	_check_weakpoint_buck(pi)
	_check_end()
	return true


## Whether any of `lines` already says this card was played.
static func logged_play(lines: Array, card_name: String) -> bool:
	for l in lines:
		if String(l).contains(" plays %s" % card_name):
			return true
	return false


## Once a hunter has dealt the sigil's damage threshold this visit, the beast
## bucks them down a hold — you can't camp the weak point. This is what makes the
## loop climb -> strike for a chunk -> get thrown -> climb again -> strike.
func _check_weakpoint_buck(pi: int) -> void:
	if boss.weak_point_threshold <= 0 or not sigil_reached(pi) or _mod("no_buck") > 0:
		return
	var ps: PlayerState = players[pi]
	if ps.weak_point_damage >= boss.weak_point_threshold + _mod("threshold"):
		# All the way to the bottom (Nick, 2026-12-11: "make the knock back to
		# the beginning"), not the next hold down.
		ps.foothold = KNOCKDOWN_TO
		ps.weak_point_damage = 0
		# sigil_rounds (backlog #86 duty 2, same shape as shift_sigil's own fix
		# in _enemy_turn) is a second, derived "how long have I been camping
		# THIS sigil" counter next to weak_point_damage above. _hold_below only
		# promises a ledge BELOW the height it's given, not below weak_point_height
		# itself -- nothing in Boss.ledges' own data enforces that a named ledge
		# sits under the sigil, only its doc comment says so. If a hunter climbed
		# past the sigil (foothold can reach FOOTHOLD_MAX, not just weak_point_height
		# -- see ally_grip/poison_lift/sac_ally_grip) and the buck lands them on a
		# ledge still at or above weak_point_height, sigil_reached(pi) never flips
		# false, so _apply_limiter()'s own reset (which only fires on that flip)
		# never runs and the fatigue clock silently survives a buck that's supposed
		# to end this visit to the sigil.
		ps.sigil_rounds = 0
		_log("The Titan bucks %s off the weak point, all the way to the bottom!" % ps.combatant.name)


## Each Titan bends one rule against a specific strategy — a wound-stacker, a
## sigil-camper, a hunter who hoards all the Height — so four Titans read as four
## puzzles rather than four HP bars (design/notes/sts2-comparison.md §3.4). One generic
## dispatch on boss.limiter (data), same pattern as the move-type match in
## _enemy_turn(). Runs once at the start of the Titan's turn, before its move.
func _apply_limiter() -> void:
	if boss.limiter.is_empty():
		return
	var value: int = int(boss.limiter.get("value", 0))
	match String(boss.limiter.get("type", "")):
		"wound_decay":  # sheds Poison/Wound each turn — a stack-and-wait strategy decays away
			if boss.wound > 0:
				boss.wound = maxi(boss.wound - value, 0)
			# An add's own Wound is decayed in _adds_turn() instead of here,
			# right after that add's own bleed (backlog #86 duty 2) — see the
			# comment there for why this dispatch point runs too early for it.
		"sigil_fatigue":  # can't camp the weak point turn after turn — grip burns out
			for i in range(players.size()):
				var ps: PlayerState = players[i]
				if sigil_reached(i):
					ps.sigil_rounds += 1
					if ps.sigil_rounds > value:
						ps.combatant.take_damage(SIGIL_FATIGUE_DAMAGE)
						_log("%s's grip burns from clinging too long — takes %d." % [ps.combatant.name, SIGIL_FATIGUE_DAMAGE])
				else:
					ps.sigil_rounds = 0
		"height_split":  # one hunter far above the other strains alone — split the climb
			for i in range(players.size()):
				var ps2: PlayerState = players[i]
				var mate: PlayerState = players[ally_index(i)]
				var excess: int = ps2.foothold - mate.foothold - value
				if excess > 0:
					ps2.combatant.take_damage(excess)
					_log("%s strains alone at Height %d, unsupported — takes %d." % [ps2.combatant.name, ps2.foothold, excess])


## Frail (backlog #36) — the debuff that touches BLOCK: while it's stacked, the
## carrier's Block GAINED is cut (Combatant.gain_block does the actual cut, so
## every source of Block — cards, relics, potions — feels it for free without
## each of them knowing Frail exists). Routed through here so Artifact
## (Combatant.try_block_debuff(), a ward that spends a stack to shrug off the
## next debuff) gets first say, the same gate the vulnerable/wound applications
## in play_card() already use.
func _apply_frail(target: Combatant, amount: int) -> void:
	if amount <= 0:
		return
	if target.try_block_debuff():
		_log("%s's Artifact wards off a debuff." % target.name)
		return
	target.frail += amount
	_log("%s is Frail (%d) — Block gained is reduced." % [target.name, target.frail])

## Deal card damage to the Titan, consuming one "exposed" stack for bonus.
## Returns the actual damage dealt (so the log can flag the bonus).
##
## backlog #86 duty 2: this docstring has always promised "actual damage
## dealt", but both branches returned the pre-mitigation swing — the number
## handed to take_damage(), not what it actually did to boss.hp. A "block"
## boss move (18 of the 34 beasts carry one — see bosses.json) leaves
## boss.block sitting through the whole next player round (it only resets at
## the START of the boss's OWN next turn, in _enemy_turn(), not at
## _begin_round()), so any hunter who swings at a Titan currently holding
## Block was told — in the play-by-play log AND the run-end damage_dealt
## stat (#39) — that their card did more than actually reached HP. Same
## shape as the leech fix one commit up: a number take_damage() computes
## correctly (via the same predicted_damage() preview incoming_for() already
## trusts) and never asked for by its neighbour. weak_point_damage (the
## buck-off meter) is left reading the intended swing, same as before —
## that's "how hard you struck the sigil", not "what got through Block", and
## changing what THAT counts is a mechanic-identity call, not this fix.
func _damage_boss(amount: int, pi: int) -> int:
	if boss.is_dead():  # backlog #86 duty 2: _damage_add() has always refused a dead
		# add ("already down, so a caller doesn't have to check first") but this
		# sibling never grew the same guard. play_card()'s multi-hit loop calls
		# _damage_boss() once per hit with no break on death, so a card whose
		# EARLIER hit already drops the boss to 0 still ran this function's full
		# body on every later hit — full Vulnerable/sigil bonuses, a corpse's
		# Thorns still reflecting real damage onto the hunter who just won, and
		# a phantom "dealt" total padding the log and damage_dealt_total.
		return 0
	var dealt := 0
	# Below the weak point, the beast's hide is armored — attacks barely chip it,
	# and Exposed stacks are NOT spent (they bank until a hunter reaches the sigil).
	# You have to CLIMB to deal real damage. This is what makes it a climb, not a fight.
	if boss.weak_point_height > 0 and not sigil_reached(pi):
		var divisor: int = maxi(2, ARMORED_DIVISOR - _mod("chip"))
		var swing: int = maxi(1, amount / divisor)
		dealt = boss.predicted_damage(swing)
		boss.take_damage(swing)
	else:
		# At the weak point (or a beast with no high sigil): full strike + bonuses.
		var total := amount
		if boss.vulnerable > 0:
			total += VULN_BONUS + _mod("vuln_bonus")
			boss.vulnerable -= 1
		if boss.weak_point_height > 0:
			total += SIGIL_BONUS + _mod("sigil_bonus")
			players[pi].weak_point_damage += total  # counts toward the buck-off threshold
		dealt = boss.predicted_damage(total)
		boss.take_damage(total)
	if boss.thorns > 0:  # Thorns (backlog #36): touching a spined beast costs you
		players[pi].combatant.take_damage(boss.thorns)
		_log("%s's thorns bite back — %s takes %d." % [boss.name, players[pi].combatant.name, boss.thorns])
	damage_dealt_total += dealt
	_fire(MOMENT_DAMAGE_TAKEN, {"target": boss, "amount": dealt, "player_index": pi})
	return dealt

## Deal card damage to one of the boss's adds (backlog #63). Deliberately
## flat — no weak point, no armored-hide chip, no Vulnerable bonus: adds are
## small secondary threats, not a second climb, so they don't carry the
## boss's own sigil mechanics. Returns the actual damage dealt (0 if the
## index is out of range or the add is already down, so a caller doesn't
## have to check first).
##
## backlog #86 duty 2: same gap as _damage_boss() (fixed one function up) —
## an add's own "block" move (_adds_turn()'s "block" case) gains real Block
## that survives into the players' next round exactly like the main boss's
## does, but this always returned the raw pre-mitigation `amount` rather
## than what take_damage() actually took off `add.hp`, overstating the log
## line and the damage_dealt run stat whenever an add was hit while holding
## Block.
func _damage_add(idx: int, amount: int, pi: int) -> int:
	if idx < 0 or idx >= adds.size():
		return 0
	var add: Boss = adds[idx]
	if add.is_dead():
		return 0
	var dealt := add.predicted_damage(amount)
	add.take_damage(amount)
	if add.thorns > 0:  # backlog #86 duty 2: _damage_boss() has always done this
		# (backlog #36); an add is a real Boss too (combat.gd's own doc comment
		# on `adds` says so) but this sibling path never grew the same check.
		players[pi].combatant.take_damage(add.thorns)
		_log("%s's thorns bite back — %s takes %d." % [add.name, players[pi].combatant.name, add.thorns])
	damage_dealt_total += dealt
	_fire(MOMENT_DAMAGE_TAKEN, {"target": add, "amount": dealt, "player_index": pi})
	if add.is_dead():
		_log("%s falls." % add.name)
	return dealt

## Player pi ends their turn. When every player has ended, the boss acts.
func end_turn(pi: int) -> void:
	if phase != Phase.PLAYERS:
		return
	if pi < 0 or pi >= players.size():
		return
	var ps: PlayerState = players[pi]
	if ps.ended_turn:
		return
	ps.ended_turn = true
	ps.discard_pending = 0   # the whole hand goes to the discard pile anyway
	# unend_turn() puts this hand back and returns the Energy handed off.
	# Turn-end payouts (powers) fire once a round, at the first end, so ending,
	# taking it back and ending again can't pay them twice.
	var before := ps.energy
	_ended_hand[pi] = ps.hand.duplicate()
	if not _turn_end_paid.has(pi):
		_turn_end_paid[pi] = true
		_fire(MOMENT_TURN_END, {"player": ps, "index": pi})  # relic: unspent Energy can pass to the ally
	_handed[pi] = maxi(0, before - ps.energy)
	var kept: Array = []  # Retain (backlog #28): stays in hand instead of the discard pile
	while not ps.hand.is_empty():
		var c: Card = ps.hand.pop_back()
		if c.ethereal:  # Retain's opposite (backlog #58) — checked first, so a card
			ps.exhaust_pile.append(c)  # can never be both and linger in hand forever
		elif c.retain:
			kept.append(c)
		else:
			ps.discard_pile.append(c)
	ps.hand = kept
	# backlog #86 duty 2: resolve_scry() is a COMMAND the client has to send,
	# and nothing anywhere in this codebase sends it yet -- a hunter who plays
	# a scry card and just ends their turn (today, every hunter, since no view
	# can call resolve_scry at all) left those peeked cards stuck in
	# scry_pending forever: not in hand, not in draw_pile, not in
	# discard_pile, not exhausted, gone from the fight's card economy for
	# good. Confirmed as a real dead end, not a theoretical one, by
	# tools/robustness_sweep.gd (backlog #46): a long random-policy fight
	# timed out because every attack card either hunter drew had eventually
	# been peeked away by a scry and never seen again. Defaults an unanswered
	# scry to "keep everything" -- the same no-op resolve_scry(pi, []) already
	# gives an explicit call -- rather than losing it, the same "no death
	# without a fight"/"never below MIN_DECK" idiom this project already uses
	# everywhere else a choice goes unmade.
	if not ps.scry_pending.is_empty():
		resolve_scry(pi, [])
	_log("%s ends their turn." % ps.combatant.name)
	if _all_ended():
		_ended_hand.clear()
		_handed.clear()
		_turn_end_paid.clear()
		_enemy_turn()


## Take back an ended turn while the round is still open (Nick, 2026-12-08:
## "add a way to unend your turn if you switch back to the characters").
## The hand comes back out of the discard and exhaust piles, and Energy handed
## to the ally comes back, as much as they still hold.
func unend_turn(pi: int) -> bool:
	if phase != Phase.PLAYERS:
		return false
	if pi < 0 or pi >= players.size():
		return false
	var ps: PlayerState = players[pi]
	if not ps.ended_turn or not _ended_hand.has(pi):
		return false
	ps.ended_turn = false
	var hand: Array = _ended_hand[pi]
	_ended_hand.erase(pi)
	for c in hand:
		if ps.hand.has(c):
			continue                       # retained: never left
		if ps.discard_pile.has(c):
			ps.discard_pile.erase(c)
		elif ps.exhaust_pile.has(c):
			ps.exhaust_pile.erase(c)
		else:
			continue                       # moved on since (a discard pick shuffled it away); leave it
		ps.hand.append(c)
	var given := int(_handed.get(pi, 0))
	_handed.erase(pi)
	if given > 0:
		var mate: PlayerState = players[ally_index(pi)]
		var back := mini(given, mate.energy)
		mate.energy -= back
		ps.energy += back
	_log("%s takes their turn back." % ps.combatant.name)
	return true


## Use a held potion (backlog #26): a free action outside the card economy —
## no cost, no card play — so a bad hand still has an out. Reads the same
## effect vocabulary a relic already uses (heal/block/strength/energy/draw)
## plus the co-op and beast-facing effects backlog #52 added: an `_ally`
## variant of each of those five (the same ally_index() hand-off ally_block/
## ally_energy/ally_heal cards already use, so a potion can back the ally's
## turn instead of your own — a real choice against the plain self version,
## not just a bigger number), `climb` (Height with no card and no energy —
## the thing a potion can do that a card economy cannot) and `strip_ward`
## (spends the TITAN's own Artifact directly, no debuff card required — see
## the Frost Sentinel's seeded artifact:2 in bosses.json). Run owns the
## inventory and removes the potion from its slot on success.
func use_potion(pi: int, effect: String, value: int) -> bool:
	if phase != Phase.PLAYERS:
		return false
	if pi < 0 or pi >= players.size():
		return false
	var ps: PlayerState = players[pi]
	if ps.ended_turn:
		return false
	match effect:
		"heal":
			ps.combatant.hp = mini(ps.combatant.hp + maxi(value, 0), ps.combatant.max_hp)
		"block":
			ps.combatant.gain_block(value)
		"strength":
			ps.strength += value
		"energy":
			ps.energy += value
		"draw":
			_draw(ps, value)
		# The five _ally effects are gated on has_ally (#86 duty 2), mirroring
		# play_card()'s own gate (see its comment above the ally_blk/ally_climb
		# zeroing): in a 1-player fight ally_index(pi) == pi, so an ungated
		# "give your ally X" potion would hand the drinker their own potion's
		# ally grant instead of doing nothing. The potion is still spent —
		# only the ally-only portion of its effect no-ops — matching how a
		# pure ally-only card still gets played for no self effect.
		"heal_ally":
			if has_ally(pi):
				var ally_h: PlayerState = players[ally_index(pi)]
				var healed := mini(maxi(value, 0), ally_h.combatant.max_hp - ally_h.combatant.hp)
				ally_h.combatant.hp += maxi(healed, 0)
		"block_ally":
			if has_ally(pi):
				var ally_b: PlayerState = players[ally_index(pi)]
				ally_b.combatant.gain_block(value)
		"energy_ally":
			if has_ally(pi):
				var ally_e: PlayerState = players[ally_index(pi)]
				ally_e.energy += value
		"strength_ally":
			if has_ally(pi):
				var ally_s: PlayerState = players[ally_index(pi)]
				ally_s.strength += value
		"draw_ally":
			if has_ally(pi):
				_draw(players[ally_index(pi)], value)
		"climb":
			var foothold_before_potion := ps.foothold
			ps.foothold = mini(ps.foothold + value, FOOTHOLD_MAX)
			_lift_roped_ally(pi, foothold_before_potion)  # #86 duty 2 — a climb potion ropes the ally too
			# ^ must run BEFORE _track_climb(): a roped ally's rise can itself be a
			# brand-new peak, and _track_climb only ever looks at CURRENT footholds.
			# Tracking first (the old order) read the drinker's own peak and then
			# silently missed the ally's, so a Mountain Climbers ally roped past the
			# tracked high point never updated highest_climb or fired
			# MOMENT_HUNTER_CLIMBS for their own climb.
			_track_climb()
		"strip_ward":
			boss.artifact = maxi(boss.artifact - value, 0)
		_:
			return false
	_log("%s drinks a potion." % ps.combatant.name)
	return true

# --- Internals ------------------------------------------------------------

func _begin_round() -> void:
	phase = Phase.PLAYERS
	_forced_target = -1  # taunts last only their own round
	for pi in players.size():
		var ps: PlayerState = players[pi]
		var start_ctx := {"player": ps, "carried_block": 0}
		_fire(MOMENT_TURN_START, start_ctx)
		# maxi(0, ...): a downside relic (#30) can push either bonus negative;
		# neither block nor energy is meaningful below zero (see combatant.gd's
		# take_damage, which assumes block never goes negative).
		# + plated_armour (backlog #61): re-seeded every round instead of being
		# wiped like ordinary Block — it only decays from take_damage's own cut.
		# _round_block through block_after_modifiers (backlog #86 duty 2): a
		# round-start relic Block grant is a fresh grant like any card's, so
		# Dexterity/Frail must apply to it the same way — this was the one
		# call site combatant.gd's own doc comment on gain_block() promised
		# never existed, a second copy of the "gain block" math that drifted
		# the moment Dexterity/Frail entered the fight. Left negative and
		# unmodified when <= 0 (a downside relic's own net cost), matching
		# block_after_modifiers' own "only a positive gain earns a bonus"
		# rule — it still nets against carried_block before the outer floor.
		var round_block_mod := _round_block
		if round_block_mod > 0:
			round_block_mod = Combatant.block_after_modifiers(round_block_mod, ps.combatant.dexterity, ps.combatant.frail)
		# Plated Armour's own re-seed (backlog #86 duty 2): this line already sent
		# round_block_mod through block_after_modifiers above for exactly the
		# reason given in the comment block up top — a round-start Block grant
		# is fresh, so Dexterity/Frail apply the same way gain_block() applies
		# them to the very first Plated Armour grant in play_card(). The re-seed
		# right here skipped that same treatment for plated_armour itself, so a
		# Dexterity hunter's banked Plated Armour lost its bonus the moment a
		# round rolled over. plated_armour is never negative (take_damage only
		# ever decays it toward 0), so the >0 guard is just belt-and-braces to
		# match round_block_mod's own shape.
		var plated_seed := ps.combatant.plated_armour
		if plated_seed > 0:
			plated_seed = Combatant.block_after_modifiers(plated_seed, ps.combatant.dexterity, ps.combatant.frail)
		ps.combatant.block = maxi(0, round_block_mod + int(start_ctx["carried_block"])) + plated_seed  # relic: start each round with block (+ retained Block)
		ps.energy = maxi(0, BASE_ENERGY + _energy_bonus)  # relic: extra energy
		ps.ended_turn = false
		if _mod("rhythm_keeps") <= 0:
			ps.rhythm = 0  # combo resets each turn (a relic can keep it)
		ps.cards_played_this_turn = 0  # backlog #67 — a card's "nth_card" question is per-round
		_resolve_prepared(pi)
		# Innate (backlog #28): guaranteed in the opening hand of the fight —
		# only round 1, before the normal draw, so it never displaces a card
		# that would otherwise have been drawn this round.
		var innate_drawn := 0
		if round_num == 1:
			innate_drawn = _draw_innate(ps, HAND_SIZE + _mod("draw"))
		_draw(ps, maxi(0, HAND_SIZE + _mod("draw") - innate_drawn))
	_track_climb()  # a jetpack (_resolve_prepared) can raise a foothold before any card is played this round
	_log("— Round %d —" % round_num)


## Fire any delayed effect a hunter armed last turn (Goblin Jetpack, etc.).
func _resolve_prepared(pi: int) -> void:
	var ps: PlayerState = players[pi]
	match ps.prepared:
		"jetpack":  # rockets you straight to the weak point — the Engineer's climb answer
			ps.prepared = ""
			if boss.weak_point_height > ps.foothold:  # never knock a hunter who climbed past the sigil back down
				var foothold_before_jetpack := ps.foothold
				# backlog #86 duty 3: every other foothold-raising site in this
				# file clamps to FOOTHOLD_MAX (ordinary climbs, ally_climb,
				# poison_lift, sac_ally_grip, climb potions, even shift_sigil,
				# the one place that WRITES weak_point_height). This was the
				# one site that copied weak_point_height straight into foothold
				# with no clamp, so a boss authored with a sigil above
				# FOOTHOLD_MAX could punch a hunter through the engine's own
				# height ceiling.
				ps.foothold = mini(boss.weak_point_height, FOOTHOLD_MAX)
				_log("%s's jetpack fires — rocketed to the weak point!" % ps.combatant.name)
				_lift_roped_ally(pi, foothold_before_jetpack)  # #86 duty 2 — the jetpack ropes the ally too
			else:
				# backlog #86 duty 2: every other no-op resolution in this file logs why
				# nothing happened (a hold out of reach, a meld with one card, a grapple
				# with no ally in range...) — this was the one silent exception. A hunter
				# who primes the jetpack and then climbs past the sigil some other way
				# before it fires (an ally's grapple, a climb potion, a second climbing
				# card) had it clear with no explanation at all: nothing in the log said
				# the prime was even spent, let alone why it did nothing.
				_log("%s's jetpack fizzles — already at the weak point." % ps.combatant.name)

var _ended_hand: Dictionary = {}    # player index -> the hand they ended with, this round
var _handed: Dictionary = {}        # player index -> Energy handed to the ally at end_turn
var _turn_end_paid: Dictionary = {} # player index -> turn-end payouts already fired this round

## The beast's last blow, hit by hit (Nick, 2026-12-09: "make finale card hit
## twice instead of showing one number"), and a counter so a view can tell a
## new blow from the same one sent again.
var hit_log: Array = []
var hit_seq := 0

func _all_ended() -> bool:
	for ps in players:
		if not ps.ended_turn:
			return false
	return true

## The peak Height either hunter has reached this fight (backlog #39). Called
## after anything that can raise a foothold — play_card, the jetpack's
## _resolve_prepared above, use_potion's "climb" effect, and
## _handle_power_effects' own poison_lift branch below — rather than
## duplicated at each call site.
func _track_climb() -> void:
	for ps in players:
		if ps.foothold > highest_climb:
			_fire(MOMENT_HUNTER_CLIMBS, {"player": ps, "foothold": ps.foothold})
		highest_climb = maxi(highest_climb, ps.foothold)

## The board state a boss move's "when" condition (backlog #40) reads — one
## foothold and one Block entry per hunter, in `players` order. Public: the
## telegraphed intent shown to a client (game_host.gd) must resolve a
## conditional move the same way _enemy_turn() will actually resolve it, or
## the intent icon would lie about what's coming.
func boss_context() -> Dictionary:
	var footholds: Array = []
	var blocks: Array = []
	for ps in players:
		footholds.append(ps.foothold)
		blocks.append(ps.combatant.block)
	return {"footholds": footholds, "blocks": blocks}

## The boss's own telegraphed attack lands on a hunter, then Thorns
## (backlog #36) on that hunter reflects back — the debuff axis that punishes
## the act of ATTACKING, not just being hit. Deliberately only wraps the
## boss's real attack moves in _enemy_turn() below — not fall()'s knockdown,
## not the sigil-fatigue/height-split limiter chip — since those are the hunter
## hurting themselves, not the beast striking them, and Thorns has nothing to
## answer there.
## `attacker` (backlog #63) is who Thorns bites back at — null (every existing
## caller) means the boss itself, exactly as before this param existed; an add's
## own attack (see _adds_turn()) passes itself so Thorns reflects onto the add
## that actually landed the hit, not the main boss standing next to it.
##
## backlog #86 duty 2: same gap _damage_boss()/_damage_add() already had —
## this fired MOMENT_DAMAGE_TAKEN with the raw pre-mitigation `dmg`, not what
## take_damage() actually took off the hunter's hp. A hunter holding
## Block/Buffer/Intangible against a boss "attack"/"attack_all"/"swipe_*"/
## "rift" move (every _boss_hits() caller in _enemy_turn()/_adds_turn()) would
## have this moment overstate the hit exactly the way the player-hits-boss
## direction used to, before those two were fixed.
##
## backlog #86 duty 2 (second pass): fixing that moment wasn't the whole gap
## -- `dealt` was computed correctly right here and then thrown away, because
## this was a `void` function. Every caller still logged its own raw
## pre-mitigation `dmg`/`dmg_all`/`dh`/`dl`/`dr` straight into the
## player-facing play-by-play (`_log("... attacks ... for %d" % dmg)`), the
## exact same "told more than actually reached HP" bug _damage_boss()'s own
## docstring already named, just unmirrored onto this side. Now returns
## `dealt` so a caller CAN report the truth; see _enemy_turn()/_adds_turn()
## for the single-target callers that now do.
func _boss_hits(ps: PlayerState, dmg: int, attacker: Combatant = null) -> int:
	var atk: Combatant = attacker if attacker != null else boss
	var was_dead := ps.combatant.is_dead()
	var dealt := ps.combatant.predicted_damage(dmg)
	ps.combatant.take_damage(dmg)
	if not was_dead and ps.combatant.is_dead():
		last_attacker_name = atk.name  # backlog #86 duty 2: name the real killer, not always the main boss
	_fire(MOMENT_DAMAGE_TAKEN, {"target": ps, "amount": dealt, "from_boss": true})
	if ps.combatant.thorns > 0:
		atk.take_damage(ps.combatant.thorns)
		_log("%s's thorns bite back — %s takes %d." % [ps.combatant.name, atk.name, ps.combatant.thorns])
	return dealt

## The one hunter a claw sweep rakes: of those climbed close enough, the
## highest; on a tie, the one the beast is aiming at, else the first. -1 when
## nobody is close. One hunter only (Nick, 2026-12-11: "the only attack that
## should hit multiple players is when he raises his hand to call in a meteor").
func claw_victim(move: Dictionary) -> int:
	var best := -1
	for i in range(players.size()):
		var f: int = (players[i] as PlayerState).foothold
		if not Boss.claw_catches(move, f):
			continue
		if best < 0 or f > (players[best] as PlayerState).foothold \
				or (f == (players[best] as PlayerState).foothold and i == boss_target_index()):
			best = i
	return best


func _enemy_turn() -> void:
	phase = Phase.ENEMY
	if _check_end():
		return
	# backlog #86 duty 2: resolved before EITHER of the two things below that can
	# mutate the board this same turn — the wound bleed and _apply_limiter().
	# Every client-facing preview of this move — incoming_for() and
	# game_host.gd's own "intent" snapshot key — reads boss.current_move()
	# live, during the player's turn, which is necessarily before this turn's
	# own bleed has landed and before a sigil_fatigue/height_split limiter has
	# spent anything. The move used to be captured AFTER the bleed below,
	# which mutates boss.hp the exact same way _apply_limiter() mutates player
	# state (already fixed once for that half): a beast pairing hurt_pct/
	# hurt_moves (#44) with enough Wound to bleed itself across that threshold
	# switched from its healthy pattern to its hurt one the instant its OWN
	# bleed crossed the line, even though every client spent the whole
	# preceding player turn being shown a move from the healthy list — a
	# Titan whose intent icon said "attack 10" the entire turn and then
	# actually swung for 30. Capturing the move here, against the exact state
	# every preview already saw, keeps the two in agreement; the bleed and
	# _apply_limiter()'s own damage still land in the same place afterward, so
	# incoming_for()'s "limiter chip spends Block first" chain (see
	# _predicted_limiter_damage()) is unaffected.
	var move := boss.current_move(boss_context())
	# backlog #86 duty 2: every living add's move is captured HERE too, against
	# the same untouched board every preview (incoming_for(), game_host.gd's
	# "intent" snapshot) already saw during the player's turn — not re-read
	# live inside _adds_turn() below, which runs after the bleed above,
	# _apply_limiter(), and the main boss's own move have all had a chance to
	# mutate footholds/Block this same turn. A conditional add move
	# ("when":"undefended"/min_height/max_height/at_sigil, #40) could
	# therefore silently disagree with what it telegraphed the entire
	# preceding turn: the main boss's own plain "attack" zeroing a hunter's
	# Block a few lines below is enough to flip "undefended" true for an add
	# that had shown its fallback the whole time, the exact "Titan whose
	# intent icon lied" bug already fixed above for the boss's own bleed/
	# limiter mutations — this is the same class of gap, just unmirrored onto
	# the add's sibling call site.
	var add_moves: Array = []
	for add_v0 in adds:
		var a0: Boss = add_v0
		add_moves.append(a0.current_move(boss_context()) if not a0.is_dead() else {})
	if boss.wound > 0:  # bleed ignores the Titan's block
		boss.hp = maxi(boss.hp - boss.wound, 0)
		_log("%s bleeds for %d." % [boss.name, boss.wound])
		if _check_end():
			return
	_apply_limiter()
	if _check_end():
		return
	# backlog #86 duty 2: through block_after_modifiers now, same fix and same
	# reason as the players' own re-seed above — no beast currently grants
	# itself Dexterity or Frail, but nothing stops a future move from doing so
	# (boss.dexterity/frail already exist on Boss, see its own comment), and
	# this would have silently dropped the bonus/cut the day one did.
	boss.block = Combatant.block_after_modifiers(boss.plated_armour, boss.dexterity, boss.frail) if boss.plated_armour > 0 else 0  # backlog #61 — re-seeded rather than wiped, same as the players' reset
	var value := int(move.get("value", 0))
	match String(move.get("type", "")):
		"attack":
			var dmg := value + boss.strength
			var target: PlayerState = players[boss_target_index()]
			# backlog #86 duty 2: log what _boss_hits() actually took off HP, not
			# the raw pre-mitigation swing -- a hunter holding Block/Buffer/
			# Intangible was told the full dmg landed even when little or none did.
			var dealt := _boss_hits(target, dmg)
			_log("%s attacks %s for %d." % [boss.name, target.combatant.name, dealt])
		"leech":
			var ldmg := value + boss.strength
			var lt: PlayerState = players[boss_target_index()]
			# backlog #86 duty 2 — heal on what actually reached HP, not the raw
			# pre-mitigation value: previewed BEFORE _boss_hits() spends the
			# target's Block/Buffer/Intangible, the same predicted_damage()
			# incoming_for() already previews a hit with. A fully-Blocked (or
			# Buffered/Intangible-capped) "drain" wasn't a drain at all — nothing
			# left the target — but the Titan recovered the full ldmg regardless,
			# turning a well-blocked hit into a free heal for the boss instead of
			# the whiff a real drain would be.
			# backlog #86 duty 2 — headroom is ALSO previewed before _boss_hits(),
			# not read off boss.hp afterward: if the target carries Thorns,
			# _boss_hits() reflects that damage onto the boss's own hp first,
			# which shrinks boss.hp and manufactures extra headroom out of the
			# boss's own self-inflicted wound, letting the heal quietly refund
			# part of the Thorns bite the boss should have actually paid.
			var real_dmg := lt.combatant.predicted_damage(ldmg)
			var headroom := boss.max_hp - boss.hp
			_boss_hits(lt, ldmg)
			# backlog #86 duty 2 — a Thorns reflection inside _boss_hits() above can
			# itself be lethal (the target's thorns >= the boss's remaining hp).
			# The heal below used to be unconditional, so a boss that had already
			# died to its own reflected damage got refunded back to life by the
			# same move that killed it, and _check_end() a few lines down would
			# see a live boss.hp and report Result.ONGOING instead of the WIN that
			# should already have happened.
			if not boss.is_dead():
				var healed := mini(real_dmg, headroom)
				boss.hp += healed
				# backlog #86 duty 2: real_dmg, not the raw ldmg -- same gap as the
				# "attack" case above, just unmirrored onto this log line even though
				# the heal a few lines up already knew to use real_dmg.
				_log("%s drains %s for %d and recovers %d." % [boss.name, lt.combatant.name, real_dmg, healed])
			else:
				_log("%s drains %s for %d but dies to the reflected thorns before it can recover." % [boss.name, lt.combatant.name, real_dmg])
		"attack_all":
			var dmg_all := value + boss.strength
			for ps in players:
				_boss_hits(ps, dmg_all)
				if _mod("shake_resist") <= 0:  # a relic can anchor you against sweeps
						ps.foothold = KNOCKDOWN_TO   # to the bottom, like every knockdown
						ps.weak_point_damage = 0
						# Same sigil_rounds gap as _check_weakpoint_buck above and
						# shift_sigil in this same function (backlog #86 duty 2): a
						# sweep that lands a hunter on a ledge still at/above
						# weak_point_height never flips sigil_reached(), so the
						# fatigue clock from before the sweep would otherwise survive it.
						ps.sigil_rounds = 0
				# backlog #86 duty 2 — _boss_hits() above can reflect a lethal Thorns
				# bite back onto the boss mid-loop (see its own comment). Without this,
				# the loop kept marching to the remaining hunters and hit them for real,
				# un-mitigated damage from a boss that had already died — see the
				# _check_end() gap fixed below for the other half of this bug.
				if boss.is_dead():
					break
			# backlog #86 duty 2: same raw-swing-in-the-log gap as the single-target
			# "attack"/"leech" cases above still applies here -- dmg_all is the
			# nominal swing before either hunter's own Block/Buffer/Intangible, and
			# the two hunters can mitigate it differently, so there is no single
			# "actual damage" to swap in on one line -- a real fix needs a per-hunter
			# message, not just a different variable, so it is left as dmg_all here.
			_log("%s hits both hunters for %d and throws them to the bottom." % [boss.name, dmg_all])
		"swipe_high":  # a lash along the flank — only hunters off the ground are hit
			var dh := value + boss.strength
			var caught_high: Array = []
			for i in range(players.size()):
				if players[i].foothold > 0:
					_boss_hits(players[i], dh)
					caught_high.append(players[i].combatant.name)
					if boss.is_dead():  # backlog #86 duty 2 — same lethal-Thorns-mid-loop gap
						break
			if caught_high.is_empty():
				_log("%s lashes along its flank — nobody is clinging to it." % boss.name)
			else:
				# backlog #86 duty 2: same "no single actual number for multiple hunters"
				# gap noted on "attack_all" above -- dh is the nominal swing, not
				# necessarily what each caught hunter's own Block/Buffer/Intangible let through.
				_log("%s lashes its flank for %d — %s caught on it." % [boss.name, dh, ", ".join(caught_high)])
		"claw_sweep":  # a claw across its face — throws anyone climbed close back down
			var dc := value + boss.strength
			var reach := Boss.claw_reach(move)
			var thrown: Array = []
			var victim := claw_victim(move)
			for i in range(players.size()):
				var pc: PlayerState = players[i]
				if i != victim:
					continue
				_boss_hits(pc, dc)
				thrown.append(pc.combatant.name)
				if _mod("shake_resist") <= 0:  # the same relic that anchors you against a Sweep
					pc.foothold = KNOCKDOWN_TO   # to the bottom, like every knockdown
					pc.weak_point_damage = 0
					pc.sigil_rounds = 0  # same fatigue-clock reset as attack_all above
				if boss.is_dead():  # backlog #86 duty 2 — same lethal-Thorns-mid-loop gap
					break
			if thrown.is_empty():
				_log("%s rakes its claw past its face — nobody is close enough." % boss.name)
			else:
				_log("%s rakes its claw for %d and throws %s to the bottom." % [boss.name, dc, ", ".join(thrown)])
		"swipe_low":  # it stamps the ground — safe only if you're ON the beast
			var dl := value + boss.strength
			var caught_low: Array = []
			for i in range(players.size()):
				if players[i].foothold <= 0:
					_boss_hits(players[i], dl)
					caught_low.append(players[i].combatant.name)
					if boss.is_dead():  # backlog #86 duty 2 — same lethal-Thorns-mid-loop gap
						break
			if caught_low.is_empty():
				_log("%s stamps the ground — both hunters are above it." % boss.name)
			else:
				# backlog #86 duty 2: same gap as swipe_high above -- dl is the nominal swing.
				_log("%s stamps for %d — %s still on the ground." % [boss.name, dl, ", ".join(caught_low)])
		"rift":  # the further apart the hunters are, the worse it hurts — climb together
			var gap: int = _rift_gap(players)
			var dr: int = value + boss.strength + gap * RIFT_PER_GAP
			for ps3 in players:
				_boss_hits(ps3, dr)
				if boss.is_dead():  # backlog #86 duty 2 — same lethal-Thorns-mid-loop gap
					break
			# backlog #86 duty 2: same gap as attack_all/swipe_* above -- dr is the
			# nominal swing, not necessarily what each hunter's own mitigation let through.
			_log("%s wrenches the hunters apart for %d (gap of %d)." % [boss.name, dr, gap])
		"shift_sigil":  # the weak point moves — whatever you climbed is now wrong
			var moved: int = clampi(value, 1, FOOTHOLD_MAX)
			boss.weak_point_height = moved
			for ps4 in players:
				ps4.weak_point_damage = 0
				# sigil_rounds (backlog #86 duty 2) is a second, derived "how long
				# have I been camping THIS sigil" counter next to weak_point_damage
				# above, and it has the same problem: if the shift lands at or
				# below a hunter's current foothold, sigil_reached() stays true
				# straight through it, so _apply_limiter()'s own reset (which only
				# fires when sigil_reached flips false) never runs and the fatigue
				# clock from the OLD sigil silently carries onto the new one.
				ps4.sigil_rounds = 0
			_log("%s's sigil shifts to Height %d." % [boss.name, moved])
		"frail":  # backlog #69 — a debuff move: chips Block gained rather than HP
			var ft: PlayerState = players[boss_target_index()]
			_log("%s claws at %s, sapping their guard." % [boss.name, ft.combatant.name])
			_apply_frail(ft.combatant, value)  # same generic path a card uses on the Titan — Artifact wards it
		"curse":  # backlog #69 — hands the targeted hunter a status card, same idiom as an event's curse_card
			var ct: PlayerState = players[boss_target_index()]
			var curse_id := String(move.get("card", "bruised_grip"))
			var cname := String(Content.make_card(curse_id).name)
			var n := maxi(value, 1)
			for i in range(n):
				ct.discard_pile.append(Content.make_card(curse_id))
			_log("%s curses %s — %d %s%s land in their discard pile." % [boss.name, ct.combatant.name, n, cname, "s" if n > 1 else ""])
		"enrage":
			boss.strength += value
			_log("%s enrages (+%d strength, now +%d)." % [boss.name, value, boss.strength])
		"regen":
			boss.hp = mini(boss.hp + value, boss.max_hp)
			_log("%s recovers %d HP." % [boss.name, value])
		"block":
			boss.gain_block(value)
			_log("%s defends (+%d block)." % [boss.name, value])
		_:
			_log("%s hesitates." % boss.name)
	# backlog #86 duty 2 — every branch above that can reflect a lethal Thorns
	# bite (or, via a curse/frail move landing on the last-standing hunter's
	# own follow-up, kill a player) used to fall straight through into
	# _adds_turn()/boss.advance_move() with no death check in between; only the
	# _check_end() AFTER both of those ran ever looked. A boss that died mid-turn
	# to its own reflected Thorns still let every living add take a full,
	# undefended attack that same round, and still advanced its own move index.
	if _check_end():
		return
	_adds_turn(add_moves)
	boss.advance_move()
	if _check_end():
		return
	round_num += 1
	_begin_round()

## backlog #63: each living add acts after the boss, on its own move pattern
## (a real Boss, so current_move()/advance_move() already work). Deliberately
## thin — only "attack" (at the same hunter the boss is currently targeting)
## and "block" are handled; an add is a small secondary threat, not a second
## full beast with the whole move vocabulary.
##
## `+ add.strength` (#86 duty 2): the main boss's every attack branch in
## _enemy_turn() adds its own `.strength` to `value`; this one didn't, so an
## add ignored its own Strength entirely — silent even under ascension's
## boss_strength ("Meaner Beasts"), which run.gd now grants to adds too.
##
## Poison bleed (#86 duty 2): _enemy_turn() ticks `boss.wound` at the start of
## the boss's own turn, but a card that Poisons the chosen add (now that
## play_card() can actually land Poison on one — see the `debuff_target` fix
## above) had nowhere to ever pay out, since this loop never read `add.wound`
## at all. Same shape as the Strength gap above: a stat every add already
## carries (Boss extends Combatant) that this loop simply never consulted.
##
## `captured_moves` (#86 duty 2): one entry per `adds`, taken by _enemy_turn()
## before anything this turn could mutate the board — see the comment on that
## capture. Falls back to a live current_move() only when nothing was
## captured (empty array), so any other/future caller keeps working exactly
## as before this param existed.
func _adds_turn(captured_moves: Array = []) -> void:
	for i in range(adds.size()):
		var add: Boss = adds[i]
		if add.is_dead():
			continue
		if add.wound > 0:
			add.hp = maxi(add.hp - add.wound, 0)
			_log("%s bleeds for %d." % [add.name, add.wound])
			if add.is_dead():
				_log("%s falls." % add.name)
				continue
			# backlog #86 duty 2: wound_decay only ever chipped the main boss's
			# own Wound in _apply_limiter() -- a Poison card can land on an add
			# instead (play_card's enemy_index/debuff_target routing), and that
			# stack bled every turn same as the boss's own, just above, but
			# never decayed back down, letting a stack-and-wait strategy dodge
			# the limiter's whole documented counter by parking on an add.
			# Decayed HERE, right after this add's own bleed, to match the main
			# boss's bleed-then-decay order (its bleed runs before
			# _apply_limiter() in _enemy_turn()) -- _apply_limiter() itself
			# runs BEFORE this bleed each turn, so decaying there would shave
			# the stack down before it had a chance to bleed for its full
			# amount this turn.
			if String(boss.limiter.get("type", "")) == "wound_decay":
				add.wound = maxi(add.wound - int(boss.limiter.get("value", 0)), 0)
		# backlog #86 duty 2: same block_after_modifiers fix as the boss's own
		# reset above, for the same reason — an add's Dexterity/Frail (Boss
		# extends Combatant, same as the main boss) would otherwise be silently
		# dropped from its banked Plated Armour every round.
		add.block = Combatant.block_after_modifiers(add.plated_armour, add.dexterity, add.frail) if add.plated_armour > 0 else 0  # reseeded each round, same as the boss's own reset above
		# backlog #86 duty 2: same missing-context gap as incoming_for()'s add
		# loop above (see that comment) -- the omitted context meant an add's
		# "when"-conditioned move (min_height/max_height/at_sigil/undefended,
		# #40) could never actually resolve its reactive branch here either,
		# so the real hit would silently disagree with what a correctly-fixed
		# preview started promising.
		#
		# `captured` (#86 duty 2, second half): prefer the move _enemy_turn()
		# captured before this turn's own bleed/limiter/main-boss-attack could
		# mutate footholds or Block -- a live current_move() call here would
		# see a board this same turn has already changed, disagreeing with
		# what incoming_for() and game_host.gd's own intent snapshot showed
		# the player the whole preceding turn.
		var captured: Dictionary = captured_moves[i] if i < captured_moves.size() else {}
		var move: Dictionary = captured if not captured.is_empty() else add.current_move(boss_context())
		var value := int(move.get("value", 0))
		match String(move.get("type", "")):
			"attack":
				var dmg := value + add.strength
				var target: PlayerState = players[boss_target_index()]
				# backlog #86 duty 2: same fix as the main boss's own "attack" case.
				var dealt := _boss_hits(target, dmg, add)
				_log("%s attacks %s for %d." % [add.name, target.combatant.name, dealt])
			"block":
				add.gain_block(value)
				_log("%s defends (+%d block)." % [add.name, value])
			_:
				pass
		add.advance_move()

func _draw(ps: PlayerState, n: int) -> void:
	var reshuffled := false
	for _i in n:
		if ps.draw_pile.is_empty():
			if ps.discard_pile.is_empty():
				return
			ps.draw_pile = ps.discard_pile.duplicate()
			ps.discard_pile.clear()
			_shuffle(ps.draw_pile)
			reshuffled = true
		var drawn: Card = ps.draw_pile.pop_back()
		_deal_offer_if_new(drawn)
		ps.hand.append(drawn)
	# backlog #86 duty 2: same fix as _peek_top()'s own reshuffle-mid-batch
	# case just below — a reshuffle here REPLACES ps.draw_pile outright, so a
	# scry_floor recorded before this draw (an open Scry batch, ps.scry_floor
	# >= 0) now indexes into a pile it was never measured against. _peek_top()
	# was re-anchored for its own reshuffle; a plain draw effect (the far more
	# common trigger — any card or potion that draws while a batch is open)
	# was not, so kept cards from resolve_scry() silently landed at the bottom
	# of the fresh pile instead of "next to draw" as promised.
	if reshuffled and ps.scry_floor >= 0:
		ps.scry_floor = ps.draw_pile.size()

## Backlog #62 (discard as a cost): throw `n` random cards from hand into the
## discard pile — through `_rng` so it stays deterministic under a seed the
## same as `_shuffle`, since a card-picker UI is a needs-a-screen follow-up
## this engine-only pass can't build. Stops early if the hand runs out rather
## than failing the whole play. Returns how many actually went, for the log.
func _discard_random(ps: PlayerState, n: int) -> int:
	var tossed := 0
	for _i in n:
		if ps.hand.is_empty():
			break
		var idx := _rng.randi_range(0, ps.hand.size() - 1)
		ps.discard_pile.append(ps.hand[idx])
		ps.hand.remove_at(idx)
		tossed += 1
	return tossed

## Backlog #59 (Scry): lift up to `n` cards off the TOP of the draw pile (same
## end the deck draws from, reshuffling the discard pile in exactly like _draw
## does if it runs out) WITHOUT drawing them — the caller holds them until
## resolve_scry() puts each one back or bins it. Index 0 is the next card that
## would be drawn, same order _draw() would have taken them in.
func _peek_top(ps: PlayerState, n: int) -> Array:
	var out: Array = []
	var reshuffled := false
	for _i in n:
		if ps.draw_pile.is_empty():
			if ps.discard_pile.is_empty():
				break
			ps.draw_pile = ps.discard_pile.duplicate()
			ps.discard_pile.clear()
			_shuffle(ps.draw_pile)
			reshuffled = true
		out.append(ps.draw_pile.pop_back())
	# backlog #86 duty 2: a reshuffle REPLACES ps.draw_pile outright with a fresh
	# array built from the discard pile — so a scry_floor recorded during an
	# EARLIER peek of this same open batch (play_card() only sets it on the
	# first peek; see its own comment) now indexes into a pile it was never
	# measured against. Left alone, resolve_scry() reinserts the kept cards
	# partway down the new pile instead of "next to draw" as promised. Only
	# re-anchor when a batch is already open (ps.scry_floor >= 0) — the first
	# peek of a fresh batch sets its own floor right after this call returns,
	# reshuffle or not, and that path already worked.
	if reshuffled and ps.scry_floor >= 0:
		ps.scry_floor = ps.draw_pile.size()
	return out

## Quick Purge's discards, picked from the hand after its draw: `indices` are
## hand positions. Exactly as many as are pending; anything else is refused.
func resolve_discard(pi: int, indices: Array) -> bool:
	if pi < 0 or pi >= players.size():
		return false
	var ps: PlayerState = players[pi]
	if ps.discard_pending <= 0:
		return false
	var picked: Array = []
	for v in indices:
		var i := int(v)
		if i >= 0 and i < ps.hand.size() and not picked.has(ps.hand[i]):
			picked.append(ps.hand[i])
	if picked.size() != mini(ps.discard_pending, ps.hand.size()):
		return false
	for c in picked:
		ps.hand.erase(c)
		ps.discard_pile.append(c)
	ps.discard_pending = 0
	_log("%s discards %d card(s)." % [ps.combatant.name, picked.size()])
	return true

## Backlog #59: the player's decision after a Scry reveal — bin any of the
## revealed cards (indices into scry_pending) to the discard pile; everything
## else returns to the draw pile in the same order it was revealed, so a card
## a player chooses to keep is still the next one they'd draw — UNLESS a
## topdeck/shuffle_in card was played while this scry sat unresolved, in which
## case that card's own "the very next card you draw" promise (#68) wins: kept
## cards reinsert at `scry_floor` (backlog #86 duty 2), the position right
## where the peeked block used to sit, not always the pile's current top. With
## nothing played in between, `scry_floor` IS the current top, so this is
## byte-identical to a plain re-append.
## The command the host validates: an out-of-range index is just ignored
## rather than failing the whole call, and calling this with nothing pending
## is a harmless no-op that reports false.
func resolve_scry(pi: int, bin_indices: Array) -> bool:
	if pi < 0 or pi >= players.size():
		return false
	var ps: PlayerState = players[pi]
	if ps.scry_pending.is_empty():
		return false
	var binned := {}
	for idx_v in bin_indices:
		var idx := int(idx_v)
		if idx >= 0 and idx < ps.scry_pending.size():
			binned[idx] = true
	var kept: Array = []
	var bin_count := 0
	for i in range(ps.scry_pending.size()):
		var c: Card = ps.scry_pending[i]
		if binned.has(i):
			ps.discard_pile.append(c)
			bin_count += 1
		else:
			kept.append(c)
	# backlog #86 duty 2: insert at the recorded floor rather than always
	# appending to the pile's CURRENT end — a topdeck/shuffle_in card played
	# while this scry sat open already grew draw_pile past that floor, and
	# appending unconditionally buried it under a batch that was "next to
	# draw" before that card was ever played, silently breaking topdeck's own
	# "the very next card you draw" promise. Clamped for safety against a
	# second, deeper scry batch that shrank draw_pile below the first batch's
	# floor (scry_floor is only ever set from the FIRST peek of an open batch
	# — see play_card()'s own comment).
	#
	# kept[0] must be the next card popped, so insert forward at the SAME
	# fixed index each time: each later insert pushes the earlier ones one
	# slot higher (closer to the top), so kept[0] ends up highest — the exact
	# ordering the old "append in reverse" loop produced, and identical to it
	# whenever nothing grew draw_pile past the floor in between (see the
	# doc comment above).
	var insert_at: int = mini(ps.scry_floor, ps.draw_pile.size()) if ps.scry_floor >= 0 else ps.draw_pile.size()
	for c2 in kept:
		ps.draw_pile.insert(insert_at, c2)
	ps.scry_pending = []
	ps.scry_floor = -1
	_log("%s bins %d card(s) from the scry." % [ps.combatant.name, bin_count])
	return true

## Innate (backlog #28): pull every innate card straight out of the (already
## shuffled) draw pile into the opening hand, in whatever order they fell —
## no need to reshuffle what's left, since removing entries doesn't bias it.
## Returns how many were pulled, so the normal draw can make room for them.
## Innate fills a normal-draw SLOT (backlog #28) — never more of them than the
## round's own draw would hand out, so a deck holding more innate cards than
## `cap` (reachable: first_strike carries no per-copy limit) leaves the
## overflow in the draw pile instead of blowing past the opening hand size.
func _draw_innate(ps: PlayerState, cap: int) -> int:
	var kept: Array = []
	var pulled := 0
	for c in ps.draw_pile:
		if c.innate and pulled < cap:
			_deal_offer_if_new(c)
			ps.hand.append(c)
			pulled += 1
		else:
			kept.append(c)
	ps.draw_pile = kept
	return pulled

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

## Build Tool (Nick, 2026-12-07: "a random selection of all the build cards"):
## deal its Workshop offer, create_offer different tools from create_pool,
## through `_rng` so a seeded fight deals the same ones. Sets `create`, which
## everything downstream (the Workshop, play_card's pick check, saves) reads.
## Deal a card its offer if it has none yet: one made mid-fight (a tutor, a
## shuffle-in, a dev hand) never went through the deal at the start.
func _deal_offer_if_new(card: Card) -> void:
	if card != null and card.create == "":
		_deal_offer(card)

## Every card in a hunter's hand that has no offer yet gets one. For code
## outside Combat that puts cards straight into a hand.
func deal_offers(ps: PlayerState) -> void:
	for c in ps.hand:
		_deal_offer_if_new(c)

func _deal_offer(card: Card) -> void:
	if card == null or card.create_pool == "" or card.create_offer <= 0:
		return
	var pool := Array(Card.split_build(card.create_pool))
	_shuffle(pool)
	card.create = ",".join(PackedStringArray(pool.slice(0, mini(card.create_offer, pool.size()))))

func _check_end() -> bool:
	if boss.is_dead():
		phase = Phase.OVER
		_log("%s is defeated. Victory!" % boss.name)
		return true
	for ps in players:
		if ps.combatant.is_dead():
			phase = Phase.OVER
			_log("%s has fallen. Defeat." % ps.combatant.name)
			return true
	return false

## A rule-changing relic total (0 when the team has none of that relic).
func _mod(key: String) -> int:
	return int(_mods.get(key, 0))

# --- Trigger moments (backlog #43) -----------------------------------------
#
# A small, named set of points in a round anything can subscribe to instead
# of being wired into its own call site. `ctx` is a plain Dictionary the
# subscriber can both read AND write — GDScript passes Dictionaries by
# reference, so a handler that wants to change what the caller does next
# (block_carries deciding how much Block survives the reset, below) mutates
# a key on it rather than needing its own return-value protocol.

## Subscribe `handler` to run every time `moment` fires, in registration order.
func _on(moment: String, handler: Callable) -> void:
	if not _hooks.has(moment):
		_hooks[moment] = []
	_hooks[moment].append(handler)

## Fire every handler subscribed to `moment`.
func _fire(moment: String, ctx: Dictionary = {}) -> void:
	for h in _hooks.get(moment, []):
		(h as Callable).call(ctx)

## block_carries relic (turn_start): half of last round's unspent Block
## survives the reset instead of draining to zero. Reads `ps.combatant.block`
## BEFORE _begin_round() overwrites it — the caller fires this while the old
## value still stands, then applies whatever `carried_block` ends up holding.
func _handle_block_carries(ctx: Dictionary) -> void:
	if _mod("block_carries") <= 0:
		return
	var ps: PlayerState = ctx["player"]
	ctx["carried_block"] = ps.combatant.block / 2

## energy_handoff relic (turn_end): a hunter's unspent Energy passes to their
## ally instead of vanishing, if the ally hasn't ended their turn yet.
func _handle_energy_handoff(ctx: Dictionary) -> void:
	if _mod("energy_handoff") <= 0:
		return
	var ps: PlayerState = ctx["player"]
	var pi: int = ctx["index"]
	if ps.energy <= 0:
		return
	var mate: PlayerState = players[ally_index(pi)]
	if mate.ended_turn:
		return
	mate.energy += ps.energy
	_log("%s hands off %d unspent Energy to %s." % [ps.combatant.name, ps.energy, mate.combatant.name])
	ps.energy = 0

## fight_start relics (backlog #70): each reads its own _mod() key so a fresh
## opener is just one more line here, the same shape block_carries/
## energy_handoff already use for their own single _mod(). All four land
## effects that PERSIST past round 1's reset (Artifact/Thorns/Intangible are
## spent-on-use, not decayed by round — see combatant.gd — and a seeded power
## just joins the same ps.powers dict _handle_power_effects already pays out
## every turn_end), so firing this once before the first round is enough.
func _handle_opening_relics(ctx: Dictionary) -> void:
	var ps: PlayerState = ctx["player"]
	var power_stacks := _mod("open_power")
	if power_stacks > 0:
		var entry: Dictionary = ps.powers.get("iron_husk", {"stacks": 0, "value": 0})
		entry["stacks"] = int(entry.get("stacks", 0)) + power_stacks
		entry["value"] = int(entry.get("value", 0)) + power_stacks * Content.make_card("iron_husk").power_value
		ps.powers["iron_husk"] = entry
		_log("%s's relic ignites Iron Husk before the fight begins." % ps.combatant.name)
	var artifact_amt := _mod("open_artifact")
	if artifact_amt > 0:
		ps.combatant.artifact += artifact_amt
		_log("%s starts the fight warded (Artifact %d)." % [ps.combatant.name, ps.combatant.artifact])
	var thorns_amt := _mod("open_thorns")
	if thorns_amt > 0:
		ps.combatant.thorns += thorns_amt
		_log("%s starts the fight bristling (Thorns %d)." % [ps.combatant.name, ps.combatant.thorns])
	var intangible_amt := _mod("open_intangible")
	if intangible_amt > 0:
		ps.combatant.intangible += intangible_amt
		_log("%s starts the fight barely-there (Intangible %d)." % [ps.combatant.name, ps.combatant.intangible])

## Not a relic — a fixed core rule (backlog #57, Powers): a `type: "power"`
## card never returns to your hand once played (see the "power" branch in
## play_card's discard routing above), so its payoff has to fire on its own
## from somewhere. turn_end is the moment, same as StS's Metallicize: a power
## played THIS turn already pays out at the end of THIS turn, and every turn
## after, for as long as the fight lasts. `entry.value` is the SUM of what
## every played copy actually carried (see play_card's power branch) so a
## campfire-upgraded copy keeps its bumped number instead of the payout
## re-deriving a flat per-stack amount off the unupgraded data-file card.
## Only the effect KIND (never touched by upgraded_copy()) and the name/text
## for the log line come from Content.make_card(id) — that part is safe to
## look up fresh, the same "look it up rather than cache it" trick
## block_carries/energy_handoff don't need because they aren't per-card.
## Vocabulary matches use_potion()'s self-only effects (heal/block/strength/
## vulnerable/wound/frail/thorns) so a future power can pick from the same
## list without new code, the same "one generic rule" idiom relics/potions
## already use for their own {effect, value} pair.
func _handle_power_effects(ctx: Dictionary) -> void:
	var ps: PlayerState = ctx["player"]
	var pi: int = int(ctx["index"])
	for id in ps.powers.keys():
		var entry: Dictionary = ps.powers[id]
		var amount: int = int(entry.get("value", 0))
		if amount == 0:
			continue
		# Prefer the effect/name captured when the card was played (backlog
		# #86 duty 2); fall back to the id lookup for older saves and the
		# hand-built {stacks, value} test entries that predate this field —
		# both only ever used real content ids, which Content.make_card can
		# still resolve.
		var effect: String = String(entry.get("effect", ""))
		var pname: String = String(entry.get("name", ""))
		var fans_out: bool = bool(entry.get("hits_all_enemies", false))
		if effect == "":
			var pc := Content.make_card(String(id))
			effect = pc.power_effect
			pname = pc.name
			fans_out = pc.hits_all_enemies
		if effect == "":
			continue
		match effect:
			"block":
				# The log must print what the combatant actually ends up with, not
				# the raw power number -- b3476ca fixed this exact drift for
				# play_card()'s own Block lines (pv["block"] is deliberately
				# pre-modifier), but this sibling turn-end payout still logged
				# `amount` straight through, so a power like Iron Husk misreported
				# its real gain the moment Dexterity or Frail was on the board.
				var real_amount := Combatant.block_after_modifiers(amount, ps.combatant.dexterity, ps.combatant.frail)
				ps.combatant.gain_block(amount)
				_log("%s's %s triggers — +%d Block." % [ps.combatant.name, pname, real_amount])
			"strength":
				ps.strength += amount
				_log("%s's %s triggers — +%d Strength." % [ps.combatant.name, pname, amount])
			"thorns":
				ps.combatant.thorns += amount
				_log("%s's %s triggers — +%d Thorns." % [ps.combatant.name, pname, amount])
			"heal":
				ps.combatant.hp = mini(ps.combatant.hp + amount, ps.combatant.max_hp)
				_log("%s's %s triggers — heals %d." % [ps.combatant.name, pname, amount])
			"wound":
				# #86 duty 2: play_card()'s own Poison branch fans out to the boss
				# AND every living add when the card that granted this power also
				# carried hits_all_enemies (debuff_targets, above) — but this
				# recurring turn-end copy only ever knew about `boss`, so a melded
				# power+Cleave card (Seeping Venom fused with Sweeping Strike, both
				# in Goblin Mech's own reward_pool) poisoned every enemy once on
				# play and then only the boss on every turn after. Mirror the same
				# fan-out rule so the two halves of one card can't drift again.
				# A flat Poison, not a growing one (Nick, 2026-12-11: "make seeping
				# venom not gain 2 additional a turn it should just be a flat 2"):
				# Poison never wears off here, so the power lands its value once and
				# the beast bleeds that much every turn. Only what has not landed
				# yet is added: a second copy played later adds its own 2.
				var fresh := amount - int(entry.get("landed", 0))
				if fresh <= 0:
					continue
				var wound_targets: Array = ([boss] + adds) if fans_out else [boss]
				var any_poisoned := false
				for wt in wound_targets:
					var t: Boss = wt
					if t.is_dead():
						continue
					if t.try_block_debuff():
						_log("%s's Artifact wards off %s's Poison." % [t.name, ps.combatant.name])
					else:
						t.wound += fresh
						_log("%s's %s triggers — Poison %d on %s." % [ps.combatant.name, pname, t.wound, t.name])
						any_poisoned = true
				if any_poisoned:
					entry["landed"] = amount
				if any_poisoned and ps.poison_lift > 0 and has_ally(pi):  # Vine-Weaver: the vines feed on the poison and lift the ally (same rule play_card's Poison branch applies) — once per trigger, not once per target (same idiom as play_card's own poison_lift). Gated on has_ally (#86 duty 2), mirroring play_card's own gate above: no ally means nothing to lift, not a free climb for the caster.
					var fed_ally: PlayerState = players[ally_index(pi)]
					var fed_ally_before := fed_ally.foothold
					fed_ally.foothold = mini(fed_ally.foothold + ps.poison_lift, FOOTHOLD_MAX)
					_log("%s's vines surge — %s climbs +%d." % [ps.combatant.name, fed_ally.combatant.name, ps.poison_lift])
					_lift_roped_ally(ally_index(pi), fed_ally_before)  # the lifted ally might themselves be roped (#86 duty 2)
					# backlog #86 duty 2: play_card()'s own poison_lift branch (a few
					# hundred lines up) sits inside a function that unconditionally
					# calls _track_climb() once before returning, so a played Poison
					# card's ally-lift always reached highest_climb (#39) immediately.
					# This copy fires from end_turn() -> _fire(MOMENT_TURN_END, ...)
					# instead, and end_turn() never calls _track_climb() itself — the
					# next _begin_round() does, but only if the fight is still ONGOING
					# when it gets there. A fight that ends in the very next
					# _enemy_turn() (the boss's own Wound bleed finishing it off, or
					# its telegraphed move downing a hunter) never reaches another
					# _begin_round(), so a new peak reached by THIS climb was silently
					# dropped from the run-end summary stat forever, even though
					# ps.foothold itself was already correct (the _test_backlog86_
					# power_triggered_poison_lifts_the_vine_weaver_ally test above
					# only ever checked the foothold, never highest_climb).
					_track_climb()
			"vulnerable":
				if boss.try_block_debuff():
					_log("%s's Artifact wards off %s's Expose." % [boss.name, ps.combatant.name])
				else:
					boss.vulnerable += amount
					_log("%s's %s triggers — %s exposed (%d)." % [ps.combatant.name, pname, boss.name, boss.vulnerable])
			"frail":
				# backlog #86 duty 2: the SAME "two copies of one truth" gap the
				# wound branch above was fixed for (melded power+Cleave, ae3d1bd) —
				# card.frail's one-time application (play_card, above) already
				# fans out across `debuff_targets` ([boss]+adds when the card
				# carries hits_all_enemies, else whichever single target
				# enemy_index named), the same array card.wound reads. This
				# recurring payout hard-coded `boss` regardless of `fans_out`
				# (captured from the SAME card.hits_all_enemies the wound branch
				# already reads), so a melded power+Cleave card carrying a
				# recurring Frail instead of Poison would frail the boss every
				# turn and leave any add it fanned onto at the initial play
				# never re-frailed — unlike Vulnerable just above, nothing about
				# Frail is boss-only by design: an add's own gain_block() (its
				# "block" move) already reads its own `frail` stack exactly like
				# the boss's does.
				for ft in (([boss] + adds) if fans_out else [boss]):
					var t3: Boss = ft
					if t3.is_dead():
						continue
					if t3.try_block_debuff():
						_log("%s's Artifact wards off %s's %s." % [t3.name, ps.combatant.name, pname])
					else:
						t3.frail += amount
						_log("%s's %s triggers — %s frailed (%d)." % [ps.combatant.name, pname, t3.name, t3.frail])

## Not a relic — a fixed core rule (landing a timed card builds Rhythm) moved
## onto the same moment as the third proof effect, since it fires from
## exactly the same place a relic-driven card_played handler would.
func _handle_timed_rhythm(ctx: Dictionary) -> void:
	var card: Card = ctx["card"]
	if not card.timed or not bool(ctx.get("landed", true)):
		return  # only a LANDED timed card builds Rhythm; a miss plays plain
	var ps: PlayerState = ctx["player"]
	if ps.rhythm_bonus:
		ps.rhythm += 1

func _log(msg: String) -> void:
	log.append(msg)

# --- saving -----------------------------------------------------------------
#
# Backlog #14: a fight used to be the one thing Run.to_dict() skipped, so
# quitting mid-combat replayed it from scratch. Everything a save needs to put
# the fight back exactly where it was: both hunters' full state (PlayerState
# does its own to_dict/from_dict, piles included), the boss's dynamic state
# (Boss.to_dict — static data comes back from its id), the round/phase/log,
# and the combat RNG's own state — without that last one, reloading would
# reshuffle differently than the fight actually would have, same trap
# Run.to_dict's own comment already calls out for the run-level RNG.

func to_dict() -> Dictionary:
	var player_dicts: Array = []
	for ps in players:
		player_dicts.append((ps as PlayerState).to_dict())
	var add_dicts: Array = []
	for a in adds:
		add_dicts.append((a as Boss).to_dict())
	return {
		"players": player_dicts, "boss": boss.to_dict(), "adds": add_dicts,
		"round_num": round_num, "phase": phase, "log": log,
		"forced_target": _forced_target,
		"energy_bonus": _energy_bonus, "attack_bonus": _attack_bonus,
		"round_block": _round_block, "mods": _mods,
		"rng_state": str(_rng.state),  # a uint64; JSON floats would round it
		"damage_dealt_total": damage_dealt_total, "cards_played_total": cards_played_total,
		"highest_climb": highest_climb, "last_attacker_name": last_attacker_name,
	}

## Rebuild an in-progress Combat. _init is bypassed (empty decks/combatants —
## real state is overlaid right after) the same way Run.from_dict sidesteps
## its own _init.
static func from_dict(d: Dictionary) -> Combat:
	var c := Combat.new([], [], Content.boss_from_dict(d.get("boss", {})))
	# c.adds was already rebuilt fresh (full HP) inside _init above, from the
	# same immutable data the boss's own id points at — overlay only the
	# DYNAMIC per-fight state saved below, same split Boss.apply_dict() uses.
	var add_dicts: Array = d.get("adds", [])
	for i in range(mini(c.adds.size(), add_dicts.size())):
		(c.adds[i] as Boss).apply_dict(add_dicts[i])
	c.players = []
	for pd in d.get("players", []):
		c.players.append(PlayerState.from_dict(pd))
	c.round_num = int(d.get("round_num", 1))
	c.phase = int(d.get("phase", Phase.PLAYERS))
	c.log = (d.get("log", []) as Array).duplicate()
	c._forced_target = int(d.get("forced_target", -1))
	c._energy_bonus = int(d.get("energy_bonus", 0))
	c._attack_bonus = int(d.get("attack_bonus", 0))
	c._round_block = int(d.get("round_block", 0))
	c._mods = (d.get("mods", {}) as Dictionary).duplicate()
	c._rng.state = int(String(d.get("rng_state", "0")))
	c.damage_dealt_total = int(d.get("damage_dealt_total", 0))
	c.cards_played_total = int(d.get("cards_played_total", 0))
	c.highest_climb = int(d.get("highest_climb", 0))
	c.last_attacker_name = String(d.get("last_attacker_name", ""))
	return c
