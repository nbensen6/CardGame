extends SceneTree
## Temporary: open edges and loose pieces of one GLB, given as path=<abs path>.

func _initialize() -> void:
	var p := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("path="):
			p = a.substr(5)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(p, st) != OK:
		print("CANNOT READ ", p)
		quit()
		return
	var sc := doc.generate_scene(st)
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		_report((mi as MeshInstance3D).mesh)
	sc.free()
	quit()


func _report(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var key := {}
		var id := PackedInt32Array()
		id.resize(v.size())
		for i in v.size():
			var k := Vector3i((v[i] * 1000.0).round())
			if not key.has(k):
				key[k] = key.size()
			id[i] = key[k]
		var edges := {}
		var parent := PackedInt32Array()
		parent.resize(key.size())
		for i in parent.size():
			parent[i] = i
		for t in range(0, idx.size(), 3):
			for e in 3:
				var a := id[idx[t + e]]
				var b := id[idx[t + (e + 1) % 3]]
				var ek := Vector2i(mini(a, b), maxi(a, b))
				edges[ek] = int(edges.get(ek, 0)) + 1
				var ra := _find(parent, a)
				var rb := _find(parent, b)
				if ra != rb:
					parent[ra] = rb
		var open := 0
		for ek in edges:
			if edges[ek] == 1:
				open += 1
		var sizes := {}
		for i in parent.size():
			var r := _find(parent, i)
			sizes[r] = int(sizes.get(r, 0)) + 1
		var big := sizes.values()
		big.sort()
		big.reverse()
		print("tris %d  open edges %d  pieces %d  biggest %s" % [idx.size() / 3, open, sizes.size(), str(big.slice(0, 6))])


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i
