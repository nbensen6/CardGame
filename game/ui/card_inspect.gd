class_name CardInspect
extends ColorRect
## Right-click (or the inspect button on touch) on a card: a big copy of the card
## in the middle of the screen, and beside it, in the HUD's glass, what it does
## and every keyword on it (Nick, 2026-12-06: "when you right click a card it
## bring up a bigger version of the card on the screen with the explanation").
##
## The big card is a real object in 3D (Nick, 2026-12-07: "make the cards be 3d
## in game like you can rotate the whole card while inspecting it to see the
## back side"). Its face is the CardView drawn into an offscreen viewport and
## laid on a quad; the back is a second quad and a thin rounded edge joins them.
## Drag the card to turn it (sideways all the way round, up and down a little);
## tap it to flip it over. One pointer does everything, so it works by touch.
## The turn also drives the card's foil and its 3D-art window, so a rare's
## picture shifts inside the frame as the card turns.
##
## Presentation only: it is handed the same card dict the hand drew, so the big
## card and the small one can never disagree. Tap anywhere to close; Escape too.
##
## dress_menu() puts an existing menu panel (Settings) in the same glass ("also
## update the menu to match the new hud").

signal closed

## Card face size at scale 1 (CardView's own portrait size).
const CARD := Vector2(162, 227)
## Share of the screen's height the big card takes.
const CARD_SHARE := 0.74
const PANEL_W := 400.0        # in the HUD's 1280x720 basis
const GAP := 36.0
const DIM := Color(0.0, 0.0, 0.0, 0.62)
const OLD_GOLD := Color(1, 0.86, 0.5)

var _data: Dictionary
var _card: CardView
var _holder: Control
var _panel: PanelContainer
var _row: BoxContainer
var _built := false

## --- the 3D card ---
## How much bigger the 3D view is than the card, so a turned or tipped card's
## corners stay inside it.
const VIEW_MARGIN := 1.18
const FOV := 30.0
## Card thickness and corner radius, in card-widths (the card is 1 wide).
const THICK := 0.016
const CORNER := 12.0 / 162.0
## Up/down tip limit, radians. Sideways is unlimited: that is how you see the back.
const PITCH_MAX := 0.45
## A press that travels less than this (px) is a tap, not a drag.
const TAP_SLOP := 8.0
var _view: TextureRect
var _vp3: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _face_vp: SubViewport
var _back_vp: SubViewport
var _back: Control
var _hint: Label
var _yaw := 0.0
var _pitch := 0.0
var _target := 0.0
var _vel := 0.0
var _drag := false
var _press_on_card := false
var _moved := 0.0
var _last_ms := 0


## Open over `host` (the view's overlay layer). Returns the overlay; it frees
## itself when closed.
static func open(host: Node, data: Dictionary) -> CardInspect:
	var ci := CardInspect.new()
	ci._data = data
	host.add_child(ci)
	ci._build()   # now, not at _ready: a caller can look inside at once
	return ci


func _ready() -> void:
	_build()
	if not get_viewport().size_changed.is_connected(_fit):
		get_viewport().size_changed.connect(_fit)
	_fit()


func _build() -> void:
	if _built:
		return
	_built = true
	name = "CardInspect"
	color = DIM
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	_row = BoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_row)

	var cardcol := VBoxContainer.new()
	cardcol.name = "CardCol"
	cardcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cardcol.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_child(cardcol)
	_holder = Control.new()
	_holder.name = "BigCard"
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cardcol.add_child(_holder)
	_build_3d()
	_hint = _label("Drag the card to turn it  ·  tap it to flip", 13, Color(GlassHud.TEXT, 0.55), 400)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cardcol.add_child(_hint)

	_panel = _explain()
	_row.add_child(_panel)

	# Last child, over everything: one tap anywhere closes, and the big card
	# never reacts to the mouse (no hover lift, no drag, no play).
	var catch := Control.new()
	catch.name = "Catch"
	catch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catch.mouse_filter = Control.MOUSE_FILTER_STOP
	catch.gui_input.connect(_on_catch)
	add_child(catch)

	_fit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


