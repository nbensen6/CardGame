## Sound-effect generator (an sfxr/Bfxr-style synthesizer, in code).
##
## Rather than hand-tune a web tool by ear (which I can't hear), this bakes the
## whole game palette to real .wav files in res://audio/ from explicit parameters
## chosen for the "small charming climbers vs. a huge weighty beast" identity.
## The game (ui/sfx.gd) auto-loads res://audio/<event>.wav, so these override the
## code fallback tones the moment they exist.
##
## To regenerate after tweaking a parameter:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path "G:\Co Op Game\game" --script res://tools/gen_sfx.gd
##
## Then open the project once so Godot imports the new .wav files.
##
## Synth features: square/saw/sine/triangle/noise voices, ADSR + sustain punch,
## exponential pitch glide, vibrato, one-pole low/high-pass filters, and two
## composition helpers — `notes` (a sequence, for chimes/arpeggios) and `layers`
## (summed voices, for meaty impacts). All deterministic (seeded noise).
extends SceneTree

const SR := 44100
const OUT_DIR := "res://audio/"


func _init() -> void:
	if not DirAccess.dir_exists_absolute(OUT_DIR):
		DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var defs := _defs()
	# Bake only the named events when given (-- stagger felled): a full run
	# would write .wav twins that shadow the hand-picked .mp3 files.
	var only := OS.get_cmdline_user_args()
	for name in defs:
		if not only.is_empty() and not only.has(String(name)):
			continue
		var samples := _render(defs[name])
		var path := OUT_DIR + String(name) + ".wav"
		_write_wav(path, samples)
		print("  wrote %-18s %5d samples  %.3fs" % [String(name) + ".wav", samples.size(), float(samples.size()) / SR])
	print("\nDone — sounds written to %s" % OUT_DIR)
	quit(0)


