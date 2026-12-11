## Authoritative co-op host (CLAUDE.md §2, §6, §7). Owns the ONLY real game state
## (a /core Run of Titan encounters), maps each peer to a hunter slot, validates
## every command against the rules, and sends per-hunter snapshots. Clients never
## mutate state — they ask; the host decides.
##
## Snapshot split (THE core idea, §2):
##   shared  — what everyone sees: run phase/encounter, the Titan (+ who it
##             targets), both hunters' public status, round, log.
##   private — only the recipient's own hand (or, in REWARD, their card choices).
## Each snapshot carries `you` = the recipient's hunter slot.
class_name GameHost
extends RefCounted

var _transport: Transport
var _run: Run
var _seed: int
var _required: int
var _slot_of: Dictionary = {}  # peer_id -> hunter slot
var _peers: Array = []         # peer_ids in join order (slot = position)
var paused: bool = false       # a hunter dropped mid-run; play is halted
# Hunter slots currently dropped mid-run, in the order they dropped (backlog
# #86 duty 2: this used to be a single int, so a SECOND drop while the first
# was still pending overwrote it outright -- see _on_peer_left/_handle_join).
var _disconnected_slots: Array = []
var _character_of: Dictionary = {}  # peer_id -> chosen character id (lobby select)
# Solo: one player controls BOTH hunters. required=1; both characters picked by
# the one peer; commands carry an explicit "slot".
var _solo: bool = false
var _solo_chars: Array = ["", ""]
var _ascension: int = 0  # difficulty tier chosen at the menu
var _unlocked_wins: int = Content.UNLOCKED_ALL  # career-total gate on locked content (backlog #42)
var _daily_date: String = ""  # set => start_new_run() rolls a shared daily (backlog #49)
var _history_recorded: bool = false  # this run's ending has been logged (backlog #65)

func _init(transport: Transport, seed_value: int = 0, required_players: int = 2, solo: bool = false,
		ascension: int = 0, unlocked_wins: int = Content.UNLOCKED_ALL, daily_date: String = "") -> void:
	_ascension = ascension
	_unlocked_wins = unlocked_wins
	_transport = transport
	_seed = seed_value
	_solo = solo
	_required = 1 if solo else required_players
	_daily_date = daily_date
	_transport.command_received.connect(_on_command)
	_transport.peer_left.connect(_on_peer_left)

## Resume a saved run instead of rolling a new one. The lobby's character select
## is skipped entirely — the hunters were chosen when the run began, and their
## decks have been played with since.
func resume_run(saved: Run) -> void:
	_run = saved
	_history_recorded = false
	_ascension = saved.ascension
	_unlocked_wins = saved.unlocked_wins()
	# A save now captures an in-progress fight too (backlog #14 — Combat has its
	# own to_dict/from_dict), so a resumed run can land back inside COMBAT rather
	# than always bouncing to the map. Defensive fallback for the
	# should-never-happen case of a COMBAT-phase save with no combat in it.
	if _run.phase == Run.Phase.COMBAT and _run.combat == null:
		_run.phase = Run.Phase.MAP
	_broadcast_state()


func start_new_run() -> void:
	var char_ids := _solo_chars if _solo else _co_op_char_ids()
	var decks: Array = []
	var names: Array = []
	var passives: Array = []
	for cid_v in char_ids:
		var cid := String(cid_v)
		decks.append(Content.character_deck(cid))
		names.append(Content.character_name(cid))
		passives.append(Content.character_passive(cid))
	if _daily_date != "":
		_run = Run.new_daily(decks, names, _daily_date, passives)
		_ascension = _run.ascension  # backlog #86 duty 2: Run.new_daily() pins ascension
		# to DAILY_ASCENSION regardless of whatever tier the menu selected — re-sync
		# the same way resume_run() already does for a loaded save, or the stale
		# menu value leaks into the shared "ascension" HUD field and into
		# Progress.record_win()'s unlock check on a win.
		_unlocked_wins = _run.unlocked_wins()  # backlog #86 duty 2: same drift, second axis —
		# new_daily() now pins _unlocked_wins to DAILY_UNLOCKED_WINS too (it used to pass
		# the caller's real, unpinned value straight through), so this host's own copy
		# must be re-synced the same way _ascension is above, or a reward/shop roll
		# built from this stale, real _unlocked_wins would hand two players on the
		# SAME daily seed reward pools of different sizes, landing the identical
		# RNG draw on different cards/relics for each of them.
	else:
		_run = Run.new(decks, names, _seed, passives, _ascension, _unlocked_wins)
	_history_recorded = false
	_run.start()
	_broadcast_state()

# --- Command handling (client -> host) ------------------------------------

func _on_command(peer_id: int, command: Dictionary) -> void:
	match String(command.get("type", "")):
		"join":
			_handle_join(peer_id)
		"console":
			# The dev console, run here because this is where the game lives
			# (session/host_console.gd). Online that is the room server.
			var cs := _acting_slot(peer_id, command)
			if cs < 0:
				cs = int(command.get("slot", 0))
			var said := HostConsole.run(self, cs, String(command.get("text", "")))
			_transport.send_to(peer_id, {"type": "console_reply", "for_peer": peer_id, "text": said})
		"select_character":
			if _run == null:
				var char_id := String(command.get("character", ""))
				if _solo:
					var slot := clampi(int(command.get("slot", 0)), 0, 1)
					if char_id == "" or not _solo_character_taken(char_id, slot):
						_solo_chars[slot] = char_id
				elif char_id == "" or not _character_taken_by_another_peer(char_id, peer_id):
					_character_of[peer_id] = char_id
				# else: refused -- see _solo_character_taken()'s own comment for why.
			_try_start_or_broadcast()
		"play_card":
			var ps0 := _acting_slot(peer_id, command)
			_in_combat_action(ps0, func() -> void:
				_run.combat.play_card(ps0, int(command.get("index", -1)), bool(command.get("timing", true)),
					int(command.get("sac", -1)), int(command.get("target", -1)), -1,
					int(command.get("quality", Combat.TIMING_PERFECT)), int(command.get("enemy", -1)),
					String(command.get("build", "")), command.get("discards", []) as Array))
		"end_turn":
			var ps1 := _acting_slot(peer_id, command)
			_in_combat_action(ps1, func() -> void:
				_run.combat.end_turn(ps1))
		"unend_turn":
			var psu := _acting_slot(peer_id, command)
			_in_combat_action(psu, func() -> void:
				_run.combat.unend_turn(psu))
		"fall":  # the client's real-time grip timer ran out while climbing
			var psf := _acting_slot(peer_id, command)
			_in_combat_action(psf, func() -> void:
				_run.combat.fall(psf))
		"use_potion":  # backlog #26/#45 -- mid-fight only, same reason Run.use_potion() gates it
			var up := _acting_slot(peer_id, command)
			_in_combat_action(up, func() -> void:
				_run.use_potion(up, int(command.get("index", -1))))
		"resolve_scry":  # backlog #59 -- which of the revealed top cards to bin
			var sc := _acting_slot(peer_id, command)
			_in_combat_action(sc, func() -> void:
				_run.combat.resolve_scry(sc, command.get("bin", [])))
		"resolve_discard":  # Quick Purge: which hand cards to discard, picked after its draw
			var rd := _acting_slot(peer_id, command)
			_in_combat_action(rd, func() -> void:
				_run.combat.resolve_discard(rd, command.get("discards", [])))
		"discard_potion":  # legal any phase you're carrying one -- not gated on combat
			var dp := _acting_slot(peer_id, command)
			if not paused and _run != null and dp >= 0:
				_run.discard_potion(dp, int(command.get("index", -1)))
			_broadcast_state()
		"pick_node":  # the route is a shared choice — any hunter may step
			if not paused and _run != null:
				_run.pick_node(int(command.get("col", -1)))
			_broadcast_state()
		"pick_event":  # events are a shared choice, like the route
			if not paused and _run != null:
				_run.pick_event(int(command.get("choice", -1)))
			_broadcast_state()
		"campfire":
			var cs := _acting_slot(peer_id, command)
			if not paused and _run != null and cs >= 0:
				_run.campfire_action(cs, String(command.get("action", "")), int(command.get("index", -1)))
			_broadcast_state()
		"skip_reward":
			var sk := _acting_slot(peer_id, command)
			if not paused and _run != null and sk >= 0:
				_run.skip_reward(sk)
			_broadcast_state()
		"take_key":  # backlog #64 -- trade this node's relic for a key; see Run.take_key
			var tk := _acting_slot(peer_id, command)
			if not paused and _run != null and tk >= 0:
				_run.take_key(_run.node_type)
			_broadcast_state()
		"buy":
			if not paused and _run != null:
				_run.buy(int(command.get("index", -1)), int(command.get("card_index", -1)))
			_broadcast_state()
		"leave_shop":
			if not paused and _run != null:
				_run.leave_shop()
			_broadcast_state()
		"pick_card":
			var pslot := _acting_slot(peer_id, command)
			if not paused and _run != null and pslot >= 0:
				_run.pick_reward(pslot, int(command.get("choice", -1)))
			_broadcast_state()
		"restart":
			# backlog #86 duty 2: every other mutating branch above is gated
			# "not paused and _run != null" -- this was the one copy of that
			# same guard that dropped the "not paused" half. location_3d.gd's
			# "Hunt again" button (shown on the WON/LOST screen) sends this
			# with no idea whether `paused` is set -- nothing under
			# game/views ever reads that key -- so back when _on_peer_left
			# paused on any drop where `_run != null`, with no is_over() gate,
			# a teammate who disconnected AFTER the fight ends still set
			# `paused` exactly as it would mid-fight. The remaining player
			# clicking "Hunt again" used to sail straight past that into a
			# brand-new start_new_run() -- leaving `paused`/
			# `_disconnected_slots` (neither touched by start_new_run())
			# still set against the FRESH run, so its very first broadcast
			# was already frozen: every other handler's own "not paused"
			# guard then silently dropped pick_node, buy, every command in
			# the new run, with nothing on screen explaining why.
			# _on_peer_left now gates the pause itself on is_over() (see
			# there), so a post-game drop no longer sets `paused` at all --
			# this guard stays as the belt to that suspenders, since a
			# genuine mid-fight drop still must not be sailed past.
			if not paused and _run != null:
				# backlog #86 duty 2: `_daily_date` lives on the HOST, not the run, and
				# start_new_run()'s daily branch reads it unconditionally — so "Hunt
				# again" after a daily run used to hand back Run.new_daily() with the
				# exact same date-derived seed all over again: identical map, shop
				# stock and every event/reward roll, now played with foreknowledge.
				# Run.new_daily()'s own doc comment is "a shared seed only races fair
				# if everyone plays the same difficulty" — a seed you can keep
				# re-attempting after seeing it once is the same unfairness from the
				# other direction. A daily is a one-shot; restarting one steps back
				# into an ordinary random run instead of replaying the same date.
				_daily_date = ""
				start_new_run()
		_:
			push_warning("GameHost: unknown command '%s'" % command.get("type", ""))

