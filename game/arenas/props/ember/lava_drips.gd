@tool
extends Node3D
## Fits a pillar's lava to where the pillar ended up (lava_drips.tscn).
##
## The strands (lava_strands_mesh.res) carry the beads they drip from; this
## drops the falling drops from those beads, gives each drop just long enough
## to reach the lake under this pillar, and puts the splashes where they land.
## A climb stone is stretched by its rock shader (arena.gd _reach_floor), so
## the strands take the same stretch and the beads move with it.

## Drops a second off one pillar, before its own variation. A slow drip
## (Nick, 2026-12-06: "make them all slow drip and way less often"): a pillar
## lets go of one drop every two or three seconds, not eight a second.
@export var drop_rate := 0.45
## Each pillar runs its own lava (Nick, 2026-12-06: "add variation on how the
## lava looks per pillar"): one of these strand layouts, and its own heat,
## colour, speed, crust and drip rate, picked from where it stands so it is
## the same every time. Off for one look everywhere.
@export var vary := true
const STRAND_MESHES := [
	preload("res://arenas/props/ember/lava_strands_0.res"),
	preload("res://arenas/props/ember/lava_strands_1.res"),
	preload("res://arenas/props/ember/lava_strands_2.res"),
	preload("res://arenas/props/ember/lava_strands_3.res"),
]
## The coolest and hottest lava a pillar can run: [melt, core].
const COOL := [Color(0.92, 0.2, 0.03), Color(1.0, 0.5, 0.18)]
const HOT := [Color(1.0, 0.46, 0.08), Color(1.0, 0.9, 0.55)]
## Where the lake is when no arena is found above this (world y).
@export var fallback_lake_y := -0.35
## Gravity on the drops, as lava_drips.tscn sets it: slow, thick lava.
const FALL := 4.0
## How long a splash shows, however long its emitter's cycle is.
const SPLASH_SHOW := 0.7

var _queued := false


func _ready() -> void:
	set_notify_transform(true)
	_queue()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_queue()


func _queue() -> void:
	if _queued:
		return
	_queued = true
	_fit.call_deferred()


func _fit() -> void:
	_queued = false
	if not is_inside_tree():
		return
	var strands := get_node_or_null("Strands") as MeshInstance3D
	var drips := get_node_or_null("LavaDrips") as CPUParticles3D
	if strands == null or strands.mesh == null or drips == null:
		return
	var stretch := 1.0
	var split := -1.0
	var rock := get_parent().get_node_or_null("Mesh") as MeshInstance3D
	if rock != null and rock.material_override is ShaderMaterial:
		var rm := rock.material_override as ShaderMaterial
		var v = rm.get_shader_parameter("stretch")
		if v != null:
			stretch = float(v)
		v = rm.get_shader_parameter("split")
		if v != null:
			split = float(v)
	var look := _look()
	if vary:
		strands.mesh = STRAND_MESHES[int(look.variant)]
	if strands.material_override is ShaderMaterial and not strands.has_meta("own_mat"):
		strands.material_override = strands.material_override.duplicate()
		strands.set_meta("own_mat", true)
	if strands.material_override is ShaderMaterial:
		var sm := strands.material_override as ShaderMaterial
		sm.set_shader_parameter("stretch", stretch)
		sm.set_shader_parameter("split", split)
		if vary:
			sm.set_shader_parameter("hot_color", look.hot)
			sm.set_shader_parameter("core_color", look.core)
			sm.set_shader_parameter("heat", look.heat)
			sm.set_shader_parameter("flow_speed", look.speed)
			sm.set_shader_parameter("drip_period", look.period)
			sm.set_shader_parameter("crust", look.crust)
	# The rock's painted seams run the same lava (painted_rock.gdshader
	# "molten"), on its own copy of the material, as arena.gd's stretch does.
	var col := get_parent()
	if vary and rock != null and rock.material_override is ShaderMaterial:
		if not col.has_meta("own_mat"):
			rock.material_override = rock.material_override.duplicate()
			col.set_meta("own_mat", true)
		var rm2 := rock.material_override as ShaderMaterial
		rm2.set_shader_parameter("molten_hot", look.hot)
		rm2.set_shader_parameter("molten_core", look.core)
		rm2.set_shader_parameter("molten_heat", look.heat)
		rm2.set_shader_parameter("molten_speed", look.speed)
		rm2.set_shader_parameter("molten_crust_amount", look.crust)
		rm2.set_shader_parameter("molten_seed", look.seed)
	# The rock shader moves the strands past the mesh's own bounds.
	strands.extra_cull_margin = maxf(0.0, 13.0 * (stretch - 1.0))

	var lake := _lake_y()
	var tips: PackedVector3Array = strands.mesh.get_meta("tips", PackedVector3Array())
	var from := PackedVector3Array()
	var land := PackedVector3Array()
	var most := 0.0
	for t in tips:
		var p := t
		if p.y < split:
			p.y = split + (p.y - split) * stretch
		var g := global_transform * p
		var fall := g.y - lake
		if fall <= 0.05:
			continue
		from.append(p)
		land.append(to_local(Vector3(g.x, lake + 0.04, g.z)))
		most = maxf(most, fall)
	drips.visible = not from.is_empty()
	for n in ["Splash", "Spray"]:
		var sp := get_node_or_null(n) as CPUParticles3D
		if sp != null:
			sp.visible = not from.is_empty()
	if from.is_empty():
		return
	drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	drips.emission_points = from
	# A drop lives at least long enough for the highest one to reach the lake
	# (a lower one goes on under the surface, which hides it), and as long as
	# the wait for the next drop, since an emitter lets go of `amount` per
	# lifetime: rarer drops just sink out of sight for longer.
	var rate := drop_rate * (float(look.rate) if vary else 1.0)
	var fall := sqrt(2.0 * most / FALL) + 0.08
	var count := maxi(1, int(ceil(rate * fall)))
	var life := maxf(fall, float(count) / rate)
	if not is_equal_approx(drips.lifetime, life) or drips.amount != count:
		drips.amount = count
		drips.lifetime = life
		drips.preprocess = life
	if vary and drips.color_ramp != null and not drips.has_meta("own_ramp"):
		# The drops in this pillar's colours, cooling as they fall: the
		# colour is the melt, the alpha how hot it still is (lava_blob).
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		var c: Color = look.core
		var h: Color = look.hot
		g.colors = PackedColorArray([Color(h.lerp(c, 0.35), 1.0), Color(h, 0.9),
			Color(h.darkened(0.2), 0.55)])
		drips.color_ramp = g
		drips.set_meta("own_ramp", true)
	# One splash and one burst of spray per drop, on the same slow cycle; what
	# they look like is squeezed into the first SPLASH_SHOW seconds of it.
	var cycle := float(count) / rate
	for n in ["Splash", "Spray"]:
		var sp := get_node_or_null(n) as CPUParticles3D
		if sp == null:
			continue
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		sp.emission_points = land
		if not sp.has_meta("show_ramp"):
			sp.set_meta("show_ramp", sp.color_ramp)
			sp.set_meta("show_curve", sp.scale_amount_curve)
		# The splash: one per drop over the drops' cycle. The spray: a burst
		# of four, once per drop.
		var span := cycle if n == "Splash" else 1.0 / rate
		var f := clampf(SPLASH_SHOW / span, 0.02, 1.0)
		sp.color_ramp = _squeeze_ramp(sp.get_meta("show_ramp"), f)
		if sp.get_meta("show_curve") != null:
			sp.scale_amount_curve = _squeeze_curve(sp.get_meta("show_curve"), f)
		sp.amount = count if n == "Splash" else 4
		sp.explosiveness = 0.0 if n == "Splash" else 1.0
		sp.lifetime = span
		sp.preprocess = span


