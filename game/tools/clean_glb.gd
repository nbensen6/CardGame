extends SceneTree
## Drops triangles from a Meshy .glb by rewriting ONLY its index list: the
## vertices, skin, bones, clips and textures stay byte for byte as they were.
## (Nick, 2026-12-06: edit the jackal itself rather than cutting it at every
## load. A Blender round trip was tried first and flips some bones' rest
## orientation 180 degrees, which breaks combat_3d's bone-local clip fixes.)
##
## What goes is what combat_3d used to cut at load: the pale loose pieces
## (strip_wisps' rule: every island but the body whose mean texture colour is
## not orange) and every triangle wholly inside a "cut" box (mesh space).
## "radial" then presses curls that are the limb's own skin back onto it
## (moving vertices; see _press_radial).
##
##   Godot_v4.7.1-stable_win64_console.exe --headless --path game --script res://tools/clean_glb.gd -- in=<raw.glb> out=<clean.glb> [wisps] [cut=x,y,z,sx,sy,sz ...] [radial=cx,cz,y0,y1,R,dx,dz,half ...]
##
## The jackal: in=../design/files/meshy/jackal/cinder_jackal_v3_raw.glb
##   out=assets/3d/cast/cinder_jackal_v3.glb wisps
##   cut=-1.17,1.44,-0.37,0.32,0.26,0.21 cut=-1.17,1.36,-0.26,0.22,0.18,0.21
##   radial=-0.77,-0.17,0.8,1.6,0.235,-1,0.15,80
##   radial=-0.77,-0.17,1.3,1.6,0.215,-1,0.15,80

const GLB_MAGIC := 0x46546C67
const CHUNK_JSON := 0x4E4F534A
const CHUNK_BIN := 0x004E4942


func _init() -> void:
	var src := ""
	var dst := ""
	var wisps := false
	var boxes: Array[AABB] = []
	var radials: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("in="):
			src = a.substr(3)
		elif a.begins_with("out="):
			dst = a.substr(4)
		elif a == "wisps":
			wisps = true
		elif a.begins_with("cut="):
			var f := a.substr(4).split_floats(",")
			boxes.append(AABB(Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5])))
		elif a.begins_with("radial="):
			radials.append(a.substr(7).split_floats(","))
	var res := clean(src, dst, wisps, boxes, radials)
	print("CLEAN_GLB ", res)
	quit(0 if res.has("kept") else 1)


