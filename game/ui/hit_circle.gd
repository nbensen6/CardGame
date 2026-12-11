## An osu-style approach circle, drawn at the hold you are climbing to.
##
## Nick, 2026-08-22: "change the timing mechanic to mimicc osu so something pops
## up and you do a quick osu like timing thing". The sweep bar asks WHEN. This
## asks when AND where in one gesture, because it appears on the beast at the
## hold you are reaching for rather than in a strip under the card — so your eyes
## are on the climb instead of on the HUD while the most tense moment resolves.
##
## The rules half already exists (Combat.TIMING_PERFECT / GOOD / MISS, backlog
## #33), so this is purely a second FACE over the same grading. It emits the same
## `resolved(quality)` the card face does and nothing downstream can tell them
## apart. Both are kept and switchable, because which one feels better is a
## question only playing can answer (backlog #34).
class_name HitCircle
extends Control

## Same contract as CardView.timing_resolved.
signal resolved(quality: int)

## Fired as each note in a chain lands, so the view can react per hit rather
## than only at the end. `index` is 0-based, `quality` grades that note alone.
signal note_hit(index: int, quality: int)

## Seconds for the ring to close on the target.
##
## 1.15 was a countdown and read as waiting. 0.58 was a beat but left no room to
## aim, especially once a chain asks you to read the next note while hitting this
## one. 0.80 is the settle (Nick, 2026-08-25: "add a little bit more timing for
## it") — still a beat, with time to look ahead.
## 0.62 (Nick, 2026-12-10: "the timing is too easy ... make it harder").
const APPROACH_SECONDS := 0.62
## How far past the target the ring may travel before the window closes, as a
## fraction of the approach. A late tap has to be possible or the whole thing is
## a coin flip on latency.
const OVERRUN := 0.30
## Hit windows, in SECONDS, and deliberately not a fraction of the approach.
##
## osu keeps these separate for a reason: approach rate says how long you SEE a
## note, overall difficulty says how close to the beat you must be. Ours were a
## fraction of the approach, so shortening the approach for a stream silently
## shrank the window too — and after a hit the next note could not be struck at
## all for 200ms, however dead-centre the cursor was (Nick, 2026-08-25:
## "sometimes im clicking in the circle but it says miss"). Absolute windows mean
## a quick note and a slow one are equally fair to hit.
## 70/185ms was too easy (Nick, 2026-12-10); 45/120ms is a real beat.
const PERFECT_WINDOW := 0.045
const GOOD_WINDOW := 0.120
## How long a note in a stream is visible for, after the first one. The first
## gets the full approach so you can read the pattern; the rest come at tempo.
## 0.34 with a 185ms window means the next note is hittable 155ms after the last
## one landed — fast enough to tap through, slow enough to be a beat.
const STREAM_BEAT := 0.28
## A click must land within this of the live note to count. Farther away it is
## ignored ENTIRELY rather than judged — clicking the circle you are looking at
## while an earlier one is still live used to grade that earlier one, early, and
## report a miss you did not make.
const HIT_RADIUS := 58.0

const TARGET_RADIUS := 40.0
const START_SCALE := 2.9      # ring radius at the start, in target radii
## Seconds of fade-in as the note appears. osu never pops a circle in at full
## opacity; the fade is what tells you a new one has started.
const FADE_IN := 0.11
## Dimmest a note is drawn while it is still too early to hit.
##
## It used to be drawn SOLID from 110ms and stay solid for the rest of its life,
## while only 39% of that life could actually be struck — so it looked clickable
## for half a second before it was, and clicking it then was a miss you had every
## reason to think was a hit (Nick, 2026-08-25: "im clicking directly on the
## circles and it says miss"). Now solid means hittable.
const EARLY_ALPHA := 0.34
## How much of the NEXT note is already on screen while you are hitting this one.
## osu never shows you one circle at a time — the pattern is legible several
## notes ahead, and reading ahead is most of the skill. Without this a chain is
## just the same prompt three times (Nick, 2026-08-25: "it should be a fluid
## function mimicing how osu has multiple clicks for timing not just one").
const LOOKAHEAD_ALPHA := 0.34
## ...but never dimmer than this, or the fourth step of a dear card is a ring
## nobody can count (grader, 2026-09-29: "the fourth step is missing").
const LOOKAHEAD_FLOOR := 0.24
## The least a note's dark disc ever fades to, so its rim and number have a ground.
const NOTE_DISC_MIN := 0.7
## Seconds of head start the next note's approach ring gets, so it is already
## closing when the current one resolves. Over half the approach, so the first
## note gives you time to read the pattern and the rest come in quick succession
## — a stream, not three separate reaction tests (Nick, 2026-08-25).
const CHAIN_OVERLAP := 0.44
## A slider: press on the beat, then HOLD while the follower runs the path.
## Seconds for it to travel the whole chain.
const SLIDE_SECONDS := 0.70
## Let go after this much of the path and it still counts, downgraded. Releasing
## a hair early is a slip; releasing at the start is not doing it at all.
const SLIDE_RESCUE := 0.85

