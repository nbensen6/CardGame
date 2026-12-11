## Loads game content from /data (cards, decks, bosses) into /core objects.
##
## Reading data files is a /core concern (rules live in data — CLAUDE.md §11);
## it does NOT couple /core to /views, /input, or /net. Combat and Run take
## already-built Card/Boss objects, so they stay testable without the filesystem.
class_name Content
extends RefCounted

const CARDS_PATH := "res://data/cards.json"
const BOSSES_PATH := "res://data/bosses.json"
const EVENTS_PATH := "res://data/events.json"
const RELICS_PATH := "res://data/relics.json"
const CHARACTERS_PATH := "res://data/characters.json"
const ASCENSION_PATH := "res://data/ascension.json"
const KEYWORDS_PATH := "res://data/keywords.json"
const ENCHANTS_PATH := "res://data/enchants.json"
const POTIONS_PATH := "res://data/potions.json"
const BOONS_PATH := "res://data/boons.json"

static var _cache: Dictionary = {}

## Sentinel `wins` value for relic_pool()/reward_pool(): every existing caller
## (menus, tests, the ~150 other content calls that predate backlog #42) omits
## `wins` and gets the whole pool, same as before this gate existed.
const UNLOCKED_ALL := 999999

static func _read_json(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Content: could not read " + path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Content: malformed JSON in " + path)
		return {}
	_cache[path] = data
	return data

## Build one card by id from data (fresh instance).
static func make_card(id: String) -> Card:
	var cards: Dictionary = _read_json(CARDS_PATH).get("cards", {})
	if not cards.has(id):
		push_warning("Content: unknown card '%s'" % id)
		return Card.new()
	var cd: Dictionary = (cards[id] as Dictionary).duplicate()
	cd["id"] = id
	return Card.from_dict(cd)

## One keyword as {id, name, text}, for the card inspector. Empty if unknown.
static func keyword(id: String) -> Dictionary:
	var all: Dictionary = _read_json(KEYWORDS_PATH).get("keywords", {})
	if not all.has(id):
		return {}
	var k: Dictionary = (all[id] as Dictionary).duplicate()
	k["id"] = id
	return k


## Every keyword id — used by tests to prove nothing references a missing one.
## Underscore keys are editorial notes in the data file, not vocabulary.
static func keyword_ids() -> Array:
	var out: Array = []
	for id in (_read_json(KEYWORDS_PATH).get("keywords", {}) as Dictionary).keys():
		if not String(id).begins_with("_"):
			out.append(id)
	return out


## Every card id in cards.json, reachable or not — content-integrity checks
## walk the whole set rather than just what a reward pool happens to offer.
static func all_card_ids() -> Array:
	return (_read_json(CARDS_PATH).get("cards", {}) as Dictionary).keys()

## A card's rarity without building the whole Card — reward rolls ask for this
## once per candidate, so it stays a plain dictionary lookup.
static func card_rarity(id: String) -> String:
	var cards: Dictionary = _read_json(CARDS_PATH).get("cards", {})
	return String((cards.get(id, {}) as Dictionary).get("rarity", "common"))

## Whether a card is retired: kept in cards.json (tests and old saves still
## build it) but in no deck or pool. The six one-tool build cards were retired
## for Build Tool (Nick, 2026-12-07).
static func card_retired(id: String) -> bool:
	var cards: Dictionary = _read_json(CARDS_PATH).get("cards", {})
	return bool((cards.get(id, {}) as Dictionary).get("retired", false))

## A card's DERIVED archetype tags (Card.archetype_tags(), backlog #72) by id,
## for a reward roll weighing many candidates without building a full Card for
## each one — same shape and reason as card_rarity() above.
static func card_tags(id: String) -> Array:
	return make_card(id).archetype_tags()


## Build a hunter's starting deck from data.
static func build_starter_deck() -> Array:
	var deck: Array = []
	for id in _read_json(CARDS_PATH).get("starter_deck", []):
		deck.append(make_card(String(id)))
	return deck

