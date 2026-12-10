extends Node3D
## A climb stone held up by the heat (Nick, 2026-12-10: "only have the top
## part and also spin? with the air below it blurry to give the illusion the
## heat is making it float"). The slab turns slowly on the spot, each stone
## at its own pace and way round, picked from where it stands so it is the
## same every run; the shimmer under it is stone_haze.gdshader. Only the
## Model turns: arena.gd places this node and its column turn.

## Turns a minute, before each stone's own variation.
@export var turns_per_minute := 1.6
## Each stone's pace, from this fraction slower to this much faster.
@export var vary := 0.45

var _speed := 0.0
@onready var _model: Node3D = $Model


func _ready() -> void:
	set_process(not Engine.is_editor_hint())


func _process(delta: float) -> void:
	if _speed == 0.0:
		var p := global_position
		var h := float(hash(Vector3i(roundi(p.x), roundi(p.y), roundi(p.z)))) / 4294967295.0
		var dir := 1.0 if h < 0.5 else -1.0
		_speed = dir * turns_per_minute / 60.0 * TAU * lerpf(1.0 - vary, 1.0 + vary, fposmod(h * 7.0, 1.0))
	_model.rotate_y(_speed * delta)
