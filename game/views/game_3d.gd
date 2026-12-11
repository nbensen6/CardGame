## The run in 3D — one router that keeps the right client on screen.
##
## The two 3D scenes were each proven on their own; this is what makes them a
## loop. It watches the authoritative `phase` and swaps the client that owns it:
##
##   map    -> views/overworld_3d.tscn   (walk the region to choose your route)
##   combat -> views/combat_3d.tscn      (climb the beast, play cards)
##   reward -> views/location_3d.tscn    (standing over what you just felled)
##   select, event, campfire, shop, won, lost -> the same scene
##
## The table is the whole contract: every phase /core can report has a 3D screen,
## so there is no 2D fallback any more. A phase this table doesn't know is a bug
## in one of the two, not a case to paper over — it holds the current screen and
## shouts, rather than swapping to something arbitrary mid-run.
##
## Every child scene already builds itself from the snapshot on `_ready`, so a
## swap needs no handover — the router owns nothing but which scene is current.
extends Node

const SCENES := {
	"select": "res://views/location_3d.tscn",
	"map": "res://views/overworld_3d.tscn",
	"combat": "res://views/combat_3d.tscn",
	"reward": "res://views/location_3d.tscn",
	"event": "res://views/location_3d.tscn",
	"campfire": "res://views/location_3d.tscn",
	"shop": "res://views/location_3d.tscn",
	"won": "res://views/location_3d.tscn",
	"lost": "res://views/location_3d.tscn",
}

const MUSIC_COMBAT := "combat"
const MUSIC_AMBIENT := "menu"

var _client: GameClient
var _current := ""   # the scene path on screen, so identical phases don't churn
var _view: Node
var _dying := false      # the fight view is playing the beast's death; hold it
var _death_done := false # ...and has played it: the next _sync swaps


func _ready() -> void:
	Screen.fit(self)   # a phone gets a physically larger interface
	_client = Session.client
	if _client == null:
		return
	_client.state_updated.connect(func(_s: Dictionary, _p: Dictionary) -> void: _sync())
	if Session.transport != null:
		Session.transport.server_lost.connect(_on_host_lost)
	_sync()


func _sync() -> void:
	_show_paused(bool(_client.shared.get("paused", false)) and (Session.host != null or Session.room != ""))
	var phase := String(_client.shared.get("phase", ""))
	if phase.is_empty():
		return
	Music.play(music_for_phase(phase))
	if not SCENES.has(phase):
		push_error("game_3d: no 3D client for phase '%s' — staying on %s" % [phase, _current])
		return
	var want: String = String(SCENES[phase])
	if want == _current or _dying:
		return
	if holds_for_death(_current, phase) and not _death_done \
			and _view != null and _view.has_method("play_death"):
		var hold := float(_view.call("play_death"))
		if hold > 0.0:
			_dying = true
			# real seconds: the death's own slow motion must not stretch the hold
			await get_tree().create_timer(hold, true, false, true).timeout
			_dying = false
			_death_done = true
			_sync()
			return
	_death_done = false
	_current = want
	if _view != null:
		# drop it out of the tree NOW, not at the end of the frame — otherwise
		# both clients render, and both react to the same snapshot, for a frame
		remove_child(_view)
		_view.queue_free()
	var scene: PackedScene = load(want)
	if scene == null:
		push_error("game_3d: could not load %s" % want)
		return
	_view = scene.instantiate()
	add_child(_view)


## Whether leaving `from` for `phase` means the beast just fell, so the fight
## stays on screen long enough to show it (combat_3d.play_death).
static func holds_for_death(from: String, phase: String) -> bool:
	return from == String(SCENES["combat"]) and phase in ["reward", "won"]


## Which track a phase's screen should be playing. Only two tracks exist
## (menu.ogg, combat.ogg — see ui/music.gd), so every phase reduces to one of
## the two rather than needing an entry per phase the way SCENES does.
static func music_for_phase(phase: String) -> String:
	return MUSIC_COMBAT if phase == "combat" else MUSIC_AMBIENT


# --- the connection (Nick, 2026-12-10: playing with a friend) ---------------

var _notice: CanvasLayer


## The friend's side: the host closed the game or the line dropped. Nothing
## more will arrive, so say so and offer the way out.
func _on_host_lost() -> void:
	if Session.room != "":
		_notice_show("Lost the connection to the game server. Join again with code %s to pick the run back up." % Session.room)
	else:
		_notice_show("Lost the connection to the host's game.")


## The host's side: the friend dropped mid-run. The host pauses the run and
## keeps the seat; the friend gets it back by joining the same address.
func _show_paused(on: bool) -> void:
	if on:
		_notice_show("Your friend dropped out. The run waits: they can join again with %s." % (
			"the code " + Session.room if Session.room != "" else "the same address"))
	elif _notice != null and (Session.host != null or Session.room != ""):
		_notice.queue_free()
		_notice = null


func _notice_show(text: String) -> void:
	if _notice != null:
		(_notice.find_child("Text", true, false) as Label).text = text
		return
	_notice = CanvasLayer.new()
	_notice.layer = 50
	add_child(_notice)
	var p := GlassHud.glass(16, 24, 16)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -280
	p.offset_right = 280
	p.offset_top = 120
	_notice.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	p.add_child(col)
	var l := GlassHud.label(text, 16, GlassHud.TEXT, 600)
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(500, 0)
	col.add_child(l)
	var b := Button.new()
	b.text = "Back to the menu"
	b.custom_minimum_size = Vector2(220, 44)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	GlassHud.dress_glass_button(b, 12, 10.0, 0.0)
	b.pressed.connect(_back_to_menu)
	col.add_child(b)


func _back_to_menu() -> void:
	multiplayer.multiplayer_peer = null
	var link := get_tree().root.get_node_or_null("NetLink")
	if link != null:
		link.queue_free()
	PortOpener.close()
	Session.reset()
	get_tree().change_scene_to_file("res://views/menu.tscn")
