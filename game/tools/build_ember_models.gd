extends SceneTree
## Turns the Meshy rocks in res://assets/3d/env/ember/*.glb into pieces for the
## Cinder Jackal's set: res://arenas/props/ember/rock_*.tscn.
##
##   godot --headless --path game --script res://tools/build_ember_models.gd
##
## Run it, then `godot --headless --path game --import`, then run it again:
## the first run pulls each model's painted texture out to a PNG (Godot has to
## import that before a material can use it), the second builds the pieces.
##
## Each piece: the model's mesh, sized for the arena and standing with its base
## on the floor (y 0), wearing painted_rock.gdshader so its painted lava cracks
## glow. The materials (rock_*_mat.tres) are only written once, so tuning them
## in the Inspector survives a rebuild.
##
## Where the models came from (Meshy, 2026-12-04, image-to-image from
## design/concepts/arena/arena-05-combined.png, then image-to-3d meshy-t2 +
## meshy-n1): the pictures are in design/concepts/arena/meshy/, the task ids in
## the *_meta.json next to each .glb.

const SRC := "res://assets/3d/env/ember/"
const OUT := "res://arenas/props/ember/"
const SHADER := preload("res://arenas/props/ember/painted_rock.gdshader")

## glb name -> [piece name, how it is sized, size, how far it sinks into the floor]
## "height": that tall. "width": that wide (x or z, whichever is more).
## "top": that wide, with its TOP at the origin (the climb stone: its slab top is
## where the hunter stands).
const PIECES := {
	"shard_tall": ["rock_spire", "height", 28.0, 1.0],
	"shard_cluster": ["rock_cluster", "height", 13.0, 0.8],
	"boulders": ["rock_boulders", "height", 4.5, 0.4],
	"cliff_section": ["rock_cliff", "width", 60.0, 2.0],
	"climb_stone": ["rock_stone", "top", 5.6, 0.0],
	# Design D, the crumbling ancient column (Nick, 2026-12-04: "I like D if lava
	# drips from it"). Sized by its base ring, a little wider than the capstone.
	"pillar_ancient": ["rock_pillar", "top", 4.8, 0.0],
}
## Scenes instanced into a built piece.
const EXTRAS := {
	"rock_pillar": "res://arenas/props/ember/lava_drips.tscn",
}


func _meshes(n: Node, xf: Transform3D, out: Array) -> void:
	var here := xf * ((n as Node3D).transform if n is Node3D else Transform3D.IDENTITY)
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([n, here])
	for c in n.get_children():
		_meshes(c, here, out)


func _initialize() -> void:
	for glb in PIECES:
		_build(glb, PIECES[glb])
	quit()


## The detailed models (meshy-t2.5 smart topology + meshy-7 PBR at 4K, 2026-12-04)
## live outside the game, in design/concepts/arena/meshy/<glb>/hd/ (model.glb and
## texture_0_*.png, from `meshy download --all`). They are ~60 MB a rock, so
## that folder is not in git; what the game needs is baked from it: the mesh
## (rock_*_mesh.res) and 2K albedo, normal and roughness maps here in SRC.
## Without an hd/ folder the old Meshy model in SRC is used.
const TEX_SIZE := 2048
## Off (2026-12-04): Meshy's smart-topology output came back torn (the boulders
## and climb stone are mostly loose shards with more open edges than triangles;
## tools/_mesh_holes.gd counts them), so the closed meshy-t2 models are used and
## the painted shader sets the look. The hd/ files stay for a later fix.
const USE_HD := false


