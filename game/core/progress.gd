## Persistent player progress (the only thing that survives a run).
##
## Small enough to be a ConfigFile at user://progress.cfg. Keeps the ascension
## ladder honest: you unlock the next tier by clearing the current one.
class_name Progress
extends RefCounted

const DEFAULT_PATH := "user://progress.cfg"

## Redirectable, exactly like RunSave.path and for exactly the same reason: a
## tool that opens the game must not edit the player's settings as a side effect.
## tools/screenshot.gd used to turn Nick's tips off every time it ran, and it
## would now flip his timing style too — a screenshot is meant to observe the
## game, not change it.
static var path := DEFAULT_PATH


## Point every read and write at a throwaway file. Tools call this first.
static func use_scratch_slot(name: String) -> void:
	path = "user://%s.cfg" % name
const SECTION := "run"

## Highest ascension the player may select (0 = base difficulty).
static func unlocked_ascension() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 0
	return int(cfg.get_value(SECTION, "unlocked_ascension", 0))

## Coach hints already shown to this player. Each fires once, ever — a returning
## player should never be re-taught.
static func hint_seen(id: String) -> bool:
	return id in _seen_hints()

static func mark_hint_seen(id: String) -> void:
	var seen: Array = _seen_hints()
	if id in seen:
		return
	seen.append(id)
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "seen_hints", seen)
	cfg.save(path)

## Tips off entirely (Nick, 2026-08-06). Deliberately separate from seen_hints:
## OFF silences everything including hints you've never been shown, while
## reset_hints only makes already-taught ones eligible again. Turning tips back on
## therefore returns you to exactly where you were, rather than re-teaching you
## the whole game.
static func hints_enabled() -> bool:
	var cfg := ConfigFile.new()
	# OFF by default (Nick, 2026-08-15) — the tips get in the way while the game is
	# still being built. Flip this back when onboarding is the thing being worked on.
	if cfg.load(path) != OK:
		return false
	return bool(cfg.get_value(SECTION, "hints_enabled", false))


static func set_hints_enabled(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "hints_enabled", on)
	cfg.save(path)


## A sound group's volume, 0..1 (Settings > Audio): "battle", "card", "menu".
static func volume(group: String) -> float:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 1.0
	return clampf(float(cfg.get_value(SECTION, "volume_" + group, 1.0)), 0.0, 1.0)


static func set_volume(group: String, level: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "volume_" + group, clampf(level, 0.0, 1.0))
	cfg.save(path)


## Music on/off. Stored beside the tips flag so both survive a run and a restart.
static func music_enabled() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return true
	return bool(cfg.get_value(SECTION, "music_enabled", true))


static func set_music_enabled(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "music_enabled", on)
	cfg.save(path)


## Which face the timing window wears: the sweep bar under the card, or the
## osu-style approach circle out on the beast at the hold you are climbing to.
##
## A setting rather than a replacement because the two cannot be compared any
## way except by playing both, and the bar is the thing Nick already said felt
## good ("grip timing feels nice") — replacing it outright on a hunch would
## throw away the only part of the feel that is known to land (backlog #34).
const TIMING_BAR := "bar"
const TIMING_CIRCLE := "circle"

static func timing_style() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return TIMING_CIRCLE
	var v := String(cfg.get_value(SECTION, "timing_style", TIMING_CIRCLE))
	return v if v in [TIMING_BAR, TIMING_CIRCLE] else TIMING_CIRCLE


static func set_timing_style(style: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "timing_style", style)
	cfg.save(path)


## Keyboard accelerators, remappable from the settings menu.
##
## This array is both the defaults and the order the settings menu lists them in.
## Every action here also has a button on the HUD — CLAUDE.md §5, the keyboard is
## an accelerator and never the only path — so a key bound to something silly can
## never lock a player out of an action, and the mobile target loses nothing.
const KEYBINDS := [
	{"id": "end_turn", "name": "End turn", "default": KEY_SPACE},
	{"id": "swap", "name": "Swap hunter", "default": KEY_TAB},
	{"id": "hunter_1", "name": "Hunter 1", "default": KEY_1},
	{"id": "hunter_2", "name": "Hunter 2", "default": KEY_2},
]


static func keybind(id: String) -> int:
	var stored: Dictionary = _keybinds()
	if stored.has(id):
		return int(stored[id])
	for k in KEYBINDS:
		if String((k as Dictionary)["id"]) == id:
			return int((k as Dictionary)["default"])
	return KEY_NONE


