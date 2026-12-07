## Main menu / lobby (CLAUDE.md §7 build step 3B). Picks a networked transport —
## host a game or join one by IP — wires up Session, then hands off to the combat
## view. The view itself is transport-agnostic; only this screen knows about ENet.
##
## One machine, two players (how to test locally): launch the game twice — one
## window clicks Host, the other clicks Join with IP 127.0.0.1.
extends Control

const PORT := 9999

## The Frog stands in the menu in three dimensions, not as a 64px portrait.
## She is the first thing in this game that is OURS rather than a Kenney
## placeholder, so she should be the first thing you see, and she should move —
## a still image of a model says nothing a painting could not.

@onready var _ip: LineEdit = %IpEdit
@onready var _status: Label = %Status
@onready var _host_btn: Button = %HostBtn
@onready var _join_btn: Button = %JoinBtn


@onready var _solo_btn: Button = %SoloBtn
@onready var _continue_btn: Button = %ContinueBtn
@onready var _asc_label: Label = %AscLabel
@onready var _asc_text: Label = %AscText
@onready var _asc_down: Button = %AscDown
@onready var _asc_up: Button = %AscUp
@onready var _reset_hints: Button = %ResetHints
@onready var _tips_toggle: Button = %TipsToggle

## Chosen difficulty tier. You may pick anything up to what you've unlocked;
## clearing a tier unlocks the next (see core/progress.gd).
var _ascension := 0


func _ready() -> void:
	Screen.fit(self)   # a phone gets a physically larger interface
	Dev.boot()         # `-- borderless foil hand=...`, for looking at rare pulls
	_compact_for_handheld()
	Session.reset()
	if Dev.fight != "":
		# `fight=<beast>` skips this whole screen. Deliberately after reset() so
		# it starts from the same clean slate the buttons below do, and DEFERRED
		# because it ends in change_scene_to_file: swapping the scene while this
		# node is still being added throws "Parent node is busy adding/removing
		# children" and leaves you on a half-built menu.
		_straight_into_a_fight.call_deferred(Dev.fight)
		return
	Music.play("menu")
	_ascension = Progress.unlocked_ascension()  # default to your hardest cleared tier
	_asc_down.pressed.connect(func() -> void: _set_ascension(_ascension - 1))
	_asc_up.pressed.connect(func() -> void: _set_ascension(_ascension + 1))
	_refresh_ascension()
	_tips_toggle.pressed.connect(func() -> void:
		Progress.set_hints_enabled(not Progress.hints_enabled())
		_refresh_tips())
	_reset_hints.pressed.connect(func() -> void:
		Progress.reset_hints()
		Progress.set_hints_enabled(true)   # asking to replay them implies wanting them
		_refresh_tips()
		_reset_hints.text = "Tips will show again"
		_reset_hints.disabled = true)
	_refresh_tips()
	_refresh_continue()
	_continue_btn.pressed.connect(_on_continue)
	_solo_btn.pressed.connect(_on_solo)
	_host_btn.pressed.connect(_on_host)
	_join_btn.pressed.connect(_on_join)


## This column is taller than a handheld's logical viewport, and a CenterContainer
## that overflows clips BOTH ends — the title off the top and the buttons off the
## bottom, with no way to reach either. Rather than let it scroll (a menu you have
## to scroll to find "play" is a bad menu), it gives up the things a phone doesn't
## need: the tagline, the local-network hint that assumes two windows on one
## desktop, and some of the breathing room.
func _compact_for_handheld() -> void:
	if not Screen.is_handheld():
		return
	var box := get_node_or_null("Center/Box") as VBoxContainer
	if box == null:
		return
	box.add_theme_constant_override("separation", 7)
	var title := box.get_node_or_null("Title") as Label
	if title != null:
		title.add_theme_font_size_override("font_size", 30)
	for hide_me in ["Subtitle", "Hint"]:
		var n := box.get_node_or_null(hide_me) as Control
		if n != null:
			n.visible = false
	for b in [_continue_btn, _solo_btn, _host_btn]:
		b.custom_minimum_size = Vector2(300, 44)


## Continue only appears when there is something to continue, and it says WHICH
## run — "Act 2 · The Frog & The Goblin Engineer" — because the one thing you
## want to know before pressing it is whether it is the run you remember.
func _refresh_continue() -> void:
	var state := continue_button_state(RunSave.summary())
	_continue_btn.visible = state["visible"]
	_continue_btn.text = state["continue_text"]
	_solo_btn.text = state["solo_text"]


