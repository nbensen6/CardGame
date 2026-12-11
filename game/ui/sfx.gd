## Sound effects (build step 5+). Generates simple placeholder tones in code, so
## the game has audio with NO asset files yet. To use real sounds later, drop an
## `.ogg`/`.wav` into res://audio/ named after the event (e.g. audio/card.ogg) —
## it's picked up automatically, overriding the synthesized tone.
##
## Static + lazy: the first play() spins up a small AudioStreamPlayer pool under
## the scene root, so callers just do `Sfx.play("card")` — no autoload needed.
class_name Sfx
extends RefCounted

const AUDIO_DIR := "res://audio/"
const SAMPLE_RATE := 22050

# event -> {f: base freq, d: seconds, w: "sine"|"square"}
const DEFS := {
	"card": {"f": 620.0, "d": 0.05, "w": "square"},
	"attack": {"f": 240.0, "d": 0.10, "w": "square"},
	"block": {"f": 160.0, "d": 0.12, "w": "sine"},
	"end_turn": {"f": 360.0, "d": 0.10, "w": "sine"},
	"reward": {"f": 720.0, "d": 0.16, "w": "sine"},
	"nail": {"f": 900.0, "d": 0.13, "w": "sine"},
	"slip": {"f": 190.0, "d": 0.14, "w": "square"},
	"win": {"f": 860.0, "d": 0.35, "w": "sine"},
	"lose": {"f": 120.0, "d": 0.45, "w": "sine"},
	# Climb loop — richer .wav versions live in res://audio/ (tools/gen_sfx.gd);
	# these are the code fallbacks if the files are ever missing.
	"lock": {"f": 440.0, "d": 0.09, "w": "square"},
	"climb": {"f": 300.0, "d": 0.08, "w": "square"},
	"reach_sigil": {"f": 780.0, "d": 0.18, "w": "sine"},
	"shake": {"f": 90.0, "d": 0.30, "w": "square"},
	"strike_weakpoint": {"f": 160.0, "d": 0.22, "w": "square"},
}

# Events with no stand-in tone: silent until a file named after them is in
# res://audio/ (e.g. audio/fireball.ogg). A beep would be worse than nothing.
const FILE_ONLY := ["fireball", "fire_hit", "hurt", "roar", "hurt_frog", "hurt_goblin_mech", "card_select", "card_play",
		"stagger", "felled", "click",
		"beast_inhale", "beast_snarl", "beast_guard", "beast_howl", "beast_mend",
		"beast_guard_fall"]

# Per-event loudness, dB (Nick, 2026-12-09: "the roar is too loud").
const VOLUME_DB := {"roar": -14.0, "card_select": -12.0, "card": -9.0, "nail": -9.0, "fire_hit": -4.0, "fireball": -3.0,
		"click": -10.0, "beast_inhale": -8.0, "beast_snarl": -8.0, "beast_guard": -8.0, "beast_guard_fall": -8.0,
		"beast_howl": -10.0, "beast_mend": -8.0}

# The three volume sliders in Settings > Audio (Nick, 2026-12-09).
const GROUPS := ["battle", "card", "menu"]
const GROUP_NAMES := {"battle": "Battle Sounds", "card": "Card Sounds", "menu": "Menus"}
const CARD_EVENTS := ["card", "card_play", "card_select", "nail", "slip"]
const MENU_EVENTS := ["end_turn", "reward", "lock", "win", "lose", "click"]
# What a slider plays when you let go of it, so you hear the new level.
const GROUP_SAMPLE := {"battle": "attack", "card": "card_play", "menu": "end_turn"}

# A card's own effect sounds (the chop on the beast, the climb, the sigil)
# stay quiet just after you play it: one card, one sound (Nick, 2026-12-09:
# "please have one sound for a card being played").
const CARD_EFFECTS := ["attack", "strike_weakpoint", "climb", "reach_sigil", "block"]
const CARD_QUIET_MS := 1500