## Slider ticks, as a fraction of the path. osu dots the body at regular
## intervals; passing one is a beat you can hear yourself keeping, and it turns a
## hold from "wait" into "travel".
const TICK_STEP := 0.2
## The follow circle: osu draws a ring around the ball WHILE you hold it, and
## drops it the instant you let go. It is the clearest "you still have this"
## signal in the game.
const FOLLOW_SCALE := 1.55
## A drag, not a hold: stray this far from the ball while it runs and you have
## let go of it. Generous -- the ball is a thumb's width, and a thumb is not a
## cursor -- but far enough that pressing and then parking does not pass
## (Nick, 2026-09-29: "add a mechanic of click and drag").
const DRAG_RADIUS := TARGET_RADIUS * FOLLOW_SCALE * 1.15
## How many notes past the live one are drawn (Nick, 2026-12-11: "so that you
## don't see the full event only the next 1-2 as they come"). The rest of the
## chain appears one step at a time as you play it. A drag ahead counts as one.
const LOOKAHEAD_STEPS := 1
## A reverse drag (Nick, 2026-12-11: "draw a line and then go backwards"): the
## ball runs to the end of the road, turns at the arrow and runs back to the
## head. Each pass takes REVERSE_PASS of SLIDE_SECONDS, so the whole hold is
## a little longer than a plain drag, not twice as long.
const REVERSE_PASS := 0.75

## The HUD's own palette (GlassHud), so the notes read as part of the HUD
## rather than a pasted-on minigame (Nick, 2026-12-10: "update the hud to timing").
const GOLD := GlassHud.EMBER_TEXT
const RING := GlassHud.TEXT
const CORE := GlassHud.CALM_TEXT
const MISS := GlassHud.INTENT_TEXT
const DISC := Color(22.0 / 255.0, 14.0 / 255.0, 18.0 / 255.0, 0.82)

var zone_bonus := 0.0         # relic widening, same units the card face uses

var _live := false
var _t := 0.0                 # seconds since this window opened
var _hits_needed := 1
var _hits_done := 0
var _worst := Combat.TIMING_PERFECT
var _flash := 0.0
var _burst_grade := -1        # judgement being popped, osu's 300 / 100 / X
var _burst_note := 0          # which note it belongs to, so it follows the camera
var _burst_dropped := false   # this MISS/downgrade came from letting go a slider hold, not a mistimed tap -- _offset()'s early/late sign is stale for it
var _combo := 0               # notes landed in a row, reset by a miss
var _approach := APPROACH_SECONDS   # this note's own approach length
var _slider := false          # this window ends in a drag rather than a last tap
var _drag_from := -1          # note index the drag starts at; the notes before it are taps
var _drag_to := -1            # one past the drag's last path point; the notes from here on are taps again
var _holding := false         # the press has landed and the follower is running
var _slide := 0.0             # 0..1 of the whole hold (a reverse drag's two passes included)
var _reverse := false         # this drag runs to the end and back (REVERSE_PASS)
var _press_quality := Combat.TIMING_PERFECT
var _slider_note_hit := false # note_hit already told a slider's one note its press quality; _finish() must not report it again with a conflicting one if the hold later breaks
var _cam: Camera3D
var _notes: PackedVector3Array = PackedVector3Array()   # one world point per hit
## Screen points instead of world points, for a pattern pinned beside the card
## you tapped. A world point drifts every time the camera eases, which is how a
## stream that opened on the card ended up under the grip banner.
var _flat: PackedVector2Array = PackedVector2Array()
var _at := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Full-rect and STOP while live, so the tap lands here rather than on a card
	# behind it or the camera drag underneath. Ignored when idle so it never eats
	# an ordinary click.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)