# --- The palette ----------------------------------------------------------
# Each event maps to synth parameters. Comments say what the sound "is".
func _defs() -> Dictionary:
	return {
		# A hunter plays a card — a light, papery tap. Quick and unobtrusive.
		"card": {
			"wave": "triangle", "freq": 660.0, "freq_end": 540.0,
			"attack": 0.004, "sustain": 0.010, "decay": 0.055,
			"punch": 0.3, "lp": 4200.0, "gain": 0.55,
		},
		# A hunter strikes the armored hide — a light "tk" that doesn't bite.
		"attack": {
			"wave": "noise", "attack": 0.001, "sustain": 0.010, "decay": 0.060,
			"punch": 0.5, "hp": 900.0, "lp": 3200.0, "gain": 0.60, "seed": 7,
		},
		# Brace / block — a low, woody thud. Reassuring, soft.
		"block": {
			"wave": "sine", "freq": 210.0, "freq_end": 120.0,
			"attack": 0.002, "sustain": 0.020, "decay": 0.110,
			"punch": 0.4, "lp": 1400.0, "gain": 0.75,
		},
		# End of turn — a gentle descending two-tone. Calm hand-off.
		"end_turn": {
			"wave": "sine", "freq": 520.0, "freq_end": 340.0,
			"attack": 0.006, "sustain": 0.030, "decay": 0.090,
			"lp": 3000.0, "gain": 0.6,
		},
		# Card reward — a pleasant rising two-note chime.
		"reward": {"gain": 0.7, "notes": [
			{"f": 659.0, "d": 0.09, "w": "sine"},
			{"f": 988.0, "d": 0.18, "w": "sine"},
		]},
		# Grapple timing SUCCESS — a bright metallic "ting" that jumps up.
		"nail": {"gain": 0.75, "notes": [
			{"f": 1047.0, "d": 0.05, "w": "triangle"},
			{"f": 1568.0, "d": 0.12, "w": "triangle"},
		]},
		# Grapple timing FUMBLE — a deflating downward "womp".
		"slip": {
			"wave": "saw", "freq": 320.0, "freq_end": 110.0,
			"attack": 0.002, "sustain": 0.020, "decay": 0.170,
			"lp": 1600.0, "gain": 0.7,
		},
		# Victory — a small triumphant major arpeggio (C E G C).
		"win": {"gain": 0.85, "notes": [
			{"f": 523.0, "d": 0.11, "w": "triangle"},
			{"f": 659.0, "d": 0.11, "w": "triangle"},
			{"f": 784.0, "d": 0.11, "w": "triangle"},
			{"f": 1047.0, "d": 0.26, "w": "triangle"},
		]},
		# Defeat — a slow descending minor fall.
		"lose": {"gain": 0.8, "notes": [
			{"f": 330.0, "d": 0.16, "w": "sine"},
			{"f": 262.0, "d": 0.18, "w": "sine"},
			{"f": 196.0, "d": 0.34, "w": "sine"},
		]},

		# --- climb loop (new) -------------------------------------------------
		# Gaining a foothold — a short, dry scrape/grip. Filtered noise.
		"climb": {
			"wave": "noise", "attack": 0.002, "sustain": 0.018, "decay": 0.060,
			"punch": 0.4, "hp": 700.0, "lp": 2600.0, "gain": 0.5, "seed": 3,
		},
		# Reaching the weak point — a bright three-note "you made it!" flourish.
		"reach_sigil": {"gain": 0.8, "notes": [
			{"f": 784.0, "d": 0.07, "w": "triangle"},
			{"f": 1047.0, "d": 0.07, "w": "triangle"},
			{"f": 1319.0, "d": 0.18, "w": "triangle"},
		]},
		# The beast bucks (Sweep / attack_all) — a heavy low buckling rumble.
		"shake": {"gain": 0.95, "layers": [
			{"wave": "square", "freq": 92.0, "freq_end": 52.0,
			 "attack": 0.002, "sustain": 0.050, "decay": 0.300, "punch": 0.6, "lp": 420.0},
			{"wave": "noise", "attack": 0.004, "sustain": 0.040, "decay": 0.280,
			 "punch": 0.4, "lp": 520.0, "seed": 11},
		]},
		# A real hit on the weak point — a meaty low thud + a sharp crack transient.
		"strike_weakpoint": {"gain": 1.0, "layers": [
			{"wave": "square", "freq": 180.0, "freq_end": 90.0,
			 "attack": 0.001, "sustain": 0.020, "decay": 0.200, "punch": 0.6, "lp": 900.0},
			{"wave": "noise", "attack": 0.0, "sustain": 0.005, "decay": 0.080,
			 "punch": 0.8, "hp": 1500.0, "seed": 5},
		]},
		# A blow of 20+ knocks the stone beast back — a deep crunch of rock
		# with grit skittering off its hide after it.
		"stagger": {"gain": 1.0, "layers": [
			{"wave": "square", "freq": 120.0, "freq_end": 42.0,
			 "attack": 0.001, "sustain": 0.040, "decay": 0.420, "punch": 0.7, "lp": 480.0},
			{"wave": "noise", "attack": 0.0, "sustain": 0.020, "decay": 0.220,
			 "punch": 0.9, "lp": 1800.0, "seed": 21, "mix": 0.8},
			{"wave": "noise", "attack": 0.010, "sustain": 0.050, "decay": 0.300,
			 "hp": 2200.0, "lp": 6000.0, "seed": 22, "delay": 0.07, "mix": 0.25},
		]},
		# The beast is felled — a long slump of stone, a second slam as the
		# body hits the ground, then lava hissing over it.
		"felled": {"gain": 1.0, "layers": [
			{"wave": "sine", "freq": 80.0, "freq_end": 30.0,
			 "attack": 0.020, "sustain": 0.300, "decay": 1.300, "punch": 0.3, "lp": 300.0},
			{"wave": "noise", "attack": 0.050, "sustain": 0.400, "decay": 1.100,
			 "lp": 350.0, "seed": 31, "mix": 0.9},
			{"wave": "square", "freq": 95.0, "freq_end": 38.0, "delay": 0.55,
			 "attack": 0.001, "sustain": 0.040, "decay": 0.500, "punch": 0.8, "lp": 420.0},
			{"wave": "noise", "delay": 0.55, "attack": 0.0, "sustain": 0.020,
			 "decay": 0.300, "punch": 0.9, "lp": 1600.0, "seed": 32, "mix": 0.7},
			{"wave": "noise", "delay": 0.70, "attack": 0.250, "sustain": 0.300,
			 "decay": 0.900, "hp": 3000.0, "seed": 33, "mix": 0.12},
		]},
		# --- The beast's moves: each its own wind-up (Nick, 2026-12-11) ---
		# Fire breath wind-up — a low throaty growl (Nick, 2026-12-11: "low
		# growls for before the fire ball"), the heat hissing in at its end.
		"beast_inhale": {"gain": 0.95, "room": 0.45, "layers": [
			{"wave": "noise", "attack": 0.250, "sustain": 0.650, "decay": 0.450,
			 "lp": 420.0, "hp": 55.0, "poles": 2, "seed": 53,
			 "am_depth": 0.75, "am_speed": 27.0, "am_jitter": 0.35},
			{"wave": "saw", "freq": 46.0, "freq_end": 57.0, "vib_depth": 3.0, "vib_speed": 4.0,
			 "attack": 0.250, "sustain": 0.650, "decay": 0.450, "lp": 230.0, "poles": 2,
			 "am_depth": 0.6, "am_speed": 27.0, "am_jitter": 0.35, "mix": 0.8},
			{"wave": "noise", "delay": 0.75, "attack": 0.400, "sustain": 0.100, "decay": 0.200,
			 "hp": 1800.0, "lp": 4500.0, "poles": 2, "seed": 54, "mix": 0.12},
		]},
		# Claw sweep — a rattling snarl, then the swish of the claw going by.
		"beast_snarl": {"gain": 0.9, "layers": [
			{"wave": "saw", "freq": 150.0, "freq_end": 95.0, "vib_depth": 28.0, "vib_speed": 31.0,
			 "attack": 0.020, "sustain": 0.250, "decay": 0.220, "punch": 0.3, "lp": 1100.0},
			{"wave": "noise", "attack": 0.020, "sustain": 0.200, "decay": 0.200,
			 "lp": 900.0, "seed": 61, "mix": 0.35},
			{"wave": "noise", "delay": 0.32, "attack": 0.110, "sustain": 0.0, "decay": 0.160,
			 "hp": 1200.0, "lp": 5500.0, "seed": 62, "mix": 0.7},
		]},
		# Block / guard (Nick, 2026-12-11: match the block animation). Lava
		# rocks burst up out of the lava round the jackal (0-0.25 s), rise
		# grinding (0.7 s), then circle it hissing as they cool, dripping.
		# The fall and splash are beast_guard_fall, timed to the turn's end.
		"beast_guard": {"gain": 0.95, "room": 0.4, "layers": [
			{"wave": "noise", "delay": 0.0, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 101, "mix": 1.0},
			{"wave": "sine", "freq": 150.0, "freq_end": 55.0, "delay": 0.0, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.5},
			{"wave": "noise", "delay": 0.04, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 102, "mix": 0.7},
			{"wave": "sine", "freq": 141.0, "freq_end": 55.0, "delay": 0.04, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.35},
			{"wave": "noise", "delay": 0.09, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 103, "mix": 0.85},
			{"wave": "sine", "freq": 132.0, "freq_end": 55.0, "delay": 0.09, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.42},
			{"wave": "noise", "delay": 0.13, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 104, "mix": 0.6},
			{"wave": "sine", "freq": 123.0, "freq_end": 55.0, "delay": 0.13, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.3},
			{"wave": "noise", "delay": 0.17, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 105, "mix": 0.8},
			{"wave": "sine", "freq": 114.0, "freq_end": 55.0, "delay": 0.17, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.4},
			{"wave": "noise", "delay": 0.21, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 106, "mix": 0.65},
			{"wave": "sine", "freq": 105.0, "freq_end": 55.0, "delay": 0.21, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.33},
			{"wave": "noise", "delay": 0.25, "attack": 0.004, "sustain": 0.030, "decay": 0.260,
			 "punch": 0.6, "lp": 950.0, "poles": 2, "seed": 107, "mix": 0.75},
			{"wave": "sine", "freq": 96.0, "freq_end": 55.0, "delay": 0.25, "attack": 0.003,
			 "sustain": 0.020, "decay": 0.150, "mix": 0.38},
			{"wave": "saw", "freq": 38.0, "freq_end": 72.0, "attack": 0.500, "sustain": 0.200,
			 "decay": 0.400, "lp": 260.0, "poles": 2,
			 "am_depth": 0.5, "am_speed": 21.0, "am_jitter": 0.5, "mix": 0.55},
			{"wave": "noise", "attack": 0.450, "sustain": 0.250, "decay": 0.400,
			 "lp": 500.0, "poles": 2, "seed": 111, "mix": 0.5},
			{"wave": "noise", "delay": 0.20, "attack": 0.300, "sustain": 0.500, "decay": 1.000,
			 "hp": 3000.0, "lp": 8000.0, "poles": 2, "seed": 112,
			 "am_depth": 0.55, "am_speed": 17.0, "am_jitter": 0.6, "mix": 0.22},
			{"wave": "noise", "delay": 0.60, "attack": 0.300, "sustain": 1.000, "decay": 0.300,
			 "lp": 320.0, "poles": 2, "seed": 113,
			 "am_depth": 0.6, "am_speed": 1.5, "mix": 0.9},
			{"wave": "sine", "freq": 950.0, "freq_end": 475.0, "delay": 0.55, "attack": 0.002,
			 "sustain": 0.010, "decay": 0.060, "mix": 0.10},
			{"wave": "sine", "freq": 820.0, "freq_end": 410.0, "delay": 0.83, "attack": 0.002,
			 "sustain": 0.010, "decay": 0.060, "mix": 0.10},
			{"wave": "sine", "freq": 1010.0, "freq_end": 505.0, "delay": 1.12, "attack": 0.002,
			 "sustain": 0.010, "decay": 0.060, "mix": 0.10},
			{"wave": "sine", "freq": 880.0, "freq_end": 440.0, "delay": 1.41, "attack": 0.002,
			 "sustain": 0.010, "decay": 0.060, "mix": 0.10},
			{"wave": "sine", "freq": 760.0, "freq_end": 380.0, "delay": 1.66, "attack": 0.002,
			 "sustain": 0.010, "decay": 0.060, "mix": 0.10},
		]},
		# The guard's rocks drop back into the lava: a falling rush, then the
		# plunge and splash (at 0.5 s) and a hiss of steam.
		"beast_guard_fall": {"gain": 0.95, "room": 0.4, "layers": [
			{"wave": "noise", "attack": 0.420, "sustain": 0.0, "decay": 0.080,
			 "hp": 400.0, "lp": 2200.0, "poles": 2, "seed": 121, "mix": 0.8},
			{"wave": "noise", "delay": 0.47, "attack": 0.003, "sustain": 0.040, "decay": 0.380,
			 "punch": 0.7, "lp": 1200.0, "poles": 2, "seed": 122},
			{"wave": "noise", "delay": 0.50, "attack": 0.003, "sustain": 0.030, "decay": 0.330,
			 "punch": 0.7, "lp": 1000.0, "poles": 2, "seed": 123, "mix": 0.8},
			{"wave": "noise", "delay": 0.54, "attack": 0.003, "sustain": 0.030, "decay": 0.300,
			 "punch": 0.6, "lp": 1400.0, "poles": 2, "seed": 124, "mix": 0.6},
			{"wave": "sine", "freq": 120.0, "freq_end": 42.0, "delay": 0.48, "attack": 0.002,
			 "sustain": 0.030, "decay": 0.320, "punch": 0.5, "mix": 0.7},
			{"wave": "noise", "delay": 0.52, "attack": 0.050, "sustain": 0.150, "decay": 0.600,
			 "hp": 2500.0, "lp": 8000.0, "poles": 2, "seed": 125,
			 "am_depth": 0.5, "am_speed": 15.0, "am_jitter": 0.6, "mix": 0.28},
		]},
		# Enrage / curse / weaken — a rising, wavering howl that falls away.
		"beast_howl": {"gain": 0.85, "layers": [
			{"wave": "saw", "freq": 190.0, "freq_end": 320.0, "vib_depth": 7.0, "vib_speed": 6.0,
			 "attack": 0.080, "sustain": 0.250, "decay": 0.050, "lp": 1300.0},
			{"wave": "saw", "freq": 320.0, "freq_end": 170.0, "vib_depth": 9.0, "vib_speed": 6.0,
			 "delay": 0.38, "attack": 0.020, "sustain": 0.200, "decay": 0.450, "lp": 1300.0},
			{"wave": "noise", "attack": 0.080, "sustain": 0.500, "decay": 0.450,
			 "lp": 1200.0, "seed": 81, "mix": 0.25},
		]},
		# Regen — a slow low breath with a lava-bubble glug: the hide mends.
		"beast_mend": {"gain": 0.8, "layers": [
			{"wave": "noise", "attack": 0.250, "sustain": 0.200, "decay": 0.400,
			 "lp": 500.0, "seed": 91},
			{"wave": "sine", "freq": 110.0, "freq_end": 240.0, "delay": 0.15,
			 "attack": 0.005, "sustain": 0.020, "decay": 0.090, "mix": 0.6},
			{"wave": "sine", "freq": 90.0, "freq_end": 200.0, "delay": 0.42,
			 "attack": 0.005, "sustain": 0.020, "decay": 0.110, "mix": 0.5},
		]},
		# A menu button — a small dry tick, like a pebble set on stone.
		"click": {"gain": 0.7, "layers": [
			{"wave": "triangle", "freq": 1250.0, "freq_end": 880.0,
			 "attack": 0.001, "sustain": 0.006, "decay": 0.030, "punch": 0.4},
			{"wave": "noise", "attack": 0.0, "sustain": 0.002, "decay": 0.012,
			 "hp": 3500.0, "seed": 41, "mix": 0.35},
		]},
	}