## Side by side on a wide screen; card above the text on a tall one (a phone
## held upright), both sized from the screen so nothing is pinned to one size.
func _fit() -> void:
	# Out of the tree (built before the first frame) it sizes for the basis
	# screen; size_changed refits it to the real one.
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else GlassHud.BASIS
	var tall := vp.y > vp.x * 0.9
	# Held upright the basis turns too, 720 wide by 1280 tall, or a phone's
	# text would be drawn at half size.
	var basis := Vector2(GlassHud.BASIS.y, GlassHud.BASIS.x) if tall else GlassHud.BASIS
	var u := minf(vp.x / basis.x, vp.y / basis.y)
	_row.vertical = tall
	_row.add_theme_constant_override("separation", int(GAP * u * (0.5 if tall else 1.0)))
	var pw := minf(PANEL_W * u, vp.x * (0.92 if tall else 0.42))
	_panel.custom_minimum_size = Vector2(pw, 0)
	for l in _panel.find_children("*", "Control", true, false):
		if l.has_meta("wrap"):
			(l as Control).custom_minimum_size.x = pw - 44.0 * u
		if l.has_meta("size"):
			var px := maxi(11, roundi(float(l.get_meta("size")) * u))
			if l is RichTextLabel:
				for k in ["normal_font_size", "bold_font_size"]:
					l.add_theme_font_size_override(k, px)
			else:
				l.add_theme_font_size_override("font_size", px)
	var h := vp.y * CARD_SHARE
	if tall:
		h = minf(h, vp.y * 0.4)
	var k := minf(h / CARD.y, (vp.x * (0.9 if tall else 0.5)) / CARD.x) / VIEW_MARGIN
	_holder.custom_minimum_size = CARD * k * VIEW_MARGIN
	# The face is drawn a little above its on-screen size, so it stays crisp
	# when the card is tipped toward you; never below 2x.
	# Screen pixels per layout unit: 2 on a 2560x1440 monitor, 1 at 720p.
	var px := 1.0
	if is_inside_tree() and vp.y > 0.0:
		px = maxf(float(get_window().size.y) / vp.y, 1.0)
	_vp3.size = Vector2i((CARD * k * VIEW_MARGIN * px).ceil())
	var res := clampf(k * px * 1.25, 2.0, 8.0)
	_card.scale = Vector2(res, res)
	_back.scale = Vector2(res, res)
	_face_vp.size = Vector2i((CARD * res).ceil())
	_back_vp.size = _face_vp.size
	if _hint:
		_hint.add_theme_font_size_override("font_size", maxi(11, roundi(13 * u)))
	var sb := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.content_margin_left = 22.0 * u
		sb.content_margin_right = 22.0 * u
		sb.content_margin_top = 18.0 * u
		sb.content_margin_bottom = 18.0 * u


## The card as a 3D object: an offscreen viewport for each face, two quads and
## a rounded edge, one camera. Built once; _fit() sizes the viewports.
func _build_3d() -> void:
	# A TextureRect showing the 3D viewport, not a SubViewportContainer: the
	# game lays its UI out at 1280x720 and stretches it to the screen, and a
	# stretching container would render the card at that size and blow it up
	# (Nick, 2026-12-07: "it still feels low rez while inspecting"). _fit()
	# sizes the viewport in the screen's real pixels instead.
	_view = TextureRect.new()
	_view.name = "Card3D"
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_view)
	_vp3 = SubViewport.new()
	_vp3.name = "World"
	_vp3.own_world_3d = true
	_vp3.transparent_bg = true
	_vp3.msaa_3d = Viewport.MSAA_4X
	_vp3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.add_child(_vp3)
	_view.texture = _vp3.get_texture()

	# The face: the very CardView the hand draws, so the two never disagree.
	# Its text is MSDF, so it stays sharp at the viewport's resolution.
	_face_vp = _face_viewport("Face")
	_vp3.add_child(_face_vp)
	_card = CardView.new()
	_card.window_hd = true    # the big card loads the double-size 3D art
	var d := _data.duplicate()
	d["playable"] = true      # shown as it reads in the hand, never greyed
	_face_vp.add_child(_card)
	_card.setup(d, true, false)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.tilt_overridden = true

	_back_vp = _face_viewport("Back")
	_vp3.add_child(_back_vp)
	_back = card_back(String(_data.get("character", "")))
	_back_vp.add_child(_back)

	var hue: Color = CardView.EDGE.get(String(_data.get("character", "")), CardView.EDGE["common"])
	_pivot = Node3D.new()
	_pivot.name = "Card"
	_vp3.add_child(_pivot)
	var h := CARD.y / CARD.x
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, h)
	var front := MeshInstance3D.new()
	front.name = "Front"
	front.mesh = quad
	front.position.z = THICK * 0.5
	front.material_override = _face_mat(_face_vp.get_texture())
	_pivot.add_child(front)
	var back := MeshInstance3D.new()
	back.name = "BackFace"
	back.mesh = quad
	back.rotation.y = PI
	back.position.z = -THICK * 0.5
	back.material_override = _face_mat(_back_vp.get_texture())
	_pivot.add_child(back)
	var edge := MeshInstance3D.new()
	edge.name = "Edge"
	edge.mesh = edge_mesh(1.0, h, CORNER, THICK)
	var em := StandardMaterial3D.new()
	em.albedo_color = hue.darkened(0.55)
	em.roughness = 0.45
	em.metallic = 0.3
	edge.material_override = em
	_pivot.add_child(edge)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.5, -0.6, 0.0)
	sun.light_energy = 1.4
	_vp3.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	_vp3.add_child(env)

	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	# Far enough that the card plus its margin exactly fills the view's height.
	_cam.position.z = h * VIEW_MARGIN * 0.5 / tan(deg_to_rad(FOV * 0.5))
	_vp3.add_child(_cam)
	_cam.current = true
	_apply_turn()


