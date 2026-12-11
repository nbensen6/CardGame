## Main menu / lobby (CLAUDE.md §7 build step 3B). Picks a networked transport —
## host a game or join one by address — wires up Session, then hands off to the
## combat view. The view itself is transport-agnostic; only this screen knows
## about ENet.
##
## Dressed in the fight HUD's Ember Glass (Nick, 2026-12-10: "getting the main
## menu up to date with the style of the hud"): the arena behind, one glass
## panel, the orange End Turn face on the main button, Barlow throughout.
##
## One machine, two players (how to test locally): launch the game twice — one
## window clicks Host, the other joins 127.0.0.1.
extends Control

const PORT := PortOpener.PORT
## How long Join waits for a host before giving up. ENet's own timeout is
## about half a minute of a frozen-looking menu.
const JOIN_TIMEOUT := 12.0
## The hunters shown on the menu panel (the playable roster).
const FACE := 54.0

@onready var _ip: LineEdit = %IpEdit
@onready var _status: Label = %Status
@onready var _host_btn: Button = %HostBtn
@onready var _join_btn: Button = %JoinBtn
@onready var _host_lan_btn: Button = %HostLanBtn


@onready var _solo_btn: Button = %SoloBtn
@onready var _continue_btn: Button = %ContinueBtn
@onready var _asc_label: Label = %AscLabel
@onready var _asc_text: Label = %AscText
@onready var _asc_down: Button = %AscDown
@onready var _asc_up: Button = %AscUp
@onready var _reset_hints: Button = %ResetHints
@onready var _tips_toggle: Button = %TipsToggle
@onready var _version: Label = %Version

var _joining := false

## Chosen difficulty tier. You may pick anything up to what you've unlocked;
## clearing a tier unlocks the next (see core/progress.gd).
var _ascension := 0


func _ready() -> void:
	Dev.boot()         # `-- borderless foil hand=...`, for looking at rare pulls
	PortOpener.close()   # back from a hosted game: give the router its port back
	Session.reset()
	_dress()
	if Dev.fight != "":
		# `fight=<beast>` skips this whole screen. Deliberately after reset() so
		# it starts from the same clean slate the buttons below do, and DEFERRED
		# because it ends in change_scene_to_file: swapping the scene while this
		# node is still being added throws "Parent node is busy adding/removing
		# children" and leaves you on a half-built menu.
		_straight_into_a_fight.call_deferred(Dev.fight)
		return
	Music.play("menu")
	_check_for_update()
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
	# Every menu button ticks when pressed (sound agent, 2026-12-11).
	for b: BaseButton in [_continue_btn, _solo_btn, _host_btn, _host_lan_btn, _join_btn,
			_asc_down, _asc_up, _tips_toggle, _reset_hints]:
		b.pressed.connect(func() -> void: Sfx.play("click"))
	_continue_btn.pressed.connect(_on_continue)
	_solo_btn.pressed.connect(_on_solo)
	_host_btn.pressed.connect(func() -> void: _online("create"))
	_host_lan_btn.pressed.connect(_on_host)
	_join_btn.pressed.connect(_on_join)


## Continue only appears when there is something to continue, and it says WHICH
## run — "Act 2 · The Frog & The Goblin Engineer" — because the one thing you
## want to know before pressing it is whether it is the run you remember.
func _refresh_continue() -> void:
	var state := continue_button_state(RunSave.summary())
	_continue_btn.visible = state["visible"]
	_continue_btn.text = state["continue_text"]
	_solo_btn.text = state["solo_text"]
	_dress_main_buttons(bool(state["visible"]))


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


## How many reward cards each hunter gets on top of the starter deck in a
## test fight: TEST_EXTRA_MIN to TEST_EXTRA_MAX, rolled each launch.
const TEST_EXTRA_MIN := 4
const TEST_EXTRA_MAX := 5