## Open a chain of timing windows. `points` is one world position per hit — a
## climb card's three windows are three places up the beast, so the chain reads
## as the climb it is rather than as the same prompt three times.
## `slider` makes the whole window one held note travelling the path, instead of
## a tap at each point.
func begin(bonus: float, cam: Camera3D, points: PackedVector3Array,
		slider: bool = false, drag_from: int = -1) -> void:
	if _live or points.is_empty():
		return
	_flat = PackedVector2Array()
	_reverse = false
	_open(bonus, cam, points, 0 if slider else drag_from)


## The same window, drawn at fixed SCREEN points: taps at `points[0..drag_from)`,
## then a drag along the next `drag_len` points (all the rest when -1), then
## taps again. `drag_from` -1 is taps only. The drag can sit anywhere in the
## chain (Nick, 2026-09-29: "randomize the order for drag").
func begin_flat(bonus: float, points: PackedVector2Array, drag_from: int = -1,
		drag_len: int = -1, reverse: bool = false) -> void:
	if _live or points.is_empty():
		return
	_flat = points
	_reverse = reverse
	var dummy := PackedVector3Array()
	dummy.resize(points.size())
	_open(bonus, null, dummy, drag_from, drag_len)


## A drag needs a path: at least two points from where it starts.
func _open(bonus: float, cam: Camera3D, points: PackedVector3Array, drag_from: int,
		drag_len: int = -1) -> void:
	_live = true
	_drag_to = points.size() if drag_len < 0 else mini(drag_from + drag_len, points.size())
	_drag_from = drag_from if drag_from >= 0 and _drag_to - drag_from >= 2 else -1
	if _drag_from < 0:
		_drag_to = -1
	_slider = _drag_from >= 0
	_holding = false
	_slide = 0.0
	_press_quality = Combat.TIMING_PERFECT
	_slider_note_hit = false
	_burst_dropped = false
	_notes = points
	# Every note is one thing to hit, except the drag's path: its head is the
	# press, and the points after it are the road, not more taps.
	_hits_needed = points.size() - (_drag_to - _drag_from - 1 if _slider else 0)
	_hits_done = 0
	_worst = Combat.TIMING_PERFECT
	_approach = APPROACH_SECONDS
	_t = 0.0
	_flash = 0.0
	zone_bonus = bonus
	_cam = cam
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	queue_redraw()


func is_live() -> bool:
	return _live


## The taps before it are done and the next thing is the drag.
func _in_drag() -> bool:
	return _slider and _hits_done >= _drag_from and _hits_done < _drag_to


## The number printed on note `i`: the drag's road points are not notes, so
## the taps after a drag carry on counting from the drag's head.
func _label(i: int) -> int:
	if _slider and i >= _drag_to:
		return i + 1 - (_drag_to - _drag_from - 1)
	return i + 1


## How bright a note `depth` steps ahead of the live one draws. Counted in
## steps, not note indices: a drag's road points are not steps.
func _lookahead(depth: int) -> float:
	return maxf(LOOKAHEAD_ALPHA * pow(0.62, depth - 1), LOOKAHEAD_FLOOR)


## How long a whole hold takes: one pass, or two shorter ones for a reverse.
static func hold_seconds(reverse: bool) -> float:
	return SLIDE_SECONDS * (2.0 * REVERSE_PASS if reverse else 1.0)


## Where along the road (0 head .. 1 tail) the ball is, `slide` of the way
## through the hold: out and back for a reverse drag.
static func ball_t(slide: float, reverse: bool) -> float:
	if not reverse:
		return clampf(slide, 0.0, 1.0)
	var u := clampf(slide, 0.0, 1.0) * 2.0
	return u if u <= 1.0 else 2.0 - u


## The drag's road as screen points, head to tail.
func _drag_path() -> PackedVector2Array:
	if not _slider:
		return PackedVector2Array()
	return _screen_path(_drag_from, _drag_to)


