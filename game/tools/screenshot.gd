## Visual verification harness. Boots the game into a chosen state, waits for a
## real rendered frame, saves a PNG, and quits — so UI work can be CHECKED BY
## LOOKING AT IT instead of shipped blind (headless can't render; this runs
## windowed, flashing a window for ~2s).
##
##   Godot_v4.7.1-stable_win64_console.exe --path game --script res://tools/screenshot.gd -- out=C:/path/shot.png state=combat
##
## states: menu | goblin (fight with the wordiest deck as the active hunter) |
##   3dselect 3dmap 3d 3dclimb 3dstrike 3dgrip 3dsel 3dreward 3devent 3dcampfire
##   3dshop 3dwon | 3dswap (drives the keybinds and reports) | 3drebind (drives the
##   settings menu's key remapping and reports) | 3dgame 3dloop (the router itself,
##   walking a whole lap)
## modifiers: hold= (stop a driven sequence at a phase) beast= act= orbit= size=WxH
##   mobile (force the handheld layout) slot=N (force the active hunter — camera work)
##   foil (force every card foil — a foil is a rare pull, so it needs forcing)
##   borderless (force the borderless treatment; only bites on cards with art)
##   turn=-1..1 (pin a 3D-window card to one view, so the parallax can be shot)
##   hover=N (lift the Nth card in the hand — the fan hides rules until hover)
##   hand=leap,hop,brace (deal exactly these cards, instead of trusting the shuffle)
##   console="hand crescendo;foil on" (run dev-console commands, semicolon separated)
##   beat=attack|hit|rest actor=N (3dstrike: hunter N lunges, flinches, or
##     neither; default hunter 0 lunging. Camera shake is zeroed so the three
##     frames share one camera and the other hunter can be checked for stillness)
##   beat=loop (3dstrike: hunters stay on the ground and hunter N lunges, comes
##     home, flinches, comes home, on the real clock; the shot is a 2x2 strip.
##     In play it runs a few rounds and hands the fight over live)
##   beatat=0.1,0.2,0.3,0.4 (with beat=loop, unattended: instead of the peaks,
##     shoot hunter N's lunge that many seconds after it starts, so a change of
##     speed shows in stills)
##   beat=impact (3dstrike, unattended: the hit-stop on a 3x2 strip. Rest, a
##     blow and a weak-point blow each landing and 0.10 s later, the bite)
##   drag=2,300,240 (carry the Nth card of the hand to that point, and hold it there)
##   fly=N,M (tap those cards of the hand in turn; each resolves on the tap)
##   deathat=0.3,1.2,2.5 (3dreward: land the killing blow in the fight and
##     shoot a grid of frames that many real seconds after it; a time past the
##     hold shows the cut to the reward screen)
##   rest=1 (3dosu: open the timed card with both hunters still on the ground)
##   turnat=0.2,0.8,1.4 (End Turn until the beast's turn starts, then a grid of
##     frames that many real seconds into it; move=block|claw_sweep|enrage|...
##     forces the move it makes, so each move's clip can be shot)
##   strikeat=0,0.2,0.5 (a blow lands on the beast, then a grid of its
##     reaction; add `weak` for a weak-point blow, the full stagger)
##   closeup=N lungeat=0.1,0.2 (the close-up while hunter N attacks, a grid)
##   closeup=N (a camera a few metres from hunter N, on the main camera's side,
##     looking at it: its back shows if it faces the beast, its face if not)
##   idleat=0,0.4,0.8,1.2 (a grid of whole frames that many real seconds after
##     the camera settles, nothing pressed: proof the rest pose holds still)
##   press=F8 (feed one real key press before the shot — for a live-toggle key
##     whose only visible effect is a HUD note, not a layout change)
extends SceneTree

var _out := "shot.png"
var _strip: Image = null  # a state that composes its own frame (3dgrip) saves this instead
var _state := "combat"
var _hold := ""   # 3dloop: stop the lap at this phase instead of finishing it
var _beat := "attack"  # 3dstrike beat=attack|hit|rest: the beat hunter _actor takes
var _actor := 0
var _beatat: Array[float] = []  # beat=loop beatat=: seconds into the lunge to shoot
var _beast := ""  # force a specific beast, to check a model that RNG rarely picks
var _shade := ""  # "ao" | "shader" | "full" — the rendering prototype, see _apply_shade
var _wide := false  # hold the establishing shot — see _capture
var _endturns := 0  # endturn=N — press End Turn N times before the shot
var _thenend := 0  # thenend=N — press End Turn N more times AFTER console=, log open
var _enemyat := -1.0  # enemyat=S — shoot S real seconds after the last End Turn press
var _miss := false  # miss=1 — tap the first timed card and let its timing MISS
var _nail := false  # nail=1 — the same, but a PERFECT hit, to set beside a miss
var _flyi := -1  # fly=N — tap the Nth card of the hand
var _flys: Array[int] = []  # fly=N,M — each tapped in turn
var _deathat: Array = []  # deathat=0.3,1.2,2.5 — 3dreward: frames through the death
var _idleat: Array = []  # idleat=0,0.4,0.8 — rest frames over real time
var _fidget := ""  # fidget=bench@1 — start that hunter's idle fidget, then the idleat= frames
var _turnat: Array = []  # turnat=0.2,0.8 — the beast's turn over real time
var _strikeat: Array = []  # strikeat=0,0.2 — the beast's reaction to a blow
var _move := ""  # move=block — the move the beast makes in turnat
var _closeup := -1  # closeup=N — a camera beside hunter N
var _lungeact := "attack"  # lungeact=fly — what lungeat= plays: the lunge, or a fly caught (_hunter_fly)
var _lungeat: Array = []  # lungeat=0.1,0.2 — with closeup=N, hunter N attacks; a grid
var _pickrect := Rect2()  # pickrect=x0,y0,x1,y1 — with closeup=beast, which mesh verts land there
var _weak := false  # weak — strikeat lands on the weak point
var _anim := ""  # anim=attack@0.5 — pose the beast's own animation; see _capture
var _act := 0     # 3dmap: fast-forward to this act, so later regions get looked at
var _devzoom := 0  # devzoom=N — Dev camera on, then N wheel-ups at the centre
var _devfly := 0.0  # devfly=secs — Dev camera on, hold W that long in real time
var _devorbit := 0.0  # devorbit=deg — with devzoom, then swing the dev camera this far round
var _orbit := 999.0  # 3D combat: drive the orbit camera to this yaw, in degrees
var _strikeevery := 0.0  # strikeevery=secs — with play: the beast takes a hit every secs
var _hopevery := 0.0  # hopevery=secs — with play: hunter 0 climbs one Height every secs, wrapping
var _size := Vector2i.ZERO  # size=WxH — shoot at a different screen shape
var _slot := -1  # slot=N — force the active hunter, so camera framing can be compared
var _taps := false
var _rest := false  # rest=1 — 3dosu: open the timed card with both hunters on the ground
## Card index to hover in the hand, or -1. The fan hides a card's rules until
## it is hovered, and a mouse cannot hover in a headless run - so without this
## flag the harness can only ever photograph the resting state, and every claim
## about the hover would be an untested claim.
var _hover := -1  # taps — report whether the map's nodes can be hit with a thumb
## hand=leap,hop — deal these exact cards instead of trusting the shuffle.
var _hand := ""
## console=hand crescendo;turn 0.6 — run dev-console commands once the fight is
## up, semicolon-separated. The console is the thing most likely to break
## silently (it reaches into the host's live Run), and a screenshot cannot type.
var _console := ""
## land=K -- with a console `climb`, freeze the followed hunter the moment it
## touches down for the K-th time, instead of waiting for the whole climb. A
## finished climb only ever shows the last stone; this shows a hop in between,
## which is where a landing on open air hides.
var _land := 0
## midair=S -- with a console `climb`, let the climb and the camera run LIVE for
## S seconds of game time, then freeze time and shoot WITHOUT snapping the
## camera. Every other shot snaps it, which hides exactly the thing Nick saw:
## a follow camera that lags, overshoots or cuts while the hunter is mid-hop.
var _midair := 0.0
## touch=K,S -- with a console `climb`, run LIVE until the followed hunter
## touches down for the K-th time, then S more seconds of game time, and shoot
## WITHOUT snapping the camera. land= pauses at the start of the NEXT hop, a
## quarter second after touchdown; a camera's landing overshoot is over by then.
var _touch_k := 0
var _touch_s := 0.0
## drag=2,300,240 — pick card 2 up and carry it to (300,240), then shoot it
## there without letting go. A screenshot cannot drag, so without this the
## whole drag-to-play gesture could only ever be claimed to work.
var _drag := ""
## press=F8 (or F8,F8) — feed real key presses through Input.parse_input_event before
## the shot, same path a keyboard does. For a live-toggle key (a HUD note that
## appears and fades, not a layout change) this is the only way a screenshot
## can show it took effect at all.
var _press_key := ""
## play — set the scenario up exactly as for a shot, then HAND IT TO NICK:
## no capture, no quit, a normal focused window on his main screen (he asked
## for it by clicking "Test this now" on the ticket, 2026-09-28). Values may
## use '+' for a space (console=climb+5) so the args survive a URL.
var _play := false
## bake_arena — once the fight is on screen, write its hand-editable arena
## scene and Ghost (combat_3d.bake_arena). Run through tools\bake_arena.cmd.
var _bake := false
## nohud — hide every 2D layer (HUD, hand, overlays) before the capture: the
## bare 3D scene, as a background for HUD mockups (2026-12-06).
var _nohud := false


## Take the shot without stealing the screen.
##
## Nick, 2026-09-09: the builder lane "pulls up godot over my screen and the
## mouse alt tabs for a moment" while he is playing something else. A lane that
## interrupts the machine every run is a lane he turns off.
##
## Godot cannot screenshot under --headless — that mode has no renderer at all —
## so a real window has to exist. It does not have to be focused, on top, or
## anywhere he can see:
##
##   NO_FOCUS       stops the alt-tab. This is the one that matters; the flick
##                  of focus is what interrupts a game, not the window itself.
##   position       far off the desktop, so it cannot cover anything even for
##                  the frame before the flag takes effect.
##   MOUSE_PASSTHROUGH so a window that somehow lands on screen still cannot
##                  swallow a click meant for whatever is underneath it.
##
## Deliberately NOT minimised: a minimised window on Windows can stop presenting
## frames, and the capture would come back blank or stale — which is exactly the
## sort of silent wrong answer this harness exists to avoid.
func _stay_out_of_the_way() -> void:
	var w := root
	if w == null:
		return
	w.set_flag(Window.FLAG_NO_FOCUS, true)
	w.set_flag(Window.FLAG_MOUSE_PASSTHROUGH, true)
	# NOT (-8000, -8000): Godot clamps an off-desktop position back onto the
	# primary screen's corner, so that line was actively dragging the window
	# ONTO the main screen (measured 2026-09-22, landed at -8,-31). Put it on
	# any screen that is not the primary one instead; with a single monitor,
	# leave it where tools/shot.cmd's override.cfg put it.
	var primary := DisplayServer.get_primary_screen()
	for i in DisplayServer.get_screen_count():
		if i != primary:
			var r := DisplayServer.screen_get_usable_rect(i)
			w.position = r.position + Vector2i(40, 40)
			break