## Card ids offered as rewards. A character draws from THEIR pool (their
## archetype cards plus neutrals) so a run can be drafted toward a build; the
## shared pool is the fallback. `wins` gates a card carrying an `unlock_wins`
## field (backlog #42) — a career total below that bar is filtered out. Always
## a fresh Array (safe for callers to filter/erase from without touching the cache).
static func reward_pool(character_id: String = "", wins: int = UNLOCKED_ALL) -> Array:
	var raw: Array
	if character_id != "":
		var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
		var own: Array = (chars.get(character_id, {}) as Dictionary).get("reward_pool", [])
		raw = own if not own.is_empty() else (_read_json(CARDS_PATH).get("reward_pool", []) as Array)
	else:
		raw = _read_json(CARDS_PATH).get("reward_pool", []) as Array
	var cards: Dictionary = _read_json(CARDS_PATH).get("cards", {})
	var out: Array = []
	for id_v in raw:
		var id := String(id_v)
		if int((cards.get(id, {}) as Dictionary).get("unlock_wins", 0)) <= wins:
			out.append(id)
	return out

## Relic ids that can be offered as rewards, gated by `wins` the same way
## reward_pool() gates cards (backlog #42). Excludes `tier: "boss"` relics —
## those are withheld from every normal offer (shop, treasure, elite reward,
## event grant) and only reachable through boss_relic_pool() below (backlog
## #48). Returns a fresh Array — callers filter and erase from these lists,
## and mutating the cache would drain the pool globally.
static func relic_pool(wins: int = UNLOCKED_ALL) -> Array:
	var relics: Dictionary = _read_json(RELICS_PATH).get("relics", {})
	var out: Array = []
	for id_v in (_read_json(RELICS_PATH).get("pool", []) as Array):
		var id := String(id_v)
		var rd: Dictionary = relics.get(id, {})
		if String(rd.get("tier", "common")) == "boss":
			continue
		if int(rd.get("unlock_wins", 0)) <= wins:
			out.append(id)
	return out

## The relic pool a Titan itself pays out — `tier: "boss"` only. Same
## unlock_wins gate as relic_pool(); a fresh Array for the same reason.
static func boss_relic_pool(wins: int = UNLOCKED_ALL) -> Array:
	var relics: Dictionary = _read_json(RELICS_PATH).get("relics", {})
	var out: Array = []
	for id_v in (_read_json(RELICS_PATH).get("pool", []) as Array):
		var id := String(id_v)
		var rd: Dictionary = relics.get(id, {})
		if String(rd.get("tier", "common")) != "boss":
			continue
		if int(rd.get("unlock_wins", 0)) <= wins:
			out.append(id)
	return out

## Every relic id in relics.json, reachable or not — content-integrity checks
## walk the whole set rather than just what the reward pool happens to offer.
static func all_relic_ids() -> Array:
	return (_read_json(RELICS_PATH).get("relics", {}) as Dictionary).keys()

## A relic as a plain dict {id, name, effect, value, text} (relics are passive
## data, not behaviour — Run/Combat read the effect+value).
##
## backlog #86 duty 2: duplicate(true), not duplicate() — every relic field is
## flat today, so a shallow copy has looked identical to a deep one, but this
## was the one call in this exact "make_X" family (make_card, make_event,
## make_boon all already go deep — see build_boss()'s own comment on why a
## shallow copy here is a landmine, not a bug, until the day some relic grows
## a nested field like a downside's own {effect, value} pair) that didn't
## match the depth _test_content_pools_are_copies() already claimed it had.
static func make_relic(id: String) -> Dictionary:
	var relics: Dictionary = _read_json(RELICS_PATH).get("relics", {})
	if not relics.has(id):
		push_warning("Content: unknown relic '%s'" % id)
		return {}
	var rd: Dictionary = (relics[id] as Dictionary).duplicate(true)
	rd["id"] = id
	return rd