func _in_combat_action(pi: int, action: Callable) -> void:
	if not paused and _run != null and _run.phase == Run.Phase.COMBAT and pi >= 0 and pi < _run.player_count():
		action.call()
		_run.sync()
	_broadcast_state()

## Persist the run every time the state settles, which is the honest definition
## of "a safe point": the host has just finished resolving something — a card
## played, a turn ended, mid-fight included since RunSave now covers Combat
## (backlog #14). Finishing the run clears the slot — a dead or won run must
## not offer to be continued.
func _autosave() -> void:
	if _run == null or not _solo:
		return  # co-op resume needs a rendezvous, not a file (see RunSave)
	if _run.is_over():
		RunSave.clear()
		return
	RunSave.save(_run)


## Which hunter slot a command acts on: in solo the peer names it; in co-op it's
## the peer's own slot.
func _acting_slot(peer_id: int, command: Dictionary) -> int:
	if _solo:
		return int(command.get("slot", -1))
	return _slot(peer_id)

## backlog #86 duty 2: once a run exists, _run.player_passives (slot-indexed) is
## the source of truth for who is playing which hunter -- the same reason
## _slot_char() below prefers it over _character_of, this dict's peer_id-keyed
## lobby mirror. _co_op_char_ids() used to read _character_of unconditionally,
## which is exactly wrong on "restart": _reclaim_slot() migrates _peers/_slot_of
## to a reconnecting peer's NEW id after a mid-run drop but never touches
## _character_of, so the finished run's _character_of still only knows the DEAD
## peer id. A restart after that silently rebuilt the new run with the
## reconnected player defaulted back to "frog" -- their real character choice,
## which _run.player_passives had correctly tracked all along, thrown away with
## no error and no input from anyone.
func _co_op_char_ids() -> Array:
	var ids: Array = []
	for i in range(_peers.size()):
		var pid: int = _peers[i]
		var from_run := ""
		if _run != null and i < _run.player_passives.size():
			from_run = String((_run.player_passives[i] as Dictionary).get("character", ""))
		ids.append(from_run if from_run != "" else String(_character_of.get(pid, "frog")))
	return ids

## A hunter dropped. In the lobby we free their slot; mid-run we pause.
func _on_peer_left(peer_id: int) -> void:
	if not _slot_of.has(peer_id):
		return
	if _run == null:
		_peers.erase(peer_id)
		_slot_of.erase(peer_id)
		# backlog #86 duty 2: _character_of is keyed by peer_id, a SEPARATE
		# piece of state from _peers/_slot_of above -- erasing the peer there
		# but not here left a departed peer's character claim standing forever.
		# _character_taken_by_another_peer() reads ALL of _character_of, not
		# just current peers, so a player who picked a character then dropped
		# before the run started (crash, bad connection, backing out) locked
		# that character out of the lobby permanently -- unpickable by anyone
		# else, and unpickable by the SAME player rejoining with a fresh peer
		# id, with no visible reason since _selections() (built from _peers)
		# never showed them as having picked it in the first place.
		_character_of.erase(peer_id)
		_reindex_slots()
	elif not _run.is_over():
		# backlog #86 duty 2: this used to pause on ANY drop where _run != null,
		# with no is_over() gate -- so a teammate closing the app on the WON/LOST
		# screen (ordinary end-of-session behavior, not a mid-fight drop) paused
		# the host exactly as a real disconnect would. `restart` ("Hunt again",
		# location_3d.gd's _render_over) is gated "not paused" like every other
		# mutating command, so that pause could never clear -- start_new_run()
		# doesn't touch `paused`/`_disconnected_slots`, and nothing under
		# game/views reads `paused` to show the survivor why the button does
		# nothing. A finished run has no in-progress state left to protect by
		# pausing, so there is nothing to reconnect to; only an in-progress run
		# needs the pause.
		paused = true
		var slot := _slot(peer_id)
		if not _disconnected_slots.has(slot):
			_disconnected_slots.append(slot)
	_broadcast_state()

func _reindex_slots() -> void:
	_slot_of.clear()
	for i in range(_peers.size()):
		_slot_of[_peers[i]] = i

func _handle_join(peer_id: int) -> void:
	if _slot_of.has(peer_id):
		# A rejoin that happens to land on its OLD peer id (unusual for ENet,
		# which hands out a fresh one, but the local loopback transport used in
		# tests can) still needs to clear the pause -- otherwise it sits
		# "known" but frozen forever.
		if paused and _disconnected_slots.has(_slot(peer_id)):
			_disconnected_slots.erase(_slot(peer_id))
			paused = not _disconnected_slots.is_empty()
		_try_start_or_broadcast()
		return
	# backlog #51: a hunter dropped mid-run leaves their slot held (_on_peer_left
	# does not erase it) so the NEXT unrecognised "join" -- a fresh ENet
	# connection, since a rejoin always gets a new peer id -- reclaims that
	# slot instead of being turned away for the party already being full.
	# backlog #86 duty 2: reclaims the FIRST slot that dropped, so a second
	# connection lost while the first is still pending doesn't strand either
	# hunter's real seat behind the other's.
	if paused and not _disconnected_slots.is_empty():
		_reclaim_slot(peer_id, _disconnected_slots.pop_front())
		return
	if _peers.size() < _required:
		_slot_of[peer_id] = _peers.size()
		_peers.append(peer_id)
	_try_start_or_broadcast()

## Hand a rejoining peer the slot its predecessor held and resume play. The
## dropped connection's own id is forgotten -- it can never come back to life,
## and holding onto it would just be a stale key nothing looks up again.
func _reclaim_slot(peer_id: int, slot: int) -> void:
	var old_peer_id: int = _peers[slot]
	_slot_of.erase(old_peer_id)
	_peers[slot] = peer_id
	_slot_of[peer_id] = slot
	paused = not _disconnected_slots.is_empty()
	_broadcast_state()

## Start the run once everyone has joined AND chosen a character; else broadcast.
func _try_start_or_broadcast() -> void:
	if _run == null and _peers.size() >= _required and _all_selected():
		start_new_run()
	else:
		_broadcast_state()

func _all_selected() -> bool:
	if _solo:
		return _solo_chars[0] != "" and _solo_chars[1] != ""
	for pid in _peers:
		# backlog #86 duty 2: select_character lets a peer send "" to deselect
		# (mirroring the solo path, which already checks the VALUE here, not
		# just whether a slot has ever been written). Checking .has(pid) alone
		# let a deselected peer still count as "selected" once every peer had
		# been written to at least once -- _try_start_or_broadcast() would
		# start the run with that peer's _character_of entry sitting at "",
		# and Content.character_deck("") is an empty deck: a permanently
		# unplayable hunter for the whole run.
		if String(_character_of.get(pid, "")) == "":
			return false
	return true