func _initialize() -> void:
	_play = "play" in OS.get_cmdline_user_args()
	if not _play:
		_stay_out_of_the_way()
	for raw in OS.get_cmdline_user_args():
		var a: String = raw.replace("+", " ") if _play else raw
		if a == "bake_arena":
			_bake = true
		if a == "nohud":
			_nohud = true
		if a == "foil":
			CardView.force_foil = true
		if a == "borderless":
			CardView.force_borderless = true
		if a.begins_with("cardframe="):
			CardView.frame_mock = a.substr(10)
		if a.begins_with("turn="):
			CardView.force_turn = float(a.substr(5))
		if a.begins_with("hover="):
			_hover = int(a.substr(6))
		if a.begins_with("hand="):
			_hand = a.substr(5)
		if a.begins_with("console="):
			_console = a.substr(8)
		if a.begins_with("drag="):
			_drag = a.substr(5)
		if a.begins_with("land="):
			_land = int(a.substr(5))
		if a.begins_with("midair="):
			_midair = float(a.substr(7))
		if a.begins_with("touch="):
			var ks := a.substr(6).split(",")
			_touch_k = int(ks[0])
			_touch_s = float(ks[1]) if ks.size() > 1 else 0.0
		if a.begins_with("press="):
			_press_key = a.substr(6)
		if a.begins_with("out="):
			_out = a.substr(4)
		elif a.begins_with("state="):
			_state = a.substr(6)
		elif a.begins_with("hold="):
			_hold = a.substr(5)
		elif a.begins_with("beat="):
			_beat = a.substr(5)
		elif a.begins_with("beatat="):
			for t in a.substr(7).split(","):
				_beatat.append(float(t))
		elif a.begins_with("actor="):
			_actor = int(a.substr(6))
		elif a.begins_with("beast="):
			_beast = a.substr(6)
		elif a.begins_with("shade="):
			# shade=ao | shade=shader | shade=full — the 2026-09-08 rendering
			# prototype. Off by default, so every existing capture is unchanged
			# and a before/after is the same command twice.
			_shade = a.substr(6)
		elif a.begins_with("variant="):
			# variant=_ai loads <beast>_ai.glb — the 2026-09-22 graphics spike.
			load("res://views/combat_3d.gd").model_variant = a.substr(8)
		elif a == "toon":
			load("res://views/combat_3d.gd").toon = true
		elif a.begins_with("endturn="):
			_endturns = int(a.substr(8))
		elif a.begins_with("thenend="):
			_thenend = int(a.substr(8))
		elif a.begins_with("enemyat="):
			_enemyat = float(a.substr(8))
		elif a == "miss=1":
			_miss = true
		elif a == "nail=1":
			_nail = true
		elif a.begins_with("turnat="):
			for t in a.substr(7).split(","):
				_turnat.append(float(t))
		elif a.begins_with("strikeat="):
			for t in a.substr(9).split(","):
				_strikeat.append(float(t))
		elif a.begins_with("pickrect="):
			var pr := a.substr(9).split(",")
			_pickrect = Rect2(float(pr[0]), float(pr[1]), float(pr[2]) - float(pr[0]), float(pr[3]) - float(pr[1]))
		elif a.begins_with("lungeact="):
			_lungeact = a.substr(9)
		elif a.begins_with("lungeat="):
			for t in a.substr(8).split(","):
				_lungeat.append(float(t))
		elif a == "closeup=beast":
			_closeup = 99
		elif a.begins_with("closeup="):
			_closeup = int(a.substr(8))
		elif a.begins_with("move="):
			_move = a.substr(5)
		elif a == "weak":
			_weak = true
		elif a.begins_with("fidget="):
			_fidget = a.substr(7)
		elif a.begins_with("idleat="):
			for t in a.substr(7).split(","):
				_idleat.append(float(t))
		elif a.begins_with("deathat="):
			for t in a.substr(8).split(","):
				_deathat.append(float(t))
		elif a.begins_with("flyt="):
			pass   # the card flight is gone; old Test links still carry it
		elif a.begins_with("fly="):
			for n in a.substr(4).split(",", false):
				_flys.append(int(n))
			_flyi = _flys[0] if not _flys.is_empty() else -1
		elif a.begins_with("anim="):
			_anim = a.substr(5)
		elif a == "classic":
			load("res://views/combat_3d.gd").classic = true
		elif a == "wide":
			_wide = true
		elif a.begins_with("act="):
			_act = int(a.substr(4))
		elif a.begins_with("devzoom="):
			_devzoom = int(a.substr(8))
		elif a.begins_with("devfly="):
			_devfly = float(a.substr(7))
		elif a.begins_with("devorbit="):
			_devorbit = float(a.substr(9))
		elif a.begins_with("strikeevery="):
			_strikeevery = float(a.substr(12))
		elif a.begins_with("hopevery="):
			_hopevery = float(a.substr(9))
		elif a.begins_with("orbit="):
			_orbit = float(a.substr(6))
		elif a == "taps":
			_taps = true
		elif a == "rest=1":
			_rest = true
		elif a.begins_with("slot="):
			_slot = int(a.substr(5))   # which hunter is ACTIVE, for camera framing work
		elif a == "mobile":
			Screen.force_handheld = true   # shoot the phone layout from a desktop
		elif a.begins_with("size="):
			# size=2340x1080 — shoot at a phone's aspect ratio. The HUD is laid out
			# against 1280x720 (1.78); a modern phone is 2.17, which is a much
			# SHORTER viewport once the width is matched, and that is where a
			# desktop HUD falls apart.
			var wh: PackedStringArray = a.substr(5).split("x")
			if wh.size() == 2:
				_size = Vector2i(int(wh[0]), int(wh[1]))
	# The game is landscape-locked (project.godot handheld/orientation), so a
	# portrait size shoots an orientation that can never happen on a device. It
	# letterboxes a 16:9 canvas into a tall window, which looks exactly like a
	# broken layout and is not one — that false alarm cost a round trip on
	# 2026-08-24. Rotate it and say so, rather than quietly rendering a lie.
	if _size.y > _size.x:
		print("NOTE size=%dx%d is portrait; the game is landscape-locked. Shooting %dx%d."
			% [_size.x, _size.y, _size.y, _size.x])
		_size = Vector2i(_size.y, _size.x)
	if arms_failsafe(OS.get_cmdline_user_args()):
		_failsafe()  # never hang the machine
	# Shots should show onboarding as a NEW player sees it, whatever this machine's
	# config happens to say — otherwise turning tips off while playing silently
	# changes what every screenshot verifies.
	# A GameHost autosaves, and this harness starts real ones. Without this, taking
	# a screenshot would overwrite the designer's actual saved run — the same way
	# it used to flip their tips setting.
	if _size != Vector2i.ZERO:
		# Halve anything that would not fit on the desktop it is being shot from;
		# the ASPECT is what is being tested, not the pixel count.
		var shot := _size
		while shot.x > 1900:
			shot /= 2
		DisplayServer.window_set_size(shot)
		# A minimized window (override.cfg) ignores the line above, and the root
		# viewport is reset to the window once it opens; size it after that.
		var ad := root.get_node_or_null("AgentDraw")
		if ad != null:
			ad.call("hold_size", shot)
	# Silence. These run while Nick is playing something else, and a harness
	# that sings over his game is a harness he turns off (2026-09-23).
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	RunSave.use_scratch_slot("run_screenshot")
	RunSave.clear()
	# Settings go to a scratch file too. Every Progress write below used to land
	# in the designer's real user://progress.cfg, so taking a screenshot silently
	# changed his own game — his tips, and now his timing style. A tool that opens
	# the game to LOOK at it must not edit it.
	Progress.use_scratch_slot("progress_screenshot")
	Progress.reset_hints()
	Progress.set_hints_enabled(false)   # the shipping default (off, 2026-08-15)
	# The scratch config persists between runs, so a previous 3dbar would leave
	# "bar" set and the next 3dosu would silently shoot the wrong face. State it.
	Progress.set_timing_style(Progress.TIMING_BAR if _state == "3dbar"
		else Progress.TIMING_CIRCLE)
	# The camera needs no reset here: Dev lives for one launch only
	# (Progress.dev_camera_enabled), so every shot starts on Player.
	if _state == "menu":  # just the main menu, no session
		change_scene_to_file("res://views/menu.tscn")
		_capture()
		return
	var transport := LocalTransport.new()
	Session.transport = transport
	Session.host = GameHost.new(transport, 42, 2, true)  # deterministic solo game
	Session.client = GameClient.new(transport, 1)
	Session.client.join()
	if _state in ["goblin", "3dosu"]:  # goblin active: he owns the 3-window Satchel Charge
		Session.client.select_character("goblin_mech", 0)
		Session.client.select_character("frog", 1)
	elif _state != "3dselect":
		Session.client.select_character("frog", 0)
		Session.client.select_character("goblin_mech", 1)
	# 3dfreecam and 3dfocus MUST be here. Without it they mount combat_3d with no
	# fight behind it: no beast, so _aim_camera bails, and no HUD, so a drag-
	# anywhere sweep proves nothing because there is nothing there to block it.
	if _state in ["goblin", "3d", "3dclimb", "3dinspect", "3dsettings", "3dswap", "3drebind",
			"3dstrike", "3dgame", "3dgrip", "3dsel", "3dreward", "3dwon",
			"3dfreecam", "3dfocus", "3dosu", "3dbar", "3dslide"]:  # 3dloop deliberately starts ON the map  # step off the map into a fight
		var r: Run = Session.host._run
		var g := 0
		while r.phase == Run.Phase.MAP and g < 30:
			g += 1
			r.pick_node(int(r.available_nodes()[0]))
		Session.host._broadcast_state()
	if _state == "3dshop":  # the same stocked trader, shown by the 3D client
		var s3: Run = Session.host._run
		s3.gold = 260
		s3.map_row = 0
		s3.node_type = "shop"
		s3._begin_shop()
		Session.host._broadcast_state()
	if _state == "3dcampfire":  # a campfire, shown by the 3D client
		var c4: Run = Session.host._run
		c4.map_row = 0
		c4.node_type = "rest"
		c4._begin_campfire()
		Session.host._broadcast_state()
	if _state == "3devent":  # the same forced event, shown by the 3D client
		var r3: Run = Session.host._run
		r3.map_row = 0
		r3.node_type = "event"
		r3._begin_event()
		Session.host._broadcast_state()
	if _state in ["3dmap", "3dcross"]:  # a couple of rows in, so the walked route is visible
		var rm: Run = Session.host._run
		# one step for act 1; for later acts, walk the whole way there.
		# 3dcross stops ON the act's Titan — the act boundary, where the party
		# stands in one region with the next one ahead of them.
		var steps: int = 1 if _act <= 0 else (_act * (RunMap.ROWS_PER_ACT + 1) + 1)
		if _state == "3dcross":
			steps = (_act + 1) * (RunMap.ROWS_PER_ACT + 1)
		for _s in range(steps):
			if rm.phase != Run.Phase.MAP or rm.available_nodes().is_empty():
				break
			rm.pick_node(int(rm.available_nodes()[0]))
			if rm.phase == Run.Phase.COMBAT:
				rm.combat.boss.hp = 0
				rm.combat.phase = Combat.Phase.OVER
				rm.sync()
			var spin := 0
			while rm.phase not in [Run.Phase.MAP, Run.Phase.WON, Run.Phase.LOST] and spin < 40:
				spin += 1
				match rm.phase:
					Run.Phase.REWARD:
						for slot in range(rm.player_count()):
							rm.pick_reward(slot, 0)
					Run.Phase.EVENT:
						rm.pick_event(0)
					Run.Phase.CAMPFIRE:
						for slot in range(rm.player_count()):
							rm.campfire_action(slot, "rest")
					Run.Phase.SHOP:
						rm.leave_shop()
					_:
						break
		print("MAP at row %d, phase %s" % [rm.map_row, rm.phase])
		Session.host._broadcast_state()
	if _state == "3dstrike" and not _beat in ["loop", "impact"]:  # mid-ascent AND mid-hit, to check the 3D juice
		var cs: Combat = Session.host._run.combat
		cs.players[0].foothold = cs.boss.weak_point_height
		cs.players[1].foothold = maxi(cs.boss.weak_point_height - 1, 1)
		Session.host._broadcast_state()
	if _beast != "" and Session.host._run.combat != null:
		Session.host._run.combat.boss = Content.build_boss(_beast)
		Session.host._broadcast_state()
	if _state == "3dreward" and not _deathat.is_empty():
		# The fight stays up with a sliver of HP; _capture lands the blow.
		Session.host._run.combat.boss.hp = 6
		Session.host._broadcast_state()
	elif _state in ["3dreward", "3dwon"]:  # fell the beast so the phase after opens
		var rr2: Run = Session.host._run
		rr2.combat.boss.hp = 0
		rr2.combat.phase = Combat.Phase.OVER
		rr2.sync()
		if _state == "3dwon":  # drive it all the way to the end of the run
			var spin2 := 0
			while rr2.phase not in [Run.Phase.WON, Run.Phase.LOST] and spin2 < 400:
				spin2 += 1
				match rr2.phase:
					Run.Phase.REWARD:
						for sl in range(rr2.player_count()):
							rr2.pick_reward(sl, 0)
					Run.Phase.MAP:
						rr2.pick_node(int(rr2.available_nodes()[0]))
						if rr2.phase == Run.Phase.COMBAT:
							rr2.combat.boss.hp = 0
							rr2.combat.phase = Combat.Phase.OVER
							rr2.sync()
					Run.Phase.EVENT: rr2.pick_event(0)
					Run.Phase.CAMPFIRE:
						for sl2 in range(rr2.player_count()):
							rr2.campfire_action(sl2, "rest")
					Run.Phase.SHOP: rr2.leave_shop()
					_: break
			print("RUN ended in phase %s" % rr2.phase)
		Session.host._broadcast_state()
	if _state == "3dsel":  # a Meld in hand, so the pick flow can be exercised
		var cm: Combat = Session.host._run.combat
		cm.players[0].hand[0] = Content.make_card("meld")
		cm.players[0].energy = 5
		Session.host._broadcast_state()
	if _state == "3dgrip":  # BETWEEN holds: the grip timer should be live
		var cg: Combat = Session.host._run.combat
		# find a height that is neither the ground, a ledge, nor the sigil
		var unsafe := 1
		for h in range(1, cg.boss.weak_point_height):
			if not (h in cg.boss.ledge_heights()):
				unsafe = h
				break
		cg.players[0].foothold = unsafe
		cg.players[1].foothold = maxi(cg.boss.weak_point_height - 1, 1)
		# The other hunter hangs too (between holds, above the first), so the
		# shot can show whose grip is paused while you hold hunter 0.
		for h2 in range(unsafe + 1, cg.boss.weak_point_height):
			if not (h2 in cg.boss.ledge_heights()):
				cg.players[1].foothold = h2
				break
		Session.host._broadcast_state()
	if _state == "3dclimb":  # mid-ascent in 3D — hunters should be up ON the beast
		var c3: Combat = Session.host._run.combat
		c3.players[0].foothold = c3.boss.weak_point_height
		c3.players[1].foothold = maxi(c3.boss.weak_point_height - 1, 1)
		Session.host._broadcast_state()
	# hand=leap,hop,brace — deal a KNOWN hand instead of whatever the shuffle
	# gave. Card-face work needs a specific card on screen (the one with art,
	# the one with the longest name, the timed one) and until now the only way
	# to get one was to re-roll the seed until it turned up. `foil`/`borderless`
	# apply on top, so any card can be photographed in any treatment.
	if _hand != "" and Session.host._run != null and Session.host._run.combat != null:
		var ch: Combat = Session.host._run.combat
		var who: int = maxi(_slot, 0)
		var ids: PackedStringArray = _hand.split(",", false)
		ch.players[who].hand.clear()
		for cid in ids:
			var made := Content.make_card(String(cid).strip_edges())
			# make_card hands back a blank Card, not null, when the id is
			# unknown - so the id is what says whether it found anything.
			if made.id == "":
				print("HAND unknown card id '%s'" % cid)
				continue
			ch.players[who].hand.append(made)
		ch.deal_offers(ch.players[who])   # Build Tool's three tools
		ch.players[who].energy = 9   # so nothing is greyed out as unaffordable
		print("HAND %s" % ", ".join(ids))
		Session.host._broadcast_state()

	# the router for anything it stages, the overworld for 3dmap, else the fight
	var scene := "res://views/combat_3d.tscn"
	if _state in ["3dgame", "3dloop", "3dreward", "3dwon", "3devent",
			"3dcampfire", "3dshop", "3dselect"]:
		scene = "res://views/game_3d.tscn"
	elif _state in ["3dmap", "3dcross"]:
		scene = "res://views/overworld_3d.tscn"
	change_scene_to_file(scene)
	_capture()


## The 2026-09-08 rendering prototype, applied to the live fight.
##
## Nick: "many of the base models are fine, but the quality needs to increase."
## They are — the models were never what made them look cheap. Every beast
## renders on one material, one flat palette swatch per part, roughness 1.0, no
## normal map, no AO, and no shader (kenney.py:204). This applies the two things
## that change that, so the difference can be SEEN rather than argued:
##
##   shade=ao      swap in <beast>_ao.glb, whose vertex colours carry baked
##                 ambient occlusion (tools/blender/aobake.py)
##   shade=shader  apply assets/3d/creature.gdshader — rim light, specular,
##                 a ground tint on downward faces, AO honoured if present
##   shade=full    both
##
## Nothing here is wired into the game. It is a switch on the harness so the
## before and the after are the same command twice.
func _apply_shade(view: Node) -> void:
	var beast: Node3D = view.get("_beast") as Node3D
	if beast == null:
		print("SHADE n/a: %s has no _beast" % view)
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(beast, meshes)
	if meshes.is_empty():
		print("SHADE n/a: no MeshInstance3D under the beast")
		return

	if _shade in ["ao", "full"] and _beast != "":
		var path := "res://assets/3d/cast/%s_ao.glb" % _beast
		if not ResourceLoader.exists(path):
			print("SHADE no baked model at %s — run tools/blender/aobake.py" % path)
		else:
			var root := (load(path) as PackedScene).instantiate()
			var baked: Array[MeshInstance3D] = []
			_collect_meshes(root, baked)
			# One joined mesh per model is the export contract (asset-loop.md),
			# so index alignment is safe; guard anyway rather than assume.
			for i in mini(meshes.size(), baked.size()):
				meshes[i].mesh = baked[i].mesh
			print("SHADE swapped %d mesh(es) for the AO bake" % mini(meshes.size(), baked.size()))
			root.free()   # the meshes are referenced now; the scene itself is not

	if _shade in ["shader", "full"]:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/3d/creature.gdshader")
		mat.set_shader_parameter("atlas", load("res://assets/3d/cast/Textures/colormap.png"))
		for m in meshes:
			m.material_override = mat
		print("SHADE applied creature.gdshader to %d mesh(es)" % meshes.size())