## Pure half of _refresh_continue, lifted out so it's testable headless and so
## a test can catch _continue_btn's visibility and _solo_btn's warning text
## drifting apart the way they used to: _continue_btn.visible always tracked
## whether a save exists, but _solo_btn.text was only ever written inside the
## "a save exists" branch and never reset in the other one. A save that
## disappeared mid-session (_on_continue()'s own "could not be read" path
## calls _refresh_continue() again) left the "overwrites your save" warning
## on screen with no Continue button left to overwrite anything.
static func continue_button_state(summary: String) -> Dictionary:
	if summary == "":
		return {"visible": false, "continue_text": "Continue", "solo_text": "Solo  (play both hunters)"}
	return {
		"visible": true,
		"continue_text": "Continue  —  %s" % summary,
		# Starting a new run would overwrite the save, so say so rather than
		# letting someone lose an hour to a misread button.
		"solo_text": "New run  (overwrites your save)",
	}


## Resume the saved run. Solo only, and the character-select lobby is skipped —
## those hunters were chosen an hour ago.
func _on_continue() -> void:
	var saved := RunSave.load_run()
	if saved == null:
		_status.text = "That save could not be read. Starting fresh instead."
		_refresh_continue()
		return
	var transport := LocalTransport.new()
	Session.transport = transport
	Session.host = GameHost.new(transport, 0, 2, true, saved.ascension)
	Session.client = GameClient.new(transport, 1)
	Session.client.join()
	Session.host.resume_run(saved)
	_goto_combat()


## Two separate controls, because they answer different questions. The toggle is
## "do I want to be taught at all"; Replay is "teach me the ones I've already
## dismissed". Replaying with tips switched off would do nothing visible, so it
## switches them back on.
func _refresh_tips() -> void:
	var state := tips_toggle_state(Progress.hints_enabled())
	_tips_toggle.text = state["tips_text"]
	_reset_hints.visible = state["reset_visible"]


## Pure half of _refresh_tips, lifted out the same way continue_button_state/
## ascension_display_state were: the toggle's own label and whether Replay
## should show at all, testable headless with no scene tree. Replay stays
## hidden while tips are off -- pressing it would silently do nothing, since
## every dismissed hint would still be suppressed by the toggle itself.
static func tips_toggle_state(on: bool) -> Dictionary:
	return {"tips_text": "Tips: On" if on else "Tips: Off", "reset_visible": on}


## Single-player: one player controls both hunters, all in-process (no networking).
func _on_solo() -> void:
	var transport := LocalTransport.new()
	Session.transport = transport
	Session.host = GameHost.new(transport, 0, 2, true, _ascension, Progress.total_wins())  # solo = true
	Session.client = GameClient.new(transport, 1)
	Session.client.join()  # enters the (solo) character-select lobby
	_goto_combat()


## `fight=<beast_id>` — solo, Frog and Goblin, in front of that beast, now.
##
## Nick clicks these from the beast notes in Obsidian (the titan:// scheme,
## tools/titan_uri.cmd). It is the menu's own solo start, walked one step
## further: take the first map node to reach a fight, then swap the beast the
## way the console's `beast <id>` does — build_boss AND build_boss_adds, which
## have to name the same beast or the previous one's adds keep fighting for it.
##
## An id the content does not know leaves you on the menu with the list, rather
## than in a fight against build_boss's 1 HP fallback "Titan" — which looks like
## a broken beast rather than a typo.
func _straight_into_a_fight(beast_id: String) -> void:
	if not (beast_id in Content.list_boss_ids()):
		_status.text = "no such beast: %s" % beast_id
		print("DEV fight=%s is not a beast. Known: %s" % [
			beast_id, ", ".join(Content.list_boss_ids())])
		return
	var transport := LocalTransport.new()
	Session.transport = transport
	Session.host = GameHost.new(transport, 0, 2, true, _ascension, Progress.total_wins())
	Session.client = GameClient.new(transport, 1)
	Session.client.join()
	Session.client.select_character("frog", 0)
	Session.client.select_character("goblin_mech", 1)
	var r: Run = Session.host._run
	var guard := 0
	while r.phase == Run.Phase.MAP and not r.available_nodes().is_empty() and guard < 30:
		guard += 1
		r.pick_node(int(r.available_nodes()[0]))
	if r.phase == Run.Phase.COMBAT:
		r.combat.boss = Content.build_boss(beast_id)
		r.combat.adds = Content.build_boss_adds(beast_id)
		_deal_test_decks(r)
		r.sync()
	Session.host._broadcast_state()
	# Say what you got, not what you asked for. A silent launch cannot tell the
	# difference between "walked into the fight" and "stalled on the map".
	print("DEV fight -> %s, phase %d, hunters %s" % [
		r.combat.boss.name if r.phase == Run.Phase.COMBAT else "(no fight)",
		r.phase, ", ".join(PackedStringArray(["frog", "goblin_mech"]))])
	_goto_combat()


## How many cards each hunter takes into a test fight.
const TEST_DECK_SIZE := 15


