@tool
extends EditorPlugin
## The brush for PropBrush and LavaSlabs nodes (anything with brush_dab and
## brush_properties). Select one, keep "Paint" on in the 3D toolbar:
## drag to paint, Shift-drag to erase, Ctrl + wheel to resize, Alt-drag to
## move the painted thing nearest the mouse, Alt + wheel to turn it, Ctrl+Z
## undoes a stroke, move or turn. Turn "Paint" off to click-select things in the view again.

var _target: Node3D
var _toggle: Button
var _ring: MeshInstance3D
var _painting := false
var _erase := false
var _before := {}
var _last := Vector3.INF
var _moving := -1          # Alt-drag: the index of the copy being moved
var _stroke_name := ""


func _enter_tree() -> void:
	_toggle = Button.new()
	_toggle.text = "Paint"
	_toggle.tooltip_text = "Prop brush: drag to paint, Shift-drag to erase, Ctrl+wheel to resize."
	_toggle.toggle_mode = true
	_toggle.button_pressed = true
	_toggle.flat = false
	_toggle.visible = false
	_toggle.toggled.connect(func(_on: bool) -> void:
		_hide_ring()
		_style_toggle())
	_style_toggle()
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _toggle)


## On: a green "PAINTING" button. Off: a grey "Paint off". Nick, 2026-12-09:
## "make sure that the toggle is clear if i have it selected or not".
func _style_toggle() -> void:
	var on := _toggle.button_pressed
	_toggle.text = "  PAINTING  " if on else "  Paint off  "
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.16, 0.62, 0.3) if on else Color(0.22, 0.22, 0.25)
	box.border_color = Color(0.5, 1.0, 0.6) if on else Color(0.4, 0.4, 0.45)
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	box.content_margin_left = 6
	box.content_margin_right = 6
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		_toggle.add_theme_stylebox_override(st, box)
	var fc := Color.WHITE if on else Color(0.7, 0.7, 0.72)
	for fc_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_toggle.add_theme_color_override(fc_name, fc)


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _toggle)
	_toggle.queue_free()
	_drop_ring()


func _handles(object: Object) -> bool:
	return object is Node3D and object.has_method("brush_dab") and object.has_method("brush_properties")


func _edit(object: Object) -> void:
	if _painting:
		_end_stroke()
	if _moving >= 0:
		_moving = -1
		_commit("Move prop")
	_drop_ring()
	_target = object as Node3D


func _make_visible(visible: bool) -> void:
	_toggle.visible = visible
	if not visible:
		_hide_ring()


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _target == null or not is_instance_valid(_target) or not _toggle.button_pressed:
		return AFTER_GUI_INPUT_PASS
	if _target.get("edit_as_nodes") == true:
		return AFTER_GUI_INPUT_PASS
	if not (event is InputEventMouse):
		return AFTER_GUI_INPUT_PASS
	var hit := _pick(camera, (event as InputEventMouse).position)
	_show_ring(hit, event is InputEventWithModifiers and (event as InputEventWithModifiers).shift_pressed)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.ctrl_pressed and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var r: float = _target.get("brush_radius")
			_target.set("brush_radius", clampf(r * (1.1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1), 0.5, 200.0))
			_show_ring(hit, mb.shift_pressed)
			return AFTER_GUI_INPUT_STOP
		# Alt + wheel: turn the copy nearest the mouse.
		if mb.alt_pressed and mb.pressed and not hit.is_empty() and _target.has_method("brush_turn") \
				and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var i: int = _target.brush_pick(hit["position"])
			if i >= 0:
				_snapshot()
				_target.brush_turn(i, deg_to_rad(10.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -10.0))
				_commit("Turn prop")
			return AFTER_GUI_INPUT_STOP
		if mb.button_index == MOUSE_BUTTON_LEFT:
			# Alt-drag: move the copy nearest the mouse.
			if mb.pressed and mb.alt_pressed and not hit.is_empty() and _target.has_method("brush_pick"):
				var i: int = _target.brush_pick(hit["position"])
				if i >= 0:
					_snapshot()
					_moving = i
				return AFTER_GUI_INPUT_STOP
			if not mb.pressed and _moving >= 0:
				_moving = -1
				_commit("Move prop")
				return AFTER_GUI_INPUT_STOP
			if mb.pressed and not hit.is_empty():
				_begin_stroke(mb.shift_pressed)
				_dab(hit)
				return AFTER_GUI_INPUT_STOP
			if not mb.pressed and _painting:
				_end_stroke()
				return AFTER_GUI_INPUT_STOP
	elif event is InputEventMouseMotion and _moving >= 0:
		if not hit.is_empty():
			_target.brush_move(_moving, hit["position"], _probe.bind(_target.get_world_3d()))
		return AFTER_GUI_INPUT_STOP
	elif event is InputEventMouseMotion and _painting:
		if not hit.is_empty():
			var r: float = _target.get("brush_radius")
			if (hit["position"] as Vector3).distance_to(_last) > r * 0.35:
				_dab(hit)
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _begin_stroke(erase: bool) -> void:
	if _target.has_method("brush_stroke_begin"):
		_target.brush_stroke_begin()
	_painting = true
	_erase = erase
	_last = Vector3.INF
	_snapshot()


