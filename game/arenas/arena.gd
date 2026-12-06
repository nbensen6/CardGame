@tool
class_name Arena
extends Node3D
## A fight's arena, laid out by hand in the Godot editor.
## How to use it: design/guide/arenas.md.
##
## combat_3d builds every fight from code: the floor, the cliffs, the lava, the
## embers and the light. An arena scene sits on top of that. Each switch below
## keeps or removes one of those code-built layers, and anything you put under
## `Props` stands exactly where you dragged it.
##
## Children this script knows about (all optional):
##   Props        - your own pieces. Drag models in here and move them freely.
##   Lighting     - a WorldEnvironment and lights. Used only when
##                  keep_built_lighting is off; otherwise removed at runtime.
##   BeastSpot    - where the beast stands. Its scale grows or shrinks the
##                  drawing.
##   FrogStart    - where the Frog (player 1, left) starts. GoblinStart, the
##   GoblinStart    Goblin (player 2, right).
##   FrogPath     - Stone_1 .. Stone_N, the Frog's climb stones, bottom to top.
##   GoblinPath     Each marker's scale sizes its stone. The hunter lands on it.
##   GameView     - (under FrogStart) the camera shot. Select it and tick
##                  Preview. Used in the game when keep_built_camera is off,
##                  riding along with the hunter the camera follows (mirrored
##                  for the Goblin).
## A marker you delete goes back to where the code puts it.
##
## In the editor each marker shows the real piece it places (the jackal, a
## stone, a hunter on its rock), so clicking the piece selects the marker. The
## rest of the fight shows as a Ghost (floor, cliffs, lava). Both come from
## <beast>_ghost.scn and are never saved into this scene or shown in the game.
## Make or refresh them with tools\bake_arena.cmd <beast_id>, then reopen this
## scene.
##
## Coordinates are the fight's own world space: the beast stands near the
## origin and the hunters start on +Z, looking toward -Z.

@export_group("Keep code-built layers")
## The ground disc and the generated cracked floor.
@export var keep_built_floor := true
## The ring of cliffs round the arena and the flank rock masses.
@export var keep_built_walls := true
## The lava ring and its heat haze.
@export var keep_built_lava := true
## Rising embers over the arena.
@export var keep_built_embers := true
## The code's sun, fill and rim lights, fog and sky. Turn this off to use this
## scene's own Lighting node instead.
@export var keep_built_lighting := true
## The code's orbiting follow camera. Turn this off to use GameView's framing
## instead (it follows the hunter at the same offset).
@export var keep_built_camera := true

@export_group("Climb stones")
## The code's own climb stones. Turn this off when Stone Column brings its own
## slab (the hunters stand at each marker's height either way).
@export var keep_built_stones := true
## The code's own dark pedestals the hunters wait on. Turn this off when
## Stone Column also stands under FrogStart and GoblinStart (Start Columns).
@export var keep_built_rest := true
## A column under FrogStart and GoblinStart too, so the hunters start on the
## same stone they climb (Nick, 2026-12-05: open lava, no floor, the heroes
## on a slab).
@export var start_columns := false:
	set(v):
		start_columns = v
		if is_inside_tree():
			_add_columns()
## A column under each climb stone, from just under its top down into the
## floor. It follows its stone's marker. Empty for no columns.
@export var stone_column: PackedScene:
	set(v):
		stone_column = v
		if is_inside_tree():
			_add_columns()
## How far under a stone's top its column starts (in stone sizes).
@export var column_top := 0.6
## Where columns end: the floor's height in this scene, a little under it.
@export var column_floor := -0.8
## Stretch the column down to the floor. Off for a model that is a whole
## stone (slab and column in one): it is placed as it is, its top at the
## marker, and simply runs on down into the floor.
@export var column_stretch := true

@export_group("Beast")
## Which jackal the fight shows: the drawing, or the rigged 3D model
## (cast/<beast>_v3.glb), to compare them. Read when the fight starts.
@export_enum("Drawn", "3D model") var beast_model := 0
## The 3D model's size, times BeastSpot's scale. The drawing has its own
## zoom; the climb stones and holds stay where they are either way.
@export var model_scale := 2.6

@export_group("Editor preview")
## Show the frozen fight while arranging. Never shown in the game.
@export var show_ghost := true:
	set(v):
		show_ghost = v
		if _ghost != null:
			_ghost.visible = v
		for p in _previews:
			if is_instance_valid(p):
				(p as Node3D).visible = v

var _ghost: Node3D = null
var _previews: Array = []
## [marker, column] for each climb stone.
var _columns: Array = []

## Filled in the game from GameView: offset (from FrogStart), basis, fov,
## h_offset, v_offset. Empty if there is no GameView.
var shot: Dictionary = {}


func _ready() -> void:
	_add_columns()
	set_process(Engine.is_editor_hint())
	if Engine.is_editor_hint():
		_load_ghost()
		return
	# Editor-only camera: read the shot from it, then it goes (the game has its own).
	var view := find_child("GameView", true, false) as Camera3D
	if view != null:
		var xf := _in_arena(view)
		var start := get_node_or_null("FrogStart") as Node3D
		var from := _in_arena(start).origin if start != null else Vector3.ZERO
		shot = {
			"offset": xf.origin - from,
			"basis": xf.basis.orthonormalized(),
			"fov": view.fov,
			"h_offset": view.h_offset,
			"v_offset": view.v_offset,
		}
		view.get_parent().remove_child(view)
		view.free()
	if keep_built_lighting:
		var lighting := get_node_or_null("Lighting")
		if lighting != null:
			lighting.free()


## In the editor: keep each column under its stone while the marker is dragged.
func _process(_delta: float) -> void:
	_fit_columns()