# The beast's wind-up, one sound per move type (Nick, 2026-12-11: "it makes
# the same roar on every move"). The big meteor slam keeps the roar.
const BEAST_MOVE_SOUND := {
	"attack": "beast_inhale", "leech": "beast_inhale",
	"claw_sweep": "beast_snarl",
	"attack_all": "roar",
	"block": "beast_guard",
	"regen": "beast_mend",
	"enrage": "beast_howl", "frail": "beast_howl", "curse": "beast_howl",
}


## The wind-up sound for a beast move type; anything unlisted roars.
static func beast_move(kind: String) -> String:
	return String(BEAST_MOVE_SOUND.get(kind, "roar"))


static var _players: Array = []
static var _vol := {}
static var _card_ms := -100000
static var _sounds: Dictionary = {}
static var _idx := 0


static func play(event: String) -> void:
	_ensure()
	if _players.is_empty() or not _sounds.has(event):
		return
	var now := Time.get_ticks_msec()
	if event == "card_play":
		_card_ms = now
	elif event in CARD_EFFECTS and now - _card_ms < CARD_QUIET_MS:
		return
	var level := group_volume(group_of(event))
	if level <= 0.001:
		return
	var p: AudioStreamPlayer = _players[_idx]
	_idx = (_idx + 1) % _players.size()
	p.stream = _sounds[event]
	p.volume_db = float(VOLUME_DB.get(event, 0.0)) + linear_to_db(level)
	p.play()


## Play `event` `delay` seconds from now: for a sound that has to land on a
## beat later in an animation (the guard's rocks splashing back down).
static func play_at(event: String, delay: float) -> void:
	if delay <= 0.0:
		play(event)
		return
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		(loop as SceneTree).create_timer(delay).timeout.connect(func() -> void: play(event))


## Which slider an event answers to.
static func group_of(event: String) -> String:
	if event in CARD_EVENTS:
		return "card"
	if event in MENU_EVENTS:
		return "menu"
	return "battle"


## A group's volume, 0..1, as saved in Settings > Audio.
static func group_volume(group: String) -> float:
	if not _vol.has(group):
		_vol[group] = Progress.volume(group)
	return float(_vol[group])


static func set_group_volume(group: String, level: float) -> void:
	_vol[group] = clampf(level, 0.0, 1.0)
	Progress.set_volume(group, float(_vol[group]))


## Whether `event` has a sound to play.
static func has(event: String) -> bool:
	_ensure()
	return _sounds.has(event)


static func _ensure() -> void:
	if not _players.is_empty():
		return
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var root: Window = (loop as SceneTree).root
	if root == null:
		return
	for ev in DEFS:
		_sounds[ev] = _load_or_synth(ev)
	for ev in FILE_ONLY:
		var s := _load_file(ev)
		if s != null:
			_sounds[ev] = s
	for _i in range(4):  # a small pool so quick sounds can overlap
		var pl := AudioStreamPlayer.new()
		root.add_child(pl)
		_players.append(pl)


static func _load_file(event: String) -> AudioStream:
	for ext in [".ogg", ".wav", ".mp3"]:
		var path: String = AUDIO_DIR + event + String(ext)
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Prefer a real file in res://audio/ if present; otherwise synthesize a tone.
static func _load_or_synth(event: String) -> AudioStream:
	var f := _load_file(event)
	if f != null:
		return f
	var d: Dictionary = DEFS[event]
	return _synth(float(d["f"]), float(d["d"]), String(d["w"]))


static func _synth(freq: float, dur: float, wave: String) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := pow(1.0 - float(i) / n, 1.5)  # quick decay
		var s := sin(TAU * freq * t)
		if wave == "square":
			s = 1.0 if s >= 0.0 else -1.0
		data.encode_s16(i * 2, int(clampf(s * env * 0.35, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SAMPLE_RATE
	w.stereo = false
	w.data = data
	return w