## Remember the brush's data before a change, for undo.
func _snapshot() -> void:
	_before.clear()
	for p in _target.brush_properties():
		var v: Variant = _target.get(p)
		_before[p] = v.duplicate() if (v is Array or v is PackedVector2Array) else v


## One undo step from the snapshot to now.
func _commit(name: String) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var ur := get_undo_redo()
	ur.create_action(name, UndoRedo.MERGE_DISABLE, _target)
	for p in _before:
		ur.add_do_property(_target, p, _target.get(p))
		ur.add_undo_property(_target, p, _before[p])
	ur.commit_action(false)


func _dab(hit: Dictionary) -> void:
	_last = hit["position"]
	_target.brush_dab(hit["position"], hit["normal"], _erase, _probe.bind(_target.get_world_3d()))


func _end_stroke() -> void:
	_painting = false
	if _target == null or not is_instance_valid(_target):
		return
	var ur := get_undo_redo()
	ur.create_action("Erase props" if _erase else "Paint props", UndoRedo.MERGE_DISABLE, _target)
	for p in _before:
		ur.add_do_property(_target, p, _target.get(p))
		ur.add_undo_property(_target, p, _before[p])
	ur.commit_action(false)


## Where the mouse points: the first collider under it, else the flat plane at
## the brush node's height. LavaSlabs always uses its plane (the lake).
func _pick(camera: Camera3D, pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	if not (_target.get("brush_flat") == true):
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0)
		var h := camera.get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty():
			return {"position": h["position"], "normal": h["normal"]}
	var y := _target.global_position.y
	if absf(dir.y) < 0.0001:
		return {}
	var t := (y - from.y) / dir.y
	if t <= 0.0:
		return {}
	return {"position": from + dir * t, "normal": Vector3.UP}


## The ground under a world point, for each painted copy: straight down onto a
## collider, else the brush node's height.
func _probe(point: Vector3, world: World3D) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 300.0, point + Vector3.DOWN * 300.0)
	var h := world.direct_space_state.intersect_ray(q)
	if not h.is_empty():
		return {"position": h["position"], "normal": h["normal"]}
	return {"position": Vector3(point.x, point.y, point.z), "normal": Vector3.UP}


func _show_ring(hit: Dictionary, erase: bool) -> void:
	if hit.is_empty():
		_hide_ring()
		return
	if _ring == null or not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.96
		torus.outer_radius = 1.0
		torus.rings = 64
		_ring.mesh = torus
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test = true
		m.albedo_color = Color(0.4, 1.0, 0.6)
		_ring.material_override = m
		_target.add_child(_ring, false, Node.INTERNAL_MODE_BACK)
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.35, 0.3) if erase else Color(0.4, 1.0, 0.6)
	var r: float = _target.get("brush_radius")
	_ring.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, r, r)), (hit["position"] as Vector3) + Vector3.UP * 0.05)
	_ring.visible = true


func _hide_ring() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.visible = false


func _drop_ring() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