## Returns {kept, dropped, pressed} counts, or {error}.
static func clean(src: String, dst: String, wisps: bool, boxes: Array[AABB],
		radials: Array = []) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(src)
	if bytes.size() < 20 or bytes.decode_u32(0) != GLB_MAGIC:
		return {"error": "not a glb: " + src}
	var jlen := bytes.decode_u32(12)
	if bytes.decode_u32(16) != CHUNK_JSON:
		return {"error": "no JSON chunk"}
	var gltf: Dictionary = JSON.parse_string(bytes.slice(20, 20 + jlen).get_string_from_utf8())
	var boff := 20 + jlen
	var blen := bytes.decode_u32(boff)
	if bytes.decode_u32(boff + 4) != CHUNK_BIN:
		return {"error": "no BIN chunk"}
	var bin := bytes.slice(boff + 8, boff + 8 + blen)
	var meshes: Array = gltf.get("meshes", [])
	if meshes.size() != 1 or (meshes[0]["primitives"] as Array).size() != 1:
		return {"error": "expects one mesh with one primitive"}
	var prim: Dictionary = meshes[0]["primitives"][0]
	var pos := _read_floats(gltf, bin, int(prim["attributes"]["POSITION"]), 3)
	var uv := _read_floats(gltf, bin, int(prim["attributes"]["TEXCOORD_0"]), 2)
	var ia := int(prim["indices"])
	var idx := _read_ints(gltf, bin, ia)
	var n := pos.size() / 3
	var drop := {}   # triangle number -> true
	if wisps:
		var img := _base_color(gltf, bin, prim)
		if img == null:
			return {"error": "no base colour image for the wisp rule"}
		for t in _wisp_triangles(pos, uv, idx, img, n):
			drop[t] = true
	for box in boxes:
		for t in range(0, idx.size() / 3):
			var inside := true
			for e in 3:
				var i := idx[t * 3 + e]
				if not box.has_point(Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])):
					inside = false
					break
			if inside:
				drop[t] = true
	# Last, so the cuts above are judged on the model as Meshy made it.
	var pressed := 0
	for r in radials:
		pressed += _press_radial(gltf, bin, prim, pos, r)
	var keep := PackedInt32Array()
	for t in range(0, idx.size() / 3):
		if not drop.has(t):
			keep.append(idx[t * 3])
			keep.append(idx[t * 3 + 1])
			keep.append(idx[t * 3 + 2])
	# The new index list goes at the end of the buffer, in its own view; the
	# accessor points there. The old list stays as unused bytes.
	var acc: Dictionary = gltf["accessors"][ia]
	var ct := int(acc["componentType"])
	var size := 4 if ct == 5125 else 2
	while bin.size() % 4 != 0:
		bin.append(0)
	var at := bin.size()
	var add := PackedByteArray()
	add.resize(keep.size() * size)
	for i in keep.size():
		if size == 4:
			add.encode_u32(i * 4, keep[i])
		else:
			add.encode_u16(i * 2, keep[i])
	bin.append_array(add)
	while bin.size() % 4 != 0:
		bin.append(0)
	var views: Array = gltf["bufferViews"]
	views.append({"buffer": 0, "byteOffset": at, "byteLength": add.size(), "target": 34963})
	acc["bufferView"] = views.size() - 1
	acc["byteOffset"] = 0
	acc["count"] = keep.size()
	acc.erase("min")
	acc.erase("max")
	gltf["buffers"][0]["byteLength"] = bin.size()
	var js := JSON.stringify(gltf).to_utf8_buffer()
	while js.size() % 4 != 0:
		js.append(0x20)
	var out := PackedByteArray()
	out.resize(12)
	out.encode_u32(0, GLB_MAGIC)
	out.encode_u32(4, 2)
	out.encode_u32(8, 12 + 8 + js.size() + 8 + bin.size())
	var h := PackedByteArray()
	h.resize(8)
	h.encode_u32(0, js.size())
	h.encode_u32(4, CHUNK_JSON)
	out.append_array(h)
	out.append_array(js)
	h.encode_u32(0, bin.size())
	h.encode_u32(4, CHUNK_BIN)
	out.append_array(h)
	out.append_array(bin)
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return {"error": "cannot write " + dst}
	f.store_buffer(out)
	f.close()
	return {"kept": keep.size() / 3, "dropped": drop.size(), "pressed": pressed}


static func _view(gltf: Dictionary, acc: Dictionary) -> Dictionary:
	var v: Dictionary = gltf["bufferViews"][int(acc["bufferView"])]
	return {"start": int(v.get("byteOffset", 0)) + int(acc.get("byteOffset", 0)),
		"stride": int(v.get("byteStride", 0))}


static func _read_floats(gltf: Dictionary, bin: PackedByteArray, ai: int, comps: int) -> PackedFloat32Array:
	var acc: Dictionary = gltf["accessors"][ai]
	var vw := _view(gltf, acc)
	var stride: int = vw["stride"] if int(vw["stride"]) > 0 else comps * 4
	var out := PackedFloat32Array()
	out.resize(int(acc["count"]) * comps)
	for i in int(acc["count"]):
		for c in comps:
			out[i * comps + c] = bin.decode_float(int(vw["start"]) + i * stride + c * 4)
	return out


static func _read_ints(gltf: Dictionary, bin: PackedByteArray, ai: int) -> PackedInt32Array:
	var acc: Dictionary = gltf["accessors"][ai]
	var vw := _view(gltf, acc)
	var ct := int(acc["componentType"])
	var out := PackedInt32Array()
	out.resize(int(acc["count"]))
	for i in out.size():
		match ct:
			5125: out[i] = bin.decode_u32(int(vw["start"]) + i * 4)
			5123: out[i] = bin.decode_u16(int(vw["start"]) + i * 2)
			_: out[i] = bin.decode_u8(int(vw["start"]) + i)
	return out


static func _base_color(gltf: Dictionary, bin: PackedByteArray, prim: Dictionary) -> Image:
	var mat: Dictionary = gltf["materials"][int(prim["material"])]
	var ti := int(mat["pbrMetallicRoughness"]["baseColorTexture"]["index"])
	var im: Dictionary = gltf["images"][int(gltf["textures"][ti]["source"])]
	var v: Dictionary = gltf["bufferViews"][int(im["bufferView"])]
	var data := bin.slice(int(v.get("byteOffset", 0)), int(v.get("byteOffset", 0)) + int(v["byteLength"]))
	var img := Image.new()
	var err := img.load_png_from_buffer(data) if String(im.get("mimeType", "")) == "image/png" \
		else img.load_jpg_from_buffer(data)
	return img if err == OK else null