## Where the hand actually is, in screen pixels. A centred fan should have its
## centre at half the screen width; Nick has twice seen it pushed right over
## End Turn, and a screenshot shows that only when you happen to look.
func _hand_geometry(view: Node) -> void:
	var row: Control = view.get("_hand_row") if view != null else null
	if row == null or row.get_child_count() == 0:
		return
	var sc := row.get_parent() as Control
	var lo := INF
	var hi := -INF
	for c in row.get_children():
		var r := (c as Control).get_global_rect()
		lo = minf(lo, r.position.x)
		hi = maxf(hi, r.end.x)
	var screen_w := float(get_root().get_visible_rect().size.x)
	var centre := (lo + hi) * 0.5
	# The fan centres on the strip between the draw counter and End Turn, not
	# on the screen, so that strip's centre is what it is held to.
	var want := sc.get_global_rect().get_center().x if sc else screen_w * 0.5
	print("HANDGEO screen_w=%.0f scroller=%s row=%s cards=%.0f..%.0f centre=%.0f off_centre=%+.0f %s" % [
		screen_w, sc.get_global_rect() if sc else "-", row.get_global_rect(),
		lo, hi, centre, centre - want,
		"OK" if absf(centre - want) < 12.0 else "OFF-CENTRE"])


func _collect_meshes(n: Node, into: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		into.append(n)
	for c in n.get_children():
		_collect_meshes(c, into)


## Can a thumb hit the map's nodes?
##
## A screenshot cannot answer this: a node can be perfectly legible and still be
## four pixels of tappable target, and the far rows of a region are exactly that.
## So ask the view the same question the player's finger does — tap at the node,
## then at a thumb's width off it — and count what resolves.
##
## Run it at the size you care about:
##   screenshot.gd -- state=3dmap taps mobile size=667x375
func _tap_check(view: Node) -> void:
	if view == null or not view.has_method("_node_under_mouse"):
		print("TAPS n/a: %s has no _node_under_mouse" % view)
		return
	var nodes: Dictionary = view.get("_nodes")
	var cam: Camera3D = view.get("_cam")
	if nodes == null or cam == null:
		return
	var slip := 26.0 if Screen.is_handheld() else 14.0   # how far a thumb misses by
	var open_n := 0
	var exact := 0
	var sloppy := 0
	var missed: Array = []
	var px: Array = []
	for col in nodes:
		if not bool(nodes[col]["open"]):
			continue
		open_n += 1
		var at: Vector3 = nodes[col]["pos"]
		if cam.is_position_behind(at):
			continue
		var mid: Vector2 = cam.unproject_position(at)
		# How big the WORLD-space target actually is in pixels. This is the number
		# that decides whether a thumb can hit it, and no screenshot shows it.
		var edge: Vector2 = cam.unproject_position(at + Vector3(0.62, 0.0, 0.0))
		px.append("%s:%.0fpx" % [col, mid.distance_to(edge)])
		if int(view.call("_node_under_mouse", mid)) == int(col):
			exact += 1
		var all_off := true
		for d in [Vector2(slip, 0), Vector2(-slip, 0), Vector2(0, slip), Vector2(0, -slip)]:
			if int(view.call("_node_under_mouse", mid + d)) == int(col):
				all_off = false
		if all_off:
			missed.append(str(col))
		else:
			sloppy += 1
	print("TAPS %d open nodes: %d hit dead-on, %d survive a %.0fpx miss%s | world target %s"
		% [open_n, exact, sloppy, slip,
			"" if missed.is_empty() else " — UNREACHABLE: " + ", ".join(missed),
			", ".join(px)])


## The router's whole job is showing the right client for the phase, so check
## exactly that: what phase does the host report, and what is actually mounted.
func _router_is(router: Node, phase: String, want_scene: String) -> void:
	var actual := String(Session.client.shared.get("phase", "?"))
	var mounted := "(nothing)"
	if router.get_child_count() > 0:
		mounted = router.get_child(router.get_child_count() - 1).name
	var ok: bool = actual == phase and mounted == want_scene
	print("ROUTER %s: phase=%s (wanted %s) showing=%s (wanted %s)" % [
		"OK" if ok else "FAIL", actual, phase, mounted, want_scene])


## land=K: pause the climb the instant hop K has landed. `home` moves at the
## START of every hop (_advance_climb_home, a tween_callback), so the (K+1)-th
## move is that instant, caught on the tween's own step_finished. A pause
## there does not stop the rest of that frame's delta running on, so hop K
## itself plays at a fiftieth of real time: what runs on past the callback
## is a few milliseconds of the next crouch, which does not move the hunter.
## If the climb ends first, the hunter is already on its last landing.
func _freeze_at_landing(view: Node, k: int) -> void:
	var hunters: Array = view.get("_hunters")
	var slot: int = int(view.call("lock_slot_for", view.get("_lock_slot"), hunters.size(), view.call("_me")))
	var tw: Tween = (view.get("_climb_tw") as Dictionary).get(slot) as Tween
	if slot < 0 or tw == null or not tw.is_valid():
		print("LAND no climb to freeze")
		return
	var h: Dictionary = hunters[slot]
	# A tween that has already run a frame has already fired hop 1's callback.
	var seen := {"last": h["home"], "moves": 1 if tw.get_total_elapsed_time() > 0.0 else 0}
	tw.step_finished.connect(func(_idx: int) -> void:
		if h["home"] != seen["last"]:
			seen["last"] = h["home"]
			seen["moves"] = int(seen["moves"]) + 1
			if int(seen["moves"]) == k:
				# Hop K is in the air: slow time so no frame's delta can carry
				# the tween past its landing and on into the next jump.
				Engine.time_scale = 0.02
			if int(seen["moves"]) > k:
				tw.pause())
	var t0 := Time.get_ticks_msec()
	while tw.is_valid() and tw.is_running() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	Engine.time_scale = 1.0
	var node: Node3D = h["node"]
	# The callback that stopped it already aimed the camera at the NEXT hop,
	# and home.y is still the climb's final height; point both back at the
	# landing the hunter is standing on, or the frame shows the wrong place.
	h["home"] = node.position
	print("LAND %d hunter%d at %s after %d home moves" % [k, slot, str(node.position), int(seen["moves"])])


## touch=K,S: see _touch_k. Touchdown is the body arriving on `home`, which
## _advance_climb_home moves to each leg's stone as the leg starts. The clock
## runs at a tenth so no frame's delta can step far past either moment.
func _freeze_after_touchdown(view: Node, k: int, secs: float) -> void:
	var hunters: Array = view.get("_hunters")
	var slot: int = int(view.call("lock_slot_for", view.get("_lock_slot"), hunters.size(), view.call("_me")))
	if slot < 0 or slot >= hunters.size():
		print("TOUCH no hunter to follow")
		return
	var h: Dictionary = hunters[slot]
	var node: Node3D = h["node"]
	Engine.time_scale = 0.1
	var down := true
	var seen := 0
	var t0 := Time.get_ticks_msec()
	while seen < k and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		var now_down: bool = node.position.distance_to(h["home"] as Vector3) < 0.005
		if now_down and not down:
			seen += 1
		down = now_down
	var t := 0.0
	var last := Time.get_ticks_usec()
	while t < secs:
		await process_frame
		var now := Time.get_ticks_usec()
		t += float(now - last) / 1000000.0 * Engine.time_scale
		last = now
	Engine.time_scale = 0.0
	await process_frame
	var cam: Camera3D = view.get("_cam")
	var sp := cam.unproject_position(node.global_position + Vector3(0, 0.35, 0))
	print("TOUCH %d of %d +%.3fs hunter%d at %s screen=(%d,%d) cam=%s" % [
		seen, k, t, slot, str(node.position), int(sp.x), int(sp.y), str(cam.global_position)])


## midair=S: run the climb and the follow camera in real time for `secs` of
## game time, then stop the clock (time_scale 0 freezes tweens and _process's
## delta alike) so the PNG is what a player saw at that instant. Prints where
## the followed hunter sits on screen and how far the lens is from them -- the
## numbers a camera that "jumps around" gets wrong.
func _freeze_midair(view: Node, secs: float) -> void:
	var hunters: Array = view.get("_hunters")
	var slot: int = int(view.call("lock_slot_for", view.get("_lock_slot"), hunters.size(), view.call("_me")))
	if slot < 0 or slot >= hunters.size():
		print("MIDAIR no hunter to follow")
		return
	var node: Node3D = hunters[slot]["node"]
	var t := 0.0
	var last := Time.get_ticks_usec()
	while t < secs:
		await process_frame
		var now := Time.get_ticks_usec()
		t += float(now - last) / 1000000.0 * Engine.time_scale
		last = now
		# Slow the clock as the moment nears so the freeze lands close to it.
		Engine.time_scale = clampf((secs - t) * 4.0, 0.05, 1.0)
	Engine.time_scale = 0.0
	await process_frame
	var cam: Camera3D = view.get("_cam")
	var eye: Vector3 = node.global_position + Vector3(0, 0.35, 0)
	var sp := cam.unproject_position(eye)
	var vp := view.get_viewport().get_visible_rect().size
	print("MIDAIR t=%.2f hunter%d at %s screen=(%d,%d) %s behind=%s cam_dist=%.2f airborne=%s" % [
		t, slot, str(node.position), int(sp.x), int(sp.y),
		"ON" if Rect2(Vector2.ZERO, vp).has_point(sp) and not cam.is_position_behind(eye) else "OFF",
		str(cam.is_position_behind(eye)), cam.global_position.distance_to(eye),
		str(view.call("_followed_is_airborne"))])


## Wait for the combat camera to stop moving.
##
## It eases toward its target over real seconds (the opening pull-in, and the ride
## up the beast as you climb), and this harness runs frames far faster than real
## time — so a fixed frame count catches it mid-glide and every shot lies about
## where the camera settles. Wait on the state, not on a count.
func _await_camera(view: Node) -> void:
	if view == null or not view.has_method("snap_camera"):
		return
	view.call("snap_camera")
	for _i in 3:  # a few settled frames before the shot
		await process_frame


## Where the things the player MUST see actually landed, in pixels.
##
## Eyeballing a 1280x720 render can't settle whether a hunter is on screen or two
## pixels behind the coach panel — and "can I see my climbers and the sigil" is
## the whole readability question the big-beast framing risks. So project them and
## check against the region the HUD does not own.
##
## Safe region excludes the left rail (x<312), the top bar + grip strip (y<140,
## which is where the grip bar ends), and the bottom-right party + buttons block.
## The coach now lives along the bottom centre, inside the party block's row.
func _report_visibility(view: Node) -> void:
	if view == null or not view.has_method("_climb_frame"):
		return
	var cam: Camera3D = view.get("_cam")
	if cam == null:
		return
	var vp := Vector2(1280, 720)
	var box: AABB = view.get("_beast_box")
	print("CAM pos=%v pivot=%v dist=%.2f pitch=%.3f h=%.2f v=%.2f | box pos=%v size=%v" % [
		cam.position, view.get("_pivot"), view.get("_dist"), view.get("_pitch"),
		cam.h_offset, cam.v_offset, box.position, box.size])
	var marks: Array = []
	var hunters: Array = view.get("_hunters")
	for i in range(hunters.size()):
		var home: Vector3 = (hunters[i] as Dictionary)["home"]
		# The WORLD position too, not just whether it projects on screen. "Off
		# the right edge" and "standing inside the beast" look identical in a
		# projected coordinate, and they are completely different bugs.
		# Where the game THINKS it is, and where the model actually IS. They
		# disagreed for months and nothing noticed, because every check asked
		# the game: hunters were created at Vector3.ZERO - the beast's own
		# centre - and on the first frame nothing assigned node.position, so
		# both hunters were drawn standing inside the Titan while `home` said
		# otherwise. A harness that only reports the logical position cannot
		# see that class of bug at all.
		var node: Node3D = (hunters[i] as Dictionary)["node"]
		var drawn: Vector3 = node.position if node != null else home
		var gap: float = home.distance_to(drawn)
		print("HUNTER%d home=%v drawn=%v %s" % [i, home, drawn,
			"OK" if gap < 0.05 else "DRAWN %.2f FROM ITS OWN HOME" % gap])
		marks.append(["hunter%d" % i, home])
	# The sigil is only expected on screen once the hunter you're PLAYING is close
	# enough for the camera's look-ahead to reach it. Below that, a Titan's weak
	# point being over the horizon of the frame is the scale doing its job, not a
	# framing bug — so don't assert it and don't cry wolf about it.
	# Every stone and every rung, in world and on screen: "the hunter hangs
	# beside its stone" is a claim about two positions, so print both.
	print("RUNGS %s" % [view.get("_climb_points")])
	var cps: Dictionary = view.get("_climb_points")
	for h in cps.keys():
		var cw: Vector3 = cps[h]
		if not cam.is_position_behind(cw):
			print("CLIMB%d screen=(%d, %d)" % [int(h), int(cam.unproject_position(cw).x), int(cam.unproject_position(cw).y)])
	var stones: Array = view.get("_float_stones")
	for k in range(stones.size()):
		var st: Node3D = stones[k]
		var sp: String = "behind" if cam.is_position_behind(st.position) 			else "(%d, %d)" % [int(cam.unproject_position(st.position).x), int(cam.unproject_position(st.position).y)]
		print("STONE%d world=%v screen=%s" % [k, st.position, sp])
	var sigil: Node3D = view.get("_sigil")
	if sigil != null and sigil.visible:
		var me := int(view.call("_me"))
		var mine: float = float((hunters[me] as Dictionary)["home"].y) if me < hunters.size() else 0.0
		if mine > 0.5 and sigil.position.y - mine <= 3.5:
			marks.append(["sigil", sigil.position])
		else:
			print("VIS n/a sigil: hunter is %.1f below it — out of frame by design" % (
				sigil.position.y - mine))
	for m in marks:
		var world: Vector3 = m[1]
		if cam.is_position_behind(world):
			print("VIS FAIL %s: behind the camera" % m[0])
			continue
		var p: Vector2 = cam.unproject_position(world)
		var on: bool = p.x > 312 and p.x < vp.x - 8 and p.y > 140 and p.y < vp.y - 8
		# the bottom-right block is party + turn buttons
		if p.x > vp.x - 320 and p.y > vp.y - 220:
			on = false
		print("VIS %s %s: (%d, %d)" % ["OK" if on else "FAIL", m[0], int(p.x), int(p.y)])


## Feed a real key press through the input system, so this exercises the same path
## a player's keyboard does rather than calling the handler directly.
func _press(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)


## The first RichTextLabel under a node — a card's rules body.
func _find_rich(node: Node) -> RichTextLabel:
	if node is RichTextLabel:
		return node as RichTextLabel
	for c in node.get_children():
		var hit := _find_rich(c)
		if hit != null:
			return hit
	return null


## Every Label / RichTextLabel string under a node, in tree order.
func _all_text(node: Node) -> Array:
	var out: Array = []
	if node == null:
		return out
	if node is Label:
		out.append((node as Label).text)
	elif node is RichTextLabel:
		out.append((node as RichTextLabel).get_parsed_text())
	for c in node.get_children():
		out += _all_text(c)
	return out


## The first CardView in the hand rail, or null if the hand hasn't been built.
func _first_card(view: Node) -> Control:
	if view == null:
		return null
	var hand := view.get_node_or_null("%Hand")
	if hand == null:
		return null
	for c in hand.get_children():
		if c is CardView:
			return c as Control
	return null


## The first node at or under `root` that has `prop`. The 3D views are mounted
## by a router, so "the campfire" is not a fixed path from the scene root.
func _find_with(root: Node, prop: String) -> Node:
	if root.get(prop) != null:
		return root
	for c in root.get_children():
		var hit := _find_with(c, prop)
		if hit != null:
			return hit
	return null


func _capture() -> void:
	if _wide and current_scene != null and current_scene.get("_want_third") != null:
		# Hold the establishing shot instead of falling in to the shoulder cam,
		# so the whole beast is in frame — the 2026-09-22 graphics spike.
		current_scene.set("_want_third", false)
		current_scene.set("_user_framed", true)
	for _i in 15:  # let the scene lay out and draw
		await process_frame
	await _await_camera(current_scene)
	if _bake and current_scene != null and current_scene.has_method("bake_arena"):
		print(current_scene.call("bake_arena"))
	if _wide and current_scene != null and current_scene.has_method("_take_manual_control"):
		current_scene.call("_take_manual_control")
		current_scene.set("_dist", float(current_scene.get("_dist")) * 2.6)
		current_scene.set("_pan", Vector3(0, float(current_scene.get("_beast_height")) * 0.35, 0))
		current_scene.call("_apply_orbit")
		for _i in 20:
			await process_frame
	if _anim != "" and current_scene != null:
		var ap: AnimationPlayer = current_scene.get("_beast_anim")
		var parts := _anim.split("@")
		if ap == null or not ap.has_animation(parts[0]):
			print("ANIM n/a: %s" % _anim)
		else:
			ap.play(parts[0])
			ap.seek(float(parts[1]) if parts.size() > 1 else 0.0, true)
			ap.pause()
			print("ANIM %s" % _anim)
			for _i in 2:
				await process_frame
	if _shade != "":
		_apply_shade(current_scene)
		for _i in 3:
			await process_frame
	for _t in _endturns:
		if current_scene == null or not current_scene.has_method("_end_turn"):
			break
		current_scene.call("_end_turn")
		# enemyat=S: a frame from INSIDE the beast's turn (wind-up, bite, number,
		# new hand), timed on the wall clock the view's own staging runs on.
		if _enemyat >= 0.0 and _t == _endturns - 1:
			# On the view's own beast-turn clock while one is playing, so the
			# frame is the same beat on every machine; wall clock otherwise.
			var t0 := Time.get_ticks_msec()
			while true:
				var st = current_scene.get("_enemy_stage")
				if st != null and String(st) != "":
					if float(current_scene.get("_enemy_t")) >= _enemyat:
						break
				elif Time.get_ticks_msec() - t0 >= int(_enemyat * 1000.0):
					break
				await process_frame
			# Freeze the view (its clock, tweens, clips) so the capture frame is
			# this beat and not the next slow software-rendered one.
			current_scene.process_mode = Node.PROCESS_MODE_DISABLED
			print("ENEMYAT %.2fs stage=%s beats=%s" % [_enemyat, str(current_scene.get("_enemy_stage")), str(current_scene.get("_enemy_beats"))])
			await _save_and_quit()
			return
		for _i in 90:   # the beast's turn plays out, then the new hand deals
			await process_frame
		_hand_geometry(current_scene)
	_hand_geometry(current_scene)
	if _taps:
		_tap_check(current_scene)
	if _slot >= 0 and current_scene != null and current_scene.has_method("_switch_to"):
		current_scene.call("_switch_to", _slot)
		# snap rather than wait: this harness runs frames as fast as it can, so the
		# real-time ease barely advances and every measurement would be mid-glide.
		if current_scene.has_method("snap_camera"):
			current_scene.call("snap_camera")
		for _i in 4:
			await process_frame
		print("SLOT active=%s lock=%s pivot=%s at=%s" % [str(current_scene.get("_active_slot")), str(current_scene.get("_lock_slot")), str(current_scene.get("_pivot")), str(current_scene.call("_lock_point"))])
	# 3dcampfire hold=upgrade / hold=remove — open the campfire's card chooser,
	# which is a click the harness cannot otherwise perform and is now the whole
	# deck screen rather than a list of names.
	if _state == "3dcampfire" and _hold in ["upgrade", "remove"] and current_scene != null:
		# The campfire is mounted BY game_3d, so current_scene is the router and
		# the view is somewhere under it. Found by the property rather than by a
		# node path, which would break the next time the router is rearranged.
		var cf := _find_with(current_scene, "_deck_pick")
		if cf == null:
			print("CAMPFIRE no view with a card picker under %s" % current_scene.name)
		else:
			cf.set("_deck_pick", _hold)
			cf.call("_refresh")
			for _p in 3:
				await process_frame
			print("CAMPFIRE picker open for %s" % _hold)

	# Console commands BEFORE the hover, because most of them change the hand
	# and a card lifted out of the old one is a card that no longer exists.
	if _console != "" and current_scene != null:
		# Recursive: the 3D views are mounted by a router, so the console is a
		# grandchild at a campfire and a direct child in a fight.
		var dc := current_scene.find_child("DevConsole", true, false)
		if dc == null:
			print("CONSOLE none attached to this view")
		else:
			for cmd in _console.split(";", false):
				var said: String = dc.call("run", String(cmd).strip_edges())
				# Strip the bbcode; this goes to a terminal, not a RichTextLabel.
				var re := RegEx.new()
				re.compile("\\[/?[^\\]]*\\]")
				print("CONSOLE %s -> %s" % [String(cmd).strip_edges(),
					re.sub(said, "", true).replace("\n", " | ")])
			var live := _midair > 0.0 or _touch_k > 0
			if _midair > 0.0:
				await _freeze_midair(current_scene, _midair)
			elif _touch_k > 0:
				await _freeze_after_touchdown(current_scene, _touch_k, _touch_s)
			elif _land > 0:
				await _freeze_at_landing(current_scene, _land)
			for _c in (0 if live else 3):
				await process_frame
			# A `climb` starts a real-time hop: shoot where it lands, not mid-air.
			var t0 := Time.get_ticks_msec()
			while not live and current_scene.has_method("_followed_is_airborne") \
					and bool(current_scene.call("_followed_is_airborne")) \
					and Time.get_ticks_msec() - t0 < 20000:
				await process_frame
			if not live:
				await _await_camera(current_scene)

	# devzoom=N: how close the dev free camera gets. Turns Dev on, rolls the
	# wheel N times at the centre of the screen, and settles the chase.
	if _devzoom > 0 and current_scene != null and current_scene.has_method("snap_camera"):
		Progress.set_dev_camera_enabled(true)
		current_scene.call("_sync_dev_camera_tag")
		var vp := get_root().get_visible_rect().size
		for _z in _devzoom:
			var wu := InputEventMouseButton.new()
			wu.button_index = MOUSE_BUTTON_WHEEL_UP
			wu.pressed = true
			wu.position = vp * Vector2(0.5, 0.45)
			Input.parse_input_event(wu)
		await process_frame
		await process_frame
		if _devorbit != 0.0:
			current_scene.set("_yaw_target",
				float(current_scene.get("_yaw_target")) + deg_to_rad(_devorbit))
		current_scene.call("snap_camera")
		await process_frame
		print("DEVZOOM %d wheel-ups -> dist %.2f" % [_devzoom, float(current_scene.get("_dist"))])

	# devfly=secs: how far the dev camera's WASD gets in a fixed real time.
	if _devfly > 0.0 and current_scene != null and current_scene.has_method("snap_camera"):
		Progress.set_dev_camera_enabled(true)
		current_scene.call("_sync_dev_camera_tag")
		var p0: Vector3 = current_scene.get("_pan")
		var kd := InputEventKey.new()
		kd.keycode = KEY_W
		kd.pressed = true
		Input.parse_input_event(kd)
		await create_timer(_devfly).timeout
		var ku := InputEventKey.new()
		ku.keycode = KEY_W
		ku.pressed = false
		Input.parse_input_event(ku)
		await process_frame
		current_scene.call("snap_camera")
		await process_frame
		print("DEVFLY W held %.1fs -> pivot moved %.2f" % [_devfly,
			(current_scene.get("_pan") as Vector3).distance_to(p0)])

	if _hopevery > 0.0:
		_hop_loop()
	if _strikeevery > 0.0:
		_struck_loop()

	if not _deathat.is_empty():
		await _shoot_death()
		return

	if not _idleat.is_empty():
		await _shoot_idle()
		return

	if _closeup >= 0:
		await _shoot_closeup()
		return

	if not _turnat.is_empty() or not _strikeat.is_empty():
		await _shoot_beast()
		return

	# thenend=N: the beast's turn resolved against a board console= set up (say,
	# a hunter climbed into a move's reach), with the log open as the proof.
	if _thenend > 0 and current_scene != null and current_scene.has_method("_end_turn"):
		current_scene.set("_log_expanded", true)
		for _t in _thenend:
			current_scene.call("_end_turn")
			for _i in 90:
				await process_frame
		await _await_camera(current_scene)

	# miss=1: play the first timed card in hand and fail its timing, through the
	# same circle a player taps, so the shot shows what a miss leaves behind:
	# the beast's HP, the hand and the discard count (Nick, 2026-09-29: a miss
	# plays the plain value and you keep the card).
	if (_miss or _nail) and current_scene != null and current_scene.has_method("_on_card_tapped"):
		var mc: Combat = Session.host._run.combat
		var mhand: Array = Session.client.private.get("slots", [{}])[0].get("hand", [])
		var mi := -1
		for i in range(mhand.size()):
			if bool((mhand[i] as Dictionary).get("timed", false)):
				mi = i
				break
		if mi < 0:
			print("MISS no timed card in hand")
		else:
			var mps: PlayerState = mc.players[int(current_scene.call("_cmd_slot"))]
			var hp0 := mc.boss.hp
			var disc0 := mps.discard_pile.size()
			var name0 := String((mhand[mi] as Dictionary).get("name", "?"))
			current_scene.set("_log_expanded", true)  # the log line is the proof of what happened
			var mrow: Node = current_scene.get("_hand_row")
			current_scene.call("_on_card_tapped", mhand[mi], mrow.get_child(mi))
			await process_frame
			var mcircle = current_scene.get("_circle")
			if mcircle != null:
				mcircle.call("_finish", Combat.TIMING_MISS if _miss else Combat.TIMING_PERFECT)
			for _i in 20:
				await process_frame
			print("MISS %s (%s): beast hp %d -> %d, discard %d -> %d" % [name0, "miss" if _miss else "perfect", hp0, mc.boss.hp,
				disc0, mps.discard_pile.size()])

	# fly=N,M: tap each card in turn (indices read against the hand as it
	# stands then). A played card resolves on the tap: the flight to its target
	# was reverted on Nick's word (2026-09-29 20:59, "feel really bad").
	if _flyi >= 0 and current_scene != null and current_scene.has_method("_on_card_tapped"):
		for fi in _flys:
			var fhand: Array = Session.client.private.get("slots", [{}])[0].get("hand", [])
			var frow: Node = current_scene.get("_hand_row")
			if fi >= fhand.size() or frow == null or fi >= frow.get_child_count():
				print("FLY no card %d in hand" % fi)
				break
			var fcard: Dictionary = fhand[fi]
			current_scene.call("_on_card_tapped", fcard, frow.get_child(fi))
			print("FLY %s resolved on the tap" % String(fcard.get("name", "?")))
			for _i in 20:   # the hand settles before the next tap
				await process_frame

	# Carry a card. Driven by calling the view's own drag handlers with real
	# InputEvents rather than by poking at positions, so what is photographed is
	# the code path a hand actually takes.
	if _drag != "" and current_scene != null:
		var parts: PackedStringArray = _drag.split(",", false)
		var hand2 := current_scene.get_node_or_null("%Hand")
		if hand2 == null or parts.size() < 3:
			print("DRAG needs drag=<card>,<x>,<y> and a hand")
		else:
			var which := clampi(int(parts[0]), 0, hand2.get_child_count() - 1)
			var cv: Control = hand2.get_child(which)
			var to := Vector2(float(parts[1]), float(parts[2]))
			var from: Vector2 = cv.get_global_rect().get_center()
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.position = from
			down.global_position = from
			# The REAL card dict, from the same private state the hand was built
			# from. It is only read on release, to decide what to play - but
			# passing {} meant the play branch blew up on a missing "index" and
			# looked like a bug in the drag rather than in this driver.
			var priv2: Dictionary = current_scene.call("_my_private")
			var hand_data: Array = priv2.get("hand", [])
			var cdata: Dictionary = hand_data[which] if which < hand_data.size() else {}
			current_scene.call("_card_pressed", down, cv, cdata)
			# Several steps, because the first one only crosses the slop.
			for step in range(1, 7):
				var at: Vector2 = from.lerp(to, float(step) / 6.0)
				var mm := InputEventMouseMotion.new()
				mm.position = at
				# global_position is what the view reads. Warping the real cursor
				# was the first approach and it does not work: the OS position
				# lags, and it is meaningless when the window has no focus.
				mm.global_position = at
				mm.relative = at - from.lerp(to, float(step - 1) / 6.0)
				current_scene.call("_drag_input", mm)
				await process_frame
			print("DRAG card %d carried to %s | rect=%s parent=%s z=%d"
				% [which, str(to), str(cv.get_global_rect()),
					str(cv.get_parent().name), cv.z_index])
			# drag=1,x,y,drop — let go, which is where the whole gesture either
			# plays the card or puts it back. Without this the release path
			# could only ever be reasoned about.
			if parts.size() > 3 and String(parts[3]) == "drop":
				var up := InputEventMouseButton.new()
				up.button_index = MOUSE_BUTTON_LEFT
				up.pressed = false
				up.position = to
				up.global_position = to
				current_scene.call("_drag_input", up)
				for _r in 6:
					await process_frame
				var hand3 := current_scene.get_node_or_null("%Hand")
				print("DROP at %s -> hand now %d card(s)"
					% [str(to), 0 if hand3 == null else hand3.get_child_count()])
			for _d in 3:
				await process_frame

	if _hover >= 0 and current_scene != null:
		var hand := current_scene.get_node_or_null("%Hand")
		if hand != null and _hover < hand.get_child_count():
			current_scene.set("_hand_hover", hand.get_child(_hover))
			current_scene.call("_layout_hand")
			for _i in 3:
				await process_frame
			# the lift glides (combat_3d.FAN_GLIDE_SECS): shoot it risen, not halfway
			await create_timer(float(current_scene.get_script().get_script_constant_map().get("FAN_GLIDE_SECS", 0.2)) + 0.05).timeout
			print("HOVER card %d lifted" % _hover)
	# press=F8,F8 presses in turn, so a toggle can be shown going AND coming back.
	for pk in (_press_key.split(",", false) if _press_key != "" else PackedStringArray()):
		var code := OS.find_keycode_from_string(pk)
		if code == KEY_NONE:
			print("PRESS unknown key '%s'" % pk)
		else:
			_press(code)
			# Enough for the note to draw; a software-rendered frame here is
			# ~0.2 s, so more would outlive F8's one-second note.
			for _i in 4:
				await process_frame
			print("PRESS %s" % pk)
	if _state.begins_with("3d") and _state not in ["3dmap", "3dloop"]:
		_report_visibility(current_scene)
	if _state in ["3dosu", "3dbar", "3dslide"]:  # open a timed card's window and hold it there
		var tv := current_scene
		if _state == "3dosu":
			# Partway up, which is where the path gets long: from a card at the
			# bottom of the screen to a hold near a Titan's sigil is most of a
			# frame, and that is the case where a note used to fall off the top.
			# rest=1 leaves both on the ground, where a fight opens: the hunter
			# stands lowest on screen, right over the hand.
			var cu: Combat = Session.host._run.combat
			if not _rest:
				cu.players[0].foothold = maxi(int(cu.boss.weak_point_height * 0.55), 1)
				cu.players[1].foothold = maxi(int(cu.boss.weak_point_height * 0.35), 1)
			Session.host._broadcast_state()
			await process_frame
			await process_frame
			# And with the camera CUT IN on the hunter, which is where this really
			# bites: picking someone pulls the shot to ~7 units, and from there the
			# hold a card reaches for is a long way outside the frame.
			tv.call("_focus_camera")
			tv.call("snap_camera")
			await process_frame
		if _state == "3dslide":
			# Every timed card that climbs enough to BE a slider lives in the
			# reward pool, so an opening hand never holds one. Deal one.
			var c3: Combat = Session.host._run.combat
			c3.players[0].hand.push_front(Content.make_card("grand_leap"))
			Session.host._broadcast_state()
			await process_frame
			await process_frame
		tv.call("snap_camera")
		await process_frame
		if _state == "3dosu":
			# Let the hunters' hops to their new footholds land first: the notes
			# are laid out around the hunter's on-screen rect at the tap, and a
			# tap mid-hop laid them round where the hunter no longer was.
			await create_timer(1.0).timeout
			tv.call("snap_camera")
			await process_frame
		var hand: Array = Session.client.private.get("slots", [{}])[0].get("hand", [])
		# 3dosu wants the most WINDOWS (a one-window card cannot show a chain);
		# 3dslide wants the most CLIMB, since a long haul is what becomes a hold.
		var timed_at := -1
		var best := 0
		for i in range(hand.size()):
			var c: Dictionary = hand[i]
			if not bool(c.get("timed", false)):
				continue
			var n := int((c.get("base", {}) as Dictionary).get("grip", 0)) if _state == "3dslide" else int(c.get("timed_hits", 1))
			if n > best:
				best = n
				timed_at = i
		if timed_at < 0:
			print("TIMING no timed card in hand — nothing to show")
		else:
			var row: Node = tv.get("_hand_row")
			var cv: Node = row.get_child(timed_at)
			tv.call("_on_card_tapped", hand[timed_at], cv)
			# hold= parks the note straight away: under a software renderer a
			# frame can take a tenth of a second, and 26 of them closed the
			# whole window before the shot was taken.
			for _i in (1 if _hold != "" else 26):   # part-way through the approach
				await process_frame
			var circle = tv.get("_circle")
			# Park the note at a chosen point in its life so a shot can show the
			# early state and the hittable state side by side. Without this every
			# screenshot catches it a few frames in, which is exactly the state
			# that used to LOOK hittable and was not.
			if circle != null and _hold != "":
				var park := HitCircle.APPROACH_SECONDS
				if _hold == "early":
					park = HitCircle.APPROACH_SECONDS * 0.25
				elif _hold == "late":
					park = HitCircle.APPROACH_SECONDS + HitCircle.GOOD_WINDOW * 0.8
				circle.set("_t", park)
				circle.set_process(false)   # and keep it there for the shot
				circle.queue_redraw()
				await process_frame
			print("TIMING style=%s card=%s windows=%d circle_live=%s"
				% [Progress.timing_style(), String((hand[timed_at] as Dictionary).get("name", "?")),
				   int((hand[timed_at] as Dictionary).get("timed_hits", 1)),
				   str(circle != null and circle.call("is_live"))])
			if _state == "3dosu" and circle != null:
				# How many taps and whether a drag, by the card's cost (Nick, 2026-09-29).
				var card_open: Dictionary = hand[timed_at]
				var plan: Vector2i = tv.call("timing_plan", int(card_open.get("cost", 0)),
					int(card_open.get("timed_hits", 1)), int(tv.call("card_climb_for", card_open)))
				print("TIMING notes: live=%d  plan=%d taps%s  drag_from=%d"
					% [(circle.get("_notes") as PackedVector3Array).size(), plan.x,
					   " + drag" if plan.y > 0 else "", int(circle.get("_drag_from"))])
				# Every note must be ON the screen. One you cannot see is not a
				# timing test, it is a guaranteed miss.
				var frame := Rect2(Vector2.ZERO, (circle as Control).size)
				var off: Array[String] = []
				var raw_off: Array[String] = []
				var cam3: Camera3D = tv.get("_cam")
				var live_notes: PackedVector3Array = circle.get("_notes")
				for i in range(live_notes.size()):
					var drawn: Vector2 = circle.call("_screen", i)
					if not frame.has_point(drawn):
						off.append(str(i + 1))
					if circle.get("_flat").is_empty() \
							and not frame.has_point(cam3.unproject_position(live_notes[i])):
						raw_off.append(str(i + 1))
				# And none over the hand (Nick, 2026-09-29: "i do see timing over
				# the cards still"): the lowest note's bottom edge against the
				# top of the highest card.
				var low := -INF
				for i in range(live_notes.size()):
					low = maxf(low, (circle.call("_screen", i) as Vector2).y + HitCircle.TARGET_RADIUS)
				var htop: float = tv.call("_hand_top")
				print("TIMING lowest note bottom=%d  hand top=%d  %s" % [int(low), int(htop),
					"clear of the hand" if low <= htop else "OVER THE HAND"])
				print("TIMING on screen: %s  (unclamped would lose: %s)" % [
					"all" if off.is_empty() else "MISSING " + ", ".join(off),
					"none" if raw_off.is_empty() else ", ".join(raw_off)])
			if _state == "3dslide" and circle != null:
				# Press on the beat, then walk the follower down the path and let
				# go at three places: held to the end, let go just past the rescue
				# mark, and let go at the start.
				print("TIMING slider=%s" % str(circle.get("_slider")))
				for probe in [["held to the end", 1.0, Combat.TIMING_PERFECT],
						["let go late", 0.80, Combat.TIMING_GOOD],
						["let go early", 0.20, Combat.TIMING_MISS]]:
					var got := [-99]
					var pc := HitCircle.new()
					get_root().add_child(pc)
					pc.resolved.connect(func(q: int) -> void: got[0] = q)
					pc.begin(0.0, tv.get("_cam"),
						PackedVector3Array([Vector3.ZERO, Vector3(0, 2, 0)]), true)
					pc.set("_t", HitCircle.APPROACH_SECONDS)
					pc.call("_fire")                     # the press
					pc.set("_slide", float(probe[1]))
					if float(probe[1]) >= 1.0:
						pc.call("_finish", pc.get("_press_quality"))
					else:
						var up := InputEventMouseButton.new()
						up.button_index = MOUSE_BUTTON_LEFT
						up.pressed = false
						pc.call("_gui_input", up)
					# The burst label a player would actually SEE for this release --
					# a dropped hold (let go before the rescue mark) used to read
					# "TOO EARLY"/"TOO LATE" off the press's own stale timing sign,
					# never "LET GO", however dead-on-beat the press was.
					var shown := HitCircle.burst_label(int(pc.get("_burst_grade")),
						bool(pc.get("_burst_dropped")), pc.call("_offset") < 0.0)
					print("TIMING   %-16s -> %s  %s  burst=\"%s\"" % [probe[0], _quality_name(int(got[0])),
						"OK" if int(got[0]) == int(probe[2])
						else "FAIL want " + _quality_name(int(probe[2])), shown])
					# Leave the dropped-hold circle live for the state's own final
					# screenshot, so the burst text above is a rendered pixel, not
					# just a printed claim -- see design/files/frames/fixer/.
					if String(probe[0]) != "let go early":
						pc.queue_free()
			if _state == "3dosu" and circle != null:
				# It must be able to RECEIVE the tap, not just draw.
				print("TIMING circle takes taps: %s"
					% str(int(circle.get("mouse_filter")) == Control.MOUSE_FILTER_STOP))
				# The window a STREAM note gets, in milliseconds, against the wait
				# it used to impose. This is the number the bug was hiding in.
				print("TIMING windows: perfect +/-%dms, good +/-%dms; a note after a hit is hittable from %dms"
					% [int(HitCircle.PERFECT_WINDOW * 1000), int(HitCircle.GOOD_WINDOW * 1000),
					   int(maxf(HitCircle.STREAM_BEAT - HitCircle.GOOD_WINDOW, 0.0) * 1000)])
				# A click nowhere near the live note must be IGNORED, not judged.
				var stray := [-99]
				var sc := HitCircle.new()
				get_root().add_child(sc)
				sc.resolved.connect(func(q: int) -> void: stray[0] = q)
				sc.begin(0.0, tv.get("_cam"), PackedVector3Array([Vector3.ZERO, Vector3(0, 2, 0)]))
				sc.set("_t", HitCircle.APPROACH_SECONDS)
				var far := InputEventMouseButton.new()
				far.button_index = MOUSE_BUTTON_LEFT
				far.pressed = true
				far.position = sc.call("_screen", 0) + Vector2(HitCircle.HIT_RADIUS * 3.0, 0.0)
				sc.call("_gui_input", far)
				print("TIMING stray click far from the note: %s"
					% ("ignored" if int(stray[0]) == -99 else "JUDGED as " + _quality_name(int(stray[0]))))
				sc.queue_free()
				# Grade three taps by moving the clock rather than the mouse: the
				# harness runs frames far faster than real time, so waiting for the
				# ring to land would never happen.
				for probe in [["dead centre", HitCircle.APPROACH_SECONDS, Combat.TIMING_PERFECT],
						["just off", HitCircle.APPROACH_SECONDS + HitCircle.PERFECT_WINDOW * 1.6,
							Combat.TIMING_GOOD],
						["way early", HitCircle.APPROACH_SECONDS - HitCircle.GOOD_WINDOW * 2.0,
							Combat.TIMING_MISS]]:
					# An Array, not an int: a GDScript lambda captures by VALUE, so
					# assigning to a plain local inside it changes nothing out here.
					var got := [-99]
					var probe_circle := HitCircle.new()
					get_root().add_child(probe_circle)
					probe_circle.resolved.connect(func(q: int) -> void: got[0] = q)
					probe_circle.begin(0.0, tv.get("_cam"), PackedVector3Array([Vector3.ZERO]))
					probe_circle.set("_t", float(probe[1]))
					probe_circle.call("_fire")
					print("TIMING   %-12s -> %s  %s" % [probe[0], _quality_name(int(got[0])),
						"OK" if int(got[0]) == int(probe[2])
						else "FAIL want " + _quality_name(int(probe[2]))])
					probe_circle.queue_free()
	if _state == "3dfocus":  # picking a hunter must be a camera MOVE, not a nudge
		var fv := current_scene
		fv.call("snap_camera")
		await process_frame
		var before: float = float(fv.get("_dist"))
		var px0: float = float((fv.get("_pivot") as Vector3).x)
		fv.call("_switch_to", 1 - int(fv.get("_active_slot")))
		await process_frame
		var punched: float = float(fv.get("_dist"))
		var px1: float = float((fv.get("_pivot") as Vector3).x)
		for _i in 90:                       # it must NOT drift back out
			await process_frame
		var settled: float = float(fv.get("_dist"))
		print("FOCUS dist %.1f -> %.1f (in %d%%) -> %.1f after 90 frames | pivot x %.2f -> %.2f  %s"
			% [before, punched, int(round(100.0 * punched / maxf(before, 0.001))), settled,
			   px0, px1,
			   "OK" if (punched < before * 0.5 and absf(settled - punched) < 0.5
				   and absf(px1 - px0) > 0.5) else "FAIL"])
		# Fly the camera away, then re-pick the hunter you already hold: that is
		# the one gesture that has to bring you back.
		fv.set("_pan", Vector3(9.0, 4.0, 6.0))
		fv.set("_dist", 40.0)
		await process_frame
		fv.call("_switch_to", int(fv.get("_active_slot")))
		await process_frame
		var back: float = float(fv.get("_dist"))
		var pan_now: Vector3 = fv.get("_pan")
		print("FOCUS re-pick after flying off: dist %.1f, pan %s  %s"
			% [back, str(pan_now),
			   "OK" if (absf(back - settled) < 0.5 and pan_now == Vector3.ZERO) else "FAIL"])
	if _state == "3dfreecam":  # WHERE on the screen does a drag reach the camera?
		# Player is now the default with nothing set (request 2026-09-24-2155,
		# Progress.dev_camera_enabled) -- this harness exists to test the free
		# camera itself, so force Dev on the scratch config it already uses
		# rather than have every spot below read DEAD by default and prove
		# nothing.
		Progress.set_dev_camera_enabled(true)
		var cv := current_scene
		var vw := float(_size.x) if _size != Vector2i.ZERO else float(get_root().size.x)
		var vh := float(_size.y) if _size != Vector2i.ZERO else float(get_root().size.y)
		var spots := {
			"centre": Vector2(vw * 0.5, vh * 0.45),
			"sky-left": Vector2(vw * 0.30, vh * 0.18),
			"party-panel": Vector2(vw * 0.13, vh * 0.10),
			"over-cards": Vector2(vw * 0.50, vh * 0.82),
			"ground-gap": Vector2(vw * 0.50, vh * 0.63),
			"gauge": Vector2(vw * 0.96, vh * 0.45),
			"top-bar": Vector2(vw * 0.55, vh * 0.05),
		}
		var stuck: Array[String] = []
		for label in spots:
			var at: Vector2 = spots[label]
			var y0: float = float(cv.get("_yaw"))
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.position = at
			Input.parse_input_event(down)
			await process_frame
			for _i in 4:
				var mm := InputEventMouseMotion.new()
				mm.position = at
				mm.relative = Vector2(20.0, 0.0)
				Input.parse_input_event(mm)
				await process_frame
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			up.position = at
			Input.parse_input_event(up)
			await process_frame
			var moved := absf(float(cv.get("_yaw")) - y0) > 0.001
			print("FREECAM %-13s %s" % [label, "drags" if moved else "DEAD"])
			if not moved:
				stuck.append(label)
		# The party cards and the hand are meant to eat their own clicks — you
		# select a hunter and play a card with them. Anywhere ELSE that refuses a
		# drag is a bug, and the top bar was one.
		var expected := ["party-panel", "over-cards"]
		var wrong: Array[String] = []
		for z in stuck:
			if not expected.has(z):
				wrong.append(z)
		print("FREECAM dead: %s  |  unexpected: %s" % [
			"none" if stuck.is_empty() else ", ".join(stuck),
			"none" if wrong.is_empty() else ", ".join(wrong)])
		var pan0: Vector3 = cv.get("_pan")
		var mid := Vector2(vw * 0.5, vh * 0.45)
		var rdn := InputEventMouseButton.new()
		rdn.button_index = MOUSE_BUTTON_RIGHT
		rdn.pressed = true
		rdn.position = mid
		Input.parse_input_event(rdn)
		await process_frame
		for _i in 4:
			var pm := InputEventMouseMotion.new()
			pm.position = mid
			pm.relative = Vector2(18.0, 10.0)
			Input.parse_input_event(pm)
			await process_frame
		var rup := InputEventMouseButton.new()
		rup.button_index = MOUSE_BUTTON_RIGHT
		rup.pressed = false
		rup.position = mid
		Input.parse_input_event(rup)
		await process_frame
		var pan1: Vector3 = cv.get("_pan")
		# WASD: hold each key across a few frames and watch the offset move.
		var flew := {}
		for key in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_E, KEY_Q]:
			var was: Vector3 = cv.get("_pan")
			Input.action_press("ui_accept")   # keep the tree awake
			Input.action_release("ui_accept")
			var kd := InputEventKey.new()
			kd.keycode = key
			kd.pressed = true
			Input.parse_input_event(kd)
			for _i in 5:
				await process_frame
			var ku := InputEventKey.new()
			ku.keycode = key
			ku.pressed = false
			Input.parse_input_event(ku)
			await process_frame
			flew[OS.get_keycode_string(key)] = (cv.get("_pan") as Vector3).distance_to(was) > 0.001
		var dead: Array[String] = []
		for k in flew:
			if not bool(flew[k]):
				dead.append(str(k))
		print("FREECAM wasd: %s" % ("all six move the camera" if dead.is_empty()
			else "DEAD: " + ", ".join(dead)))
		# The sweep deliberately drags, pans and flies the camera into the desert,
		# and clicks land on cards along the way. Put it back so the PNG this state
		# saves is a picture of the fight rather than of the stress test.
		cv.set("_pan", Vector3.ZERO)
		cv.set("_yaw", 0.0)
		cv.set("_user_framed", false)
		if cv.has_method("snap_camera"):
			cv.call("snap_camera")
		await process_frame
		cv.call("_switch_to", 1 - int(cv.get("_active_slot")))
		await process_frame
		var pan2: Vector3 = cv.get("_pan")
		print("FREECAM pan %s -> %s %s | select clears it: %s" % [str(pan0), str(pan1),
			"panned" if pan0.distance_to(pan1) > 0.001 else "STUCK",
			"yes" if pan2 == Vector3.ZERO else "NO"])
	if _state == "3dswap":  # prove the swap keybinds actually reach the view
		var vw := current_scene
		var before: int = int(vw.get("_active_slot"))
		_press(KEY_TAB)
		await process_frame
		var after_tab: int = int(vw.get("_active_slot"))
		_press(KEY_1)
		await process_frame
		var after_1: int = int(vw.get("_active_slot"))
		_press(KEY_2)
		await process_frame
		var after_2: int = int(vw.get("_active_slot"))
		print("SWAP start=%d tab=%d key1=%d key2=%d  %s" % [before, after_tab, after_1, after_2,
			"OK" if (after_tab != before and after_1 == 0 and after_2 == 1) else "FAIL"])

		# Space ends the turn. Checked against the HOST's player state rather than
		# the button, because solo flips to the other hunter straight after and the
		# button then shows THEIR turn.
		var slot: int = int(vw.get("_active_slot"))
		var combat = Session.host._run.combat
		var ended_before: bool = combat.players[slot].ended_turn
		_press(KEY_SPACE)
		await process_frame
		print("SPACE slot=%d ended %s -> %s  %s" % [slot, ended_before,
			combat.players[slot].ended_turn,
			"OK" if (not ended_before and combat.players[slot].ended_turn) else "FAIL"])
		for _i in 3:
			await process_frame
	if _state == "3dcross":  # prove an act boundary leaves somewhere to walk to
		var vc := current_scene
		var rc: Run = Session.host._run
		var open: int = (vc.get("_nodes") as Dictionary).size()
		print("CROSS row=%d type=%s avail=%s drawn_act=%d open_nodes=%d title=%s  %s" % [
			rc.map_row, rc.map.node_at(rc.map_row, rc.map_col).get("type", "?"),
			str(rc.available_nodes()), int(vc.get("_act")), open,
			vc.get("_title").text,
			"OK" if (open > 0 and open == rc.available_nodes().size()) else "FAIL"])
		for _i in 3:
			await process_frame
	if _state == "3drebind":  # prove the settings menu can actually rebind a key
		var vr := current_scene
		# Nick's own keybinds live in user://progress.cfg. Put back exactly what
		# was there — a screenshot must never rewrite the player's settings.
		var saved := {}
		for k in Progress.KEYBINDS:
			saved[String((k as Dictionary)["id"])] = Progress.keybind(String((k as Dictionary)["id"]))
		vr.call("_open_settings")
		for _i in 4:
			await process_frame
		var row: Button = (vr.get("_rebind_btns") as Dictionary)["end_turn"]
		row.emit_signal("pressed")           # tap the key button
		await process_frame
		var listening: String = String(vr.get("_rebinding"))
		_press(KEY_E)                        # and press the key to bind
		await process_frame
		var bound: int = Progress.keybind("end_turn")
		var label: String = row.text
		print("REBIND listening=%s bound=%s label=%s  %s" % [listening,
			OS.get_keycode_string(bound), label,
			"OK" if (listening == "end_turn" and bound == KEY_E and label == "E") else "FAIL"])
		for id: String in saved:
			Progress.set_keybind(id, int(saved[id]))
		for _i in 4:
			await process_frame
	if _state == "3dsettings":  # the settings overlay behind the Menu button
		var vs := current_scene
		if vs != null and vs.has_method("_open_settings"):
			vs.call("_open_settings")
		for _i in 4:
			await process_frame
	if _state == "3dinspect":  # open the card inspector on the first card in hand
		var vi := current_scene
		# Solo (which this harness always runs) nests each hunter's hand under
		# slots[]; co-op sends a flat "hand". Handle both.
		var priv: Dictionary = Session.client.private
		var hand: Array = priv.get("hand", [])
		if hand.is_empty() and priv.has("slots"):
			var slots: Array = priv["slots"]
			if not slots.is_empty():
				hand = (slots[0] as Dictionary).get("hand", [])
		# Driven by a real RIGHT-CLICK on the card, not by calling the handler:
		# right-click has to open the inspector without also playing the card, and
		# only a genuine event through the GUI proves both halves.
		var card: Control = _first_card(vi)
		if card != null:
			var c := card.get_global_rect().get_center()
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_RIGHT
			ev.pressed = true
			ev.position = c
			ev.global_position = c
			Input.parse_input_event(ev)
			for _i in 4:
				await process_frame
			var opened: bool = vi.get("_detail") != null and is_instance_valid(vi.get("_detail"))
			print("RIGHTCLICK opened_inspector=%s  %s" % [opened, "OK" if opened else "FAIL"])
			# And a right-click ON A KEYWORD should answer that keyword alone.
			# Faked at the hover level because driving the pointer onto the exact
			# glyph is brittle; everything downstream of the hover is the real path.
			# The inspector opened above covers the screen, so close it first or
			# the next click lands on the overlay instead of on the card.
			vi.call("_close_overlay")
			for _i in 2:
				await process_frame
			card.set("_hover_meta", "kw:timed")
			Input.parse_input_event(ev)
			for _i in 4:
				await process_frame
			var panel: Node = vi.get("_detail")
			var words: Array = []
			for n in _all_text(panel):
				words.append(n)
			var only_timed: bool = words.size() >= 2 and String(words[0]).contains("Timed") 					and not "".join(words).contains("Rhythm")
			print("KEYWORD panel=%s  %s" % [str(words).substr(0, 90),
				"OK" if only_timed else "FAIL"])

			# The card body now ACCEPTS the mouse so it can tell which keyword is
			# under it. That is exactly how you break playing cards, so prove both
			# left-click paths still reach the card: bare text, and the keyword
			# itself (which the RichTextLabel consumes and forwards by hand).
			vi.call("_close_overlay")
			for _i in 2:
				await process_frame
			var lmb := InputEventMouseButton.new()
			lmb.button_index = MOUSE_BUTTON_LEFT
			lmb.pressed = true
			lmb.position = c
			lmb.global_position = c
			Input.parse_input_event(lmb)
			await process_frame
			var lup := InputEventMouseButton.new()
			lup.button_index = MOUSE_BUTTON_LEFT
			lup.pressed = false
			lup.position = c
			lup.global_position = c
			Input.parse_input_event(lup)
			for _i in 3:
				await process_frame
			var body_click: bool = bool(card.get("_timing"))
			card.set("_timing", false)

			var rtl: RichTextLabel = _find_rich(card)
			var meta_click := false
			if rtl != null:
				rtl.meta_clicked.emit("kw:timed")
				await process_frame
				meta_click = bool(card.get("_timing"))
			print("LEFTCLICK body=%s on_keyword=%s  %s" % [body_click, meta_click,
				"OK" if (body_click and meta_click) else "FAIL"])
		elif vi != null and vi.has_method("_show_card_detail") and not hand.is_empty():
			vi.call("_show_card_detail", hand[0])
		for _i in 4:
			await process_frame
	if _state == "3dstrike" and _beat in ["loop", "impact"] and current_scene.has_method("_hunter_play"):
		await _strike_loop(current_scene)
		return
	if _state == "3dstrike":  # fire the 3D strike and catch the flash + dust
		var v3 := current_scene
		if v3 != null and v3.has_method("_strike"):
			v3.call("_strike", true)
		# The damage number rides the snapshot diff (hp dropped), which this state
		# fakes rather than actually dealing — so fire the popup directly too, or
		# the one state whose whole job is checking the juice would miss it.
		if v3 != null and v3.has_method("_damage_popup"):
			var sig: Node3D = v3.get("_sigil")
			var where: Vector3 = sig.position if sig != null else Vector3.ZERO
			v3.call("_damage_popup", 34, where, true, false)
			v3.call("_damage_popup", 11, where + Vector3(-1.6, -1.2, 0.0), false, true)
		# The hunter's side of the same beat, seeked to its extreme and held
		# there rather than hoping the shutter lands on it.
		if v3 != null and v3.has_method("_hunter_play") and _beat != "rest":
			var hs: Array = v3.get("_hunters")
			var cam: Camera3D = v3.get("_cam")
			var body: Node3D = (hs[_actor] as Dictionary).get("body") if _actor < hs.size() else null
			var at_rest := cam.unproject_position(body.global_position) if cam != null and body != null else Vector2.ZERO
			v3.call("_hunter_play", _actor, _beat)
			var tw: Tween = (v3.get("_act_tw") as Dictionary).get(_actor)
			if tw != null and strike_holds_beat(_play, _beat):
				tw.pause()
				tw.custom_step(float((v3.call("hunter_act_beat", _beat) as Dictionary)["out"]))
			if cam != null and body != null:
				print("ACT %s slot=%d screen %s -> %s (scale %s)" % [_beat, _actor, at_rest,
					cam.unproject_position(body.global_position), body.scale])
		if v3 != null:
			v3.set("_shake", 0.0)
		for _i in 3:
			await process_frame
	if _state == "3dloop":  # walk the router through a whole lap of the run
		var router := current_scene
		var run: Run = Session.host._run
		_router_is(router, "map", "Overworld3D")
		run.pick_node(int(run.available_nodes()[0]))
		Session.host._broadcast_state()
		await process_frame
		_router_is(router, "combat", "Combat3D")
		run.combat.boss.hp = 0
		run.combat.phase = Combat.Phase.OVER
		run.sync()
		Session.host._broadcast_state()
		await process_frame
		_router_is(router, "reward", "Location3D")
		if _hold != "reward":  # otherwise stop here so the handover can be seen
			while run.phase == Run.Phase.REWARD:
				for slot in range(run.player_count()):
					run.pick_reward(slot, 0)
			Session.host._broadcast_state()
			await process_frame
			_router_is(router, "map", "Overworld3D")
		for _k in 8:
			await process_frame
	# Swing the camera BEFORE the walk test, not after. Now that the player can
	# look around the region, "can you still click a landmark from over here" is
	# the actual risk — and applying the orbit afterwards tested the pick from the
	# default angle every time while appearing to sweep.
	if _orbit < 900.0:
		var vo0 := current_scene
		if vo0 != null and vo0.has_method("_apply_orbit"):
			vo0.set("_yaw", deg_to_rad(_orbit))
			vo0.set("_user_framed", true)   # don't let a refresh undo it
			vo0.call("_apply_orbit")
			for _j in 3:
				await process_frame
	if _state == "3dmap":  # prove the click -> walk -> pick_node round trip
		var w := current_scene
		var before := int(Session.host._run.map_row)
		var cols: Array = w.get("_nodes").keys()
		if cols.is_empty():
			print("WALK FAIL: no reachable node was built")
		else:
			# project a reachable landmark BACK to a screen point and click it,
			# so the raycast itself is under test, not just the travel tween
			var cam: Camera3D = w.get("_cam")
			var target: Vector3 = w.get("_nodes")[cols[0]]["pos"]
			var screen: Vector2 = cam.unproject_position(target)
			var hit := int(w.call("_node_under_mouse", screen))
			print("WALK raycast: clicked %s -> node %d (wanted %d)" % [screen, hit, int(cols[0])])
			if hit == int(cols[0]):
				w.call("_travel_to", hit)
				# this harness runs frames far faster than real time, so wait on
				# the walk itself rather than a frame count
				var guard := 0
				while bool(w.get("_walking")) and guard < 3000:
					guard += 1
					await process_frame
				for _j in 4:
					await process_frame
				var after := int(Session.host._run.map_row)
				print("WALK %s: row %d -> %d, phase=%s" % [
					"OK" if after == before + 1 else "FAIL", before, after,
					Session.host._run.phase])
			else:
				print("WALK FAIL: raycast missed the landmark")
	if _state == "3dsel":  # tap Meld, then pick two cards, and check it fired
		var vs := current_scene
		var cs2: Combat = Session.host._run.combat
		var hand_before := int(cs2.players[0].hand.size())
		var meld: Dictionary = (Session.client.private.get("slots", [])[0] as Dictionary)["hand"][0]
		vs.call("_on_card_tapped", meld, CardView.new())
		await process_frame
		var armed: bool = not (vs.get("_selecting") as Dictionary).is_empty()
		print("SELECT armed=%s prompt=%s" % [armed, vs.get("_status").text])
		if _hold == "armed":  # stop here so the pick prompt can be seen
			for _k in 4:
				await process_frame
		else:
			vs.call("_pick_for_selection", 1)
			vs.call("_pick_for_selection", 2)
			for _j in 6:
				await process_frame
			var hand_after := int(Session.host._run.combat.players[0].hand.size())
			# Meld eats itself and both picks, leaving one fused card: 3 out, 1 in
			print("SELECT %s: hand %d -> %d, still selecting=%s" % [
				"OK" if hand_after == hand_before - 2 else "FAIL", hand_before, hand_after,
				not (vs.get("_selecting") as Dictionary).is_empty()])
	if _state == "3dgrip":  # let the grip run out and prove the fall lands
		var vg := current_scene
		var cg: Combat = Session.host._run.combat
		var before := int(cg.players[0].foothold)
		# Left half of the strip: the Goblin's own bar as the Frog's turn opens.
		vg.call("_switch_to", 1)
		await RenderingServer.frame_post_draw
		var start_img := root.get_viewport().get_texture().get_image()
		vg.call("_switch_to", 0)
		var other_before: float = float(((vg.get("_climb") as Dictionary).get(1, {"g": -1.0}) as Dictionary)["g"])
		var guard := 0
		while (vg.get("_climb") as Dictionary).has(0) and guard < 40000:
			guard += 1
			await process_frame
		var after := int(Session.host._run.combat.players[0].foothold)
		if not Coach.GRIP_TIMER_ON:
			# Grip is off (Nick, 2026-09-29): no bar, and the hunter never slips.
			await create_timer(1.0).timeout
			after = int(Session.host._run.combat.players[0].foothold)
			print("GRIP-OFF %s: foothold %d -> %d after 1 s, bar shown=%s" % [
				"OK" if after == before and not (vg.get("_grip_bar") as Control).visible
				else "FAIL", before, after, (vg.get("_grip_bar") as Control).visible])
		else:
			print("GRIP %s: foothold %d -> %d after the timer emptied" % [
				"OK" if after < before else "FAIL", before, after])
		# The other hunter was not held for any of that, so their grip must
		# read what it read when hunter 0's clock started.
		var other_after: float = float(((vg.get("_climb") as Dictionary).get(1, {"g": -1.0}) as Dictionary)["g"])
		if Coach.GRIP_TIMER_ON: print("GRIP-PAUSE %s: other hunter's grip %.2f -> %.2f across hunter 0's climb" % [
			"OK" if other_before > 0.0 and is_equal_approx(other_before, other_after) else "FAIL",
			other_before, other_after])
		vg.call("_switch_to", 1)   # hold the Goblin again: same bar as the left half
		await RenderingServer.frame_post_draw
		# One 1280x360 strip: before the Frog's turn | after it.
		var end_img := root.get_viewport().get_texture().get_image()
		var half := Vector2i(start_img.get_width() / 2, start_img.get_height() / 2)
		start_img.resize(half.x, half.y)
		end_img.resize(half.x, half.y)
		_strip = Image.create(half.x * 2, half.y, false, start_img.get_format())
		_strip.blit_rect(start_img, Rect2i(Vector2i.ZERO, half), Vector2i.ZERO)
		_strip.blit_rect(end_img, Rect2i(Vector2i.ZERO, half), Vector2i(half.x, 0))
	if OS.get_cmdline_user_args().has("camprobe"):  # where the camera, the anchor and each hunter are
		var fv: Node = current_scene
		var cm: Camera3D = root.get_viewport().get_camera_3d()
		print("CAMPROBE cam=%s anchor=%s shot=%s" % [cm.global_position, fv.get("_shot_anchor"), not (fv.call("_shot") as Dictionary).is_empty()])
		var cps: Dictionary = fv.get("_climb_points")
		var fh: Dictionary = (fv.get("_hunters") as Array)[0]
		var ft := int(fh.get("foot", 0))
		var pv: Vector3 = fv.get("_pivot")
		print("CAMPROBE dist=%.1f foot=%d anchor=%s hull=%.1f pivot=%s top=%s" % [fv.get("_dist"), ft, fv.call("foothold_anchor", cps, ft), fv.call("_front_of_beast", pv.x, pv.y), pv, cps.keys().max() if not cps.is_empty() else -1])
		for hh in (fv.get("_hunters") as Array):
			var hb := (hh as Dictionary)["body"] as Node3D
			print("CAMPROBE home=%s holder=%s body=%s dist=%.1f" % [(hh as Dictionary)["home"], ((hh as Dictionary)["node"] as Node3D).global_position, hb.global_position, cm.global_position.distance_to(hb.global_position)])
	_hand_geometry(current_scene)
	if _play:
		print("PLAY READY: scenario is live. Close the window when done.")
		return
	await _save_and_quit()