## backlog #86 duty 2: nothing ever stopped both hunters picking the SAME
## character -- and the Lightbearer is the one character with no climb card
## in its starter deck and no ally-lift passive (every other character has
## at least one of the two). Two Lightbearers can only ever reach a
## weak_point_height boss's sigil if the run's random reward draws happen to
## offer a climb card (Scramble) before that fight -- and when they don't,
## the fight is unwinnable, not just hard: a headless sweep of this exact
## pairing (drowned_colossus, weak_point_height 11) sat at Foothold 0 for
## 200,000 simulated rounds with the boss's own HP oscillating in a band,
## never dying. Refusing a duplicate pick keeps this reachable-but-cursed
## lobby state from ever existing -- every remaining pairing has at least one
## hunter who can always climb on their own kit.
func _solo_character_taken(char_id: String, exclude_slot: int) -> bool:
	for i in range(_solo_chars.size()):
		if i != exclude_slot and String(_solo_chars[i]) == char_id:
			return true
	return false

## Same rule as _solo_character_taken() above, for co-op: a peer other than
## the one asking has already committed to this character.
func _character_taken_by_another_peer(char_id: String, exclude_peer: int) -> bool:
	for pid in _character_of:
		if pid != exclude_peer and String(_character_of[pid]) == char_id:
			return true
	return false

# --- Snapshots (host -> clients) ------------------------------------------

## The combat whose hand has already been stocked from `Dev.hand`, so a forced
## hand is dealt ONCE per fight rather than refilled after every card played.
var _dev_stocked: Combat = null


func _broadcast_state() -> void:
	_dev_hand()
	_autosave()
	if _run == null:
		# Lobby: character select. Solo picks both hunters; co-op one each.
		for pid in _peers:
			var sh := {"waiting": true, "phase": "select", "solo": _solo,
				"joined": _peers.size(), "required": _required}
			var pv := {"characters": Content.playable_characters()}
			if _solo:
				sh["selections"] = _solo_selections()
				sh["current_slot"] = _first_unpicked_solo()
			else:
				sh["selections"] = _selections()
				pv["selected"] = String(_character_of.get(pid, ""))
			_transport.send_to(pid, {"type": "snapshot", "for_peer": pid, "you": _slot(pid),
				"shared": sh, "private": pv})
		return
	_note_progress()
	var shared := _build_shared()
	for pid in _peers:
		var pi := _slot(pid)
		_transport.send_to(pid, {
			"type": "snapshot", "for_peer": pid, "you": pi,
			"shared": shared, "private": _build_private(pi),
		})

func _build_shared() -> Dictionary:
	var s := {
		"waiting": false,
		"phase": _phase_string(),
		"encounter": _run.encounter_index + 1,
		"total_encounters": _run.total_encounters(),
		# Which kind of node is being resolved. The reward screen needs it: a
		# treasure cache opens the same REWARD phase a felled Titan does, and
		# announcing "Titan felled!" over a chest is a lie about what just
		# happened (Nick, 2026-08-16).
		"node_type": _run.node_type,
		"over": _run.is_over(),
		"result": _result_string(),
		"players": _players_public(),
		"relics": _relic_names(),
		"paused": paused,
		"disconnected_slots": _disconnected_slots,
		"solo": _solo,
		"ascension": _ascension,
		"gold": _run.gold,
		# Which of the run's three keys the team holds (backlog #64) -- the
		# reward screen needs it to know whether a key is still worth offering.
		"keys": _run.keys,
		# Relic effects the CLIENT owns (the grip timer and timing windows are
		# client-side skill, so their relics have to travel in the snapshot).
		"mods": _run.relic_totals(),
		# Readable so it can be shown and shared (backlog #38) — a bug report or
		# a race between two co-op groups needs a number a player can type back in.
		"seed": _run.seed_value(),
		"is_daily": _run.is_daily,
	}
	if _run.phase == Run.Phase.MAP and _run.map != null:
		s["map"] = {
			"rows": _run.map.rows, "row": _run.map_row, "col": _run.map_col,
			"available": _run.available_nodes(),
			"boss_art": _boss_art_per_act(),
		}
	# the reward screen is staged over the beast you just felled, so the view
	# needs to know which one it was — combat is gone by every other measure.
	# backlog #86 duty 2: `_run.combat` is set once at the run's first fight and
	# never cleared afterward (pick_node()'s "treasure"/"event" branches never
	# touch it), so a treasure or event reward later in the same run inherited
	# whatever beast was fought LAST, not "none" — the reward screen would lie
	# about a Titan being felled over an open chest. Gate on node_type, the same
	# field this dict already carries specifically so the view can tell a
	# chest's REWARD phase apart from a felled boss's (see node_type's own
	# comment two lines above).
	if _run.phase == Run.Phase.REWARD and _run.node_type in Run.COMBAT_NODE_TYPES \
			and _run.combat != null and _run.combat.boss != null:
		s["felled"] = _run.combat.boss.id
	if _run.phase == Run.Phase.EVENT:
		s["event"] = _run.event
	if _run.phase == Run.Phase.SHOP:
		s["shop"] = {"stock": _run.shop_stock, "min_deck": Run.MIN_DECK,
			"potion_slots": Run.POTION_SLOTS}
	if _run.phase == Run.Phase.CAMPFIRE:
		# backlog #86 duty 2: this used to forward the bare Run.REST_HEAL constant
		# (9) — a "two copies of one truth" bug, since Run.campfire_action()'s own
		# "rest" branch has computed the REAL amount as REST_HEAL minus ascension's
		# "rest_heal" tiers (Cold Camps, level 5+) all along. At Ascension 5+ the
		# Rest button told every player they'd recover 9 HP while actually granting
		# only 5 (or less, at a higher tier) — a real-money-adjacent lie about what
		# pressing the button does, not a display nicety.
		s["campfire"] = {"done": _run.campfire_done, "min_deck": Run.MIN_DECK,
			"heal": _run.rest_heal_amount()}
	if _run.phase == Run.Phase.COMBAT:
		var c: Combat = _run.combat
		var b: Boss = c.boss
		# backlog #63: secondary "adds" alongside the boss, if this beast has
		# any — public the same way the rest of the boss dict already is
		# (there's nothing PRIVATE about an enemy combatant).
		# backlog #86 duty 2: an add's own telegraphed move never reached this dict,
		# even though boss.gd's own header rule is "intent is always visible to the
		# player" and the main boss's "intent" key a few lines below has always
		# honoured it. Root Lurker's Root Tendril (bosses.json) carries a real
		# "attack" move and has shipped able to hit a hunter with zero warning —
		# the one enemy in the game the intent-is-always-visible rule didn't reach.
		# current_move() with no context, same as _adds_turn()'s own call.
		# backlog #86 duty 2 (third pass): 157a861 fixed _adds_turn() and
		# incoming_for()'s add loop to thread boss_context() through, so the
		# claim above ("no boss_context() to build for it") stopped being true
		# the moment that commit landed -- but this THIRD call site, the one
		# combat.gd:1567 names by file as a caller that must agree with the
		# other two, was never touched. Same "two copies of one truth" shape:
		# an add's reactive move ("when": min_height/max_height/at_sigil/
		# undefended, #40) now resolves correctly in _adds_turn() and
		# incoming_for(), but the intent ICON here would still show the plain
		# fallback, because current_move() defaults an omitted context to {}.
		# backlog #86 duty 2 (second pass): the same gap as the main boss's own
		# frail/artifact/thorns/dexterity/intangible/buffer/plated_armour fix
		# (backlog Later, #60/#61) existed here too and nothing had ever closed
		# it. combat.gd's own debuff_target (line 724) can be an add, so an
		# add's Combatant fields carry real Vulnerable/Frail/Thorns/etc stacks
		# exactly like the boss's do (see 04eeedf/81e27b7/4e501cd) — but this
		# dict only ever forwarded 7 of the ~17 fields the boss side forwards.
		# Not consumed by any view yet (#90 — adds don't render at all), same
		# as the boss's own dexterity/intangible/buffer/plated_armour were
		# forwarded ahead of anything granting them, so the two stay symmetric
		# and correct the moment a renderer reads them.
		var add_views: Array = []
		for add_v in c.adds:
			var av: Boss = add_v
			add_views.append({"id": av.id, "name": av.name, "hp": av.hp,
				"max_hp": av.max_hp, "block": av.block, "art": av.art,
				"intent": av.current_move(c.boss_context()),
				"vulnerable": av.vulnerable, "strength": av.strength, "wound": av.wound,
				"frail": av.frail, "artifact": av.artifact, "thorns": av.thorns,
				"dexterity": av.dexterity, "intangible": av.intangible,
				"buffer": av.buffer, "plated_armour": av.plated_armour})
		s["boss"] = {
			"id": b.id, "name": b.name, "hp": b.hp, "max_hp": b.max_hp, "block": b.block,
			"intent": b.current_move(c.boss_context()), "target": c.boss_target_index(),
			"vulnerable": b.vulnerable, "strength": b.strength, "wound": b.wound,
			# backlog Later (found auditing #54): Frail/Artifact/Thorns are real
			# Combatant fields the boss computes correctly but never forwarded to
			# the board — a Titan you've Frailed showed nothing to look at.
			"frail": b.frail, "artifact": b.artifact, "thorns": b.thorns,
			# Same gap for Dexterity/Intangible/Buffer/Plated Armour (#60/#61):
			# nothing grants the boss any of these yet, so this side forwards
			# zeroes for now, but the hunter side below is live and the two
			# should stay symmetric.
			"dexterity": b.dexterity, "intangible": b.intangible,
			"buffer": b.buffer, "plated_armour": b.plated_armour,
			"weak_point_height": b.weak_point_height, "foothold_max": Combat.FOOTHOLD_MAX,
			# backlog #86 duty 2: this forwarded the bare data value from bosses.json,
			# not the real threshold Combat._check_weakpoint_buck() enforces -- that
			# function adds the team's relic "threshold" total (Deep Hooks +8, Barbed
			# Pitons +14) before comparing, so a team holding either relic got bucked
			# off later than this number claimed. Same "two copies of one truth" shape
			# as the campfire heal fix a few lines above: one place computes the real,
			# modified number and a sibling snapshot copy skipped the modifier.
			"ledges": b.ledges,
			# backlog #86 duty 2 (second pass): the fix above only ever added the
			# relic bonus in -- it never re-checked the other half of the rule it
			# claims to mirror. `_check_weakpoint_buck()` (combat.gd) returns
			# immediately on `boss.weak_point_threshold <= 0`, which Boss.gd's own
			# field comment spells out as "0 = no limit" -- a beast can have a
			# climbable sigil (weak_point_height > 0) with camping left
			# deliberately unlimited, and `_test_backlog86_weakpoint_buck_disabled_
			# when_threshold_is_zero` already proves the real rule never bucks that
			# hunter no matter how much sigil damage lands. The unconditional `+`
			# below told a team holding Deep Hooks/Barbed Pitons a hard number (the
			# relic's own flat bonus) for a beast that in fact enforces no limit at
			# all -- the same "two copies of one truth" shape the relic-bonus fix
			# closed for the nonzero case, just left open on the zero one. No
			# beast in bosses.json pairs weak_point_height > 0 with threshold 0
			# today, but the rule itself is wrong regardless of current content.
			#
			# backlog #86 duty 2 (third pass): `_check_weakpoint_buck()` has a
			# THIRD early return this snapshot still never checked: `_mod("no_buck")
			# > 0`. Grapnel Clamp (relics.json, effect "no_buck") means the real
			# rule never bucks a hunter off a sigil at all, no matter how much
			# weak_point_damage piles up -- but the two fixes above only ever
			# taught this field "0 = unlimited" for a beast authored with
			# threshold 0, not for a team that made camping unlimited with a
			# relic. A team holding Grapnel Clamp on a beast with a real
			# threshold got told a hard buck-off number (possibly with Deep
			# Hooks/Barbed Pitons' own bonus stacked on top) for a fight that,
			# per the real rule right above this comment, will never buck them.
			# relic_totals()'s "no_buck" entry is the same real value the wire
			# already sends wholesale under this dict's own "mods" key --
			# nothing new to compute, just another place this field must
			# consult it, same as "threshold" already does.
			"weak_point_threshold": 0 if (b.weak_point_threshold <= 0 \
				or int(_run.relic_totals().get("no_buck", 0)) > 0) \
				else (b.weak_point_threshold + int(_run.relic_totals().get("threshold", 0))),
			# The rule this Titan bends (boss.limiter, backlog #55/#40) is real
			# public data Combat._apply_limiter() reads every Titan turn, but was
			# never forwarded — a client had no way to know a fight even HAS a
			# bent rule, let alone which one or its threshold.
			"limiter": b.limiter,
			# Where the beast turns to its hurt pattern; the HP bar notches it.
			"hurt_pct": b.hurt_pct,
			# Each hit of the last multi-hit card, so the board shows them one by one.
			"hits": _run.combat.hit_log.duplicate(), "hit_seq": _run.combat.hit_seq,
			"art": b.art, "adds": add_views,
		}
		s["round"] = c.round_num
		s["base_energy"] = Combat.BASE_ENERGY
		s["log"] = c.log.slice(maxi(c.log.size() - 18, 0))  # enough for the expanded log view
		# How many lines the whole fight has logged. The view redraws when this
		# moves; the tail above stops growing at 18, so counting IT froze the
		# log view for the rest of the fight (Nick, 2026-12-11).
		s["log_total"] = c.log.size()
	return s