## combat_3d.strip_wisps' rule on raw data: weld by position, join islands
## along triangles, drop every island but the biggest (the body) whose mean
## texture colour is not orange (g > r * 0.65).
static func _wisp_triangles(pos: PackedFloat32Array, uv: PackedFloat32Array,
		idx: PackedInt32Array, img: Image, n: int) -> Array:
	var key := {}
	var wid := PackedInt32Array()
	wid.resize(n)
	for i in n:
		var k := Vector3i((Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]) * 10000.0).round())
		if not key.has(k):
			key[k] = key.size()
		wid[i] = key[k]
	var up := PackedInt32Array()
	up.resize(key.size())
	for i in up.size():
		up[i] = i
	for t in range(0, idx.size(), 3):
		var a := _root(up, wid[idx[t]])
		for e in [1, 2]:
			var b := _root(up, wid[idx[t + e]])
			if a != b:
				up[b] = a
				a = _root(up, a)
	var count := {}
	var col := {}
	for i in n:
		var r := _root(up, wid[i])
		count[r] = int(count.get(r, 0)) + 1
		var p := Vector2i(clampi(int(uv[i * 2] * img.get_width()), 0, img.get_width() - 1),
			clampi(int(uv[i * 2 + 1] * img.get_height()), 0, img.get_height() - 1))
		var px := img.get_pixelv(p)
		col[r] = (col.get(r, Vector3.ZERO) as Vector3) + Vector3(px.r, px.g, px.b)
	var body := -1
	for r in count:
		if body < 0 or int(count[r]) > int(count[body]):
			body = r
	var gone := {}
	for r in count:
		var mean: Vector3 = col[r] / float(count[r])
		if r != body and mean.y > mean.x * 0.65:
			gone[r] = true
	var out := []
	for t in range(0, idx.size() / 3):
		if gone.has(_root(up, wid[idx[t * 3]])):
			out.append(t)
	return out


static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]
		i = up[i]
	return i


## radial=cx,cz,y0,y1,R,dx,dz,half: a limb hanging along Y with its centre at
## (cx, cz). Every vertex with y in [y0, y1], farther than R from the centre,
## within `half` degrees of the direction (dx, dz), is pulled in to R and its
## normal pointed straight out. For painted flame curls that are the limb's own
## skin bent outward (Nick, 2026-12-06: "i would like for nothing to be
## pertruding from its arm"): cutting them leaves holes in the arm, pressing
## them onto a plane leaves a flat fin beside it, so they follow its curve and
## keep their paint. Rewrites POSITION (and NORMAL) in place in `bin`.
static func _press_radial(gltf: Dictionary, bin: PackedByteArray, prim: Dictionary,
		pos: PackedFloat32Array, a: PackedFloat64Array) -> int:
	var c := Vector2(a[0], a[1])
	var y0 := float(a[2])
	var y1 := float(a[3])
	var R := float(a[4])
	var dir := Vector2(a[5], a[6]).normalized()
	var cos_half := cos(deg_to_rad(float(a[7])))
	var pa: Dictionary = gltf["accessors"][int(prim["attributes"]["POSITION"])]
	var pv := _view(gltf, pa)
	var pstride: int = pv["stride"] if int(pv["stride"]) > 0 else 12
	var nv := {}
	var nstride := 12
	if (prim["attributes"] as Dictionary).has("NORMAL"):
		nv = _view(gltf, gltf["accessors"][int(prim["attributes"]["NORMAL"])])
		nstride = nv["stride"] if int(nv["stride"]) > 0 else 12
	var moved := 0
	for i in pos.size() / 3:
		var y := pos[i * 3 + 1]
		if y < y0 or y > y1:
			continue
		var off := Vector2(pos[i * 3], pos[i * 3 + 2]) - c
		var r := off.length()
		if r <= R or off.normalized().dot(dir) < cos_half:
			continue
		var q := c + off / r * R
		pos[i * 3] = q.x
		pos[i * 3 + 2] = q.y
		bin.encode_float(int(pv["start"]) + i * pstride, q.x)
		bin.encode_float(int(pv["start"]) + i * pstride + 8, q.y)
		if not nv.is_empty():
			var nn := off / r
			bin.encode_float(int(nv["start"]) + i * nstride, nn.x)
			bin.encode_float(int(nv["start"]) + i * nstride + 4, 0.0)
			bin.encode_float(int(nv["start"]) + i * nstride + 8, nn.y)
		moved += 1
	return moved