## deathat=: the killing blow lands through the real kill path (boss to 0, the
## run moves on to its reward), and the router's own death hold plays out. One
## frame per listed time, real seconds after the blow, side by side.
func _shoot_death() -> void:
	var fight: Node = current_scene.get("_view")
	var ta := Time.get_ticks_msec()
	while fight.has_method("_followed_is_airborne") and bool(fight.call("_followed_is_airborne")) \
			and Time.get_ticks_msec() - ta < 20000:
		await process_frame
	await _await_camera(fight)
	var rr: Run = Session.host._run
	rr.combat.boss.hp = 0
	rr.combat.phase = Combat.Phase.OVER
	rr.sync()
	Session.host._broadcast_state()
	var t0 := Time.get_ticks_msec()
	var shots: Array[Image] = []
	for t in _deathat:
		while Time.get_ticks_msec() - t0 < int(float(t) * 1000.0):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		print("DEATHAT %.2fs (real %.2fs) on=%s anim=%s" % [float(t), (Time.get_ticks_msec() - t0) / 1000.0, str(current_scene.get("_current")),
			str((fight.get("_beast_anim") as AnimationPlayer).current_animation) if is_instance_valid(fight) and fight.get("_beast_anim") != null else "-"])
		shots.append(img)
	_grid(shots)
	await _save_and_quit()