static func _face_viewport(nm: String) -> SubViewport:
	var v := SubViewport.new()
	v.name = nm
	v.transparent_bg = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.size = Vector2i((CARD * 2.0).ceil())
	return v


static func _face_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # the face keeps its own colours
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS   # rounded corners
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return m


## The card's rim: a rounded rectangle `w` x `h` with corner radius `r`,
## extruded `t` deep. Inset a hair so it never peeks past the faces' own
## anti-aliased corners.
static func edge_mesh(w: float, h: float, r: float, t: float) -> ArrayMesh:
	var inset := 0.004
	var hw := w * 0.5 - inset
	var hh := h * 0.5 - inset
	var rr := maxf(r - inset, 0.001)
	var pts: Array[Vector2] = []
	var centres := [Vector2(hw - rr, hh - rr), Vector2(-hw + rr, hh - rr),
		Vector2(-hw + rr, -hh + rr), Vector2(hw - rr, -hh + rr)]
	for c in 4:
		for i in 7:
			var a := PI * 0.5 * float(c) + PI * 0.5 * float(i) / 6.0
			pts.append((centres[c] as Vector2) + Vector2(cos(a), sin(a)) * rr)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in n:
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		var nrm := Vector3(p0.x + p1.x, p0.y + p1.y, 0.0).normalized()
		var a0 := Vector3(p0.x, p0.y, t * 0.5)
		var b0 := Vector3(p0.x, p0.y, -t * 0.5)
		var a1 := Vector3(p1.x, p1.y, t * 0.5)
		var b1 := Vector3(p1.x, p1.y, -t * 0.5)
		for v in [a0, b0, a1, a1, b0, b1]:
			st.set_normal(nrm)
			st.add_vertex(v)
	return st.commit()


## The back of every card of one hunter: the same for all of them (a back you
## can tell apart is a marked deck). A dark field, the hunter's colour in three
## nested diamonds and a rim, at CardView's own 162 x 227.
static func card_back(character: String) -> Control:
	var hue: Color = CardView.EDGE.get(character, CardView.EDGE["common"])
	var root := Panel.new()
	root.name = "CardBack"
	root.size = CARD
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.052, 0.062)
	sb.set_corner_radius_all(12)
	sb.border_color = hue.darkened(0.15)
	sb.set_border_width_all(4)
	sb.anti_aliasing = true
	root.add_theme_stylebox_override("panel", sb)
	# A faint inner rule, then the diamonds.
	var inner := Panel.new()
	var ib := StyleBoxFlat.new()
	ib.draw_center = false
	ib.border_color = Color(hue, 0.35)
	ib.set_border_width_all(1)
	ib.set_corner_radius_all(7)
	inner.add_theme_stylebox_override("panel", ib)
	inner.position = Vector2(10, 10)
	inner.size = CARD - Vector2(20, 20)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(inner)
	for i in 3:
		var dmd := ColorRect.new()
		var w: float = CARD.x * (0.46 - 0.13 * float(i))
		dmd.color = Color(hue, 0.16 + 0.18 * float(i))
		dmd.size = Vector2(w, w)
		dmd.pivot_offset = Vector2(w, w) * 0.5
		dmd.rotation = PI * 0.25
		dmd.position = (CARD - Vector2(w, w)) * 0.5
		dmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(dmd)
	return root


## Turn the card to `deg` degrees (0 face-on, 180 its back) and leave it there.
## For screenshots and tests, which cannot drag.
func spin_to(deg: float, tip_deg: float = 0.0) -> void:
	_yaw = deg_to_rad(deg)
	_target = _yaw
	_pitch = deg_to_rad(tip_deg)
	_vel = 0.0
	_apply_turn()


## Turn it over: to whichever face is not showing.
func flip() -> void:
	_target = roundf(_target / PI) * PI + PI