## Each act's Titan portrait, so the route can show what it's building toward.
func _boss_art_per_act() -> Array:
	var out: Array = []
	for id in Run.ENCOUNTERS:
		out.append(Content.build_boss(String(id)).art)
	return out

## A hunter's held potions, public (backlog #45 -- see _players_public()).
func _potion_view(pi: int) -> Array:
	var out: Array = []
	if pi < 0 or pi >= _run.potions.size():
		return out
	for i in range(_run.potions[pi].size()):
		var p: Dictionary = _run.potions[pi][i]
		out.append({"index": i, "name": String(p.get("name", "")), "text": String(p.get("text", ""))})
	return out

## A hunter's active powers, public (backlog #57 — same reasoning as potions in
## _potion_view: a played power is a standing board fact, not a secret hand
## card, so the ally should see it too). Prefers the name/text Combat.gd
## captured on the entry when the card was played; falls back to an id lookup
## for older saves. A melded power card (backlog #86 duty 2) has a synthetic
## id ("meld_a_b") that isn't in cards.json, so the id-only lookup this used
## to rely on exclusively would show it to the ally with a blank name.
func _powers_view(pi: int) -> Array:
	var out: Array = []
	if _run.phase != Run.Phase.COMBAT or pi < 0 or pi >= _run.combat.players.size():
		return out
	var ps: PlayerState = _run.combat.players[pi]
	for id in ps.powers.keys():
		var entry: Dictionary = ps.powers[id]
		var stacks: int = int(entry.get("stacks", 0))
		if stacks <= 0:
			continue
		var pname: String = String(entry.get("name", ""))
		var ptext: String = String(entry.get("text", ""))
		if pname == "":
			var pc := Content.make_card(String(id))
			pname = pc.name
			ptext = pc.text
		out.append({"id": String(id), "name": pname, "text": ptext, "stacks": stacks})
	return out

## The cards a hunter is currently deciding whether to bin, public (backlog
## #59: "scrying tells your ally what is coming" is the whole co-op reason for
## the mechanic, so it rides the same public-board reasoning as potions/powers
## rather than the private hand). Empty outside a pending scry.
func _scry_view(pi: int) -> Array:
	var out: Array = []
	if _run.phase != Run.Phase.COMBAT or pi < 0 or pi >= _run.combat.players.size():
		return out
	var ps: PlayerState = _run.combat.players[pi]
	for i in range(ps.scry_pending.size()):
		var c: Card = ps.scry_pending[i]
		out.append({"index": i, "name": c.name, "text": c.text})
	return out

func _players_public() -> Array:
	var out: Array = []
	if _run.phase == Run.Phase.COMBAT:
		var c: Combat = _run.combat
		for i in range(c.players.size()):
			var ps: PlayerState = c.players[i]
			out.append({
				"name": Content.character_name(ps.character), "hp": ps.combatant.hp,
				"portrait": Content.character_portrait(ps.character),
				# The id, so the view picks a model by CHARACTER rather than by
				# parsing a portrait filename (that guess already misfired for beasts).
				"character": ps.character,
				"max_hp": ps.combatant.max_hp, "block": ps.combatant.block, "energy": ps.energy,
				"ended": ps.ended_turn, "strength": ps.strength, "rhythm": ps.rhythm,
				# Same gap as the boss dict above, mirrored: a hunter carrying
				# Thorns, warded by Artifact, or Frailed by a beast's own "frail"
				# move showed nothing (backlog Later, found auditing #54).
				"frail": ps.combatant.frail, "artifact": ps.combatant.artifact,
				"thorns": ps.combatant.thorns,
				# Dexterity/Intangible/Buffer/Plated Armour (#60/#61) are the same
				# kind of gap: real Combatant fields cards already grant a hunter,
				# never forwarded, so an ally couldn't see a teammate's own banked
				# Dexterity or defensive stacks.
				"dexterity": ps.combatant.dexterity, "intangible": ps.combatant.intangible,
				"buffer": ps.combatant.buffer, "plated_armour": ps.combatant.plated_armour,
				# The Lightbearer's own resource (backlog #47) is the same kind of
				# gap again: PlayerState.light is a real, banked value cards already
				# read and spend, but nothing ever put it on the wire — not even for
				# the OWNING player's own client, since it was also absent from
				# _slot_private()'s combat dict. #78's HUD (needs a screen) has
				# nothing to read until this lands.
				"light": ps.light,
				# PlayerState.sigil_rounds (the "sigil_fatigue" limiter's own counter,
				# backlog #55) is the same kind of gap again: a real, incrementing
				# value Combat._apply_limiter() already reads to decide when to chip
				# a camping hunter, never forwarded — an ally had no way to see a
				# teammate about to take fatigue damage, or know it themselves.
				"sigil_rounds": ps.sigil_rounds,
				# PlayerState.prepared (a delayed effect armed this fight, e.g. Goblin
				# Jetpack's "prepare" card field) is the same kind of gap once more:
				# Combat._resolve_prepared() reads it every round-start to fire the
				# delayed effect, but nothing ever put it on the wire — not even for
				# the owning player, so a hunter who primed a jetpack had no way to
				# confirm it before it fired next round.
				"prepared": ps.prepared,
				"foothold": ps.foothold, "reached": c.sigil_reached(i),
				"secure": c.is_secure(i), "next_safe": c.next_safe_height(i),
				"wp_damage": ps.weak_point_damage,
				"weak_point_height": c.boss.weak_point_height,
					"incoming": c.incoming_for(i),  # {raw, through} — survivability at a glance
				# Potions aren't secret (backlog #45): a teammate can see what you're
				# holding, same as they see your HP -- only USING one is yours alone,
				# enforced by _acting_slot ignoring a co-op peer's claimed slot.
				"potions": _potion_view(i),
				"powers": _powers_view(i),
				"scry_pending": _scry_view(i),
				# The hunter panel (Nick, 2026-12-09: "click on the portrait ... show
				# that hunters cards"): what is in each pile. Hand is a count only;
				# what you hold stays private, the piles are the shared board.
				"piles": {"hand": ps.hand.size(), "draw": _pile_faces(i, ps.draw_pile, true),
					"discard": _pile_faces(i, ps.discard_pile, true), "burned": _pile_faces(i, ps.exhaust_pile, true)},
			})
	else:
		for i in range(_run.player_count()):
			out.append({
				"name": _run.names[i], "hp": _run.hp[i], "max_hp": _run.max_hp[i],
				"portrait": Content.character_portrait(_slot_char(i)),
				# Same reason combat sends it: the view picks a model by CHARACTER.
				# Without this the campfire and the shop fell back to guessing from
				# the portrait filename, and "sloth"/"goat"/"monkey" are not model
				# keys — so every hunter but the Frog rendered as the Frog's bunny,
				# and you met yourself twice at every campfire (Nick, 2026-08-16).
				"character": _slot_char(i),
				"picked": _run.phase == Run.Phase.REWARD and bool(_run.reward_picked[i]),
				"potions": _potion_view(i),
			})
	return out