## An enchant as a plain dict {id, name, text, effect, value} (enchants are
## passive data, not behaviour — Card/Combat read effect+value, same shape
## make_relic() already uses). duplicate(true) for the same reason as
## make_relic() above — the two are siblings and must not drift apart again.
static func make_enchant(id: String) -> Dictionary:
	var enchants: Dictionary = _read_json(ENCHANTS_PATH).get("enchants", {})
	if not enchants.has(id):
		push_warning("Content: unknown enchant '%s'" % id)
		return {}
	var ed: Dictionary = (enchants[id] as Dictionary).duplicate(true)
	ed["id"] = id
	return ed

## Every enchant id in data — content-integrity checks walk the whole set.
static func all_enchant_ids() -> Array:
	return (_read_json(ENCHANTS_PATH).get("enchants", {}) as Dictionary).keys()

## A potion as a plain dict {id, name, effect, value, text} — held per-hunter,
## same shape make_relic()/make_enchant() already use (backlog #26).
## duplicate(true) for the same reason those two now use it — see make_relic()'s
## own comment.
static func make_potion(id: String) -> Dictionary:
	var potions: Dictionary = _read_json(POTIONS_PATH).get("potions", {})
	if not potions.has(id):
		push_warning("Content: unknown potion '%s'" % id)
		return {}
	var pd: Dictionary = (potions[id] as Dictionary).duplicate(true)
	pd["id"] = id
	return pd

## Potion ids that can be found from fights or bought in a shop. Returns a COPY
## (see relic_pool()'s comment — callers erase from these while rolling).
static func potion_pool() -> Array:
	return (_read_json(POTIONS_PATH).get("pool", []) as Array).duplicate()

## Every potion id in potions.json, reachable or not — content-integrity checks
## walk the whole set rather than just what the pool happens to offer.
static func all_potion_ids() -> Array:
	return (_read_json(POTIONS_PATH).get("potions", {}) as Dictionary).keys()

## Characters, in menu order: [{id, name, desc}, ...].
## Every card id, sorted. For tools and the dev console — anything that wants to
## OFFER the catalogue rather than look one card up.
##
## Sorted, because the only two consumers are a `find` command and a listing,
## and dictionary order is insertion order in a JSON file nobody maintains
## alphabetically.
static func list_card_ids() -> Array:
	var ids: Array = _read_json(CARDS_PATH).get("cards", {}).keys()
	ids.sort()
	return ids


## Every beast id, sorted. Same reason.
##
## Worth having because build_boss() cannot report failure: an unknown id gives
## you a Boss called "Titan" with 1 HP rather than null, so the only honest way
## to check a name is to ask whether it is in this list first.
static func list_boss_ids() -> Array:
	var ids: Array = _read_json(BOSSES_PATH).get("bosses", {}).keys()
	ids.sort()
	return ids


## Pulled out of list_characters() so the "order array can drift from the
## characters dict" shape (backlog #86 duty 2) is testable headless with a
## synthetic db, no file on disk required.
##
## `order` is a curated display SEQUENCE, not the roster itself -- the roster
## is `characters`' own keys. Walking `order` alone silently drops any id
## present in `characters` but missing from `order`: a character added to the
## JSON without also being listed in `order` would never reach a single
## character-select screen, with no error anywhere (the exact "new content
## falls through to a default silently" shape hard rule #10 warns about, just
## for a hunter's own roster entry instead of a beast's/hunter's body). So any
## id in `characters` that `order` misses is appended after the curated
## sequence rather than dropped.
static func _characters_from_db(db: Dictionary) -> Array:
	var chars: Dictionary = db.get("characters", {})
	var out: Array = []
	var seen: Dictionary = {}
	for id in db.get("order", chars.keys()):
		if chars.has(id) and not seen.has(id):
			var c: Dictionary = chars[id]
			out.append({"id": id, "name": String(c.get("name", id)), "desc": String(c.get("desc", "")),
				"portrait": String(c.get("portrait", ""))})
			seen[id] = true
	for id in chars.keys():
		if not seen.has(id):
			var c: Dictionary = chars[id]
			out.append({"id": id, "name": String(c.get("name", id)), "desc": String(c.get("desc", "")),
				"portrait": String(c.get("portrait", ""))})
	return out