## `g` played over the first `f` of a lifetime, then gone.
static func _squeeze_ramp(g: Gradient, f: float) -> Gradient:
	if g == null:
		return null
	var out := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in g.get_point_count():
		offs.append(g.get_offset(i) * f)
		cols.append(g.get_color(i))
	var last := g.get_color(g.get_point_count() - 1)
	offs.append(minf(1.0, f + 0.001))
	cols.append(Color(last, 0.0))
	offs.append(1.0)
	cols.append(Color(last, 0.0))
	out.offsets = offs
	out.colors = cols
	return out


## `c` played over the first `f` of a lifetime, then held.
static func _squeeze_curve(c: Curve, f: float) -> Curve:
	var out := Curve.new()
	out.min_value = c.min_value
	out.max_value = c.max_value
	for i in c.point_count:
		var p := c.get_point_position(i)
		out.add_point(Vector2(p.x * f, p.y))
	out.add_point(Vector2(1.0, c.get_point_position(c.point_count - 1).y))
	return out


## This pillar's own lava, from where it stands: the same pillar always gets
## the same look, neighbours rarely match.
func _look() -> Dictionary:
	var at := get_parent() as Node3D if get_parent() is Node3D else self as Node3D
	var p := at.global_position
	var key := Vector3i(roundi(p.x * 2.0), roundi(p.y * 2.0), roundi(p.z * 2.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var temp := rng.randf()
	return {
		"variant": rng.randi_range(0, STRAND_MESHES.size() - 1),
		"hot": (COOL[0] as Color).lerp(HOT[0], temp),
		"core": (COOL[1] as Color).lerp(HOT[1], temp),
		"heat": lerpf(1.4, 2.6, temp) * rng.randf_range(0.85, 1.15),
		"speed": rng.randf_range(0.3, 0.9),
		"crust": lerpf(1.4, 0.6, temp) * rng.randf_range(0.85, 1.15),
		"period": rng.randf_range(4.5, 9.0),
		"rate": rng.randf_range(0.5, 1.4),
		"seed": rng.randf() * 10.0,
	}


## The lake's surface in world y: the arena's lava sheet, found up the tree.
func _lake_y() -> float:
	var at: Node = get_parent()
	while at != null:
		var sheet := at.get_node_or_null("Props/EmberSet/Lava/Sheet") as Node3D
		if sheet != null:
			return sheet.global_position.y
		at = at.get_parent()
	return fallback_lake_y