# --- Synthesis ------------------------------------------------------------

## Dispatch: a note sequence, summed layers, or a single voice — then normalize.
func _render(p: Dictionary) -> PackedFloat32Array:
	var raw: PackedFloat32Array
	if p.has("notes"):
		raw = _render_notes(p["notes"])
	elif p.has("layers"):
		raw = _render_layers(p["layers"])
	else:
		raw = _voice(p)
	if p.has("room"):
		raw = _room(raw, float(p["room"]))
	return _finish(raw, float(p.get("gain", 0.8)))


## A small stone room: a few short, darkened echoes so a sound sits in a
## space instead of in the speaker. `amount` 0..1 is the echoes' level.
func _room(dry: PackedFloat32Array, amount: float) -> PackedFloat32Array:
	var taps := [[0.031, 0.62], [0.047, 0.50], [0.067, 0.41], [0.089, 0.33], [0.113, 0.26]]
	var tail := int(SR * 0.35)
	var out := PackedFloat32Array()
	out.resize(dry.size() + tail)
	out.fill(0.0)
	for i in range(dry.size()):
		out[i] = dry[i]
	var wet := PackedFloat32Array()
	wet.resize(out.size())
	wet.fill(0.0)
	for tap in taps:
		var d := int(SR * float(tap[0]))
		var g := float(tap[1]) * amount
		for i in range(dry.size()):
			wet[i + d] += dry[i] * g
	# second bounce off the first, darker
	var a := _lp_alpha(1800.0)
	var y := 0.0
	for i in range(wet.size()):
		y += a * (wet[i] - y)
		out[i] += y
		if i + int(SR * 0.139) < out.size():
			out[i + int(SR * 0.139)] += y * 0.35
	return out


