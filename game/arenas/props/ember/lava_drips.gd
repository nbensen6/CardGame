@tool
extends Node3D
## Fits a pillar's lava to where the pillar ended up (lava_drips.tscn).
##
## The strands (lava_strands_mesh.res) carry the beads they drip from; this
## drops the falling drops from those beads, gives each drop just long enough
## to reach the lake under this pillar, and puts the splashes where they land.
## A climb stone is stretched by its rock shader (arena.gd _reach_floor), so
## the strands take the same stretch and the beads move with it.

## Drops a second off one pillar, before its own variation.
@export var drop_rate := 8.0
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
## Gravity on the drops, as lava_drips.tscn sets it.
const FALL := 7.5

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
	# Long enough for the highest drop to reach the lake; a lower one goes on
	# under the surface, which hides it.
	var rate := drop_rate * (float(look.rate) if vary else 1.0)
	var life := sqrt(2.0 * most / FALL) + 0.08
	if not is_equal_approx(drips.lifetime, life) or drips.amount != maxi(3, int(round(rate * life))):
		drips.lifetime = life
		drips.preprocess = life
		drips.amount = maxi(3, int(round(rate * life)))
	if vary and drips.color_ramp != null and not drips.has_meta("own_ramp"):
		# The drops in this pillar's colours: its core at the head, its melt
		# cooling down the tail.
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.06, 0.4, 0.85, 1.0])
		var c: Color = look.core
		var h: Color = look.hot
		g.colors = PackedColorArray([Color(c, 0.0), Color(c, 1.0), Color(h, 0.95),
			Color(h.darkened(0.25), 0.7), Color(h.darkened(0.5), 0.0)])
		drips.color_ramp = g
		drips.set_meta("own_ramp", true)
	for n in ["Splash", "Spray"]:
		var sp := get_node_or_null(n) as CPUParticles3D
		if sp == null:
			continue
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		sp.emission_points = land
		var per := 1 if n == "Splash" else 4
		var want := maxi(2, int(round(rate * per * sp.lifetime)))
		if sp.amount != want:
			sp.amount = want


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
		"period": rng.randf_range(1.6, 3.6),
		"rate": rng.randf_range(0.5, 1.5),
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
