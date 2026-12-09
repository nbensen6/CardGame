@tool
extends Node3D
## Bubbles in the lava lake (Nick, 2026-12-09: effects pass): every so often
## a dome of molten skin swells out of the lake and pops in a spray of glowing
## droplets that arc and fall back in. Drag the node to move the patch they
## rise in; `size` is that patch, `every` the seconds between bubbles. Only
## runs in the game, not in the editor.

@export var size := Vector2(70.0, 50.0)
@export var every := Vector2(0.12, 0.45)
@export var bubble_radius := Vector2(0.7, 1.8)

var _rng := RandomNumberGenerator.new()
var _next := 0.0
var _skin: StandardMaterial3D
var _drop: StandardMaterial3D


func _ready() -> void:
	_rng.randomize()
	_skin = StandardMaterial3D.new()
	_skin.albedo_color = Color(0.4, 0.12, 0.03)
	_skin.emission_enabled = true
	_skin.emission = Color(1.0, 0.72, 0.32)
	_skin.emission_energy_multiplier = 3.2
	_skin.roughness = 0.15
	_drop = StandardMaterial3D.new()
	_drop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop.albedo_color = Color(1.0, 0.62, 0.2)
	_drop.vertex_color_use_as_albedo = true
	_drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = _rng.randf_range(every.x, every.y)
	_bubble(Vector3(_rng.randf_range(-size.x, size.x) * 0.5, 0.0,
		_rng.randf_range(-size.y, size.y) * 0.5), _rng.randf_range(bubble_radius.x, bubble_radius.y))


func _bubble(at: Vector3, r: float) -> void:
	var dome := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	dome.mesh = sphere
	dome.material_override = _skin
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.position = at
	dome.scale = Vector3(0.05, 0.02, 0.05) * r
	add_child(dome)
	var swell := _rng.randf_range(0.7, 1.4)
	var tw := create_tween()
	tw.tween_property(dome, "scale", Vector3(r, r * 0.65, r), swell) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_pop(dome.position + Vector3(0, r * 0.4, 0), r)
		dome.queue_free())


func _pop(at: Vector3, r: float) -> void:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.11 * maxf(r, 0.5)
	m.height = m.radius * 2.0
	m.radial_segments = 6
	m.rings = 3
	m.material = _drop
	p.mesh = m
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = int(10 + r * 14)
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.0 * r + 1.0
	p.initial_velocity_max = 4.0 * r + 2.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
	ramp.set_color(1, Color(0.9, 0.25, 0.05, 0.0))
	p.color_ramp = ramp
	p.position = at
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