## Rode the drag to its end (or let go past the rescue mark, `quality`
## already downgraded). The chain is done if nothing follows it; otherwise
## the taps after the drag come on at stream tempo.
func _drag_done(quality: int) -> void:
	_holding = false
	_worst = mini(_worst, quality)
	_hits_done = _drag_to
	_slider_note_hit = false
	if _hits_done >= _notes.size():
		_finish(_worst)
		return
	_burst_note = _drag_to - 1
	_burst_grade = quality
	_flash = 1.0
	_approach = STREAM_BEAT
	_t = 0.0



func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 4.0)
	if _live and _holding:
		_slide += delta / hold_seconds(_reverse)
		if _slide >= 1.0:
			_drag_done(_press_quality)   # held it all the way
		queue_redraw()
		return
	if _live:
		_t += delta
		# Same boundary _fire() judges a tap against, plus the 0.08s grace below --
		# otherwise a relic/enchant zone_bonus (Wide alone is 0.30) widens what a
		# tap grades but not when the window gives up on one ever arriving, and an
		# on-time-per-the-rules late tap lands on a control this already killed.
		if _t > _approach + GOOD_WINDOW + zone_bonus * 0.35 + 0.08:
			_finish(Combat.TIMING_MISS)   # the window closed with no tap
			return
	elif _flash <= 0.0:
		visible = false
		set_process(false)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _live and _holding and event is InputEventMouseMotion:
		# The drag: keep the pointer on the ball. Wander off it and you have let
		# go, exactly as if you had lifted your finger.
		var path := _drag_path()
		if path.size() > 1 and (event as InputEventMouseMotion).position.distance_to(
				_path_point(path, ball_t(_slide, _reverse))) > DRAG_RADIUS:
			accept_event()
			_release()
		return
	if not _live or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		# Position first. A click that is not on the live note is not a mistake,
		# it is aimed at something else — ignore it rather than judging the note
		# you were not clicking. A note the camera cannot see has no on-screen
		# position to click AT ALL, so it is even less legitimate to resolve on
		# a stray tap than a visible note is — never fold "can't check position"
		# into "skip the check" (backlog #86 duty 2, fixing the gap duty 3 proved
		# in _test_backlog86_hit_circle_gui_input_skips_the_position_gate_when_the_note_is_behind_camera).
		if _hits_done < _notes.size() and not _visible_note(_hits_done):
			return
		if _hits_done < _notes.size() \
				and mb.position.distance_to(_screen(_hits_done)) > HIT_RADIUS:
			return
		accept_event()
		_fire()
		return
	accept_event()
	_release()


func _release() -> void:
	if _holding:
		# Let go. Near the end is a slip and still pays something; letting go at
		# the start means you did not hold it at all. Either way the press was
		# fine and the SIGN _offset() would show is stale (frozen the instant the
		# hold began) -- mark it `dropped` so the burst says what actually
		# happened instead of inheriting a timing verdict from the press.
		if _slide < SLIDE_RESCUE:
			_finish(Combat.TIMING_MISS, true, true)
		elif _drag_to < _notes.size():
			_drag_done(mini(_press_quality, Combat.TIMING_GOOD))   # taps still to come
		else:
			_finish(mini(_press_quality, Combat.TIMING_GOOD), false, true)


## Seconds from the beat. Negative before the ring lands, positive after; the
## sign is only for drawing, since early and late are punished identically.
func _offset() -> float:
	return _t - _approach


## How far the approach ring has closed, 0..1. Separate from _offset now that
## the window no longer scales with the approach.
func _closed() -> float:
	return clampf(_t / maxf(_approach * (1.0 + OVERRUN), 0.001), 0.0, 1.0)


## One tap. Mirrors CardView._fire exactly, including that a chain's quality is
## its WORST window rather than its last: a shaky first hit still costs you.
func _fire() -> void:
	if _holding:
		return                       # already running the path
	var off := absf(_offset())
	if off > GOOD_WINDOW + zone_bonus * 0.35:
		_finish(Combat.TIMING_MISS)
		return
	if off > PERFECT_WINDOW:
		_worst = mini(_worst, Combat.TIMING_GOOD)
	if _in_drag():
		# The press was on time. Now keep hold of it: the note is not done until
		# the follower reaches the end of the path.
		_press_quality = _worst
		_holding = true
		_slide = 0.0
		_combo += 1
		_burst_note = _hits_done
		_burst_grade = _worst
		_flash = 1.0
		note_hit.emit(_hits_done, _worst)
		_slider_note_hit = true
		return

	_hits_done += 1
	_combo += 1
	_burst_note = _hits_done - 1
	_burst_grade = Combat.TIMING_PERFECT if off <= PERFECT_WINDOW else Combat.TIMING_GOOD
	_flash = 1.0
	note_hit.emit(_hits_done - 1, Combat.TIMING_PERFECT if off <= PERFECT_WINDOW else Combat.TIMING_GOOD)
	if _hits_done >= _notes.size():
		_finish(_worst)
		return
	# The rest of the stream comes at tempo: a shorter approach, but the SAME hit
	# window, so tapping in time is exactly as forgiving as the first note was.
	_approach = STREAM_BEAT
	_t = 0.0


