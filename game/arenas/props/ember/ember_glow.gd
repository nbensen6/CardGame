@tool
extends Node3D
## Glowing embers that light what they pass: a few small orange lights drift up
## from the lava inside this node's box, flicker, fade out at the top and start
## again low. Each carries a bright spark so the light has a source.
##
## A prop (ember_glow.tscn): drag it over the lava, scale it with the box
## below. Cheap under Forward+ (clustered lights); the Compatibility renderer
## would cap each mesh at 8 lights.

## The box they rise through, centred on this node, its floor at y 0.
@export var size := Vector3(80, 18, 40):
	set(v):
		size = v
		_reset_all()
@export_range(1, 48) var count := 14:
	set(v):
		count = v
		_rebuild()
@export var color := Color(1.0, 0.5, 0.16)
@export var energy := 4.0
## How far each one lights, in metres.
@export var reach := 9.0
@export var rise_speed := Vector2(0.8, 1.8)
@export var spark_size := 0.22

var _embers: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _spark_mat: StandardMaterial3D


func _ready() -> void:
	_rng.seed = hash(name)
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for e in _embers:
		(e["light"] as Node).queue_free()
	_embers.clear()
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.albedo_color = Color(1.0, 0.78, 0.45)
	_spark_mat.disable_fog = true
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var fall := Gradient.new()
	fall.set_color(0, Color(1, 1, 1, 1))
	fall.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = fall
	_spark_mat.albedo_texture = dot
	for i in count:
		var l := OmniLight3D.new()
		l.light_color = color
		l.omni_range = reach
		l.omni_attenuation = 1.6
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 2.0
		var spark := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * spark_size
		q.material = _spark_mat
		spark.mesh = q
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.add_child(spark)
		# Internal: never saved into the scene, never selectable by a click.
		add_child(l, false, Node.INTERNAL_MODE_BACK)
		var e := {"light": l, "spark": spark}
		_embers.append(e)
		_reset(e, true)


func _reset_all() -> void:
	for e in _embers:
		_reset(e, true)


func _reset(e: Dictionary, anywhere: bool) -> void:
	var h := _rng.randf_range(0.0, size.y * 0.7) if anywhere else 0.0
	e["pos"] = Vector3(_rng.randf_range(-0.5, 0.5) * size.x, h, _rng.randf_range(-0.5, 0.5) * size.z)
	e["speed"] = _rng.randf_range(rise_speed.x, rise_speed.y)
	e["drift"] = Vector2(_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.4, 0.4))
	e["phase"] = _rng.randf() * TAU
	e["rate"] = _rng.randf_range(7.0, 13.0)


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for e in _embers:
		var p: Vector3 = e["pos"]
		var d: Vector2 = e["drift"]
		p += Vector3(d.x + sin(t * 0.7 + float(e["phase"])) * 0.3, float(e["speed"]), d.y) * delta
		if p.y > size.y:
			_reset(e, false)
			p = e["pos"]
		e["pos"] = p
		var life := p.y / size.y
		# In over the first tenth, out over the top third; a fast flicker.
		var a := smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.66, 1.0, life))
		var flick := 0.75 + 0.25 * sin(t * float(e["rate"]) + float(e["phase"])) * sin(t * 3.1 + float(e["phase"]) * 2.0)
		var l := e["light"] as OmniLight3D
		l.position = p
		l.light_energy = energy * a * flick
		var spark := e["spark"] as MeshInstance3D
		spark.visible = a > 0.02
		(spark.mesh as QuadMesh).size = Vector2.ONE * spark_size * (0.6 + 0.6 * a)
		l.light_color = color.lerp(Color(1.0, 0.25, 0.06), life)