## idleat=: the settled rest frame over real time, each hunter's height printed.
func _shoot_idle() -> void:
	var fight: Node = current_scene.get("_view") if current_scene.get("_view") != null else current_scene
	await _await_camera(fight)
	if _fidget != "":
		var fp := _fidget.split("@")
		fight.call("_hunter_" + fp[0], int(fp[1]) if fp.size() > 1 else 0)
	var t0 := Time.get_ticks_msec()
	var shots: Array[Image] = []
	for t in _idleat:
		while Time.get_ticks_msec() - t0 < int(float(t) * 1000.0):
			await process_frame
		await RenderingServer.frame_post_draw
		var ys: Array = []
		for h in fight.get("_hunters"):
			ys.append("%.4f" % ((h as Dictionary)["node"] as Node3D).position.y)
		print("IDLEAT %.2fs (real %.2fs) hunter_y=%s" % [float(t), (Time.get_ticks_msec() - t0) / 1000.0, ", ".join(ys)])
		shots.append(root.get_viewport().get_texture().get_image())
	_grid(shots)
	await _save_and_quit()


## The beast moving, on a grid: its turn (turnat=, End Turn until it starts)
## or its reaction to a blow (strikeat=). design/JACKAL-ANIMATION.md.
func _shoot_closeup() -> void:
	var fight: Node = current_scene.get("_view") if current_scene.get("_view") != null else current_scene
	await _await_camera(fight)
	for _i in 30:
		await process_frame
	var body: Node3D
	if _closeup == 99:  # closeup=beast: the whole beast, filling the frame
		body = fight.get("_beast") as Node3D
	else:
		body = ((fight.get("_hunters") as Array)[_closeup] as Dictionary)["body"] as Node3D
	var main_cam: Camera3D = root.get_viewport().get_camera_3d()
	var at := body.global_position
	var aabb_h := 0.0
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		aabb_h = maxf(aabb_h, (mi.global_transform * mi.get_aabb()).size.y)
	aabb_h = maxf(aabb_h, 0.3)
	var look := at + Vector3.UP * aabb_h * 0.5
	if _closeup == 99:  # the drawn mesh, not the rig origin
		var box := AABB()
		var first := true
		# By bones: a skinned mesh's AABB is its bind box, centimetres wide.
		for sk in body.find_children("*", "Skeleton3D", true, false):
			var skel := sk as Skeleton3D
			for b in skel.get_bone_count():
				var p := skel.global_transform * skel.get_bone_global_pose(b).origin
				box = AABB(p, Vector3.ZERO) if first else box.expand(p)
				first = false
		look = box.get_center()
		aabb_h = box.size.y
		print("BEASTBOX ", box)
	if not _lungeat.is_empty():  # the lunge leaps up and forward: room for it
		look += Vector3.UP * aabb_h * 1.2
		aabb_h *= 2.2
	var away := main_cam.global_position - look
	away.y = 0.0
	var cam := Camera3D.new()
	cam.fov = 35.0
	main_cam.get_parent().add_child(cam)
	cam.global_position = look + away.normalized() * aabb_h * (2.2 if _closeup == 99 else 4.0) + Vector3.UP * aabb_h * (0.1 if _closeup == 99 else 0.6)
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	var fwd := body.global_transform.basis.z
	var beast := (fight.call("_yaw_point") as Vector3) - at
	print("CLOSEUP hunter=%d body_yaw=%.2f +Z_toward_beast=%.2f -Z_toward_beast=%.2f" % [_closeup,
		body.global_rotation.y, Vector2(fwd.x, fwd.z).normalized().dot(Vector2(beast.x, beast.z).normalized()),
		Vector2(-fwd.x, -fwd.z).normalized().dot(Vector2(beast.x, beast.z).normalized())])
	for _i in 4:
		await process_frame
	if _pickrect.size.x > 0.0:
		_pick_verts(body, cam)
	if not _lungeat.is_empty() and _closeup != 99:
		if _lungeact == "fly":
			fight.call("_hunter_fly", _closeup)
		elif _lungeact == "bench":
			fight.call("_hunter_bench", _closeup)
		elif _lungeact == "cast":
			fight.call("_card_cast_fx", _closeup)
		else:
			fight.call("_hunter_tween_act", _closeup, _lungeact)
		var t0 := Time.get_ticks_msec()
		var shots: Array[Image] = []
		for t in _lungeat:
			while Time.get_ticks_msec() - t0 < int(float(t) * 1000.0):
				await process_frame
			await RenderingServer.frame_post_draw
			shots.append(root.get_viewport().get_texture().get_image())
		_grid(shots)
	await RenderingServer.frame_post_draw
	await _save_and_quit()