func _render_notes(notes: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for note_v in notes:
		var note: Dictionary = note_v
		out.append_array(_voice({
			"wave": String(note.get("w", "triangle")),
			"freq": float(note["f"]), "freq_end": float(note.get("f_end", note["f"])),
			"attack": 0.004, "sustain": float(note["d"]) * 0.35,
			"decay": float(note["d"]) * 0.65, "punch": 0.25,
		}))
	return out


func _render_layers(layers: Array) -> PackedFloat32Array:
	var voices: Array = []
	var n := 0
	var starts: Array = []
	for lp_v in layers:
		var v := _voice(lp_v)
		# Optional per layer: "delay" (s) before it starts, "mix" (its level).
		var mix := float((lp_v as Dictionary).get("mix", 1.0))
		for i in range(v.size()):
			v[i] *= mix
		var at := int(SR * float((lp_v as Dictionary).get("delay", 0.0)))
		voices.append(v)
		starts.append(at)
		n = maxi(n, at + v.size())
	var out := PackedFloat32Array()
	out.resize(n)
	out.fill(0.0)
	for k in range(voices.size()):
		var v: PackedFloat32Array = voices[k]
		var at: int = starts[k]
		for i in range(v.size()):
			out[at + i] += v[i]
	return out


## One synth voice -> raw float samples (un-normalized).
func _voice(p: Dictionary) -> PackedFloat32Array:
	var wave := String(p.get("wave", "sine"))
	var f0 := float(p.get("freq", 440.0))
	var f1 := float(p.get("freq_end", f0))
	var atk := float(p.get("attack", 0.005))
	var sus := float(p.get("sustain", 0.05))
	var dec := float(p.get("decay", 0.10))
	var punch := float(p.get("punch", 0.0))
	var duty := float(p.get("duty", 0.5))
	var vib_d := float(p.get("vib_depth", 0.0))
	var vib_s := float(p.get("vib_speed", 0.0))
	var lp := float(p.get("lp", 0.0))
	var hp := float(p.get("hp", 0.0))
	# Two-pole filters (a second pass) roll off harder: less "chip", more air.
	var poles := int(p.get("poles", 1))
	# Tremolo for growls and scrapes: am_speed Hz, am_depth 0..1, and
	# am_jitter wobbles the rate so it pulses like a throat, not a motor.
	var am_d := float(p.get("am_depth", 0.0))
	var am_s := float(p.get("am_speed", 0.0))
	var am_j := float(p.get("am_jitter", 0.0))
	var am_ph := 0.0

	var total := atk + sus + dec
	var n := int(SR * total)
	var out := PackedFloat32Array()
	out.resize(n)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.get("seed", 1))

	var phase := 0.0
	# one-pole low-pass / high-pass state
	var lp_y := 0.0
	var lp_y2 := 0.0
	var lp_a := _lp_alpha(lp)
	var hp_a := _hp_alpha(hp)
	var hp_prev_in := 0.0
	var hp_prev_out := 0.0

	for i in range(n):
		var t := float(i) / SR
		var frac := t / total if total > 0.0 else 0.0
		# exponential pitch glide (musical); linear if either end is non-positive
		var f := f0
		if f0 > 0.0 and f1 > 0.0:
			f = f0 * pow(f1 / f0, frac)
		else:
			f = lerpf(f0, f1, frac)
		if vib_d > 0.0:
			f += vib_d * sin(TAU * vib_s * t)
		phase += f / SR
		var ph: float = phase - floor(phase)

		var s := 0.0
		match wave:
			"sine": s = sin(TAU * ph)
			"square": s = 1.0 if ph < duty else -1.0
			"saw": s = 2.0 * ph - 1.0
			"triangle": s = 4.0 * absf(ph - 0.5) - 1.0
			"noise": s = rng.randf_range(-1.0, 1.0)

		# ADSR envelope with a sustain "punch" that decays across the sustain.
		var env := 0.0
		if t < atk:
			env = t / atk if atk > 0.0 else 1.0
		elif t < atk + sus:
			var sp := (t - atk) / sus if sus > 0.0 else 1.0
			env = 1.0 + punch * (1.0 - sp)
		else:
			var dp := (t - atk - sus) / dec if dec > 0.0 else 1.0
			env = 1.0 - dp
		env = clampf(env, 0.0, 2.0)

		if am_d > 0.0:
			var rate := am_s * (1.0 + am_j * sin(TAU * 1.3 * t) * sin(TAU * 0.71 * t + 1.0))
			am_ph += rate / SR
			env *= 1.0 - am_d * (0.5 + 0.5 * sin(TAU * am_ph))

		var val := s * env

		if lp_a > 0.0:
			lp_y += lp_a * (val - lp_y)
			val = lp_y
			if poles >= 2:
				lp_y2 += lp_a * (val - lp_y2)
				val = lp_y2
		if hp_a > 0.0:
			var hy := hp_a * (hp_prev_out + val - hp_prev_in)
			hp_prev_in = val
			hp_prev_out = hy
			val = hy

		out[i] = val
	return out