func _add_columns() -> void:
	for pair in _columns:
		if is_instance_valid(pair[1]):
			(pair[1] as Node).queue_free()
	_columns.clear()
	if stone_column == null:
		return
	var marks: Array = []
	for path in ["FrogPath", "GoblinPath"]:
		var holder := get_node_or_null(path)
		if holder != null:
			marks.append_array(holder.get_children())
	if start_columns:
		for path in ["FrogStart", "GoblinStart"]:
			if get_node_or_null(path) != null:
				marks.append(get_node(path))
	for m in marks:
		if not (m is Node3D):
			continue
		var col := stone_column.instantiate() as Node3D
		col.name = "Column"
		# INTERNAL, and in the editor owned by the marker like the previews:
		# a click on it selects the stone, and it is never saved.
		(m as Node).add_child(col, false, Node.INTERNAL_MODE_BACK)
		if Engine.is_editor_hint():
			_own(col, m)
		_columns.append([m, col])
	_fit_columns()


func _fit_columns() -> void:
	for pair in _columns:
		var m := pair[0] as Node3D
		var col := pair[1] as Node3D
		if not is_instance_valid(m) or not is_instance_valid(col):
			continue
		# Each stone turned its own way, the same way every time.
		var turn := Basis(Vector3.UP, float(hash(String(m.get_parent().name) + String(m.name))) / 4294967295.0 * TAU)
		var xf := _in_arena(m)
		var s := maxf(xf.basis.get_scale().y, 0.01)
		if not column_stretch:
			col.visible = true
			col.transform = Transform3D(turn, Vector3(0.0, -column_top, 0.0))
			_reach_floor(col, (xf.origin.y - column_floor) / s - column_top)
			continue
		var h := xf.origin.y - column_top * s - column_floor
		col.visible = h > 0.2
		col.transform = Transform3D(turn * Basis.from_scale(Vector3(1.0, maxf(h, 0.01) / s, 1.0)),
			Vector3(0.0, -column_top, 0.0))


## A whole stone (slab and column) that is too short for its height: its
## shader stretches the column below the slab, its own copy of the material
## per stone. Needs the piece's "depth" and "split" meta (build_ember_models).
func _reach_floor(col: Node3D, need: float) -> void:
	if not col.has_meta("depth") or not col.has_meta("split"):
		return
	var body := col.get_node_or_null("Mesh") as MeshInstance3D
	if body == null or not (body.material_override is ShaderMaterial):
		return
	if not col.has_meta("own_mat"):
		body.material_override = body.material_override.duplicate()
		col.set_meta("own_mat", true)
	var depth := float(col.get_meta("depth"))
	var split := float(col.get_meta("split"))
	var stretch := maxf(1.0, (need + split) / maxf(depth + split, 0.01))
	(body.material_override as ShaderMaterial).set_shader_parameter("stretch", stretch)
	(body.material_override as ShaderMaterial).set_shader_parameter("split", split)
	# The shader moves vertices the mesh's bounds don't know about.
	body.extra_cull_margin = maxf(0.0, need - depth)


## `n`'s transform relative to this arena's root.
func _in_arena(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != self:
		if at is Node3D:
			xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf


## The beast this arena belongs to: its file name (cinder_jackal.tscn).
func beast_id() -> String:
	return scene_file_path.get_file().get_basename()


func _load_ghost() -> void:
	if beast_id() == "":
		return
	var path := scene_file_path.get_base_dir().path_join(beast_id() + "_ghost.scn")
	if not ResourceLoader.exists(path):
		return
	var ps := load(path) as PackedScene
	if ps == null:
		return
	_ghost = ps.instantiate() as Node3D
	_ghost.name = "Ghost"
	_ghost.visible = show_ghost
	# INTERNAL and unowned: shown in the viewport, never in the scene tree dock
	# and never written into this scene when it is saved.
	add_child(_ghost, false, Node.INTERNAL_MODE_BACK)
	# Owned by nothing: Godot gives an unowned node no click target, so the
	# floor, cliffs and lava can't be selected (a click on them used to select
	# the whole Ghost, which highlighted everything).
	_disown(_ghost)
	# Pieces a marker places ride on that marker, so dragging the marker drags
	# what you see, and clicking the piece selects the marker. `anchor` is where
	# the marker stood when the ghost was baked.
	for piece in _ghost.get_children():
		if not (piece is Node3D) or not piece.has_meta("marker"):
			continue
		var m := get_node_or_null(NodePath(String(piece.get_meta("marker")))) as Node3D
		if m == null:
			continue
		var anchor: Transform3D = piece.get_meta("anchor")
		var local := anchor.affine_inverse() * (piece as Node3D).transform
		_ghost.remove_child(piece)
		(piece as Node3D).transform = local
		(piece as Node3D).visible = show_ghost
		m.add_child(piece, false, Node.INTERNAL_MODE_BACK)
		# Owned by the marker: a click on the piece walks up its owners to the
		# first one the scene owns, which is the marker. The scene saves only
		# what the root owns, so the piece is never written into it.
		_own(piece, m)
		_previews.append(piece)


## Owned by no scene, so nothing under `n` is ever saved into this one.
func _disown(n: Node) -> void:
	n.owner = null
	for c in n.get_children(true):
		_disown(c)


func _own(n: Node, by: Node) -> void:
	n.owner = by
	for c in n.get_children(true):
		_own(c, by)


## The environment this arena supplies when it owns the lighting, or null.
func own_environment() -> Environment:
	if keep_built_lighting:
		return null
	var we := find_child("WorldEnvironment", true, false) as WorldEnvironment
	return we.environment if we != null else null