## Nick, 2026-12-06: "can you make the cards i get when i test the fight random
## pool for the hunter? so i can test more cards". Then 2026-12-11: "make it so
## the randomization of cards does not get rid of any of the starter deck but
## adds a few of the reward pool. maybe 4-5 of random rarity". So each hunter
## keeps the whole starter deck and gets 4-5 different reward cards on top,
## each of a rarity rolled first (common, uncommon or rare, evenly) so a rare
## turns up about as often as a common. The deck is shuffled and a fresh
## opening hand dealt. A new roll every launch; the deck stays for that run.
func _deal_test_decks(r: Run) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in r.combat.players.size():
		var ps: PlayerState = r.combat.players[i]
		var ids := test_fight_extras(ps.character, rng.randi_range(TEST_EXTRA_MIN, TEST_EXTRA_MAX), rng)
		if ids.is_empty():
			continue
		var cards: Array = []
		cards.append_array(ps.hand)
		cards.append_array(ps.draw_pile)
		cards.append_array(ps.discard_pile)
		for id in ids:
			cards.append(Content.make_card(id))
			if i < r.decks.size():
				r.decks[i].append(Content.make_card(id))
		for k in range(cards.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var t: Variant = cards[k]
			cards[k] = cards[j]
			cards[j] = t
		ps.draw_pile = cards
		ps.hand = []
		ps.discard_pile = []
		r.combat._draw(ps, Combat.HAND_SIZE)
		print("DEV test deck %s: starter + %s" % [ps.character, ", ".join(PackedStringArray(ids))])


## `count` different card ids from `character`'s reward pool. Each pick rolls a
## rarity first, evenly among the rarities the pool still has, then a card of
## it. Static so a test can pin it.
static func test_fight_extras(character: String, count: int, rng: RandomNumberGenerator) -> Array:
	var by_rarity := {}
	for id in Content.reward_pool(character, Content.UNLOCKED_ALL):
		var r := Content.card_rarity(String(id))
		if not by_rarity.has(r):
			by_rarity[r] = []
		(by_rarity[r] as Array).append(id)
	var out: Array = []
	while out.size() < count and not by_rarity.is_empty():
		var rarities: Array = by_rarity.keys()
		rarities.sort()
		var r: String = rarities[rng.randi_range(0, rarities.size() - 1)]
		var group: Array = by_rarity[r]
		out.append(group.pop_at(rng.randi_range(0, group.size() - 1)))
		if group.is_empty():
			by_rarity.erase(r)
	return out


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
		_status.text = "Could not host on port %d (is another copy hosting?). Error %d." % [PORT, err]
		return
	# Ask the router to let a friend in. A few seconds of router chatter, so on
	# a thread with the menu still drawing.
	_set_busy("Opening your router for your friend…")
	var th := Thread.new()
	th.start(func() -> Dictionary: return PortOpener.open(PORT))
	while th.is_alive():
		await get_tree().process_frame
	var opened: Dictionary = th.wait_to_finish()
	var inv := PortOpener.invite(opened, PortOpener.lan_address(), PortOpener.tailscale_address())
	if String(inv["copy"]) != "":
		DisplayServer.clipboard_set(String(inv["copy"]))
	Session.invite = String(inv["text"])
	print("HOST port %d  router: %s  invite: %s" % [PORT,
		"opened, public " + String(opened.get("external", "")) if opened.get("ok", false)
			else String(opened.get("error", "")), String(inv["copy"])])
	multiplayer.multiplayer_peer = peer
	var link := _make_link()
	var transport := EnetTransport.new(link, true)
	Session.transport = transport
	Session.host = GameHost.new(transport, 0, 2, false, _ascension, Progress.total_wins())
	Session.client = GameClient.new(transport, multiplayer.get_unique_id())  # = 1
	Session.client.join()  # host joins as Player 1; combat starts when Player 2 arrives
	_goto_combat()


func _on_join() -> void:
	if _joining:
		return
	var ip := _ip.text.strip_edges()
	if ip.is_empty():
		_status.text = "Type the room code your friend got from Create online game."
		return
	Progress.set_last_join_address(ip)
	# A room code goes to the online server; an address (it has dots) is a
	# friend hosting on their own PC.
	if Online.is_room_code(ip):
		_online("join", Online.normalize_code(ip))
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		_status.text = "Could not start the connection. Error %d." % err
		return
	multiplayer.multiplayer_peer = peer
	var link := _make_link()
	_joining = true
	_set_busy("Connecting to %s…" % ip)
	var give_up := func(why: String) -> void:
		if not _joining:
			return
		_joining = false
		link.queue_free()
		multiplayer.multiplayer_peer = null
		_set_busy("", false)
		_status.text = why
	# Only once the host has checked the build does the game join.
	link.hello_answered.connect(func(ok: bool, host_build: String) -> void:
		if not _joining:
			return
		if not ok:
			give_up.call("Your friend is on a different version (theirs: %s, yours: %s). " % [
				host_build, Build.stamp()] + "Both of you need the same download.")
			return
		_joining = false
		var transport := EnetTransport.new(link, false)
		Session.transport = transport
		Session.host = null
		Session.client = GameClient.new(transport, multiplayer.get_unique_id())
		Session.client.join()
		_goto_combat()
	, CONNECT_ONE_SHOT)
	multiplayer.connected_to_server.connect(func() -> void:
		link.say_hello(Build.stamp())
	, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(func() -> void:
		give_up.call("Could not reach %s. Check the address, and that your friend is hosting." % ip)
	, CONNECT_ONE_SHOT)
	get_tree().create_timer(JOIN_TIMEOUT).timeout.connect(func() -> void:
		give_up.call("No answer from %s. Check the address. Over the internet, the host's " % ip
			+ "router may be blocking it: try Tailscale (see the guide)."))


## Ask the server whether a newer version is out (net/updater.gd). If so, an
## orange "Update" button appears at the top of the panel; pressing it
## downloads the new version and restarts the game on it.
func _check_for_update() -> void:
	if Updater.pack_path() == "":
		return                       # the editor, or a copy with nothing to swap
	var up := Updater.new()
	up.name = "Updater"
	add_child(up)
	up.checked.connect(func(yes: bool, stamp: String) -> void:
		if yes:
			_show_update_button(up, stamp))
	up.check()


func _show_update_button(up: Updater, stamp: String) -> void:
	var box := get_node("Panel/Box") as VBoxContainer
	var btn := Button.new()
	btn.name = "UpdateBtn"
	btn.text = "Update to the newest version"
	btn.tooltip_text = "Build " + stamp
	btn.custom_minimum_size = Vector2(0, 54)
	box.add_child(btn)
	box.move_child(btn, box.get_node("Gap").get_index())
	GlassHud.dress_end_turn(btn)
	btn.add_theme_font_size_override("font_size", 17)
	# The online game needs the newest version anyway; say why it matters.
	_status.text = "A new version is out. Online games need it."
	btn.pressed.connect(func() -> void:
		btn.disabled = true
		_set_busy("Downloading the update…")
		up.install())
	up.progress.connect(func(f: float) -> void:
		btn.text = "Downloading… %d%%" % int(round(f * 100.0)) if f < 1.0 else "Restarting…")
	up.failed.connect(func(why: String) -> void:
		btn.disabled = false
		btn.text = "Update to the newest version"
		_set_busy("", false)
		_status.text = why)


## Create or join a room on the online server (net/online.gd). Both players are
## clients of it; the server runs the room's GameHost.
func _online(action: String, code: String = "") -> void:
	if _joining:
		return
	var url := Online.server_url()
	var peer := Online.client_peer()
	var err := peer.create_client(url)
	if err != OK:
		_status.text = "Could not start the connection. Error %d." % err
		return
	multiplayer.multiplayer_peer = peer
	var link := _make_link()
	# Lambdas below reach the link through this, not by capturing it: a captured
	# node that has been freed makes Godot complain on every late callback.
	var ctx := {"link": link}
	_joining = true
	_set_busy("Connecting to the game server…")
	print("ONLINE %s %s via %s" % [action, code, url])
	var give_up := func(why: String) -> void:
		var l: Variant = ctx["link"]
		if not _joining or not is_instance_valid(l):
			return
		_joining = false
		(l as Node).queue_free()
		multiplayer.multiplayer_peer = null
		_set_busy("", false)
		_status.text = why
	link.room_answered.connect(func(ok: bool, got: String, why: String) -> void:
		if not _joining:
			return
		if not ok:
			give_up.call(why)
			return
		_joining = false
		var transport := EnetTransport.new(ctx["link"], false)
		Session.transport = transport
		Session.host = null
		Session.room = got
		Session.client = GameClient.new(transport, multiplayer.get_unique_id())
		if action == "create":
			DisplayServer.clipboard_set(got)
			Session.invite = "Room code:  %s\nIt is copied. Your friend types it into Join." % got
		print("ONLINE in room %s as peer %d" % [got, multiplayer.get_unique_id()])
		Session.client.join()
		_goto_combat()
	, CONNECT_ONE_SHOT)
	link.hello_answered.connect(func(ok: bool, server_build: String) -> void:
		if not _joining:
			return
		if not ok:
			give_up.call("The game server runs a different version (%s, yours: %s). " % [
				server_build, Build.stamp()] + "Get the newest download.")
			return
		_status.text = "Creating a game…" if action == "create" else "Joining %s…" % code
		(ctx["link"] as NetLink).request_room(action, code, {"ascension": _ascension, "wins": Progress.total_wins()})
	, CONNECT_ONE_SHOT)
	multiplayer.connected_to_server.connect(func() -> void:
		if is_instance_valid(ctx["link"]):
			(ctx["link"] as NetLink).say_hello(Build.stamp())
	, CONNECT_ONE_SHOT)
	# A server just woken or just updated refuses for a few seconds while it
	# starts; try again a few times before giving up.
	ctx["tries"] = 0
	ctx["fail"] = func() -> void:
		if not _joining:
			return
		if int(ctx["tries"]) < 5:
			ctx["tries"] = int(ctx["tries"]) + 1
			_status.text = "Waking the game server…"
			await get_tree().create_timer(2.0).timeout
			if not _joining:
				return
			var again := Online.client_peer()
			if again.create_client(url) == OK:
				multiplayer.multiplayer_peer = again
				multiplayer.connection_failed.connect(ctx["fail"], CONNECT_ONE_SHOT)
				return
		give_up.call("Could not reach the game server. Check your internet and try again.")
	multiplayer.connection_failed.connect(ctx["fail"], CONNECT_ONE_SHOT)
	# Longer than a direct join: a server that has been asleep takes a few
	# seconds to wake.
	get_tree().create_timer(JOIN_TIMEOUT * 2.0).timeout.connect(func() -> void:
		give_up.call("The game server did not answer. Try again in a minute."))


func _make_link() -> NetLink:
	# Same node path on every peer so RPCs route: /root/NetLink.
	var old := get_tree().root.get_node_or_null("NetLink")
	if old != null:
		old.name = "NetLinkOld"
		old.queue_free()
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
	_host_lan_btn.disabled = busy
	_solo_btn.disabled = busy


# --- the look ----------------------------------------------------------------

## Dress the scene's plain controls in the HUD's glass (GlassHud), so the menu
## and the fight read as one game.
func _dress() -> void:
	var shade := get_node("Shade") as TextureRect
	shade.texture = _shade_texture()
	var panel := get_node("Panel") as PanelContainer
	panel.add_theme_stylebox_override("panel", GlassHud.glass_style(18, 28, 24))
	GlassHud.add_blur(panel, 18)
	var box := get_node("Panel/Box") as VBoxContainer
	var title := box.get_node("Title") as Label
	_font(title, 40, GlassHud.EMBER_TEXT, 700, 3)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.12, 0.45))
	title.add_theme_constant_override("shadow_outline_size", 10)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 0)
	_font(box.get_node("Subtitle") as Label, 14, Color(1, 1, 1, 0.72), 500)
	_font(box.get_node("FriendHead") as Label, 12, Color(1, 1, 1, 0.55), 600, 2)
	_font(_asc_label, 15, GlassHud.TEXT, 600)
	_font(_asc_text, 12, Color(1, 1, 1, 0.6), 500)
	_font(_status, 13, Color(1, 1, 1, 0.8), 500)
	_font(_version, 12, Color(1, 1, 1, 0.45), 500)
	_version.text = "build %s" % Build.stamp()
	(box.get_node("FriendHead") as Label).add_theme_constant_override("line_spacing", 0)
	var heads := box.get_node("Heroes") as HBoxContainer
	for c in Content.playable_characters():
		var id := String((c as Dictionary).get("id", ""))
		var icon := Content.character_hud_icon(id)
		var path := icon if icon != "" else Content.character_portrait(id)
		if not ResourceLoader.exists(path):
			continue
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tile := GlassHud.face_tile(load(path), FACE, 12, true, 1.0 if icon != "" else 1.8)
		tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(tile)
		var name_l := GlassHud.label(String((c as Dictionary).get("name", id)), 12,
			Color(1, 1, 1, 0.75), 500)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(name_l)
		heads.add_child(col)
	for b: Button in [_host_btn, _join_btn, _asc_down, _asc_up]:
		GlassHud.dress_glass_button(b, 12, 10.0, 0.0)
		b.add_theme_font_override("font", GlassHud.font(600))
		b.add_theme_font_size_override("font_size", 15)
	for b: Button in [_tips_toggle, _reset_hints, _host_lan_btn]:
		b.add_theme_font_override("font", GlassHud.font(500))
		b.add_theme_font_size_override("font_size", 13)
		for k in ["font_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color(1, 1, 1, 0.55))
		b.add_theme_color_override("font_hover_color", GlassHud.EMBER_TEXT)
	_ip.text = Progress.last_join_address()
	_ip.add_theme_stylebox_override("normal", GlassHud.glass_style(12, 14, 0))
	var focus := GlassHud.glass_style(12, 14, 0)
	focus.border_color = Color(GlassHud.EMBER_TEXT, 0.8)
	_ip.add_theme_stylebox_override("focus", focus)
	_ip.add_theme_font_override("font", GlassHud.font(500))
	_ip.add_theme_font_size_override("font_size", 15)
	_ip.add_theme_color_override("font_color", GlassHud.TEXT)
	_ip.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
	_ip.text_submitted.connect(func(_t: String) -> void: _on_join())
	_dress_main_buttons(false)


## The orange face goes on whichever button starts play: Continue when there
## is a run to continue, else Solo.
func _dress_main_buttons(has_save: bool) -> void:
	var main := _continue_btn if has_save else _solo_btn
	var other := _solo_btn if has_save else _continue_btn
	GlassHud.dress_end_turn(main)
	main.custom_minimum_size = Vector2(0, 54)
	for b: Button in [main, other]:
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # never widen the panel
	main.add_theme_font_size_override("font_size", 18)
	# Hidden, not freed: the face's resize hook stays connected to its button.
	var on := main.get_node_or_null("EmberFace") as Control
	if on != null:
		on.visible = true
	var face := other.get_node_or_null("EmberFace") as Control
	if face != null:
		face.visible = false
	GlassHud.dress_glass_button(other, 12, 10.0, 0.0)
	other.add_theme_font_override("font", GlassHud.font(600))
	other.add_theme_font_size_override("font_size", 15)
	other.custom_minimum_size = Vector2(0, 46)


func _font(l: Label, size: int, color: Color, weight: int = 400, spacing: int = 0) -> void:
	l.add_theme_font_override("font", GlassHud.font(weight, false, spacing))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)


## Dark on the left behind the panel, clear on the right where the jackal
## stands, and a little darker along the bottom.
static func _shade_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.05, 0.02, 0.03, 0.72), Color(0.05, 0.02, 0.03, 0.25),
		Color(0.05, 0.02, 0.03, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 4
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(1, 0)
	return t