## `dropped` marks a MISS that came from letting go a slider hold early, not
## a mistimed tap -- the burst needs to say "LET GO", not inherit a stale
## early/late sign from the press. `released` marks ANY window close that
## came from the player letting go of a hold (a rescue-window downgrade is
## not a MISS, but it needs its own burst too, or a release between the
## rescue point and full completion pops nothing at all -- the press-time
## flash from _fire() has long since decayed by then).
func _finish(quality: int, dropped: bool = false, released: bool = false) -> void:
	_holding = false
	if _live and quality == Combat.TIMING_MISS:
		# A slider's one note already told note_hit its press quality (_fire()'s
		# slider branch, above) -- reporting it again here with a conflicting
		# TIMING_MISS for the SAME index would break the "quality grades that
		# note alone" contract the doc comment on note_hit promises. The note
		# landed; only the hold that followed it broke. The visual MISS burst
		# below still plays, since a player who dropped the hold needs to see
		# why, same as any other miss.
		if not _slider_note_hit:
			note_hit.emit(_hits_done, Combat.TIMING_MISS)
		_combo = 0
	if _live and (quality == Combat.TIMING_MISS or released):
		_burst_note = mini(_hits_done, maxi(_notes.size() - 1, 0))
		_burst_grade = quality
		_burst_dropped = dropped
		_flash = 1.0
	_live = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resolved.emit(quality)


## Screen position of note `i`, kept ON the screen.
##
## The path runs from the card up to the hold, and on a tall beast the far end
## of it can be above the top of the frame — so you would tap 1 and 2 and never
## find 3 (Nick, 2026-08-25). A note you cannot see is not a timing test, it is
## a guaranteed miss. Clamping here rather than where the path is built means it
## stays true while the camera moves under it, and every reader — notes, follow
## points, slider body, judgement bursts — gets the corrected position for free.
func _screen(i: int) -> Vector2:
	var at := _flat[i] if not _flat.is_empty() else _cam.unproject_position(_notes[i])
	var pad := TARGET_RADIUS * START_SCALE * 0.5 + 8.0   # room for the approach ring
	return Vector2(clampf(at.x, pad, maxf(size.x - pad, pad)),
		clampf(at.y, pad, maxf(size.y - pad, pad)))


func _visible_note(i: int) -> bool:
	if i < 0 or i >= _notes.size():
		return false
	return not _flat.is_empty() or not _cam.is_position_behind(_notes[i])


## One osu note: filled disc, bright rim, number.
func _note(at: Vector2, n: int, alpha: float) -> void:
	# The disc stays dark even on a note far ahead: over a pale stone a faded
	# disc faded into it, and the step read as missing (grader, 2026-09-29).
	draw_arc(at, TARGET_RADIUS + 3.0, 0.0, TAU, 56, Color(0, 0, 0, 0.35 * alpha), 4.0, true)
	draw_circle(at, TARGET_RADIUS, Color(DISC.r, DISC.g, DISC.b, DISC.a * maxf(alpha, NOTE_DISC_MIN)))
	draw_arc(at, TARGET_RADIUS, 0.0, TAU, 56, Color(GOLD.r, GOLD.g, GOLD.b, alpha), 3.0, true)
	var font := GlassHud.font(700, true)
	var label := str(n)
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
	draw_string(font, at + Vector2(-size.x * 0.5, 11.0), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(RING.r, RING.g, RING.b, alpha))