## Deal the hand `-- hand=crescendo,leap` asked for.
##
## Host-side rather than in Run, because /core may not read the command line
## (CLAUDE.md 2, 11) - a run is the same run whatever the launcher said. This is
## the session layer reaching in exactly the way the screenshot harness does.
##
## Once per combat, tracked by the Combat's identity: re-stamping on every
## broadcast would refill your hand every time you played a card, which is a
## cheat rather than a dev switch.
func _dev_hand() -> void:
	if Dev.hand.is_empty() or _run == null or _run.combat == null:
		return
	if _dev_stocked == _run.combat:
		return
	_dev_stocked = _run.combat
	for ps in _run.combat.players:
		var dealt: Array = []
		for cid in Dev.hand:
			var made := Content.make_card(String(cid).strip_edges())
			# Content.make_card never returns null - an unknown id gets a blank
			# Card.new() and a push_warning nobody reads. So check the id: a
			# typo in `hand=` should be a card that is missing, not a nameless
			# 0-cost blank sitting in the hand looking like a rendering bug.
			if made.id == "":
				continue
			dealt.append(made)
		if dealt.is_empty():
			continue
		ps.hand = dealt
		_run.combat.deal_offers(ps)


func _build_private(pi: int) -> Dictionary:
	if pi < 0 or _run == null:
		return {}
	# Solo controls both hunters, so send both slots' private data.
	if _solo:
		return {"solo": true, "slots": [_slot_private(0), _slot_private(1)]}
	return _slot_private(pi)

func _slot_private(pi: int) -> Dictionary:
	if _run.phase == Run.Phase.COMBAT:
		var ps: PlayerState = _run.combat.players[pi]
		var cards: Array = []
		for i in range(ps.hand.size()):
			var c: Card = ps.hand[i]
			# LIVE numbers, not the printed ones. The player should never have to
			# compute "3 dmg, +3 per EACH hunter's Height" under a draining grip bar.
			# `miss` is the same card without its timed bonus, so the face can show
			# both outcomes of a timed play. `good` is the THIRD tier graded timing
			# (backlog #33/#45) added — without it a client can only ever preview
			# the PERFECT payout, so a shrinking hit circle has no honest number to
			# show for landing just outside dead-centre.
			var hit: Dictionary = _run.combat.preview(pi, c, true)
			var miss: Dictionary = _run.combat.preview(pi, c, false)
			var good: Dictionary = _run.combat.preview(pi, c, true, Combat.TIMING_GOOD)
			cards.append({
				"index": i, "name": c.name, "cost": _run.combat.effective_cost(pi, c), "target": c.target,
				# id, type and foil are what the FACE needs and nothing else does.
				# They were missing, and three features were silently dead because
				# of it: the type pill had no type, assets/cardart/<id>.png could
				# never match an id, and a foil pulled at a reward never shimmered
				# because the card reached the client without its foil flag. This
				# dict is hand-built rather than Card.to_dict(), so anything the
				# view needs has to be added here on purpose.
				"id": c.id, "type": c.type, "foil": c.foil, "borderless": c.borderless,
				# Which copy this is, stable while it stays in the hand, so the
				# view can tell a freshly drawn card from one already held (and
				# deal only the new ones out of the draw pile).
				"uid": c.get_instance_id(),
				"text": c.text, "icon": _card_icon(c), "timed": c.timed, "timed_hits": c.timed_hits,
				"exhaust_pick": c.exhaust_pick, "cheapen_pick": c.cheapen_pick, "meld": c.meld,
				"discard_pick": c.discard_pick, "discard": c.discard,
				"playable": _run.combat.can_play(pi, i),
				"rarity": c.rarity, "keywords": _keywords_of(c),
				# backlog #86 duty 2: the "Wide" enchant ("A much wider timing window
				# for this card", effect timing_zone) never reached the client at all —
				# _keywords_of() above adds a bare "enchant" tag for the tap-to-inspect
				# tooltip, but nothing carried the actual effect/value a timed card's
				# own timing window needs to read. combat_3d.gd's zone-bonus calc only
				# ever consulted the team-wide relic mod, so enchanting a card Wide was
				# a silent no-op in real play — the enchant existed, attached, and did
				# nothing. See Combat3D.timing_zone_bonus().
				"enchant_effect": String(c.enchant_data().get("effect", "")),
				"enchant_value": int(c.enchant_data().get("value", 0)),
				"preview": hit, "preview_miss": miss, "preview_good": good,
				# The non-numeric effects, so the face can write ONE sentence
				# instead of printing a formula beside a live readout. Built by
				# _card_fx() (backlog #86 duty 2), shared with _deck_face()'s own
				# copy below — see that function's doc comment for why sharing
				# it matters more than the fields it happens to carry today.
				"fx": _card_fx(c),
				# The card's PRINTED values. The face compares live against these to
				# know which numbers a buff or scaling changed, and highlights only
				# those — that's how a player learns their Strength is doing something.
				"base": {
					"damage": c.damage, "block": c.block, "grip": c.grip,
					"ally_block": c.ally_block, "ally_grip": c.ally_grip,
				},
			})
		return {
			"hand": cards, "energy": ps.energy, "ended": ps.ended_turn,
			# Your own deck, mid-fight. Slay the Spire lets you open the draw
			# pile during a fight and this is the same promise; it is private
			# data you already know, so sending it tells you nothing new.
			"deck": _deck_cards(pi),
			# Pile sizes. The Goblin's kit scales off the exhaust pile, which was
			# invisible to the player until now.
			"draw": ps.draw_pile.size(), "discard": ps.discard_pile.size(),
			"exhaust": ps.exhaust_pile.size(),
			# The cards themselves, for tapping the Draw and Discard pills (Nick,
			# 2026-12-06). The draw pile goes out sorted by name, never in draw
			# order: looking at it shows what is left, not what comes next.
			"draw_cards": _pile_faces(pi, ps.draw_pile, true),
			"discard_cards": _pile_faces(pi, ps.discard_pile, false),
			"burned_cards": _pile_faces(pi, ps.exhaust_pile, true),
			# A Scry's revealed cards, in the order revealed (Nick, 2026-12-07:
			# "the card read the climb doesnt do anything"): the view shows
			# them and answers with resolve_scry, whose bin indices are
			"discard_pending": ps.discard_pending,
			# positions in this list.
			"scry": _pile_faces(pi, ps.scry_pending, false),
		}
	if _run.phase == Run.Phase.CAMPFIRE:
		return {"deck": _deck_cards(pi), "done": bool(_run.campfire_done[pi])}
	if _run.phase == Run.Phase.SHOP:
		return {"deck": _deck_cards(pi)}
	if _run.phase == Run.Phase.REWARD:
		var kind := _run.reward_kind
		var choices: Array = []
		for i in range(_run.reward_choices[pi].size()):
			var rc: Variant = _run.reward_choices[pi][i]
			if kind == "relic":
				choices.append({"index": i, "name": rc["name"], "text": rc["text"],
					"icon": "relic", "no_cost": true})
			else:
				# `timed` rides along so the clock badge shows on a card you are
				# choosing, not only on one already in your hand — whether a card
				# needs a timing window is half of whether you want it.
				choices.append({"index": i, "name": rc.name, "cost": rc.cost, "text": rc.text,
					"id": rc.id, "type": rc.type, "foil": rc.foil, "borderless": rc.borderless,
					"target": rc.target, "icon": _card_icon(rc), "timed": rc.timed,
					"timed_hits": rc.timed_hits, "rarity": rc.rarity,
					# So a card you are DECIDING on can be asked about, which is
					# when "what does Poison do" matters most.
					"keywords": _keywords_of(rc)})
		return {"reward": {"kind": kind, "choices": choices, "picked": bool(_run.reward_picked[pi])}}
	return {}