static func list_characters() -> Array:
	return _characters_from_db(_read_json(CHARACTERS_PATH))


## The hunters the lobby offers: every character not marked "hidden" in
## characters.json (Nick, 2026-12-10: "hide all hunters except frog and
## goblin" for playing with a friend). Hidden ones keep their data and tests;
## remove the flag to bring one back.
static func playable_characters() -> Array:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	var out: Array = []
	for c in list_characters():
		if not bool((chars.get(String(c["id"]), {}) as Dictionary).get("hidden", false)):
			out.append(c)
	return out

## Build a character's starter deck.
static func character_deck(id: String) -> Array:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	var deck: Array = []
	if chars.has(id):
		for cid in (chars[id] as Dictionary).get("starter_deck", []):
			deck.append(make_card(String(cid)))
	return deck

## A character's signature passive as {type, value, character:id}.
static func character_passive(id: String) -> Dictionary:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	var p: Dictionary = (chars.get(id, {}) as Dictionary).get("passive", {"type": "none", "value": 0})
	var out: Dictionary = p.duplicate()
	out["character"] = id
	return out

## The one-line pitch under a hunter's name (characters.json "desc").
static func character_desc(id: String) -> String:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	return String((chars.get(id, {}) as Dictionary).get("desc", ""))

static func character_name(id: String) -> String:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	return String((chars.get(id, {}) as Dictionary).get("name", id))

## The party HUD's face: a flat icon in the card art's style (Nick, 2026-12-06:
## "change the hud of the frog and goblin in the corner to match how they look
## on cards"). Already framed on the face, so the tile shows it whole. "" when a
## character has none; the HUD then falls back to the portrait.
static func character_hud_icon(id: String) -> String:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	return String((chars.get(id, {}) as Dictionary).get("hud_icon", ""))

## The keyword the HUD counts in place of Burn for this character (Nick,
## 2026-12-06: the Frog's pile pill reads Rhythm, "since that is their main
## mechanic"). "" keeps Burn.
static func character_hud_counter(id: String) -> String:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	return String((chars.get(id, {}) as Dictionary).get("hud_counter", ""))

static func character_portrait(id: String) -> String:
	var chars: Dictionary = _read_json(CHARACTERS_PATH).get("characters", {})
	return String((chars.get(id, {}) as Dictionary).get("portrait", ""))

## Every ascension tier, in order.
static func ascension_tiers() -> Array:
	return (_read_json(ASCENSION_PATH).get("tiers", []) as Array).duplicate()

static func max_ascension() -> int:
	return ascension_tiers().size()

## Cumulative difficulty modifiers for a level (tiers 1..level all apply).
static func ascension_mods(level: int) -> Dictionary:
	var m := {"boss_hp_pct": 0, "boss_strength": 0, "heal_between": 0,
		"rest_heal": 0, "reward_choices": 0, "player_hp": 0,
		"start_curse": 0, "no_shop_removal": 0}
	for t in ascension_tiers():
		var tier: Dictionary = t
		if int(tier.get("level", 99)) > level:
			continue
		var e := String(tier.get("effect", ""))
		if m.has(e):
			m[e] += int(tier.get("value", 0))
	return m

## Every event id (map EVENT nodes).
static func list_events() -> Array:
	return (_read_json(EVENTS_PATH).get("events", {}) as Dictionary).keys()

## One event as a display-ready Dictionary: {id, title, text, choices:[{label,result,effects}]}.
static func make_event(id: String) -> Dictionary:
	var events: Dictionary = _read_json(EVENTS_PATH).get("events", {})
	if not events.has(id):
		push_warning("Content: unknown event '%s'" % id)
		return {}
	var e: Dictionary = (events[id] as Dictionary).duplicate(true)
	e["id"] = id
	return e

## True if any choice of this event — including a "then" follow-up, however
## deeply nested — can grant the fourth Titan's "event" key (backlog #64).
## Used to bias event selection so the guaranteed "event" map node
## (RunMap._ensure_key_sources) actually offers the key rather than the
## uniform draw leaving it to chance which of the ~22 events shows up.
static func event_grants_key(id: String) -> bool:
	return _choices_grant_key((make_event(id).get("choices", []) as Array))

