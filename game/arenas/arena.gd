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
##   Props     - your own pieces. Drag models in here and move them freely.
##   Lighting  - a WorldEnvironment and lights. Used only when
##               keep_built_lighting is off; otherwise removed at runtime.
##   GameView  - a camera where the game's camera starts. Select it and tick
##               Preview to see the shot. Editor only.
##
## In the editor it also shows a Ghost: a frozen copy of the real fight (beast,
## stones, hunters, floor, cliffs, and GameCamera where the game's camera
## stands), loaded from <beast>_ghost.scn. The Ghost is never saved into this
## scene and never shown in the game. Make or refresh it with
## tools\bake_arena.cmd <beast_id>, then reopen this scene.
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

@export_group("Editor preview")
## Show the frozen fight while arranging. Never shown in the game.
@export var show_ghost := true:
	set(v):
		show_ghost = v
		if _ghost != null:
			_ghost.visible = v

var _ghost: Node3D = null


func _ready() -> void:
	if Engine.is_editor_hint():
		_load_ghost()
		return
	# Editor-only: the game has its own camera.
	var view := get_node_or_null("GameView")
	if view != null:
		view.free()
	if keep_built_lighting:
		var lighting := get_node_or_null("Lighting")
		if lighting != null:
			lighting.free()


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


## The environment this arena supplies when it owns the lighting, or null.
func own_environment() -> Environment:
	if keep_built_lighting:
		return null
	var we := find_child("WorldEnvironment", true, false) as WorldEnvironment
	return we.environment if we != null else null