func _lp_alpha(cutoff: float) -> float:
	if cutoff <= 0.0:
		return 0.0
	var dt := 1.0 / SR
	var rc := 1.0 / (TAU * cutoff)
	return dt / (rc + dt)


func _hp_alpha(cutoff: float) -> float:
	if cutoff <= 0.0:
		return 0.0
	var dt := 1.0 / SR
	var rc := 1.0 / (TAU * cutoff)
	return rc / (rc + dt)


## Peak-normalize, apply gain, and add a tiny fade-out to kill end clicks.
func _finish(raw: PackedFloat32Array, gain: float) -> PackedFloat32Array:
	var peak := 0.0
	for v in raw:
		peak = maxf(peak, absf(v))
	var scale := (0.95 * gain / peak) if peak > 0.0001 else 0.0
	var n := raw.size()
	var fade := mini(int(SR * 0.003), n)  # ~3ms
	for i in range(n):
		var g := scale
		var tail := n - i
		if tail < fade:
			g *= float(tail) / float(fade)
		raw[i] = clampf(raw[i] * g, -1.0, 1.0)
	return raw


# --- WAV writing (16-bit PCM mono, little-endian RIFF) --------------------

func _write_wav(path: String, samples: PackedFloat32Array) -> void:
	var n := samples.size()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("gen_sfx: cannot open %s" % path)
		return
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + n * 2)          # file size - 8
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)                  # PCM fmt chunk size
	f.store_16(1)                   # audio format = PCM
	f.store_16(1)                   # channels = mono
	f.store_32(SR)                  # sample rate
	f.store_32(SR * 2)              # byte rate (sr * channels * bytes)
	f.store_16(2)                   # block align
	f.store_16(16)                  # bits per sample
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(n * 2)               # data chunk size
	for s in samples:
		var iv := int(round(clampf(s, -1.0, 1.0) * 32767.0))
		if iv < 0:
			iv += 65536             # 16-bit two's complement for store_16
		f.store_16(iv)
	f.close()