func _hd_dir(glb: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("../design/concepts/arena/meshy/%s/hd/" % glb).simplify_path()


func _load_hd(glb: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(_hd_dir(glb).path_join("model.glb"), state) != OK:
		return null
	return doc.generate_scene(state)


## The hd maps, shrunk to TEX_SIZE, written next to the models. True when one
## was (re)written: Godot must import it before the materials can use it.
func _hd_maps(glb: String) -> bool:
	var wrote := false
	var src := _hd_dir(glb)
	var model_time := FileAccess.get_modified_time(src.path_join("model.glb"))
	for pair in [["base_color", "_albedo"], ["normal", "_normal"], ["roughness", "_rough"]]:
		var from := src.path_join("texture_0_%s.png" % pair[0])
		var to := SRC + glb + String(pair[1]) + ".png"
		if not FileAccess.file_exists(from):
			continue
		if FileAccess.file_exists(to) and FileAccess.get_modified_time(to) >= model_time:
			continue
		var img := Image.load_from_file(from)
		if img.get_width() > TEX_SIZE:
			img.resize(TEX_SIZE, TEX_SIZE, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path(to))
		print("TEXTURE %s -> %s" % [from.get_file(), to])
		wrote = true
	return wrote


func _build(glb: String, spec: Array) -> void:
	var path := SRC + glb + ".glb"
	var hd := USE_HD and FileAccess.file_exists(_hd_dir(glb).path_join("model.glb"))
	if hd and _hd_maps(glb):
		print("WAIT %s: import the new maps (godot --import), then run again" % glb)
		return
	if not hd and not ResourceLoader.exists(path):
		print("SKIP %s: not imported yet (run godot --import)" % glb)
		return
	var scene := _load_hd(glb) if hd else (load(path) as PackedScene).instantiate()
	if scene == null:
		print("SKIP %s: could not read %s" % [glb, _hd_dir(glb)])
		return
	var found: Array = []
	_meshes(scene, Transform3D.IDENTITY, found)
	if found.size() != 1:
		print("SKIP %s: %d meshes, expected 1" % [glb, found.size()])
		scene.free()
		return
	var mi := found[0][0] as MeshInstance3D
	var mxf: Transform3D = found[0][1]
	var piece: String = spec[0]
	# 1. The painted texture, out to a PNG of its own.
	var png := SRC + glb + "_albedo.png"
	if not FileAccess.file_exists(png):
		var mat := mi.get_active_material(0) as BaseMaterial3D
		if mat == null or mat.albedo_texture == null:
			print("SKIP %s: no albedo texture" % glb)
			scene.free()
			return
		var img := mat.albedo_texture.get_image()
		if img.is_compressed():
			img.decompress()
		img.save_png(ProjectSettings.globalize_path(png))
		print("TEXTURE %s -> %s (import it, then run again)" % [glb, png])
		scene.free()
		return
	if not ResourceLoader.exists(png):
		print("WAIT %s: %s not imported yet" % [glb, png])
		scene.free()
		return
	# 2. The material: once, so Inspector tuning survives.
	var mat_path := OUT + piece + "_mat.tres"
	if not ResourceLoader.exists(mat_path):
		var sm := ShaderMaterial.new()
		sm.shader = SHADER
		sm.set_shader_parameter("albedo_tex", load(png))
		ResourceSaver.save(sm, mat_path)
	# The detail maps go into an existing material too: nothing tuned is touched.
	var mat_res := load(mat_path) as ShaderMaterial
	var added := false
	for pair in [["normal_tex", "_normal"], ["rough_tex", "_rough"]]:
		var tex_path := SRC + glb + String(pair[1]) + ".png"
		if ResourceLoader.exists(tex_path) and mat_res.get_shader_parameter(pair[0]) == null:
			mat_res.set_shader_parameter(pair[0], load(tex_path))
			added = true
	# Maps baked for another mesh's UVs would paint nonsense: dropped.
	for pair in [["normal_tex", "_normal"], ["rough_tex", "_rough"]]:
		if not ResourceLoader.exists(SRC + glb + String(pair[1]) + ".png") and mat_res.get_shader_parameter(pair[0]) != null:
			mat_res.set_shader_parameter(pair[0], null)
			added = true
	if added:
		ResourceSaver.save(mat_res, mat_path)
	# 3. The mesh, without Meshy's material (the shader replaces it).
	var mesh := (mi.mesh as Mesh).duplicate() as ArrayMesh
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, null)
	# 4. Sized and stood on the floor.
	var box := mxf * mesh.get_aabb()
	var k := 1.0
	match String(spec[1]):
		"height":
			k = float(spec[2]) / box.size.y
		"width", "top":
			k = float(spec[2]) / maxf(box.size.x, box.size.z)
	var c := box.get_center()
	var lift := -box.position.y if String(spec[1]) != "top" else -box.end.y
	var place := Transform3D(Basis.from_scale(Vector3.ONE * k),
		Vector3(-c.x * k, lift * k - float(spec[3]), -c.z * k))
	# Baked into the vertices, so the mesh's own y is the piece's y (the
	# shader's stretch below the slab is measured in it).
	mesh = _baked(mesh, place * mxf)
	ResourceSaver.save(mesh, OUT + piece + "_mesh.res")
	var root := Node3D.new()
	root.name = piece.to_pascal_case()
	var body := MeshInstance3D.new()
	body.name = "Mesh"
	body.mesh = load(OUT + piece + "_mesh.res")
	body.material_override = load(mat_path)
	root.add_child(body)
	body.owner = root
	# Anything alive on the piece (the pillar's falling lava, build_lava_drips).
	if EXTRAS.has(piece) and ResourceLoader.exists(String(EXTRAS[piece])):
		var extra := (load(String(EXTRAS[piece])) as PackedScene).instantiate()
		root.add_child(extra)
		extra.owner = root
	if String(spec[1]) == "top":
		# For arena.gd: how deep it runs, and where its slab ends.
		var bb := mesh.get_aabb()
		root.set_meta("depth", -bb.position.y)
		root.set_meta("split", _slab_bottom(mesh))
		print("  depth %.2f, slab bottom %.2f" % [-bb.position.y, float(root.get_meta("split"))])
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + piece + ".tscn")
	print("BUILT %s from %s: scale %.3f, size %s" % [piece, glb, k, str((place * box).size)])
	root.free()
	scene.free()


func _baked(mesh: ArrayMesh, xf: Transform3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = xf * v[i]
		arr[Mesh.ARRAY_VERTEX] = v
		if arr[Mesh.ARRAY_NORMAL] != null:
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nb := xf.basis.inverse().transposed()
			for i in nrm.size():
				nrm[i] = (nb * nrm[i]).normalized()
			arr[Mesh.ARRAY_NORMAL] = nrm
		# Tangents are rebuilt from the baked normals and UVs for the normal map.
		arr[Mesh.ARRAY_TANGENT] = null
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		if arr[Mesh.ARRAY_NORMAL] != null and arr[Mesh.ARRAY_TEX_UV] != null:
			st.generate_tangents()
		st.commit(out)
	return out


## Where a climb stone's slab ends and its column starts: walking down from the
## top, the first height where the rock is less than half as wide as the slab.
func _slab_bottom(mesh: ArrayMesh) -> float:
	var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bins := {}
	for p in v:
		var b := int(floor(-p.y / 0.1))
		bins[b] = maxf(float(bins.get(b, 0.0)), maxf(absf(p.x), absf(p.z)))
	var slab := 0.0
	for b in range(0, 6):
		slab = maxf(slab, float(bins.get(b, 0.0)))
	var b := 0
	while b < 200:
		if bins.has(b) and float(bins[b]) < slab * 0.5 and b > 2:
			return -b * 0.1 + 0.1
		b += 1
	return -1.0