## Skins the beast's mesh to its pose on screen and prints the mesh-space box
## of the vertices that land in _pickrect: how to find a painted piece (a smoke
## curl) by pointing at it, for SURFACE_FINISH "cut".
func _pick_verts(body: Node3D, cam: Camera3D) -> void:
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if skel == null or mi.skin == null:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var k := bo.size() / v.size()
		var xf: Array[Transform3D] = []
		for j in mi.skin.get_bind_count():
			var bn := mi.skin.get_bind_bone(j)
			if bn < 0:
				bn = skel.find_bone(mi.skin.get_bind_name(j))
			xf.append(skel.global_transform * skel.get_bone_global_pose(bn) * mi.skin.get_bind_pose(j))
		var box := AABB()
		var hits := 0
		var near := INF
		var pts: Array = []
		for i in v.size():
			var p := Vector3.ZERO
			for c in k:
				var w := we[i * k + c]
				if w > 0.0:
					p += (xf[bo[i * k + c]] * v[i]) * w
			if cam.is_position_behind(p):
				continue
			if _pickrect.has_point(cam.unproject_position(p)):
				var d := cam.global_position.distance_to(p)
				near = minf(near, d)
				pts.append([d, v[i]])
		for e in pts:
			if float(e[0]) > near + 8.0:  # the front surface only, not the body behind
				continue
			box = AABB(e[1], Vector3.ZERO) if hits == 0 else box.expand(e[1])
			hits += 1
		print("PICK %d verts, mesh-space box %s" % [hits, box])