## Nick, 2026-12-06: "can you make the cards i get when i test the fight random
## pool for the hunter? so i can test more cards". Each hunter's starter deck
## is swapped for TEST_DECK_SIZE different cards drawn at random from that
## hunter's whole card pool (every card unlocked), and a fresh opening hand is
## dealt. A new roll every launch; the deck stays for the rest of that run.
func _deal_test_decks(r: Run) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in r.combat.players.size():
		var ps: PlayerState = r.combat.players[i]
		var ids := test_fight_deck(ps.character, TEST_DECK_SIZE, rng)
		if ids.is_empty():
			continue
		var deck: Array = []
		for id in ids:
			deck.append(Content.make_card(id))
		if i < r.decks.size():
			r.decks[i] = deck.duplicate()
		ps.draw_pile = deck
		ps.hand = []
		ps.discard_pile = []
		ps.exhaust_pile = []
		r.combat._draw(ps, Combat.HAND_SIZE)
		print("DEV test deck %s: %s" % [ps.character, ", ".join(PackedStringArray(ids))])


## `size` different card ids from `character`'s pool, in random order. Static
## so a test can pin it.
static func test_fight_deck(character: String, size: int, rng: RandomNumberGenerator) -> Array:
	var pool := Content.reward_pool(character, Content.UNLOCKED_ALL)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	return pool.slice(0, mini(size, pool.size()))


func _set_ascension(v: int) -> void:
	_ascension = clampi(v, 0, Progress.unlocked_ascension())
	_refresh_ascension()


func _refresh_ascension() -> void:
	var state := ascension_display_state(_ascension, Progress.unlocked_ascension(), Content.ascension_tiers())
	_asc_label.text = state["label"]
	_asc_down.disabled = state["down_disabled"]
	_asc_up.disabled = state["up_disabled"]
	_asc_text.text = state["text"]


## Pure half of _refresh_ascension, lifted out the same way continue_button_state
## was (see the test file for why): label text and both arrow-disabled flags a
## test can assert on headless, with no scene tree. Tiers are sorted by `level`
## explicitly rather than trusting data/ascension.json's own array order --
## Content.ascension_mods() only ever SUMS the matching tiers so a reordered
## file would still price a run correctly, but this loop was building the
## on-screen description off raw file order with nothing enforcing it stayed
## sorted, so a future out-of-order tier would list "Sealed Market" above
## "Thicker Hides" even though it unlocked ten climbs later.
static func ascension_display_state(ascension: int, unlocked: int, tiers: Array) -> Dictionary:
	var state := {
		"label": "Ascension %d" % ascension,
		"down_disabled": ascension <= 0,
		"up_disabled": ascension >= unlocked,
	}
	if ascension <= 0:
		state["text"] = "The base climb." if unlocked == 0 else "The base climb.  (unlocked: %d)" % unlocked
		return state
	var applicable: Array = []
	for t in tiers:
		var tier: Dictionary = t
		if int(tier.get("level", 99)) <= ascension:
			applicable.append(tier)
	applicable.sort_custom(func(a, b) -> bool: return int(a.get("level", 99)) < int(b.get("level", 99)))
	var lines: Array[String] = []
	for tier in applicable:
		lines.append("%s — %s" % [String(tier.get("name", "")), String(tier.get("text", ""))])
	state["text"] = "\n".join(lines)
	return state


func _on_host() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)  # 1 remote client + the host = 2 players
	if err != OK:
		_status.text = "Could not host on port %d (in use?). Error %d." % [PORT, err]
		return
	multiplayer.multiplayer_peer = peer
	var link := _make_link()
	var transport := EnetTransport.new(link, true)
	Session.transport = transport
	Session.host = GameHost.new(transport, 0, 2, false, _ascension, Progress.total_wins())
	Session.client = GameClient.new(transport, multiplayer.get_unique_id())  # = 1
	Session.client.join()  # host joins as Player 1; combat starts when Player 2 arrives
	_goto_combat()


func _on_join() -> void:
	var ip := _ip.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		_status.text = "Could not start client. Error %d." % err
		return
	multiplayer.multiplayer_peer = peer
	var link := _make_link()
	_set_busy("Connecting to %s:%d…" % [ip, PORT])
	multiplayer.connected_to_server.connect(func() -> void:
		var transport := EnetTransport.new(link, false)
		Session.transport = transport
		Session.host = null
		Session.client = GameClient.new(transport, multiplayer.get_unique_id())
		Session.client.join()
		_goto_combat()
	, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(func() -> void:
		link.queue_free()
		multiplayer.multiplayer_peer = null
		_set_busy("", false)
		_status.text = "Connection to %s failed." % ip
	, CONNECT_ONE_SHOT)


func _make_link() -> NetLink:
	# Same node path on every peer so RPCs route: /root/NetLink.
	var link := NetLink.new()
	link.name = "NetLink"
	get_tree().root.add_child(link)
	return link


func _goto_combat() -> void:
	get_tree().change_scene_to_file("res://views/game_3d.tscn")


func _set_busy(msg: String, busy: bool = true) -> void:
	_status.text = msg
	_host_btn.disabled = busy
	_join_btn.disabled = busy