## Whether the back is the side facing the player now.
func showing_back() -> bool:
	return cos(_yaw) * cos(_pitch) < 0.0


func _on_catch(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		close()
		return
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_press_on_card = _holder.get_global_rect().has_point(mb.global_position)
			_drag = _press_on_card
			_moved = 0.0
			_vel = 0.0
			_last_ms = Time.get_ticks_msec()
		else:
			var dragged := _drag
			_drag = false
			if _moved < TAP_SLOP:
				if _press_on_card:
					flip()
				else:
					close()
			elif dragged:
				# Let go: carry on a little the way it was going, then settle on
				# whichever face that lands nearest.
				_target = roundf((_yaw + _vel * 0.18) / PI) * PI
		return
	var mm := e as InputEventMouseMotion
	if mm != null and _drag:
		_moved += mm.relative.length()
		var span := maxf(_holder.size.x / VIEW_MARGIN, 1.0)
		var dyaw := mm.relative.x / span * PI      # one card-width = half a turn
		_yaw += dyaw
		_target = _yaw
		_pitch = clampf(_pitch + mm.relative.y / span * PI * 0.5, -PITCH_MAX, PITCH_MAX)
		var now := Time.get_ticks_msec()
		_vel = lerpf(_vel, dyaw / maxf(float(now - _last_ms) * 0.001, 0.008), 0.5)
		_last_ms = now
		_apply_turn()


func _process(delta: float) -> void:
	if _pivot == null or _drag:
		return
	var k := 1.0 - exp(-delta * 9.0)
	_yaw = lerpf(_yaw, _target, k)
	_pitch = lerpf(_pitch, 0.0, k)
	_apply_turn()


## Point the 3D card at (_yaw, _pitch), and hand the same angle to the face so
## its foil sheen and its 3D-art window turn with it.
func _apply_turn() -> void:
	if _pivot == null:
		return
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	if _card == null:
		return
	var a := wrapf(_yaw, -PI, PI)
	var side := sin(a)
	_card.turn_override = clampf(-side * 2.2, -1.0, 1.0)   # full depth by about 27 degrees
	# The live window has no last view: it keeps going the whole way round, and
	# tips up and down with the card too (Nick, 2026-12-07: "give the 3d effect
	# all the way while you are rotating").
	_card.turn_live(-side * 2.2, sin(_pitch) * 2.2)
	_card.tilt_override = Vector2(side, -sin(_pitch))


func _explain() -> PanelContainer:
	var p := GlassHud.glass(GlassHud.GLASS_RADIUS, 22, 18)
	p.name = "Explain"
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)

	col.add_child(_label(String(_data.get("name", "")), 26, GlassHud.TEXT, 700))
	var bits: PackedStringArray = []
	var cost := int(_data.get("cost", 0))
	bits.append("X energy" if cost < 0 else "%d energy" % cost)
	var t := String(_data.get("type", ""))
	if t != "":
		bits.append(t.capitalize())
	var r := String(_data.get("rarity", ""))
	if r != "":
		bits.append(r.capitalize())
	if bool(_data.get("timed", false)):
		bits.append("Timed")
	col.add_child(_label("  ·  ".join(bits), 14, GlassHud.EMBER_TEXT, 600, true))
	col.add_child(_rule())

	# What it does right now: the same sentence, from the same formatter, as the
	# card face.
	var live := RichTextLabel.new()
	live.bbcode_enabled = true
	live.text = CardView.face_text(_data, true, true)
	live.fit_content = true
	live.scroll_active = false
	live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live.add_theme_font_override("normal_font", GlassHud.font(500))
	live.add_theme_font_override("bold_font", GlassHud.font(700))
	live.add_theme_color_override("default_color", GlassHud.TEXT)
	live.set_meta("size", 18)
	live.set_meta("wrap", true)
	col.add_child(live)

	# The card's shape ("3 more per Rhythm"), the part a live number can't say.
	var shape := CardView.shape_text(_data)
	if shape != "":
		col.add_child(_label(shape, 14, Color(GlassHud.TEXT, 0.72), 400, false, true))

	var kws: Array = _data.get("keywords", [])
	if not kws.is_empty():
		col.add_child(_rule())
		for k in kws:
			var kd: Dictionary = k
			if String(kd.get("name", "")) == "":
				continue
			var head := _label(String(kd.get("name", "")), 16, GlassHud.EMBER_TEXT, 700)
			col.add_child(head)
			col.add_child(_label(String(kd.get("text", "")), 14, Color(GlassHud.TEXT, 0.82), 400, false, true))

	# How the live numbers were reached (Nick, 2026-12-09: "displayed when you
	# right click the card ... at the bottom. not on the actual card").
	var math := CardView.math_lines(_data)
	if not math.is_empty():
		col.add_child(_rule())
		for m in math:
			col.add_child(_label(String(m[0]), 16, GlassHud.EMBER_TEXT, 700))
			col.add_child(_label(String(m[1]), 14, Color(GlassHud.TEXT, 0.82), 400, false, true))

	col.add_child(GlassHud.spacer(4))
	col.add_child(_label("Tap outside the card to close", 12, Color(GlassHud.TEXT, 0.45), 400))
	return p