## The guide line to the next step (Nick, 2026-12-11: "add a line to show the
## next step like in the screen shot"): a thin streak from the live note's rim
## to the next one's, faint where it leaves and bright where it arrives, so
## your eye is pulled to where you go next.
func _follow(a: Vector2, bb: Vector2, alpha: float) -> void:
	var span := bb - a
	var length := span.length()
	if length < TARGET_RADIUS * 2.2:
		return
	var dir := span / length
	var start := a + dir * (TARGET_RADIUS + 6.0)
	var end := bb - dir * (TARGET_RADIUS + 6.0)
	var k := maxf(alpha, 0.6)
	draw_polyline_colors(PackedVector2Array([start, end]),
		PackedColorArray([Color(RING.r, RING.g, RING.b, 0.0), Color(RING.r, RING.g, RING.b, k)]),
		4.0, true)


## Every note from `from` up to `to` (the end when -1) as a screen point, in order.
func _screen_path(from: int = 0, to: int = -1) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _cam == null and _flat.is_empty():
		return out
	for i in range(maxi(from, 0), _notes.size() if to < 0 else mini(to, _notes.size())):
		if not _visible_note(i):
			return PackedVector2Array()   # any point behind us and the path is a lie
		out.append(_screen(i))
	return out


## Where the follower is, walking the path by arc length so it moves at a
## constant speed rather than hurrying through the short legs.
func _path_point(path: PackedVector2Array, t: float) -> Vector2:
	if path.size() < 2:
		return path[0] if path.size() == 1 else Vector2.ZERO
	var legs: Array[float] = []
	var total := 0.0
	for i in range(path.size() - 1):
		var d := path[i].distance_to(path[i + 1])
		legs.append(d)
		total += d
	if total <= 0.0:
		return path[0]
	var want := clampf(t, 0.0, 1.0) * total
	for i in range(legs.size()):
		if want <= legs[i] or i == legs.size() - 1:
			return path[i].lerp(path[i + 1], clampf(want / maxf(legs[i], 0.001), 0.0, 1.0))
		want -= legs[i]
	return path[path.size() - 1]


## A slider: press on the beat, then hold while the follower runs the track.
## Drawn as a road rather than as separate targets, because that is what it asks
## of you — one sustained motion, not several decisions.
func _draw_slider(path: PackedVector2Array, fade: float = -1.0, preview: bool = false) -> void:
	if fade < 0.0:
		fade = _ready_alpha()
	draw_polyline(path, Color(0.10, 0.09, 0.13, 0.40 * fade), TARGET_RADIUS * 1.05, true)
	draw_polyline(path, Color(GOLD.r, GOLD.g, GOLD.b, 0.72 * fade), 2.5, true)
	var tail := path[path.size() - 1]
	draw_arc(tail, TARGET_RADIUS * 0.6, 0.0, TAU, 32,
		Color(CORE.r, CORE.g, CORE.b, 0.7 * fade), 3.0, true)
	var bt := ball_t(_slide, _reverse) if _holding else 0.0
	var turned := _holding and _reverse and _slide > 0.5
	if _reverse and not turned:
		_reverse_arrow(tail, path[path.size() - 2], fade)

	# Slider ticks: osu dots the body at regular intervals, and passing one is a
	# beat you keep. They light as the ball goes over them, so the track fills in
	# behind you and the hold has a rhythm instead of being a wait.
	var tick := TICK_STEP
	while tick < 0.999:
		var lit: bool = _holding and (turned or bt >= tick)
		var tc := CORE if lit else RING
		draw_circle(_path_point(path, tick), 5.0 if lit else 3.8,
			Color(tc.r, tc.g, tc.b, (0.95 if lit else 0.6) * fade))
		tick += TICK_STEP

	if _holding:
		# The road behind you lights up, so "how much is left" is the thing you
		# are reading rather than a number.
		var done := PackedVector2Array()
		var steps := 14
		# Out: lit from the head to the ball. Back: lit from the ball to the tail.
		var lo := bt if turned else 0.0
		var hi := 1.0 if turned else bt
		for i in range(steps + 1):
			done.append(_path_point(path, lerpf(lo, hi, float(i) / float(steps))))
		if done.size() > 1:
			draw_polyline(done, Color(CORE.r, CORE.g, CORE.b, 0.75), 5.0, true)
		var ball := _path_point(path, bt)
		draw_circle(ball, TARGET_RADIUS * 0.52, Color(0.10, 0.09, 0.13, 0.9))
		draw_arc(ball, TARGET_RADIUS * 0.52, 0.0, TAU, 40, CORE, 4.0, true)
		# The follow circle. osu draws it around the ball only while you are
		# holding and drops it the instant you let go, which makes it the
		# clearest "you still have this" signal on the screen.
		draw_arc(ball, TARGET_RADIUS * 0.52 * FOLLOW_SCALE, 0.0, TAU, 44,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.75), 3.0, true)
		# The rescue mark: let go past this and it still pays, downgraded.
		if not _reverse or turned:
			var rescue := _path_point(path, ball_t(SLIDE_RESCUE, _reverse))
			draw_arc(rescue, 7.0, 0.0, TAU, 20, Color(GOLD.r, GOLD.g, GOLD.b, 0.6), 2.0, true)
		return

	_note(path[0], _drag_from + 1, fade)
	# Say it once, on the head: a road you have never seen before is otherwise
	# just a thicker follow line.
	var font := GlassHud.font(700, true)
	var word := "DRAG & BACK" if _reverse else "DRAG"
	var ws := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	draw_string(font, path[0] + Vector2(-ws.x * 0.5, TARGET_RADIUS + 18.0), word,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(GOLD.r, GOLD.g, GOLD.b, fade))
	if preview:
		return      # still tapping: show the road ahead, not its approach ring
	var core_r := TARGET_RADIUS * (1.0 + (PERFECT_WINDOW / maxf(_approach, 0.001)) * START_SCALE)
	draw_arc(path[0], core_r, 0.0, TAU, 48, Color(CORE.r, CORE.g, CORE.b, 0.5 * fade), 2.0, true)
	var ring := RING
	ring.a = 0.85 * fade
	draw_arc(path[0], TARGET_RADIUS * lerpf(START_SCALE, 0.30, _closed()), 0.0, TAU, 64,
		ring, 3.5, true)