func _shoot_beast() -> void:
	var fight: Node = current_scene.get("_view") if current_scene.get("_view") != null else current_scene
	await _await_camera(fight)
	var times: Array = _turnat
	if not _turnat.is_empty():
		for _k in 4:
			if String(fight.get("_enemy_stage")) != "":
				break
			if _move != "":
				fight.set("_intent_kind", _move)  # each render resets it
			fight.call("_end_turn")
			for _i in 3:
				await process_frame
		print("TURNAT stage=%s clip=%s" % [fight.get("_enemy_stage"), fight.get("_enemy_clip")])
	else:
		times = _strikeat
		fight.call("_strike", _weak)
	var t0 := Time.get_ticks_msec()
	var shots: Array[Image] = []
	for t in times:
		while Time.get_ticks_msec() - t0 < int(float(t) * 1000.0):
			await process_frame
		await RenderingServer.frame_post_draw
		var ap: AnimationPlayer = fight.get("_beast_anim")
		print("BEASTAT %.2fs clip=%s pos=%.2f" % [float(t), ap.current_animation if ap != null else "-",
			ap.current_animation_position if ap != null and ap.current_animation != "" else 0.0])
		shots.append(root.get_viewport().get_texture().get_image())
	_grid(shots)
	await _save_and_quit()