## Which keywords a card touches, derived from its FIELDS rather than declared per
## card — so a new card gets the right tooltips for free and nobody has to remember
## to tag it. Returns [{id, name, text}] for the inspector to render.
func _keywords_of(c: Card) -> Array:
	var ids: Array = []
	if c.timed or c.timed_damage > 0:
		ids.append("timed")
	# backlog #86 duty 3: `_handle_power_effects()` (combat.gd) resolves a
	# stacking power card's turn-end payout from `power_effect` alone --
	# "block"/"strength"/"thorns"/"wound"/"vulnerable"/"frail"/"heal" are all
	# real, reachable values -- but this OR-list, and until this fix
	# `Card.archetype_tags()`'s "vulnerable" branch too, only ever checked the
	# FLAT field a normal card carries. `archetype_tags()` already covered
	# wound/block/strength/thorns/frail via `power_effect ==` (added piecemeal
	# across earlier duty-2 rounds); this tap-to-inspect list never got any of
	# them. Live impact: iron_husk (power_effect "block"), old_grudge
	# ("strength"), seeping_venom ("wound"), and barbed_hide ("thorns") all
	# ship with no flat field of their own, so a player tapping to inspect any
	# of the four saw every other keyword the card earns but not the one that
	# is its entire non-damage identity.
	# backlog #86 duty 2: this comment block has named "heal" as a real,
	# reachable power_effect value since the commit above, right alongside the
	# six it actually wired in -- but no branch for it ever existed, here or
	# in keywords.json (only "mend", the ALLY-heal keyword, existed; there was
	# no self-heal keyword to append even if the check had been written). No
	# shipped card uses power_effect "heal" yet, so this had zero live impact,
	# but the same gap that hid block/strength/wound/thorns for four real
	# cards would have hidden it silently the moment one does -- the comment
	# promising coverage that was never wired in is exactly the kind of drift
	# this duty exists to catch. Added the "heal" keywords.json entry and the
	# matching check below.
	if c.wound > 0 or c.damage_per_wound > 0 or c.power_effect == "wound":
		ids.append("poison")
	if c.vulnerable > 0 or c.damage_per_vulnerable > 0 or c.power_effect == "vulnerable":
		ids.append("expose")
	if c.rhythm > 0 or c.damage_per_rhythm > 0 or c.grip_per_rhythm > 0 \
			or c.ally_grip_per_rhythm > 0:
		ids.append("rhythm")
	if c.strength > 0 or c.power_effect == "strength":
		ids.append("strength")
	if c.dexterity > 0:
		ids.append("dexterity")
	# backlog #86 duty 2: block_per_x (bonus Block per point of energy spent,
	# backlog #29) and block_per_discarded (bonus Block per card in your
	# discard pile, backlog #62) both grant Block outright, same as every
	# other field already OR'd in below — Card.archetype_tags()'s own "block"
	# OR-list already covers both (fixed in an earlier duty-2 round), this
	# tap-to-inspect list just never got the matching fix. It stayed hidden
	# because every real card with either field also carries a flat `block`
	# that separately trips this branch (refuse_wall, landfill); a card
	# authored with ONLY block_per_x or ONLY block_per_discarded as its Block
	# source would show every other keyword it earns but never "Block".
	if c.block > 0 or c.ally_block > 0 or c.block_per_play > 0 \
			or c.block_per_exhausted > 0 or c.timed_block > 0 or c.timed_ally_block > 0 \
			or c.block_per_x > 0 or c.block_per_discarded > 0 or c.power_effect == "block":
		# "player_block", not "block" — keywords.json's move-vocabulary section
		# (see its own "_comment_moves") uses ids that match a boss move `type`
		# verbatim, and a beast's Defend move is already "block" there. The two
		# collided under one JSON key until backlog's Later-section note caught
		# it: JSON keeps only the last of two duplicate keys, so this card-side
		# lookup was silently resolving to the beast's "the beast guards" text.
		ids.append("player_block")
	# backlog #86 duty 2: grip_per_rhythm (bonus Height per Rhythm banked this
	# turn) grants Height outright, same as every other field already OR'd in
	# here — Card.archetype_tags()'s own "climb" OR-list has covered it since
	# an earlier duty-2 round (b715c58); this tap-to-inspect list never got the
	# matching fix. It stayed hidden the same way block_per_x/block_per_discarded
	# did above: every shipped card with grip_per_rhythm (hop, flurry_hop,
	# grand_leap...) also carries a flat `grip` that separately trips this
	# branch, and a card authored with ONLY grip_per_rhythm would show "rhythm"
	# (it also trips that OR-list) but not "height"/"armoured" — telling the
	# player this scales with Rhythm while staying silent that it climbs at all.
	if c.grip > 0 or c.ally_grip > 0 or c.timed_grip > 0 or c.pull_ally > 0 or c.pull_choice \
			or c.sac_ally_grip > 0 or c.damage_per_foothold > 0 or c.damage_per_ally_foothold > 0 \
			or c.targets_hold or c.ally_grip_per_rhythm > 0 or c.grip_per_rhythm > 0:
		ids.append("climb")
		ids.append("height")
		ids.append("armoured")
	if c.taunt:
		ids.append("taunt")
	if c.exhaust_pick or c.damage_per_exhausted > 0 or c.block_per_exhausted > 0 or c.burn or c.create_burn:
		ids.append("burn")
	if c.enchant != "":
		ids.append("enchant")
	if c.ally_energy > 0:
		ids.append("energy")
	if c.create != "" or c.create_pool != "" or c.create_offer > 0:
		ids.append("build")
	if c.prepare != "":
		ids.append("prime")
	# backlog #86 duty 2: cheapen_amount alone can't gate this, same reason
	# upgraded_copy() (card.gd) already can't treat it as "used" on its own —
	# Card.from_dict defaults cheapen_amount to 1 on EVERY card, cheapen_pick
	# or not, so `or c.cheapen_amount > 0` used to tag all 186 non-Burn-Coal
	# cards in the game with a false "Cheapen" entry in the tap-to-inspect
	# keyword panel, explaining a mechanic the card doesn't have.
	if c.cheapen_pick:
		ids.append("cheapen")
	if c.meld:
		ids.append("meld")
	if c.hits > 1:
		ids.append("multistrike")
	if c.status:
		ids.append("status")
	if c.retain:
		ids.append("retain")
	if c.innate:
		ids.append("innate")
	if c.ethereal:
		ids.append("ethereal")
	if c.cost == -1 or c.damage_per_x > 0 or c.block_per_x > 0:
		ids.append("x_cost")
	if c.frail > 0 or c.power_effect == "frail":
		ids.append("frail")
	if c.thorns > 0 or c.power_effect == "thorns":
		ids.append("thorns")
	if c.intangible > 0:
		ids.append("intangible")
	if c.buffer > 0:
		ids.append("buffer")
	if c.plated_armour > 0:
		ids.append("plated_armour")
	if c.light_gain > 0 or c.light_cost > 0 or c.damage_per_light > 0:
		ids.append("light")
	if c.ally_heal > 0:
		ids.append("mend")
	if c.power_effect == "heal":
		ids.append("heal")
	if c.type == "power" or c.power_effect != "" or c.power_value != 0:
		ids.append("power")
	if c.scry > 0:
		ids.append("scry")
	if c.discard > 0 or c.discard_pick:
		ids.append("discard")
	if c.damage_per_discarded > 0 or c.block_per_discarded > 0:
		ids.append("hoard")   # Nick, 2026-12-08: the bonus gets its own word
	if c.block_per_play > 0:
		ids.append("reinforce")   # Nick, 2026-12-09
	if c.hits_all_enemies:
		ids.append("cleave")
	if c.topdeck != "" or c.shuffle_in != "" or c.tutor != "":
		ids.append("reach")
	# backlog #86 duty 2: condition/condition_bonus (backlog #67) got the same
	# "two functions, same question, different answer" gap this file's other
	# duty-2 fixes above have already closed for block_per_x/block_per_discarded
	# and grip_per_rhythm. Card.archetype_tags() has tagged "condition" since
	# 5bad767; this tap-to-inspect list never grew a matching branch, and
	# keywords.json had no "condition" entry to look up even if it had. It
	# stayed hidden the same way those did: every real conditional card
	# (brace/draw_aggro/harpoon/sunlight_blade/dagger/safety_line,
	# cards.json) also carries a flat block/damage/ally_block field that
	# separately trips another branch, so nobody ever saw a card with NO
	# other keyword and an empty inspector panel — the gap was that the
	# conditional-bonus mechanic itself, half of what these six cards' face
	# text describes, never got its own explanation anywhere in the glossary.
	if not c.condition.is_empty():
		# Momentum (Nick, 2026-12-09): the 3rd-card bonus has its own keyword.
		if String(c.condition.get("type", "")) == "nth_card" and int(c.condition.get("value", 1)) == 3:
			ids.append("momentum")
		else:
			ids.append("condition")
	var out: Array = []
	for id in ids:
		var k := Content.keyword(String(id))
		if not k.is_empty():
			out.append(k)
	return out