func _label(txt: String, size: int, tint: Color, weight: int = 400, condensed: bool = false,
		wrap: bool = false) -> Label:
	var l := GlassHud.label(txt, size, tint, weight, condensed)
	l.set_meta("size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.set_meta("wrap", true)
	return l


static func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = GlassHud.GLASS_EDGE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Right-click on a keyword: its name and what it means, in the HUD glass
## (Nick, 2026-12-06: "update the hud for when you click on a key word"). Sized
## from the screen `vp` the way the HUD is; the caller centres it on its own
## dimmed backdrop (DIM) and closes it on a tap.
static func keyword_panel(kw: Dictionary, vp: Vector2) -> PanelContainer:
	var tall := vp.y > vp.x * 0.9
	var basis := Vector2(GlassHud.BASIS.y, GlassHud.BASIS.x) if tall else GlassHud.BASIS
	var u := minf(vp.x / basis.x, vp.y / basis.y)
	var w := minf(380.0 * u, vp.x * 0.9)
	var p := GlassHud.glass(GlassHud.GLASS_RADIUS, 22.0 * u, 18.0 * u)
	p.name = "KeywordPanel"
	p.custom_minimum_size = Vector2(w, 0)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", int(8 * u))
	p.add_child(col)
	var px := func(s: float) -> int: return maxi(11, roundi(s * u))
	col.add_child(GlassHud.label(String(kw.get("name", "")), px.call(24), GlassHud.EMBER_TEXT, 700))
	col.add_child(_rule())
	var body := GlassHud.label(String(kw.get("text", "")), px.call(16), Color(GlassHud.TEXT, 0.88), 400)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(w - 44.0 * u, 0)
	col.add_child(body)
	col.add_child(GlassHud.spacer(2.0 * u))
	col.add_child(GlassHud.label("Tap anywhere to close", px.call(12), Color(GlassHud.TEXT, 0.45), 400))
	return p


## Put a menu built from plain Buttons, Labels and a PanelContainer (Settings)
## into the HUD's glass: the frosted ember-edged panel, Barlow type, glass
## buttons, ember headings, ember hairlines. Walks what is already there, so the
## menu's own rows and handlers are untouched. `overlay` is the dimmed backdrop.
static func dress_menu(overlay: Control) -> void:
	if overlay is ColorRect:
		(overlay as ColorRect).color = DIM
	for n in overlay.find_children("*", "", true, false):
		if n is PanelContainer and n.get_node_or_null("GlassBlur") == null:
			var st := GlassHud.glass_style(GlassHud.GLASS_RADIUS, 22, 18)
			(n as PanelContainer).add_theme_stylebox_override("panel", st)
			GlassHud.add_blur(n as Control)
		elif n is Button:
			var b := n as Button
			var tint: Color = b.get_theme_color("font_color") if b.has_theme_color_override("font_color") else GlassHud.TEXT
			var size := b.get_theme_font_size("font_size") if b.has_theme_font_size_override("font_size") else 15
			GlassHud.dress_glass_button(b, 10, 12.0, 0.0)
			b.add_theme_font_override("font", GlassHud.font(500))
			b.add_theme_font_size_override("font_size", size)
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(c, tint)
		elif n is Label:
			var l := n as Label
			var c: Color = l.get_theme_color("font_color")
			var gold := absf(c.r - OLD_GOLD.r) < 0.06 and absf(c.g - OLD_GOLD.g) < 0.06 and c.b < 0.6
			var big := l.get_theme_font_size("font_size") >= 18
			l.add_theme_font_override("font", GlassHud.font(700 if (gold or big) else 500))
			if gold:
				l.add_theme_color_override("font_color", GlassHud.EMBER_TEXT)
			elif big:
				l.add_theme_color_override("font_color", GlassHud.TEXT)
		elif n is ColorRect and (n as ColorRect).custom_minimum_size.y <= 1.0 \
				and (n as ColorRect).material == null and n != overlay:
			(n as ColorRect).color = GlassHud.GLASS_EDGE