## Whole frames on a grid (2x2 for four), so nothing the strip proves is cropped.
func _grid(shots: Array[Image]) -> void:
	var cols := ceili(sqrt(float(shots.size())))
	var rows := ceili(float(shots.size()) / cols)
	var w := 1280 / cols
	var h := 720 / cols
	_strip = Image.create(w * cols, h * rows, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGBA8)
		im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		_strip.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))


## Hide every CanvasLayer and top-level Control under n (nohud).
func _hide_2d(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
		elif c is Control:
			(c as Control).visible = false
		else:
			_hide_2d(c)


func _save_and_quit() -> void:
	if not quits_after_shot(OS.get_cmdline_user_args()):
		print("PLAY READY: scenario is live. Close the window when done.")
		return
	if _nohud:
		_hide_2d(root)
		await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image() if _strip == null else _strip
	var saved: Error = img.save_png(_out)
	if saved != OK:
		# A relative out= path from a shell not at the repo root fails here, and
		# the old code printed SHOT SAVED anyway; a builder run then shipped a
		# stale frame as proof (2026-09-25). Fail loudly, exit non-zero.
		printerr("SHOT FAILED: save_png returned %d for %s" % [saved, _out])
		quit(2)
		return
	print("SHOT SAVED: %s (%dx%d)" % [_out, img.get_width(), img.get_height()])
	quit(0)


## The 10 s failsafe is for unattended shots only. In `play` Nick is holding the
## window; arming it there closed the game under him ten seconds in, which he
## reported as "the game is crashing while testing" (2026-09-28 18:44).
static func arms_failsafe(user_args: PackedStringArray) -> bool:
	return not ("play" in user_args)


## Same rule for the end of a shot. idleat= and deathat= saved and quit when
## their last frame was taken, even in `play`, so Nick's window closed 1.2 s
## (or 6 s) after it opened, which he reported as a crash (2026-09-30 16:59).
static func quits_after_shot(user_args: PackedStringArray) -> bool:
	return not ("play" in user_args)


## 3dstrike freezes the hunter at the peak of its beat only for an unattended
## shot. In `play` a paused beat left the Frog hanging in its lunge for good,
## the "frog is stuck" Nick reported (2026-09-29 17:14).
static func strike_holds_beat(play: bool, beat: String) -> bool:
	return not play and beat in ["attack", "hit"]


## beat=loop: the beats from the ground, the way a fight shows them, with the
## hunter seen coming home. In play: three rounds on the real clock, then the
## fight is his. Unattended: one round, each beat seeked with custom_step (a
## software renderer's frames are longer than the whole lunge, so a real-clock
## shutter lands on nothing), four labelled frames on a 2x2 grid: rest, peak of
## the lunge, home again, peak of the flinch, from a camera backed off enough
## to keep the other hunter in frame.
func _strike_loop(v3: Node) -> void:
	var cam: Camera3D = v3.get("_cam")
	for _i in 30:  # let the rest camera settle
		await process_frame
	if not _play and cam != null:
		# Widen the lens (the view never writes fov) so the other hunter's
		# stone is in frame too: the proof includes that hunter NOT moving.
		cam.fov *= 1.6
		for _i in 3:
			await process_frame
	var tag := Label.new()
	var tag_layer := CanvasLayer.new()
	tag_layer.layer = 100
	tag.position = Vector2(344, 190) if not _beatat.is_empty() else Vector2(24, 170)
	tag.add_theme_font_size_override("font_size", 44)
	tag.add_theme_color_override("font_color", Color(1, 0.9, 0.4))
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 10)
	tag_layer.add_child(tag)
	root.add_child(tag_layer)
	tag_layer.visible = not _play
	var shots: Array[Image] = []
	var snap := func(label: String, keep_shake: bool = false) -> void:
		tag.text = label
		if not keep_shake:
			v3.set("_shake", 0.0)
		for _i in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		var body: Node3D = ((v3.get("_hunters") as Array)[_actor] as Dictionary).get("body")
		var other: Node3D = ((v3.get("_hunters") as Array)[1 - _actor] as Dictionary).get("body")
		print("LOOP %s: slot=%d screen %s body.pos %s scale %s | other hunter screen %s" % [label, _actor,
			cam.unproject_position(body.global_position) if cam != null else Vector2.ZERO, body.position, body.scale,
			cam.unproject_position(other.global_position) if cam != null else Vector2.ZERO])
		shots.append(root.get_viewport().get_texture().get_image())
	if not _play and _beat == "impact":
		await _strike_impact(v3, cam, snap)
	elif not _play and not _beatat.is_empty():
		# The lunge on a fixed clock: the same seconds before and after a
		# speed change land on different poses.
		v3.call("_hunter_play", _actor, "attack")
		if v3.has_method("_strike"):
			v3.call("_strike", false)
		var tw0: Tween = (v3.get("_act_tw") as Dictionary).get(_actor)
		tw0.pause()
		var at := 0.0
		for t in _beatat:
			tw0.custom_step(maxf(t - at, 0.0))
			at = t
			await snap.call("%.2f s" % t)
	elif not _play:
		await snap.call("1 rest")
	for _r in (0 if not _play and (not _beatat.is_empty() or _beat == "impact") else (3 if _play else 1)):
		for beat in ["attack", "hit"]:
			var d: Dictionary = v3.call("hunter_act_beat", beat)
			v3.call("_hunter_play", _actor, beat)
			if beat == "attack" and v3.has_method("_strike"):
				v3.call("_strike", false)  # the beast takes the blow it lunged at
				if not _play:
					await _strike_bar_blow(v3)
			if _play:
				var t0 := Time.get_ticks_msec()
				while Time.get_ticks_msec() - t0 < int((float(d["out"]) + float(d["back"]) + 0.8) * 1000.0):
					await process_frame
				continue
			var tw: Tween = (v3.get("_act_tw") as Dictionary).get(_actor)
			tw.pause()
			tw.custom_step(float(d["out"]))
			if beat == "hit":
				_bar_clock(v3, 2.0)  # the ghost gone
			await snap.call("2 strike peak" if beat == "attack" else "4 hit peak")
			tw.custom_step(float(d["back"]) + 0.05)
			if beat == "attack":
				_bar_clock(v3, 0.6)  # the ghost halfway through its drain
				await snap.call("3 home again")
	tag_layer.queue_free()
	if _play:
		print("PLAY READY: scenario is live. Close the window when done.")
		return
	var cols := 3 if shots.size() > 4 else 2
	var w := 1280 / cols
	var h := 720 / cols
	_strip = Image.create(w * cols, h * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGBA8)
		if not _beatat.is_empty():
			# beatat=: the hunter's own corner at native size, not the whole
			# frame halved, so a pose a few seconds apart can be told apart.
			var c := Vector2i(im.get_width() / 2 - w / 2, im.get_height() / 2 - h / 2)
			im = im.get_region(Rect2i(c, Vector2i(w, h)))
			im.convert(Image.FORMAT_RGBA8)
		else:
			im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		_strip.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	await _save_and_quit()


## beat=loop (unattended): the lunge lands a real blow on the beast, through
## the dev console's `hp beast` so the snapshot carries it the way a card's
## damage does. 18 is more than a hunter's hit, on purpose: the jackal's first
## notch is 16 below full, so one frame shows the ghost AND the crack. The bar's
## own clock is then frozen so a slow software frame cannot drain the ghost
## before the shutter; _bar_clock sets it by hand for the later frames.
const STRIKE_BAR_BLOW := 18

func _strike_bar_blow(v3: Node) -> void:
	var dc := current_scene.find_child("DevConsole", true, false)
	var shared: Dictionary = (v3.get("_client") as Object).get("shared")
	if dc == null or not shared.has("boss"):
		return
	var hp := int(shared["boss"]["hp"])
	print("CONSOLE -> ", dc.call("run", "hp beast %d" % maxi(hp - STRIKE_BAR_BLOW, 1)))
	for _i in 2:
		await process_frame
	_bar_clock(v3, 0.1)


func _bar_clock(v3: Node, at: float) -> void:
	var bar: Control = v3.get("_beast_bar")
	if bar == null:
		return
	bar.set_process(false)
	bar.set("t", at)
	bar.queue_redraw()
	print("BEAST BAR t=%.2f size=%s hp=%d ghost_from=%d crack=%d" % [at, bar.size, int(bar.get("hp")),
		int(bar.get("ghost_from")), int(bar.get("crack_hp"))])


## beat=impact (unattended): a blow landing on a fixed clock, six frames.
## 1 rest; 2 a 6-damage blow lands; 3 0.10 s later; 4 and 5 the same for a
## 14-damage weak-point blow; 6 the jackal's 7-damage bite on the hunter,
## 0.10 s in. Each label carries the clock's rate and the camera's offset, the
## parts a still cannot show. The view's _process is stepped by hand, since a
## software renderer's frame is longer than the whole shake.
func _strike_impact(v3: Node, cam: Camera3D, snap: Callable) -> void:
	seed(2)  # the shake's dice, the same on every run of this shot
	await snap.call("1 rest")
	var home_q := cam.basis.get_rotation_quaternion()
	var clock := func() -> String:
		return "clock x%.2f" % Engine.time_scale
	var off := func() -> String:
		return "cam %.2f m %.1f°" % [(cam.position - (v3.get("_cam_home") as Vector3)).length(),
			rad_to_deg(home_q.angle_to(cam.basis.get_rotation_quaternion()))]
	# A software frame outlasts the whole shake: hold the view's clock at the
	# blow and step it by hand to +secs, the way 60 fps would have run it.
	var hold := func() -> void:
		v3.set_process(false)
		v3.call("_process", 0.0)
		paused = true
	var step := func(secs: float) -> void:
		var left := secs
		while left > 0.0:
			v3.call("_process", minf(left, 1.0 / 60.0))
			left -= 1.0 / 60.0
	var settle := func() -> void:
		paused = false
		v3.set_process(true)
		await create_timer(0.5, true, false, true).timeout
		v3.set("_shake", 0.0)
		for _i in 10:
			await process_frame
	var n := 2
	for blow in [[6, false], [14, true]]:
		var dmg: int = blow[0]
		var weak: bool = blow[1]
		v3.call("_hunter_play", _actor, "attack")
		var tw: Tween = (v3.get("_act_tw") as Dictionary).get(_actor)
		tw.pause()
		tw.custom_step(float((v3.call("hunter_act_beat", "attack") as Dictionary)["out"]))
		# What _react does with a blow: the strike, then its number.
		v3.call("_strike", weak)
		var at: Vector3 = (v3.get("_sigil") as Node3D).position if weak \
			else (v3.get("_beast_box") as AABB).get_center()
		v3.call("_damage_popup", dmg, at, weak)
		hold.call()
		var what := "weak point %d" % dmg if weak else "blow %d" % dmg
		print("IMPACT %s lands: %s shake %.2f" % [what, clock.call(), float(v3.get("_shake"))])
		await snap.call("%d %s lands  %s" % [n, what, clock.call()], true)
		step.call(0.10)
		print("IMPACT %s +0.10 s: %s %s" % [what, clock.call(), off.call()])
		await snap.call("%d +0.10 s  %s  %s" % [n + 1, clock.call(), off.call()], true)
		n += 2
		tw.custom_step(10.0)
		await settle.call()
	# What _react does with the beast's blow on a hunter: the number, the flinch.
	var hnode: Node3D = ((v3.get("_hunters") as Array)[_actor] as Dictionary)["node"]
	v3.call("_damage_popup", 7, v3.call("hunter_popup_at", hnode.position,
		v3.call("_hunter_popup_glyph")), false, true)
	v3.call("_hunter_play", _actor, "hit")
	hold.call()
	var tw2: Tween = (v3.get("_act_tw") as Dictionary).get(_actor)
	tw2.pause()
	tw2.custom_step(float((v3.call("hunter_act_beat", "hit") as Dictionary)["out"]))
	step.call(0.10)
	print("IMPACT bite 7 +0.10 s: %s %s" % [clock.call(), off.call()])
	await snap.call("%d bite 7 +0.10 s  %s" % [n, off.call()], true)
	paused = false
	v3.set_process(true)


func _failsafe() -> void:
	# Each endturn=N plays a whole beast turn (90 frames); on a software
	# renderer that alone outlasts a flat 10 s, so give each one its own time.
	await create_timer(30.0 + 15.0 * (_endturns + _thenend) + 1.0 * _flys.size()
		+ (5.0 if _devzoom > 0 else 0.0) + _devfly * 1.5 + (20.0 if _beat == "impact" else 0.0)).timeout
	print("SHOT TIMEOUT")
	quit(1)


## Readable name for a timing quality tier, for the 3dosu report.
func _quality_name(q: int) -> String:
	match q:
		Combat.TIMING_MISS: return "miss"
		Combat.TIMING_GOOD: return "good"
		Combat.TIMING_PERFECT: return "perfect"
	return "?(%d)" % q


## hopevery=: the hunter climbs one Height at a time, back to the ground after
## the top, so a recording shows every hop between stones.
func _hop_loop() -> void:
	while true:
		await create_timer(_hopevery).timeout
		var c: Combat = Session.host._run.combat
		var top: int = c.boss.weak_point_height
		c.players[0].foothold = 0 if c.players[0].foothold >= top else c.players[0].foothold + 1
		Session.host._broadcast_state()


## strikeevery=: the beast is struck again and again, so a recording shows
## the hit and what it does after it.
func _struck_loop() -> void:
	while true:
		await create_timer(_strikeevery).timeout
		if current_scene != null and current_scene.has_method("_strike"):
			current_scene.call("_strike", false)