## The hunter's persistent deck, as card dicts the view can render.
## One combat pile as card faces (the deck view's own shape). hide_order
## sorts it by name so the draw pile's order stays secret.
func _pile_faces(pi: int, pile: Array, hide_order: bool) -> Array:
	var out: Array = []
	for i in range(pile.size()):
		var face := _deck_face(pile[i] as Card, i)
		face["character"] = _slot_char(pi)
		out.append(face)
	if hide_order:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return String(a.get("name", "")) < String(b.get("name", "")))
	return out


func _deck_cards(pi: int) -> Array:
	var out: Array = []
	var deck: Array = _run.decks[pi]
	for i in range(deck.size()):
		var c: Card = deck[i]
		var face := _deck_face(c, i)
		face["character"] = _slot_char(pi)
		# Run.campfire_action()'s real "upgrade" gate (run.gd) is three checks:
		# not upgraded, not status, and would_upgrade_change_anything() — and
		# the last one needs the real Card (rule_upgrade, enchants, history),
		# which a client holding only a face dict does not have, same reason
		# the "upgrade" preview below is built HERE rather than on the client.
		# Location3D.campfire_sharpenable() used to re-derive eligibility from
		# just "upgraded"/"status" and drifted the day would_upgrade_change_anything()
		# joined the gate (backlog #86 duty 2) — a card with nothing left to
		# bump/cheapen/retain would still show up in the "Sharpen" picker and
		# then get silently refused on click. Sending the real verdict once,
		# from the one place that can compute it, is the fix.
		face["sharpenable"] = not c.upgraded and not c.status and c.would_upgrade_change_anything()
		# What a campfire would turn it into, computed HERE from the real card.
		#
		# The deck view shows a card beside its sharpened version, and the client
		# cannot work that out for itself: upgraded_copy() reads rule_upgrade,
		# enchants and the card's own history, and a client holding a face dict
		# has none of that. Rebuilding it from the id would also be wrong, since
		# a cheapened or enchanted copy is no longer its printed self.
		#
		# No "upgrade" key inside the upgrade, so this cannot recurse.
		var up := _deck_face(c.upgraded_copy(), i)
		up["character"] = _slot_char(pi)
		face["upgrade"] = up
		out.append(face)
	return out


## One deck entry. Split out so a card and its upgraded twin are described by
## exactly the same code - if they were not, any difference between them would
## be ambiguous between "the upgrade did that" and "the two builders disagree".
func _deck_face(c: Card, i: int) -> Dictionary:
	return {
		"index": i, "name": c.name, "cost": _display_cost(c), "target": c.target,
		"text": c.text, "icon": _card_icon(c), "upgraded": c.upgraded,
		"status": c.status,
		"timed": c.timed, "timed_hits": c.timed_hits, "rarity": c.rarity,
		"keywords": _keywords_of(c),
		# id, type, foil and borderless: the FACE needs all four and this dict
		# had none of them, so a deck view built on it would have shown no art,
		# no 3D window, no type pill and no sheen. Exactly the bug the hand and
		# reward dicts had - the three hand-built payloads have drifted apart
		# once already, which is why this one is a shared function now.
		"id": c.id, "type": c.type, "foil": c.foil, "borderless": c.borderless,
		# The card's OWN numbers, in the shape CardView.face_text expects.
		#
		# Without these the face falls back to the authored `text` string, and
		# an upgraded copy prints the text of the card it was upgraded FROM:
		# the deck screen showed "Leap / Climb 3." beside "Leap+ / Climb 3.",
		# which is not just unhelpful, it is wrong. upgraded_copy() moves the
		# FIELDS; only a face built from the fields can see it.
		#
		# preview == preview_miss == base on purpose. There is no fight here to
		# ask, so nothing is buffed and nothing is timed-bonused, and having all
		# three agree is what stops the face colouring numbers green as though
		# something had changed them.
		"preview": _printed(c), "preview_miss": _printed(c), "base": _printed(c),
		"fx": _card_fx(c),
	}


## What a card says about itself with no fight to ask — its printed values.
## A card's cost as the deck view should print it: the printed number,
## adjusted for a permanent "Cheap" enchant (cost_cut) the same way
## Combat.effective_cost() adjusts it for a live hand -- but not for
## cost_reductions, which is per-fight PlayerState (Burn Coal) and has no
## meaning to a card sitting in the deck screen outside a fight. Without this,
## _deck_face()'s own comment above ("a cheapened or enchanted copy is no
## longer its printed self") was true of every field except the one most
## literally about being cheapened: `cost` read c.cost raw, so an enchanted
## deck card showed its stale, un-discounted cost everywhere the deck is
## rendered (campfire, shop, the mid-fight deck peek) while the same card in
## hand already showed the discount via effective_cost().
static func _display_cost(c: Card) -> int:
	if c.cost == -1:  # X-cost sentinel (backlog #29) -- not a fixed number to cut
		return c.cost
	if String(c.enchant_data().get("effect", "")) == "cost_cut":  # "Cheap" (backlog #50)
		return maxi(0, c.cost - int(c.enchant_data().get("value", 0)))
	return c.cost


static func _printed(c: Card) -> Dictionary:
	return {
		"damage": c.damage, "block": c.block, "grip": c.grip,
		"ally_block": c.ally_block, "ally_grip": c.ally_grip,
	}


## The non-numeric effects, so the face can write ONE sentence instead of
## printing a formula beside a live readout — everything a card DOES that
## doesn't already show up in a scaled damage/block/grip number.
##
## backlog #86 duty 2: this used to be two separately hand-copied dicts, one
## inline in _slot_private() (the live hand) and one inline in _deck_face()
## (the deck view) — literally the same field list, typed out twice. Between
## them they were caught missing a field EIGHT separate times (cheapen_amount,
## light_cost, ally_heal/scry, intangible/buffer/plated_armour, topdeck/
## shuffle_in/tutor/hits_all_enemies, targets_hold...), and twice that was
## because a fix landed in one copy and the sibling was "missed again" in the
## very same rotation cycle — the two dicts drifting from EACH OTHER, not just
## from Card. A ninth field added to Card tomorrow only has one copy of this
## list to be added to now, so there is no sibling left to miss.
static func _card_fx(c: Card) -> Dictionary:
	return {
		"wound": c.wound, "vulnerable": c.vulnerable, "strength": c.strength,
		"dexterity": c.dexterity, "frail": c.frail, "thorns": c.thorns,
		"draw": c.draw, "taunt": c.taunt, "rhythm": c.rhythm,
		"create": c.create, "prepare": c.prepare, "meld": c.meld,
		"burn": c.burn, "create_burn": c.create_burn,
		"create_pool": c.create_pool, "create_offer": c.create_offer,
		"exhaust_pick": c.exhaust_pick, "cheapen_pick": c.cheapen_pick, "discard_pick": c.discard_pick,
		"cheapen_amount": c.cheapen_amount,
		"pull_ally": c.pull_ally, "sac_ally_grip": c.sac_ally_grip, "pull_choice": c.pull_choice,
		"hits": c.hits, "light_gain": c.light_gain, "ally_energy": c.ally_energy,
		"discard": c.discard, "light_cost": c.light_cost,
		"damage_per_discarded": c.damage_per_discarded, "block_per_discarded": c.block_per_discarded,
		# every per-X bonus, so the face can say what the live number counts
		"damage_per_rhythm": c.damage_per_rhythm, "damage_per_wound": c.damage_per_wound,
		"damage_per_vulnerable": c.damage_per_vulnerable, "damage_per_foothold": c.damage_per_foothold,
		"damage_per_ally_foothold": c.damage_per_ally_foothold, "damage_per_exhausted": c.damage_per_exhausted,
		"damage_per_light": c.damage_per_light, "block_per_play": c.block_per_play,
		"block_per_exhausted": c.block_per_exhausted, "grip_per_rhythm": c.grip_per_rhythm,
		"ally_grip_per_rhythm": c.ally_grip_per_rhythm,
		"power_effect": c.power_effect, "power_value": c.power_value,
		"ally_heal": c.ally_heal, "scry": c.scry,
		"intangible": c.intangible, "buffer": c.buffer, "plated_armour": c.plated_armour,
		"topdeck": c.topdeck, "shuffle_in": c.shuffle_in, "tutor": c.tutor,
		"hits_all_enemies": c.hits_all_enemies, "targets_hold": c.targets_hold,
		# backlog #86 duty 2 — same "hand-copied field list drifts" gap this dict
		# has been caught missing many times before (cheapen_amount, light_cost,
		# ally_heal/scry, intangible/buffer/plated_armour...): retain/innate/
		# ethereal are real, non-numeric effects a card can carry (Bunker Down:
		# "Gain 4 Block. Retain."; First Strike: "Deal 5 damage. Innate.";
		# Reckless Swing: "Deal 10 damage. Ethereal.") but were never in this
		# dict at all, so face_text() (card_view.gd) had no live field to read
		# for them even if it grew a branch. See that function's own fix for
		# the other half of this bug.
		"retain": c.retain, "innate": c.innate, "ethereal": c.ethereal,
		# backlog #86 duty 2 — same gap, one field pair the reflection test
		# below deliberately can't catch (Dictionary fields aren't probed):
		# `condition`/`condition_bonus` (#67) are what Combat.preview()
		# already reads to fold a conditional bonus into the live damage/
		# block/ally_block/grip numbers above, but the CLAUSE explaining the
		# bonus exists at all — "On your 3rd card...", "Above the sigil...",
		# "If your ally is hanging..." — never had a field here for
		# face_text() to read, so dagger/brace/harpoon/sunlight_blade/
		# draw_aggro/safety_line all showed only their base line, everywhere
		# but the one-time reward offer (whose dict has no "preview" key and
		# falls back to the authored text by construction, not by design).
		"condition": c.condition, "condition_bonus": c.condition_bonus,
	}