## Bind a key, taking it off whatever else held it. Two actions on one key means
## one of them silently never fires, which reads as a broken game rather than a
## bad binding.
static func set_keybind(id: String, keycode: int) -> void:
	var stored: Dictionary = _keybinds()
	for k in KEYBINDS:
		var other := String((k as Dictionary)["id"])
		if other != id and keybind(other) == keycode:
			stored[other] = KEY_NONE
	stored[id] = keycode
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "keybinds", stored)
	cfg.save(path)


static func reset_keybinds() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "keybinds", {})
	cfg.save(path)


## The in-fight Menu's Camera: Player / Dev toggle (request 2026-09-24-2155).
## First shipped keyed off is_debug_build (Dev by default in a debug build);
## Nick, live, 22:25 EDT, the same night: *"The camera should be locked to
## 3rd person on the character. I still cannot find the toggle."* — a
## default that only locks the camera in a build nobody here ever runs is no
## lock at all. So this now defaults to Player (false) unconditionally, with
## no is_debug_build input: the free camera is opt-in from the Menu, in every
## build, debug included. Combat3D.free_camera_allowed still takes
## is_debug_build as ITS OWN separate input and ANDs it in — a release build
## stays hard-locked out of the free camera regardless of this setting.
##
## Nick, 2026-09-28 (queue: "Dev camera never survives a launch"): he pressed
## F8 once to test it, the flag was saved, and every launch after opened in
## the wide Dev view, so nothing graded on the Player camera matched what he
## saw. Dev is now for THIS launch only: held in memory, never written, and
## a stale "dev_camera_enabled" left in an old config is ignored.
static var _dev_camera_this_launch := false


static func dev_camera_enabled() -> bool:
	return _dev_camera_this_launch


static func set_dev_camera_enabled(on: bool) -> void:
	_dev_camera_this_launch = on


## Which action a key press triggers, or "" for a key that isn't bound.
static func action_for_key(keycode: int) -> String:
	if keycode == KEY_NONE:
		return ""
	for k in KEYBINDS:
		var id := String((k as Dictionary)["id"])
		if keybind(id) == keycode:
			return id
	return ""


static func _keybinds() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	return (cfg.get_value(SECTION, "keybinds", {}) as Dictionary).duplicate()


## Forget every hint — useful for testing, and offered on the menu.
static func reset_hints() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "seen_hints", [])
	cfg.save(path)

static func _seen_hints() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return []
	return (cfg.get_value(SECTION, "seen_hints", []) as Array).duplicate()


## Career total of runs won — the gate backlog #42 hangs a small content
## unlock on (see Content.relic_pool()/reward_pool()'s `wins` param). Separate
## from unlocked_ascension: that one only advances on a NEW hardest tier
## cleared, so a player replaying an already-cleared tier would never
## accumulate anything to gate content on.
static func total_wins() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 0
	return int(cfg.get_value(SECTION, "total_wins", 0))


## Call on a win. Always banks toward the total-wins gate; separately, clearing
## tier N unlocks N+1 (capped at the last tier) if this win reached a new one.
static func record_win(ascension: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep anything else already stored
	cfg.set_value(SECTION, "total_wins", total_wins() + 1)
	var top: int = mini(ascension + 1, Content.max_ascension())
	if top > unlocked_ascension():
		cfg.set_value(SECTION, "unlocked_ascension", top)
	cfg.save(path)


## Every finished run (backlog #65) — win or loss, `Run.history_entry()`'s
## shape verbatim. A loss currently leaves nothing behind but the memory of it;
## this is what lets one be looked back on as data. Stored as a plain array of
## dictionaries the same way `seen_hints` already is, which is what makes it
## additive rather than versioned: an entry an older build wrote simply lacks
## whatever field a later one adds, and a reader that asks for a field with
## `.get()` and a default (as `run_history()` callers should) never sees that
## as a reason to reject the whole file the way an unreadable RunSave would
## (backlog #35's rejection is for a save that can't be understood forward —
## a history entry with a hole in it is still worth keeping).
static func record_run(entry: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	var history: Array = run_history()
	history.append(entry)
	cfg.set_value(SECTION, "run_history", history)
	cfg.save(path)


## Every recorded run, oldest first. [] if none yet or the file can't be read.
static func run_history() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return []
	return (cfg.get_value(SECTION, "run_history", []) as Array).duplicate()


## The last address typed into the menu's Join box, so a friend's address is
## only typed once (Nick, 2026-12-10: getting ready to play with a friend).
static func last_join_address() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return ""
	return String(cfg.get_value(SECTION, "last_join_address", ""))


static func set_last_join_address(address: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "last_join_address", address)
	cfg.save(path)