static func _choices_grant_key(choices: Array) -> bool:
	for c in choices:
		var choice: Dictionary = c
		if bool((choice.get("effects", {}) as Dictionary).get("key", false)):
			return true
		var then: Dictionary = choice.get("then", {})
		if not then.is_empty() and _choices_grant_key((then.get("choices", []) as Array)):
			return true
	return false

## Every boon id (backlog #31 — the free run-start choice, offered before the
## first map step).
static func list_boons() -> Array:
	return (_read_json(BOONS_PATH).get("boons", {}) as Dictionary).keys()

## One boon as a display-ready Dictionary: {id, label, result, effects}. Same
## effect keys as an event choice (see events.json's _comment) — a boon IS an
## event choice, just offered before the map rather than found on it.
static func make_boon(id: String) -> Dictionary:
	var boons: Dictionary = _read_json(BOONS_PATH).get("boons", {})
	if not boons.has(id):
		push_warning("Content: unknown boon '%s'" % id)
		return {}
	var b: Dictionary = (boons[id] as Dictionary).duplicate(true)
	b["id"] = id
	return b

## Beast ids for a map node type ("fight" | "elite" | "boss").
static func beast_pool(kind: String) -> Array:
	var pools: Dictionary = _read_json(BOSSES_PATH).get("pools", {})
	return (pools.get(kind, []) as Array).duplicate()

## Build a Titan by id from data.
## Every beast id there is. Used by the art-coverage test, which is the only
## thing that notices a beast added to the data with no body built for it.
static func boss_ids() -> Array:
	var out: Array = []
	for id in _read_json(BOSSES_PATH).get("bosses", {}).keys():
		out.append(String(id))
	out.sort()
	return out


## A beast's own name for one of its move types ("Fire Breath" for the
## Cinder Jackal's attack), from bosses.json "move_names". "" when it has none.
static func boss_move_name(id: String, kind: String) -> String:
	var bd: Dictionary = (_read_json(BOSSES_PATH).get("bosses", {}) as Dictionary).get(id, {})
	return String((bd.get("move_names", {}) as Dictionary).get(kind, ""))


static func build_boss(id: String) -> Boss:
	var bosses: Dictionary = _read_json(BOSSES_PATH).get("bosses", {})
	var bd: Dictionary = bosses.get(id, {})
	var b := Boss.new(String(bd.get("name", "Titan")), int(bd.get("max_hp", 1)))
	b.id = id
	# backlog #86 duty 2: bd is a direct reference into Content._cache (the
	# parsed bosses.json, kept for the life of the process — see _read_json).
	# Dictionary.get() on an Array/Dictionary-valued key hands back that SAME
	# object, not a copy. Every sibling accessor in this file duplicates what
	# it returns (make_card, make_relic, make_enchant, make_potion, make_event,
	# make_boon) — this was the one place that didn't, so every Boss ever built
	# for a given beast id (this fight, a rematch, a throwaway build for
	# _boss_art_per_act()) shared the exact same moves/hurt_moves/ledges/limiter
	# objects. Nothing mutates them in place today, so it's never shown up as a
	# wrong answer in play — but it is a live landmine for the next feature that
	# does (a "shuffle my pattern" move, a ledge removed mid-fight): that would
	# silently corrupt every other instance of the same beast for the rest of
	# the process. duplicate(true) to match make_event/make_boon's depth, since
	# a move can nest its own "fallback" dictionary (Boss.current_move()).
	b.moves = (bd.get("moves", []) as Array).duplicate(true)
	b.hurt_pct = float(bd.get("hurt_pct", 0.0))     # backlog #44: second pattern below this HP fraction
	b.hurt_moves = (bd.get("hurt_moves", []) as Array).duplicate(true)
	b.weak_point_height = int(bd.get("weak_point_height", 0))
	b.ledges = (bd.get("ledges", []) as Array).duplicate(true)
	b.weak_point_threshold = int(bd.get("weak_point_threshold", 0))
	b.limiter = (bd.get("limiter", {}) as Dictionary).duplicate(true)
	b.thorns = int(bd.get("thorns", 0))      # backlog #36: a spined beast that bites back
	b.artifact = int(bd.get("artifact", 0))  # backlog #36: a warded beast that resists Expose/Poison/Frail
	b.art = String(bd.get("art", ""))
	return b