## osu's reverse arrow: drawn in the tail, pointing back up the road, so you
## know the ball turns there and comes home.
func _reverse_arrow(tail: Vector2, before: Vector2, fade: float) -> void:
	var back := (before - tail).normalized()
	if back == Vector2.ZERO:
		return
	var side := Vector2(-back.y, back.x)
	var tip := tail + back * TARGET_RADIUS * 0.42
	var base := tail - back * TARGET_RADIUS * 0.22
	var col := Color(RING.r, RING.g, RING.b, 0.95 * fade)
	draw_colored_polygon(PackedVector2Array([tip, base + side * TARGET_RADIUS * 0.34,
		base - side * TARGET_RADIUS * 0.34]), col)
	draw_line(base, tail - back * TARGET_RADIUS * 0.5, col, 6.0, true)


## The word a judgement burst shows. Pulled out of _burst() so it is testable
## without a camera or a live _draw() call. `dropped` overrides the early/late
## guess -- a dropped slider hold's press was fine, so `early` (whatever stale
## sign _offset() happens to be frozen at) would be lying about why it missed.
static func burst_label(grade: int, dropped: bool, early: bool) -> String:
	if grade >= Combat.TIMING_PERFECT:
		return "PERFECT"
	if grade >= Combat.TIMING_GOOD:
		return "GOOD"
	if dropped:
		return "LET GO"
	return "TOO EARLY" if early else "TOO LATE"


