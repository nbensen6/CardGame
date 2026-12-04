extends SceneTree
## Temporary: counts open edges (used by one triangle) in each rock mesh.

func _initialize() -> void:
	for p in ["rock_spire", "rock_cluster", "rock_boulders", "rock_cliff", "rock_stone"]:
		_report(p + " (built)", load("res://arenas/props/ember/%s_mesh.res" % p))
	for g in ["shard_tall", "boulders", "climb_stone"]:
		var sc := (load("res://assets/3d/env/ember/%s.glb" % g) as PackedScene).instantiate()
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			_report(g + " (old glb)", (mi as MeshInstance3D).mesh)
		sc.free()
	for g in ["boulders", "climb_stone", "shard_tall"]:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		doc.append_from_file(ProjectSettings.globalize_path("res://") + "../design/concepts/arena/meshy/%s/hd/model.glb" % g, st)
		var sc2 := doc.generate_scene(st)
		for mi in sc2.find_children("*", "MeshInstance3D", true, false):
			_report(g + " (raw meshy hd)", (mi as MeshInstance3D).mesh)
		sc2.free()
	quit()


func _report(label: String, mesh: Mesh) -> void:
	var tris := 0
	var open := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			for i in v.size():
				idx.append(i)
		# Weld by position, so UV seams don't count as holes.
		var key := {}
		var id := PackedInt32Array()
		id.resize(v.size())
		for i in v.size():
			var k := Vector3i((v[i] * 1000.0).round())
			if not key.has(k):
				key[k] = key.size()
			id[i] = key[k]
		var edges := {}
		for t in range(0, idx.size(), 3):
			tris += 1
			for e in 3:
				var a := id[idx[t + e]]
				var b := id[idx[t + (e + 1) % 3]]
				var ek := Vector2i(mini(a, b), maxi(a, b))
				edges[ek] = int(edges.get(ek, 0)) + 1
		for ek in edges:
			if edges[ek] == 1:
				open += 1
	print("%-26s tris %6d  open edges %6d" % [label, tris, open])