## Rebuild a Boss for a resumed fight: static data from `id` (as build_boss),
## dynamic per-fight state (hp, block, strength...) overlaid from the save.
static func boss_from_dict(d: Dictionary) -> Boss:
	var b := build_boss(String(d.get("id", "")))
	b.apply_dict(d)
	return b

## backlog #63: the boss's own secondary combatants ("adds" — a parasite, a
## guardian clinging to a hold), if its data defines any. Deliberately NOT
## looked up via a top-level bosses.json id: each add is inline data nested
## under its parent, so it carries no art-coverage requirement (boss_ids()
## only walks top-level keys) and no beast-pool/move-pattern requirement
## either — a small, thin secondary threat, not a second full Titan.
static func build_boss_adds(id: String) -> Array:
	var bosses: Dictionary = _read_json(BOSSES_PATH).get("bosses", {})
	var bd: Dictionary = bosses.get(id, {})
	var out: Array = []
	for raw in bd.get("adds", []):
		var ad: Dictionary = raw
		var a := Boss.new(String(ad.get("name", "Add")), int(ad.get("max_hp", 1)))
		a.id = String(ad.get("id", ""))
		a.moves = (ad.get("moves", []) as Array).duplicate(true)  # backlog #86 duty 2: same cache-aliasing fix as build_boss() above
		a.art = String(ad.get("art", ""))
		a.thorns = int(ad.get("thorns", 0))  # backlog #86 duty 2: was parsed for
		# the main boss (build_boss()) but never for an add, so _damage_add()'s
		# own Thorns reflection (also fixed this pass) had no data path to reach.
		a.artifact = int(ad.get("artifact", 0))  # backlog #86 duty 2: same gap,
		# found alongside the Thorns one above -- build_boss() has parsed a
		# beast's own "artifact" (backlog #36's ward) since before adds existed,
		# but this sibling builder never grew the matching line. Combat's own
		# debuff gates (play_card's Poison/Frail branches call
		# debuff_target.try_block_debuff(), and debuff_target can be an add via
		# enemy_index) already work for whatever `artifact` a Boss instance
		# carries -- they just never had a data path to put a nonzero value on
		# an add's, same as Thorns didn't until the fix beside this one.
		# backlog #86 duty 2: same shape again, this time hurt_pct/hurt_moves
		# (#44's wounded-state pattern switch). Boss._active_moves() is generic
		# Combatant/Boss behaviour with no main-boss-only check anywhere in it —
		# it reads `self.hurt_pct`/`self.hurt_moves`, and Boss extends Combatant,
		# so it already works for an add exactly the same way it works for the
		# main boss. build_boss() has parsed both off a beast's own JSON since
		# backlog #44 shipped; this sibling builder never grew the matching
		# lines, so an add authored with a second, wounded-state pattern would
		# have had it silently ignored the same way Thorns/Artifact were before
		# their own fixes above. duplicate(true) on hurt_moves for the same
		# cache-aliasing reason `moves` gets it two lines up.
		a.hurt_pct = float(ad.get("hurt_pct", 0.0))
		a.hurt_moves = (ad.get("hurt_moves", []) as Array).duplicate(true)
		a.weak_point_height = int(ad.get("weak_point_height", 0))  # backlog #86
		# duty 2: same gap as thorns/artifact/hurt_pct above. Boss._condition_met()'s
		# COND_AT_SIGIL branch is `if weak_point_height <= 0: return false` -- with
		# this field never parsed off an add's own JSON, that branch could never be
		# true for ANY add, so a move authored with "when":{"type":"at_sigil"} on an
		# add would silently always fall back, no matter how far a hunter climbed.
		out.append(a)
	return out