## osu pops a judgement at the circle the moment you hit it — 300, 100, 50 or a
## miss — and the number IS the feedback. Ours are named rather than numbered
## because the words are what the rest of the game already calls them.
func _burst(at: Vector2, grade: int, t: float) -> void:
	var tint := MISS
	var label := burst_label(grade, _burst_dropped, _offset() < 0.0)
	if grade >= Combat.TIMING_PERFECT:
		tint = CORE
	elif grade >= Combat.TIMING_GOOD:
		tint = GOLD
	var ring := tint
	ring.a = t * 0.7
	draw_arc(at, TARGET_RADIUS * (1.0 + (1.0 - t) * 1.6), 0.0, TAU, 48, ring, 4.0, true)
	var font := GlassHud.font(700, true)
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	var lift := (1.0 - t) * 22.0
	draw_string(font, at + Vector2(-size.x * 0.5, -TARGET_RADIUS - 12.0 - lift), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(tint.r, tint.g, tint.b, t))
	if _combo > 1 and grade > Combat.TIMING_MISS:
		var combo := "%dx" % _combo
		var cs := font.get_string_size(combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		draw_string(font, at + Vector2(-cs.x * 0.5, TARGET_RADIUS + 24.0 + lift * 0.5), combo,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(GOLD.r, GOLD.g, GOLD.b, t * 0.9))


## How solid the live note should look: dim while it is too early to strike,
## full the moment it enters the window. The eye reads brightness far faster
## than it reads the radius of a ring, so THIS is the cue, and the ring is the
## detail you refine against once you know the beat.
func _ready_alpha() -> float:
	var appear := clampf(_t / FADE_IN, 0.0, 1.0)
	var live := absf(_offset()) <= GOOD_WINDOW + zone_bonus * 0.35
	if live:
		return appear
	# Ramp up over the last stretch before the window rather than snapping on, so
	# there is a visible "here it comes".
	var lead := maxf(_approach - GOOD_WINDOW, 0.001)
	var toward := clampf(_t / lead, 0.0, 1.0)
	return appear * lerpf(EARLY_ALPHA, 0.92, toward * toward)


func _draw() -> void:
	if _notes.is_empty() or (_flat.is_empty() and (_cam == null or not is_instance_valid(_cam))):
		return

	if _flash > 0.0 and _burst_grade >= 0:
		var fi := clampi(_burst_note, 0, _notes.size() - 1)
		if _visible_note(fi):
			_burst(_screen(fi), _burst_grade, _flash)
	if not _live:
		return

	if _in_drag():
		var path := _drag_path()
		if path.size() > 1:
			_draw_slider(path)
		# The taps after the drag, dim, so you know the chain is not over.
		# Only the next LOOKAHEAD_STEPS of them; the guide line runs from the
		# road's tail to the first.
		for i in range(_notes.size() - 1, _drag_to - 1, -1):
			var depth := _label(i) - _label(_drag_to) + 1
			if not _visible_note(i) or depth > LOOKAHEAD_STEPS:
				continue
			var after := _lookahead(depth)
			if _visible_note(i - 1):
				_follow(_screen(i - 1), _screen(i), after)
			_note(_screen(i), _label(i), after)
		return

	var fade := _ready_alpha()

	# The notes you have not hit yet, furthest first so the current one draws on
	# top. Each is dimmer than the last: the pattern is legible ahead of time,
	# but there is never any doubt which one is yours right now. A drag still
	# ahead is drawn as its road, dim, where its head falls in the order, so
	# you can see where your finger will have to go.
	for i in range(_notes.size() - 1, _hits_done, -1):
		if _slider and i > _drag_from and i < _drag_to:
			continue                              # a road point, not a note
		var depth := _label(i) - _label(_hits_done)
		if not _visible_note(i) or depth > LOOKAHEAD_STEPS:
			continue                              # not yet: it appears as you get there
		var alpha := _lookahead(depth)
		var prev := i - 1
		if _visible_note(prev):
			_follow(_screen(prev), _screen(i), alpha)
		if _slider and i == _drag_from:
			var road := _drag_path()
			if road.size() > 1:
				_draw_slider(road, maxf(alpha, 0.55), true)
			continue
		_note(_screen(i), _label(i), alpha)

	if not _visible_note(_hits_done):
		return
	_at = _screen(_hits_done)
	_note(_at, _label(_hits_done), fade)
	# No halo inside the window any more: it told you WHEN, so you never had to
	# read the ring (Nick, 2026-12-10: "the timing is too easy").

	# The perfect band, drawn where the approach ring will be when a tap scores
	# perfect. Aim for the moment it crosses this, not for the rim.
	var core_r := TARGET_RADIUS * (1.0 + (PERFECT_WINDOW / maxf(_approach, 0.001)) * START_SCALE)
	draw_arc(_at, core_r, 0.0, TAU, 48, Color(CORE.r, CORE.g, CORE.b, 0.5 * fade), 2.0, true)

	# The approach ring, shrinking onto the rim, carrying on past it through the
	# overrun so a late tap reads as late rather than as the window having gone.
	var k := _closed()
	var radius := TARGET_RADIUS * lerpf(START_SCALE, 0.30, k)
	# One colour all the way in: a ring that turned green on the beat was a
	# second give-away. Reading it against the rim is the skill.
	var ring := RING
	ring.a = 0.85 * fade
	draw_arc(_at, radius, 0.0, TAU, 64, ring, 5.0, true)
