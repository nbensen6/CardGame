@tool
extends Node3D
## Fits a pillar's lava to where the pillar ended up (lava_drips.tscn).
##
## The strands (lava_strands_mesh.res) carry the beads they drip from; this
## drops the falling drops from those beads, gives each drop just long enough
## to reach the lake under this pillar, and puts the splashes where they land.
## A climb stone is stretched by its rock shader (arena.gd _reach_floor), so
## the strands take the same stretch and the beads move with it.

## Drops a second off one pillar.
@export var drop_rate := 8.0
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
	if strands.material_override is ShaderMaterial and not strands.has_meta("own_mat"):
		strands.material_override = strands.material_override.duplicate()
		strands.set_meta("own_mat", true)
	if strands.material_override is ShaderMaterial:
		(strands.material_override as ShaderMaterial).set_shader_parameter("stretch", stretch)
		(strands.material_override as ShaderMaterial).set_shader_parameter("split", split)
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
	var life := sqrt(2.0 * most / FALL) + 0.08
	if not is_equal_approx(drips.lifetime, life):
		drips.lifetime = life
		drips.preprocess = life
		drips.amount = maxi(3, int(round(drop_rate * life)))
	for n in ["Splash", "Spray"]:
		var sp := get_node_or_null(n) as CPUParticles3D
		if sp == null:
			continue
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		sp.emission_points = land
		var per := 1 if n == "Splash" else 4
		var want := maxi(2, int(round(drop_rate * per * sp.lifetime)))
		if sp.amount != want:
			sp.amount = want


## The lake's surface in world y: the arena's lava sheet, found up the tree.
func _lake_y() -> float:
	var at: Node = get_parent()
	while at != null:
		var sheet := at.get_node_or_null("Props/EmberSet/Lava/Sheet") as Node3D
		if sheet != null:
			return sheet.global_position.y
		at = at.get_parent()
	return fallback_lake_y