func _relic_names() -> Array:
	var out: Array = []
	for r in _run.team_relics:
		out.append(String(r.get("name", "")))
	return out

## Lobby: each hunter's chosen character (name + whether picked), in slot order.
func _selections() -> Array:
	var out: Array = []
	for pid in _peers:
		var cid := String(_character_of.get(pid, ""))
		out.append({"name": Content.character_name(cid) if cid != "" else "", "picked": cid != ""})
	return out

func _solo_selections() -> Array:
	var out: Array = []
	for cid_v in _solo_chars:
		var cid := String(cid_v)
		out.append({"name": Content.character_name(cid) if cid != "" else "", "picked": cid != ""})
	return out

func _first_unpicked_solo() -> int:
	for i in range(_solo_chars.size()):
		if String(_solo_chars[i]) == "":
			return i
	return -1

## A silhouette-icon key for a card, chosen by its dominant effect (view art).
##
## Static (#86 duty 3): reads nothing but the Card passed in, so it was already
## pure in every way that matters except the keyword — lifted the same way as
## combat_3d's route_between_rungs/foothold_anchor, so run_tests.gd can drive
## the whole priority ladder with plain Card objects and no GameHost/Run at
## all. Every real card in cards.json carries an explicit `icon` already (see
## Card.icon above), so this ladder is the fallback for cards that don't —
## today, only a melded card whose two halves both left `icon` blank.
static func _card_icon(c: Card) -> String:
	if c.icon != "":
		return c.icon  # explicit override from cards.json
	if c.power_effect != "":  # backlog #57 — infer from the recurring payoff, not a one-off field
		match c.power_effect:
			"block": return "shield"
			"strength", "heal": return "flask"
			"wound": return "skull"
			"vulnerable", "frail": return "expose"
			"thorns": return "shield"
	if c.taunt:
		return "taunt"
	if c.meld or c.create != "":
		return "gadget"
	if c.exhaust_pick:
		return "bomb"  # sacrifice/burn a card
	if c.prepare != "":
		return "climb"  # jetpack — get up the beast
	if c.pull_ally > 0 or c.sac_ally_grip > 0 or c.ally_block > 0 or c.ally_energy > 0:
		return "support"
	if c.grip > 0 or c.ally_grip > 0:
		return "climb"
	if c.ally_heal > 0:
		return "support"
	if c.light_gain > 0 or c.damage_per_light > 0:
		return "flask"
	if c.wound > 0:
		return "skull"
	if c.vulnerable > 0 and c.damage == 0:
		return "expose"
	if c.strength > 0:
		return "flask"
	if c.dexterity > 0:
		return "shield"
	if c.intangible > 0 or c.buffer > 0 or c.plated_armour > 0:
		return "shield"
	if c.draw > 0 or c.scry > 0 or c.discard > 0:
		return "draw"
	if c.damage > 0 or c.damage_per_discarded > 0:
		return "sword"
	if c.block > 0 or c.block_per_play > 0 or c.block_per_discarded > 0:
		return "shield"
	return ""

## The character id chosen for a hunter slot (works in solo and co-op).
func _slot_char(slot: int) -> String:
	# Once a run exists, _run.player_passives (set once at run start, indexed
	# by SLOT) is the source of truth. _character_of/_solo_chars are lobby-time
	# mirrors of the same fact, used only before a run exists to pick, and
	# never touched again -- so after a mid-run drop and rejoin _character_of
	# is still keyed by the dead peer id (the exact "every hunter but the Frog
	# rendered as the Frog's bunny" bug above, this time from a reconnect
	# instead of a first join), and after resume_run() loads a save, both
	# _character_of and _solo_chars are still at their fresh, empty defaults
	# (backlog #86 duty 2: resume_run() never populates either -- a resumed
	# SOLO run used to read the never-set _solo_chars unconditionally, before
	# this check even ran, and showed a blank character/portrait everywhere
	# except mid-combat, which reads PlayerState.character directly instead).
	# Checking _run first fixes both paths the same way.
	if _run != null:
		if slot < _run.player_passives.size():
			return String((_run.player_passives[slot] as Dictionary).get("character", ""))
		return ""
	if _solo:
		return String(_solo_chars[slot]) if slot < _solo_chars.size() else ""
	if slot < _peers.size():
		return String(_character_of.get(_peers[slot], ""))
	return ""

func _slot(peer_id: int) -> int:
	return int(_slot_of.get(peer_id, -1))

func _player_name(slot: int) -> String:
	return "Hunter %d" % (slot + 1)

func _phase_string() -> String:
	return phase_string_for(_run.phase)


## The wire-protocol half of the phase split: every screen game_3d.gd can show
## is keyed by one of these strings (its SCENES table), so this match is the
## other copy of that same list — the "two copies of one truth" shape backlog
## #86 duty 2 keeps finding, just here it's deliberate rather than a bug: the
## default case means an enum value with no case above (Run.Phase.BOON is the
## one that exists today, not yet wired into any run per Run.offer_run_start_
## boon()'s own comment) still resolves to a screen that exists rather than a
## phase string game_3d.gd's SCENES table has never heard of.
static func phase_string_for(phase: int) -> String:
	match phase:
		Run.Phase.MAP: return "map"
		Run.Phase.EVENT: return "event"
		Run.Phase.CAMPFIRE: return "campfire"
		Run.Phase.SHOP: return "shop"
		Run.Phase.COMBAT: return "combat"
		Run.Phase.REWARD: return "reward"
		Run.Phase.WON: return "won"
		Run.Phase.LOST: return "lost"
		_: return "combat"

func _note_progress() -> void:
	if _run == null or not _run.is_over() or _history_recorded:
		return
	_history_recorded = true  # broadcasts repeat on a finished run; the log must not
	# backlog #86 duty 2: a sealed-door ending (Run.pick_node's boss branch,
	# backlog #64 — stepping onto the fourth Titan short of all three keys)
	# sets phase = WON without ever starting that fight, so stats["true_ending"]
	# (run.gd:871, set only when the boss node is actually fought and beaten)
	# stays false. This check used to test phase alone, so a run that never
	# engaged the last Titan banked Progress.record_win() exactly like a real
	# clear — bumping total_wins and, on a first Ascension clear, advancing
	# unlocked_ascension — contradicting Progress.gd's own stated rule ("you
	# unlock the next tier by clearing the current one"). A real win always has
	# true_ending true by the time _after_node() reaches WON (sync() sets it in
	# the same call that scores the winning fight), so this costs nothing there.
	if _run.phase == Run.Phase.WON and bool(_run.stats.get("true_ending", false)):
		Progress.record_win(_ascension)
		# backlog #86 duty 2: _unlocked_wins is a snapshot of Progress.total_wins()
		# taken when the host was constructed (menu.gd) or a save was resumed —
		# record_win() just bumped the real, on-disk total, but nothing re-read it
		# back into this running host. "Hunt again" (location_3d.gd's button ->
		# GameClient.restart() -> the "restart" command below -> start_new_run(),
		# all on this SAME host instance) reuses _unlocked_wins as-is, so a win that
		# crosses a content-unlock threshold stayed locked for the very next run
		# until the player quit to the menu and relaunched, which is the only other
		# place that reads Progress fresh.
		_unlocked_wins = Progress.total_wins()
	Progress.record_run(_run.history_entry())

func _result_string() -> String:
	match _run.phase:
		Run.Phase.WON: return "win"
		Run.Phase.LOST: return "lose"
		_: return "ongoing"
