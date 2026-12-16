# gdlint: disable=max-file-lines
# Over 1,000 lines: most of it is _parse_one, one strict pass over a .mesh; split it with care.
class_name MeshDecoder
## Decodes School Tycoon .mesh files (versions 52, 53 and 55).
## Layout: docs/formats.md, "Meshes .mesh"; reference: tools/mesh2obj.py parse_all() / parse().

const NO_MATERIAL := 0xFFFFFFFF


static func _fail(reason: String) -> Dictionary:
	push_error("MeshDecoder: " + reason)
	return {}


static func _fail_all(reason: String) -> Array[Dictionary]:
	push_error("MeshDecoder: " + reason)
	var empty: Array[Dictionary] = []
	return empty


static func _has(bytes: PackedByteArray, pos: int, n: int) -> bool:
	return pos >= 0 and n >= 0 and n <= bytes.size() - pos


static func _mul_fits(count: int, stride: int, avail: int) -> bool:
	if count < 0 or stride < 0 or avail < 0:
		return false
	if count == 0 or stride == 0:
		return true
	return count <= avail / stride


static func _decode_cp1252(bytes: PackedByteArray, start: int, end: int) -> String:
	for i in range(start, end):
		if bytes[i] >= 0x80:
			return TextDecode.cp1252(bytes.slice(start, end))
	return bytes.slice(start, end).get_string_from_ascii()


static func _decode_vec3_array(bytes: PackedByteArray, start: int, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if count <= 0:
		return out
	var floats := bytes.slice(start, start + count * 12).to_float32_array()
	out.resize(count)
	for i in count:
		var k := i * 3
		out[i] = Vector3(floats[k], floats[k + 1], floats[k + 2])
	return out


static func _decode_vec2_array(bytes: PackedByteArray, start: int, count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if count <= 0:
		return out
	var floats := bytes.slice(start, start + count * 8).to_float32_array()
	out.resize(count)
	for i in count:
		var k := i * 2
		out[i] = Vector2(floats[k], floats[k + 1])
	return out


## Links parsed meshes into a depth-first joint hierarchy using each parent's child_refs and nodes.
## Sets parent (-1 for root), slot (-1 for root) and local (12-float 3x4 row-vector matrix).
## Returns false after push_error() if meshes remain outside the hierarchy.
static func link_hierarchy(meshes: Array[Dictionary]) -> bool:
	if meshes.is_empty():
		return true
	meshes[0]["parent"] = -1
	meshes[0]["slot"] = -1
	meshes[0]["local"] = _identity_matrix()
	var nxt := _walk_hierarchy(meshes, 0, 1)
	if nxt != meshes.size():
		push_error("MeshDecoder: %d meshes outside the hierarchy" % (meshes.size() - nxt))
		return false
	return true


static func _identity_matrix() -> PackedFloat32Array:
	return PackedFloat32Array([
		1.0, 0.0, 0.0,
		0.0, 1.0, 0.0,
		0.0, 0.0, 1.0,
		0.0, 0.0, 0.0,
	])


## Composes two row-vector 3x4 affine matrices in file space: applies a, then b.
static func compose(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(12)
	for i in 3:
		for j in 3:
			out[i * 3 + j] = a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]
	for j in 3:
		out[9 + j] = a[9] * b[j] + a[10] * b[3 + j] + a[11] * b[6 + j] + b[9 + j]
	return out


## Computes each mesh's world-space 3x4 row-vector matrix from the linked hierarchy.
static func world_matrices(meshes: Array[Dictionary]) -> Array[PackedFloat32Array]:
	var world: Array[PackedFloat32Array] = []
	world.resize(meshes.size())
	for i in meshes.size():
		var m := meshes[i]
		var local_mat: PackedFloat32Array = m["local"]
		var p: int = m["parent"]
		world[i] = local_mat if p < 0 else compose(local_mat, world[p])
	return world


static func _find_byte(bytes: PackedByteArray, value: int, from: int = 0) -> int:
	for i in range(from, bytes.size()):
		if bytes[i] == value:
			return i
	return -1


static func _find_data_prefix(bytes: PackedByteArray, from: int) -> int:
	var limit := bytes.size() - 5
	for i in range(from, limit + 1):
		var b0 := bytes[i] | 0x20
		if b0 != 0x64:  # 'd'
			continue
		if (bytes[i + 1] | 0x20) == 0x61 and (bytes[i + 2] | 0x20) == 0x74 and (bytes[i + 3] | 0x20) == 0x61:
			var sep := bytes[i + 4]
			if sep == 0x2F or sep == 0x5C:  # '/' or '\\'
				return i
	return -1


## Decodes a scene node's payload by id (1020 xref, 50003 area, 50000 point, 62 particles/sound,
## 107 sun).
## Returns {} for undecoded node types or (after push_error) for malformed payloads.
static func decode_node(node: Dictionary) -> Dictionary:
	var ident := int(node.get("id", -1))
	var blob: PackedByteArray = node["data"] if node.has("data") else node.get("blob", PackedByteArray())
	match ident:
		1020:
			if blob.size() < 16:
				return _fail("1020 blob too short (%d)" % blob.size())
			var u0 := blob.decode_u32(0)
			var u1 := blob.decode_u32(4)
			var u2 := blob.decode_u32(8)
			var off := blob.decode_u32(12)
			if u0 != 0x10 or u1 != 0 or u2 != 0x10 or off > blob.size():
				return _fail("unexpected 1020 header (%d, %d, %d, %d)" % [u0, u1, u2, off])
			var nul := _find_byte(blob, 0, 16)
			if nul < 0:
				return _fail("unterminated 1020 filename")
			var fname := _decode_cp1252(blob, 16, nul)
			var tail_end := _find_byte(blob, 0, nul + 1)
			if tail_end < 0:
				tail_end = blob.size()
			var tail := _decode_cp1252(blob, nul + 1, tail_end).strip_edges()
			if not tail.to_lower().begins_with("attach=xrefnode"):
				return _fail("unexpected 1020 attach string '%s'" % tail)
			var comma := tail.find(",")
			var xref_name := tail.substr(comma + 1).strip_edges() if comma >= 0 else ""
			return {
				"kind": "xref",
				"file": fname,
				"name": xref_name,
			}
		50003:
			if blob.size() < 24:
				return _fail("50003 blob too short (%d)" % blob.size())
			var min_arr := [
				blob.decode_float(0),
				blob.decode_float(4),
				blob.decode_float(8),
			]
			var max_arr := [
				blob.decode_float(12),
				blob.decode_float(16),
				blob.decode_float(20),
			]
			var end := _find_byte(blob, 0, 24)
			if end < 0:
				end = blob.size()
			var nl := _find_byte(blob, 10, 24)
			if nl >= 0 and nl < end:
				end = nl
			var area_name := _decode_cp1252(blob, 24, end).strip_edges()
			return {
				"kind": "area",
				"name": area_name,
				"min": min_arr,
				"max": max_arr,
			}
		50000:
			var end := _find_byte(blob, 0, 0)
			if end < 0:
				end = blob.size()
			return {
				"kind": "point",
				"text": _decode_cp1252(blob, 0, end).strip_edges(),
			}
		62:
			if blob.size() < 12:
				return _fail("62 blob too short (%d)" % blob.size())
			if blob.decode_u32(0) != 1000:
				return _fail("unexpected 62 header %d" % blob.decode_u32(0))
			var nul := _find_byte(blob, 0, 12)
			if nul < 0:
				return {}
			var sub := _decode_cp1252(blob, 12, nul)
			if sub == "particlesystem":
				var start := _find_data_prefix(blob, nul + 1)
				if start < 0:
					return _fail("62 particlesystem missing data path")
				var end := _find_byte(blob, 0, start)
				if end < 0:
					return _fail("62 particlesystem unterminated path")
				return {
					"kind": "particles",
					"psys": _decode_cp1252(blob, start, end),
				}
			if sub == "sound":
				if blob.size() < 89:
					return _fail("62 sound blob too short (%d)" % blob.size())
				var max_dist := blob.decode_float(54)
				var min_dist := blob.decode_float(58)
				var count := blob.decode_u32(80)
				var mode := "loop" if blob[84] == 0 else "random"
				if not _mul_fits(count, 12, blob.size() - 89):
					return _fail("62 sound entries truncated (%d entries in %d bytes)" % [count, blob.size()])
				var entries: Array[Dictionary] = []
				for k in count:
					var eo := 89 + k * 12
					var str_off := blob.decode_u32(eo)
					var weight := blob.decode_float(eo + 4)
					var delay := blob.decode_float(eo + 8)
					var s0 := 18 + str_off
					if s0 >= blob.size():
						return _fail("62 sound string offset %d out of range" % s0)
					var s1 := _find_byte(blob, 0, s0)
					if s1 < 0:
						return _fail("62 sound unterminated wav path")
					entries.append({
						"wav": _decode_cp1252(blob, s0, s1),
						"weight": weight,
						"delay": delay,
					})
				return {
					"kind": "sound",
					"mode": mode,
					"max_distance": max_dist,
					"min_distance": min_dist,
					"entries": entries,
				}
			return {}
		107:
			if blob.size() < 16:
				return _fail("107 blob too short (%d)" % blob.size())
			return {
				"kind": "sun",
				"params": [
					blob.decode_u32(0),
					blob.decode_float(4),
					blob.decode_float(8),
					blob.decode_float(12),
				],
			}
		_:
			return {}


## Decodes all supported scene nodes across a parsed mesh hierarchy with file-space world matrices.
static func decoded_nodes(meshes: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var wmats := world_matrices(meshes)
	for i in meshes.size():
		var m := meshes[i]
		var w := wmats[i]
		for node_var in m["nodes"] as Array:
			var node: Dictionary = node_var
			var payload := decode_node(node)
			if payload.is_empty():
				continue
			var node_world := compose(node["matrix"] as PackedFloat32Array, w)
			var world_arr: Array[float] = []
			world_arr.resize(12)
			for j in 12:
				world_arr[j] = node_world[j]
			var row := {
				"mesh": i,
				"id": int(node["id"]),
				"world": world_arr,
			}
			for key: String in payload:
				row[key] = payload[key]
			out.append(row)
	return out


## Decodes a type-63 scene node (animation clip table) into a list of clip dicts.
## Returns [] (after push_error) on malformed payloads.
static func decode_clips(node: Dictionary) -> Array[Dictionary]:
	var ident := int(node.get("id", -1))
	if ident != 63:
		return _fail_all("expected node id 63, got %d" % ident)
	var blob: PackedByteArray = node["data"] if node.has("data") else node.get("blob", PackedByteArray())
	if blob.size() < 4:
		return _fail_all("63 blob too short (%d)" % blob.size())
	var count := blob.decode_u16(0)
	var flag := blob.decode_u16(2)
	if flag != 0 and flag != 1:
		return _fail_all("63 header flag %d" % flag)
	if blob.size() != 4 + count * 100:
		return _fail_all("63 blob size %d != 4 + %d*100" % [blob.size(), count])

	var recs: Array[Dictionary] = []
	recs.resize(count)
	for k in count:
		var ro := 4 + k * 100
		var nul := -1
		for j in 64:
			if blob[ro + j] == 0:
				nul = ro + j
				break
		var rec_name := _decode_cp1252(blob, ro, nul if nul >= 0 else ro + 64)
		var u0 := blob.decode_u32(ro + 64)
		var rtype := blob.decode_u32(ro + 68)
		var mode := blob.decode_u32(ro + 72)
		var start_frame := blob.decode_u32(ro + 76)
		var nframes := blob.decode_u32(ro + 80)
		var fps := blob.decode_float(ro + 84)
		var dur := blob.decode_float(ro + 88)
		var inv_dur := blob.decode_float(ro + 92)
		var arg := blob.decode_u32(ro + 96)
		if u0 != 0:
			return _fail_all("63 record[%d] u0=%d" % [k, u0])
		if rtype < 1 or rtype > 4:
			return _fail_all("63 record[%d] type=%d" % [k, rtype])
		if mode > 4:
			return _fail_all("63 record[%d] mode=%d" % [k, mode])
		recs[k] = {
			"name": rec_name,
			"type": rtype,
			"mode": mode,
			"start_frame": start_frame,
			"frames": nframes,
			"fps": fps,
			"duration": dur,
			"inv_duration": inv_dur,
			"arg": arg,
		}

	var clips: Array[Dictionary] = []
	var i := 0
	while i < count:
		var g: Dictionary = recs[i]
		if int(g["type"]) != 4:
			return _fail_all("63 top-level record[%d] type=%d (expected 4)" % [i, int(g["type"])])
		var nch := int(g["arg"])
		if i + 1 + nch > count:
			return _fail_all("63 group[%d] child count %d exceeds %d" % [i, nch, count])
		var segments: Array[Dictionary] = []
		segments.resize(nch)
		for c in nch:
			var ch: Dictionary = recs[i + 1 + c]
			var seg := {
				"type": int(ch["type"]),
				"mode": int(ch["mode"]),
				"start_frame": int(ch["start_frame"]),
				"frames": int(ch["frames"]),
				"fps": float(ch["fps"]),
				"duration": float(ch["duration"]),
			}
			var ch_name: String = ch["name"]
			if not ch_name.is_empty():
				seg["name"] = ch_name
			var ch_arg := int(ch["arg"])
			if ch_arg != 0:
				seg["arg"] = ch_arg
			segments[c] = seg
		clips.append({
			"name": String(g["name"]),
			"mode": int(g["mode"]),
			"duration": float(g["duration"]),
			"segments": segments,
		})
		i += 1 + nch
	return clips


## Decodes all type-63 clip-table nodes across a parsed mesh hierarchy.
## Returns an array of {"mesh": int, "clips": Array[Dictionary]}.
static func decoded_clips(meshes: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in meshes.size():
		var m := meshes[i]
		for node_var in m["nodes"] as Array:
			var node: Dictionary = node_var
			if int(node.get("id", -1)) == 63:
				out.append({
					"mesh": i,
					"clips": decode_clips(node),
				})
	return out


static func _check_keyframe_times(floats: PackedFloat32Array, stride: int, label: String) -> bool:
	var count := floats.size() / stride
	for i in range(count - 1):
		if floats[i * stride] > floats[(i + 1) * stride] + 1e-5:
			push_error("MeshDecoder: %s timestamps out of order" % label)
			return false
	return true


static func _parse_tracks(bytes: PackedByteArray, pos: int, total: int) -> Dictionary:
	if not _has(bytes, pos, 8):
		push_error("MeshDecoder: truncated flag 0x8000 header at 0x%x" % pos)
		return {}
	var u0 := bytes.decode_u32(pos)
	var n := bytes.decode_u32(pos + 4)
	if u0 != 1:
		push_error("MeshDecoder: flag 0x8000 header u0=%d" % u0)
		return {}
	pos += 8

	var tracks: Array[Dictionary] = []
	tracks.resize(n)
	for ti in n:
		if not _has(bytes, pos, 76):
			push_error("MeshDecoder: truncated flag 0x8000 element at 0x%x" % pos)
			return {}
		var nul := -1
		for j in 64:
			if bytes[pos + j] == 0:
				nul = pos + j
				break
		var tr_name := _decode_cp1252(bytes, pos, nul if nul >= 0 else pos + 64)
		var dur := bytes.decode_float(pos + 64)
		var fps := bytes.decode_float(pos + 68)
		var dt := bytes.decode_float(pos + 72)
		if fps <= 0.0 or dur < 0.0:
			push_error("MeshDecoder: track '%s' bad timing (%s, %s, %s)" % [tr_name, str(dur), str(fps), str(dt)])
			return {}
		pos += 76

		var arrays: Array[PackedFloat32Array] = []
		arrays.resize(4)
		var strides := [5, 6, 11, 4]
		var labels := ["pos", "rot", "scale", "vis"]
		for ai in 4:
			var fstride: int = strides[ai]
			var bstride := fstride * 4
			if not _has(bytes, pos, 4):
				push_error("MeshDecoder: truncated flag 0x8000 count at 0x%x" % pos)
				return {}
			var arr_n := bytes.decode_u32(pos)
			pos += 4
			if not _mul_fits(arr_n, bstride, total - pos):
				push_error("MeshDecoder: truncated flag 0x8000 array at 0x%x" % pos)
				return {}
			var floats := PackedFloat32Array()
			if arr_n > 0:
				floats = bytes.slice(pos, pos + arr_n * bstride).to_float32_array()
				pos += arr_n * bstride
				if not _check_keyframe_times(floats, fstride, "track '%s' %s" % [tr_name, labels[ai]]):
					return {}
			arrays[ai] = floats

		var rot_floats := arrays[1]
		var rot_count := rot_floats.size() / 6
		for ri in rot_count:
			var k := ri * 6
			var qx := rot_floats[k + 2]
			var qy := rot_floats[k + 3]
			var qz := rot_floats[k + 4]
			var qw := rot_floats[k + 5]
			var ql := sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
			if absf(ql - 1.0) >= 1e-2:
				push_error("MeshDecoder: track '%s' non-unit quaternion (len=%s)" % [tr_name, str(ql)])
				return {}

		tracks[ti] = {
			"name": tr_name,
			"duration": dur,
			"fps": fps,
			"dt": dt,
			"pos": arrays[0],
			"rot": rot_floats,
			"scale": arrays[2],
			"vis": arrays[3],
		}
	return {"tracks": tracks, "end": pos}


static func _parse_skeleton(bytes: PackedByteArray, pos: int, total: int, nvert: int) -> Dictionary:
	if not _has(bytes, pos, 4):
		push_error("MeshDecoder: truncated skeleton header at 0x%x" % pos)
		return {}
	var nbones := bytes.decode_u32(pos)
	pos += 4
	var tagged := false
	var rec_size := 20
	if nbones == 100:
		if not _has(bytes, pos, 4):
			push_error("MeshDecoder: truncated skeleton v2 bone count at 0x%x" % pos)
			return {}
		nbones = bytes.decode_u32(pos)
		pos += 4
		tagged = true
		rec_size = 32
	if not _has(bytes, pos, 12):
		push_error("MeshDecoder: truncated skeleton counts at 0x%x" % pos)
		return {}
	var max_inf := bytes.decode_u32(pos)
	var nvert_skin := bytes.decode_u32(pos + 4)
	var ninf := bytes.decode_u32(pos + 8)
	pos += 12
	if nvert_skin != nvert:
		push_error("MeshDecoder: skeleton vertex count %d != %d" % [nvert_skin, nvert])
		return {}

	if not _mul_fits(nbones, 116, total - pos):
		push_error("MeshDecoder: truncated skeleton bones at 0x%x" % pos)
		return {}
	var bones: Array[Dictionary] = []
	bones.resize(nbones)
	for bi in nbones:
		var bo := pos + bi * 116
		var mat := bytes.slice(bo, bo + 48).to_float32_array()
		var parent := bytes.decode_s32(bo + 48)
		if parent < -1 or parent >= nbones:
			push_error("MeshDecoder: bone[%d] parent %d out of range (%d)" % [bi, parent, nbones])
			return {}
		var nul := -1
		for j in 60:
			if bytes[bo + 52 + j] == 0:
				nul = bo + 52 + j
				break
		var bname := _decode_cp1252(bytes, bo + 52, nul if nul >= 0 else bo + 112)
		bones[bi] = {
			"name": bname,
			"parent": parent,
			"matrix": mat,
		}
	pos += nbones * 116

	if not _mul_fits(nvert_skin + 1, 2, total - pos):
		push_error("MeshDecoder: truncated skeleton u16 table at 0x%x" % pos)
		return {}
	var offsets := PackedInt32Array()
	offsets.resize(nvert_skin + 1)
	for i in nvert_skin + 1:
		offsets[i] = bytes.decode_u16(pos + i * 2)
	pos += (nvert_skin + 1) * 2
	if offsets[0] != 0 or offsets[nvert_skin] != ninf:
		push_error("MeshDecoder: skin offsets bounds (%d, %d vs %d)" % [offsets[0], offsets[nvert_skin], ninf])
		return {}
	var hi_inf := 0
	for v in nvert_skin:
		var cnt := offsets[v + 1] - offsets[v]
		if cnt < 0:
			push_error("MeshDecoder: skin offsets decrease at vertex %d" % v)
			return {}
		if cnt > hi_inf:
			hi_inf = cnt
	if hi_inf != max_inf:
		push_error("MeshDecoder: skin max_influences %d != %d" % [max_inf, hi_inf])
		return {}

	if not _mul_fits(ninf, rec_size, total - pos):
		push_error("MeshDecoder: truncated skeleton influences at 0x%x" % pos)
		return {}
	var inf_bones := PackedInt32Array()
	inf_bones.resize(ninf)
	var inf_weights := PackedFloat32Array()
	inf_weights.resize(ninf)
	var inf_positions := PackedVector3Array()
	inf_positions.resize(ninf)
	var inf_normals := PackedVector3Array()
	if rec_size == 32:
		inf_normals.resize(ninf)
		for k in ninf:
			var io := pos + k * 32
			var bidx := bytes.decode_u16(io)
			if bidx >= nbones:
				push_error("MeshDecoder: skin bone index %d >= %d" % [bidx, nbones])
				return {}
			var nx := bytes.decode_float(io + 4)
			var ny := bytes.decode_float(io + 8)
			var nz := bytes.decode_float(io + 12)
			var nl := sqrt(nx * nx + ny * ny + nz * nz)
			if absf(nl - 1.0) >= 1e-2:
				push_error("MeshDecoder: skin non-unit normal (len=%s)" % str(nl))
				return {}
			inf_bones[k] = bidx
			inf_normals[k] = Vector3(nx, ny, nz)
			inf_positions[k] = Vector3(
				bytes.decode_float(io + 16),
				bytes.decode_float(io + 20),
				bytes.decode_float(io + 24),
			)
			inf_weights[k] = bytes.decode_float(io + 28)
	else:
		for k in ninf:
			var io := pos + k * 20
			var bidx := bytes.decode_u16(io)
			if bidx >= nbones:
				push_error("MeshDecoder: skin bone index %d >= %d" % [bidx, nbones])
				return {}
			inf_bones[k] = bidx
			inf_positions[k] = Vector3(
				bytes.decode_float(io + 4),
				bytes.decode_float(io + 8),
				bytes.decode_float(io + 12),
			)
			inf_weights[k] = bytes.decode_float(io + 16)
	pos += ninf * rec_size

	for v in nvert_skin:
		var s := offsets[v]
		var e := offsets[v + 1]
		if e > s:
			var wsum := 0.0
			for k in range(s, e):
				wsum += inf_weights[k]
			if absf(wsum - 1.0) >= 1e-3:
				push_error("MeshDecoder: vertex %d skin weight sum %s" % [v, str(wsum)])
				return {}

	return {
		"skeleton": {
			"tagged": tagged,
			"max_influences": max_inf,
			"bones": bones,
			"offsets": offsets,
			"inf_bones": inf_bones,
			"inf_weights": inf_weights,
			"inf_positions": inf_positions,
			"inf_normals": inf_normals,
		},
		"end": pos,
	}


static func _walk_hierarchy(meshes: Array[Dictionary], k: int, nxt: int) -> int:
	var child_refs: PackedInt32Array = meshes[k]["child_refs"]
	var nodes: Array = meshes[k]["nodes"]
	for i in range(child_refs.size() - 1, -1, -1):
		if nxt >= meshes.size():
			return nxt
		var ref := child_refs[i]
		var c := nxt
		nxt += 1
		var child := meshes[c]
		child["parent"] = k
		child["slot"] = ref
		var mat: PackedFloat32Array = (nodes[ref] as Dictionary)["matrix"]
		child["local"] = mat
		nxt = _walk_hierarchy(meshes, c, nxt)
	return nxt


## Parses all meshes stored back-to-back in a .mesh file.
## Returns [] after push_error() on any format or bounds error.
static func parse_all(bytes: PackedByteArray) -> Array[Dictionary]:
	if bytes.is_empty():
		return _fail_all("empty file")
	var meshes: Array[Dictionary] = []
	var pos := 0
	while pos < bytes.size():
		var mesh := _parse_one(bytes, pos)
		if mesh.is_empty():
			var empty: Array[Dictionary] = []
			return empty
		meshes.append(mesh)
		pos = mesh["end"]
	if (meshes[0]["library"] as String).is_empty():
		return _fail_all("first mesh has no material library")
	if not link_hierarchy(meshes):
		var empty: Array[Dictionary] = []
		return empty
	return meshes


static func _parse_one(bytes: PackedByteArray, base: int) -> Dictionary:
	var total := bytes.size()
	if not _has(bytes, base, 0xF0):
		return _fail("truncated header at 0x%x" % base)

	var version := bytes.decode_u32(base + 0x00)
	if version != 52 and version != 53 and version != 55:
		return _fail("unsupported version %d" % version)

	var ntri := bytes.decode_u32(base + 0x04)
	var nvert := bytes.decode_u32(base + 0x08)
	var has_face_normals := bytes.decode_u32(base + 0x10) != 0
	var center := Vector3(
		bytes.decode_float(base + 0x20),
		bytes.decode_float(base + 0x24),
		bytes.decode_float(base + 0x28),
	)
	var bbox_min := Vector3(
		bytes.decode_float(base + 0x2C),
		bytes.decode_float(base + 0x30),
		bytes.decode_float(base + 0x34),
	)
	var bbox_max := Vector3(
		bytes.decode_float(base + 0x38),
		bytes.decode_float(base + 0x3C),
		bytes.decode_float(base + 0x40),
	)
	var flags := bytes.decode_u32(base + 0x4C)

	var name_nul := -1
	for i in range(base + 0x50, total):
		if bytes[i] == 0:
			name_nul = i
			break
	if name_nul < 0:
		return _fail("unterminated mesh name")
	var mesh_name := _decode_cp1252(bytes, base + 0x50, name_nul)

	var nuv := bytes.decode_u32(base + 0x74)
	var nsmooth := bytes.decode_u32(base + 0x7C)
	var has_patches := bytes.decode_u32(base + 0x8C) != 0
	var has_smoothing_groups := bytes.decode_u32(base + 0x90) != 0
	var nnodes := bytes.decode_u32(base + 0x94)
	var n_b0 := bytes.decode_u32(base + 0xB0)
	var frames := bytes.decode_u32(base + 0xC4)
	var n_e8 := bytes.decode_u32(base + 0xE8)
	if frames < 1:
		return _fail("invalid frame count %d" % frames)

	var pos := base + 0xF0

	# 1. Indices: ntri * 3 u16
	var indices_start := pos
	if not _mul_fits(ntri, 6, total - pos):
		return _fail("truncated indices at 0x%x" % pos)
	var idx_count := ntri * 3
	var indices := PackedInt32Array()
	indices.resize(idx_count)
	for i in idx_count:
		var v := bytes.decode_u16(pos + i * 2)
		if v >= nvert:
			return _fail("triangle %d vertex index %d out of range (%d)" % [i / 3, v, nvert])
		indices[i] = v
	pos += ntri * 6
	var indices_end := pos

	# 2. Positions: nvert * frames * 3 f32 (Z-up file coordinates)
	var positions_start := pos
	if not _mul_fits(nvert, 12, total - pos):
		return _fail("truncated positions at 0x%x" % pos)
	var frame_pos_bytes := nvert * 12
	if not _mul_fits(frames, frame_pos_bytes, total - pos):
		return _fail("truncated positions at 0x%x" % pos)
	var pos_count := nvert * frames
	var positions := _decode_vec3_array(bytes, pos, pos_count)
	pos += pos_count * 12
	var positions_end := pos

	# 3. Triangles: ntri * 10 u32 (material, 3 * (uv, smooth, ARGB))
	var tris_start := pos
	if not _mul_fits(ntri, 40, total - pos):
		return _fail("truncated triangles at 0x%x" % pos)
	var materials := PackedInt32Array()
	materials.resize(ntri)
	var corner_uv := PackedInt32Array()
	corner_uv.resize(idx_count)
	var corner_smooth := PackedInt32Array()
	corner_smooth.resize(idx_count)
	var corner_color := PackedColorArray()
	corner_color.resize(idx_count)
	var uv_limit := maxi(nuv, 1)
	var smooth_limit := maxi(nsmooth, 1)
	for t in ntri:
		var o := pos + t * 40
		var mat := bytes.decode_u32(o)
		materials[t] = -1 if mat == NO_MATERIAL else mat
		var ci := t * 3
		for c in 3:
			var co := o + 4 + c * 12
			var uv := bytes.decode_u32(co)
			var sm := bytes.decode_u32(co + 4)
			if uv >= uv_limit or sm >= smooth_limit:
				return _fail("corner index out of range at triangle %d" % t)
			corner_uv[ci + c] = uv
			corner_smooth[ci + c] = sm
			corner_color[ci + c] = Color8(bytes[co + 10], bytes[co + 9], bytes[co + 8], bytes[co + 11])
	pos += ntri * 40
	var tris_end := pos

	# 4. UVs: nuv * 2 f32
	var uvs_start := pos
	if not _mul_fits(nuv, 8, total - pos):
		return _fail("truncated uvs at 0x%x" % pos)
	var uvs := _decode_vec2_array(bytes, pos, nuv)
	pos += nuv * 8
	var uvs_end := pos

	# 5. Face normals (optional): ntri * frames * 3 f32
	var face_normals := PackedVector3Array()
	if has_face_normals:
		if not _mul_fits(ntri, 12, total - pos):
			return _fail("truncated face normals at 0x%x" % pos)
		var frame_fn_bytes := ntri * 12
		if not _mul_fits(frames, frame_fn_bytes, total - pos):
			return _fail("truncated face normals at 0x%x" % pos)
		var fn_count := ntri * frames
		face_normals = _decode_vec3_array(bytes, pos, fn_count)
		pos += fn_count * 12

	# 6. Smooth normals (optional)
	var smooth := PackedInt32Array()
	var corner_refs := PackedInt32Array()
	if nsmooth > 0:
		if (flags & 0x400) == 0:
			return _fail("old smooth-normal layout (missing flag 0x400)")
		if not _mul_fits(nsmooth, 12, total - pos):
			return _fail("truncated smooth entries at 0x%x" % pos)
		var sm_count := nsmooth * 3
		smooth.resize(sm_count)
		for i in sm_count:
			smooth[i] = bytes.decode_u32(pos + i * 4)
		pos += nsmooth * 12

		if not _mul_fits(idx_count, 4, total - pos):
			return _fail("truncated corner_refs at 0x%x" % pos)
		corner_refs.resize(idx_count)
		for i in idx_count:
			corner_refs[i] = bytes.decode_u32(pos + i * 4)
		pos += idx_count * 4

		# Skip packed normals: 2 * nsmooth * frames
		if not _mul_fits(nsmooth, 2, total - pos):
			return _fail("truncated packed smooth normals at 0x%x" % pos)
		var frame_pn_bytes := nsmooth * 2
		if not _mul_fits(frames, frame_pn_bytes, total - pos):
			return _fail("truncated packed smooth normals at 0x%x" % pos)
		pos += frame_pn_bytes * frames

	# 7. Lightmap patches (optional, skipped)
	if has_patches:
		if not _has(bytes, pos, 8):
			return _fail("truncated lightmap patches header at 0x%x" % pos)
		var ptri := bytes.decode_u32(pos)
		var npatch := bytes.decode_u32(pos + 4)
		pos += 8
		if ptri != ntri:
			return _fail("patch triangle count %d != %d" % [ptri, ntri])
		if not _mul_fits(ptri, 4, total - pos):
			return _fail("truncated tri_patch at 0x%x" % pos)
		pos += ptri * 4
		if not _mul_fits(npatch, 4, total - pos):
			return _fail("truncated patch counts at 0x%x" % pos)
		var patch_tri_total := 0
		for i in npatch:
			var c := bytes.decode_u32(pos + i * 4)
			if c > (total - pos) / 4 - patch_tri_total:
				return _fail("truncated patch triangle list at 0x%x" % pos)
			patch_tri_total += c
		pos += npatch * 4
		if not _mul_fits(patch_tri_total, 4, total - pos):
			return _fail("truncated patch triangle list at 0x%x" % pos)
		pos += patch_tri_total * 4

	# 8. Per-triangle u32 / smoothing groups (optional, skipped)
	if has_smoothing_groups:
		if not _mul_fits(ntri, 4, total - pos):
			return _fail("truncated smoothing groups at 0x%x" % pos)
		pos += ntri * 4

	# 9. Scene nodes (per-node animation frames skipped)
	var nodes: Array[Dictionary] = []
	for _i in nnodes:
		if not _has(bytes, pos, 56):
			return _fail("truncated scene node at 0x%x" % pos)
		var matrix := bytes.slice(pos, pos + 48).to_float32_array()
		var ident := bytes.decode_u32(pos + 48)
		var blob_len := bytes.decode_u32(pos + 52)
		pos += 56
		if not _has(bytes, pos, blob_len):
			return _fail("truncated scene node blob at 0x%x" % pos)
		var data := bytes.slice(pos, pos + blob_len)
		pos += blob_len
		nodes.append({
			"id": ident,
			"matrix": matrix,
			"data": data,
		})
	if not _mul_fits(nnodes, 4, total - pos):
		return _fail("truncated node animation flags at 0x%x" % pos)
	var anim_nodes := 0
	for i in nnodes:
		if bytes.decode_u32(pos + i * 4) != 0:
			anim_nodes += 1
	pos += nnodes * 4
	if anim_nodes > 0:
		if not _mul_fits(frames, 48, total - pos):
			return _fail("truncated animated node matrices at 0x%x" % pos)
		var node_anim_bytes := frames * 48
		if not _mul_fits(anim_nodes, node_anim_bytes, total - pos):
			return _fail("truncated animated node matrices at 0x%x" % pos)
		pos += anim_nodes * node_anim_bytes

	# 10. Child slots (0xB0)
	if not _mul_fits(n_b0, 4, total - pos):
		return _fail("truncated child slots at 0x%x" % pos)
	var child_refs := PackedInt32Array()
	child_refs.resize(n_b0)
	for i in n_b0:
		var ref := bytes.decode_u32(pos + i * 4)
		if ref >= nnodes:
			return _fail("child slot %d out of range (%d)" % [ref, nnodes])
		child_refs[i] = ref
	pos += n_b0 * 4

	# 11. Material library name (flag 0x20000)
	var library := ""
	if (flags & 0x20000) != 0:
		if not _has(bytes, pos, 64):
			return _fail("truncated library name at 0x%x" % pos)
		var lib_nul := -1
		for i in range(pos, pos + 64):
			if bytes[i] == 0:
				lib_nul = i
				break
			if bytes[i] >= 0x80:
				return _fail("non-ASCII byte in library name")
		if lib_nul < 0:
			return _fail("unterminated library name")
		library = bytes.slice(pos, lib_nul).get_string_from_ascii()
		if not library.to_lower().ends_with("_materials.mob"):
			return _fail("unexpected library name '%s'" % library)
		pos += 64

	# 12. Flag 0x1000 and 0x2000 (skipped)
	if (flags & 0x1000) != 0:
		if not _mul_fits(nvert, 2, total - pos):
			return _fail("truncated flag 0x1000 data at 0x%x" % pos)
		var f1000_frame := nvert * 2
		if not _mul_fits(frames, f1000_frame, total - pos):
			return _fail("truncated flag 0x1000 data at 0x%x" % pos)
		pos += f1000_frame * frames
	if (flags & 0x2000) != 0:
		if not _mul_fits(n_e8, 4, total - pos):
			return _fail("truncated flag 0x2000 data at 0x%x" % pos)
		pos += n_e8 * 4

	# 13. Flag 0x4000 (unused on disc, strictly rejected)
	if (flags & 0x4000) != 0:
		return _fail("flag 0x4000 sub-object not decoded")

	# 14. Flag 0x8000: keyframe animation tracks
	var tracks: Array[Dictionary] = []
	if (flags & 0x8000) != 0:
		var parsed_tracks := _parse_tracks(bytes, pos, total)
		if parsed_tracks.is_empty():
			return {}
		tracks = parsed_tracks["tracks"]
		pos = int(parsed_tracks["end"])

	# 15. Flag 0x10000: skeleton and vertex skinning
	var skeleton: Dictionary = {}
	if (flags & 0x10000) != 0:
		var parsed_skel := _parse_skeleton(bytes, pos, total, nvert)
		if parsed_skel.is_empty():
			return {}
		skeleton = parsed_skel["skeleton"]
		pos = int(parsed_skel["end"])

	# 16. Flag 0x40000 (skipped)
	if (flags & 0x40000) != 0:
		if not _has(bytes, pos, 16):
			return _fail("truncated flag 0x40000 counts at 0x%x" % pos)
		var c0 := bytes.decode_u32(pos)
		var c1 := bytes.decode_u32(pos + 4)
		var c2 := bytes.decode_u32(pos + 8)
		var c3 := bytes.decode_u32(pos + 12)
		pos += 16
		for pair in [[c0, 4], [c1, 4], [c2, 4], [c3, 2]]:
			var cnt: int = pair[0]
			var sz: int = pair[1]
			if not _mul_fits(cnt, sz, total - pos):
				return _fail("truncated flag 0x40000 data at 0x%x" % pos)
			pos += cnt * sz

	# 17. Flag 0x100000 (skipped)
	if (flags & 0x100000) != 0:
		if not _mul_fits(nnodes, 4, total - pos):
			return _fail("truncated flag 0x100000 data at 0x%x" % pos)
		pos += nnodes * 4

	# 18. Version >= 54: lightmap channels
	var lightmaps: Array[Dictionary] = []
	if version >= 54:
		if not _has(bytes, pos, 4):
			return _fail("truncated lightmap channel count at 0x%x" % pos)
		var nchan := bytes.decode_u32(pos)
		pos += 4
		if not _mul_fits(nchan, 4, total - pos):
			return _fail("truncated lightmap channel flags at 0x%x" % pos)
		var present_pos := pos
		pos += nchan * 4
		for ch in nchan:
			if bytes.decode_u32(present_pos + ch * 4) == 0:
				continue
			if not _has(bytes, pos, 28):
				return _fail("truncated lightmap channel header at 0x%x" % pos)
			var l_nuv := bytes.decode_u32(pos)
			var l_ntri := bytes.decode_u32(pos + 4)
			var l_stride := bytes.decode_u32(pos + 12)
			pos += 28
			if l_stride != 8 or (l_ntri != 0 and l_ntri != ntri):
				return _fail("unexpected lightmap channel layout (stride=%d, ntri=%d)" % [l_stride, l_ntri])
			if not _mul_fits(l_nuv, 8, total - pos):
				return _fail("truncated lightmap uvs at 0x%x" % pos)
			var l_uvs := _decode_vec2_array(bytes, pos, l_nuv)
			pos += l_nuv * 8
			if not _mul_fits(l_ntri, 8, total - pos):
				return _fail("truncated lightmap records at 0x%x" % pos)
			var l_pages := PackedInt32Array()
			l_pages.resize(l_ntri)
			var l_corner_uv := PackedInt32Array()
			l_corner_uv.resize(l_ntri * 3)
			for t in l_ntri:
				var ro := pos + t * 8
				l_pages[t] = bytes.decode_u16(ro)
				var u0 := bytes.decode_u16(ro + 2)
				var u1 := bytes.decode_u16(ro + 4)
				var u2 := bytes.decode_u16(ro + 6)
				if u0 >= l_nuv or u1 >= l_nuv or u2 >= l_nuv:
					return _fail("lightmap uv index out of range at triangle %d" % t)
				var ci := t * 3
				l_corner_uv[ci] = u0
				l_corner_uv[ci + 1] = u1
				l_corner_uv[ci + 2] = u2
			pos += l_ntri * 8
			lightmaps.append({
				"uvs": l_uvs,
				"pages": l_pages,
				"corner_uv": l_corner_uv,
			})

	# 19. Version >= 55 trailing block (skipped)
	if version >= 55:
		if not _has(bytes, pos, 32):
			return _fail("truncated version 55 trailer at 0x%x" % pos)
		var has_extra := bytes.decode_u32(pos + 28) != 0
		pos += 32
		if has_extra:
			if not _has(bytes, pos, 0x58):
				return _fail("truncated version 55 extra block at 0x%x" % pos)
			pos += 0x58
			if not _mul_fits(nvert, 4, total - pos):
				return _fail("truncated version 55 extra vertex table at 0x%x" % pos)
			pos += nvert * 4

	return {
		"version": version,
		"name": mesh_name,
		"ntri": ntri,
		"nvert": nvert,
		"frames": frames,
		"flags": flags,
		"library": library,
		"end": pos,
		"center": center,
		"bbox": [bbox_min, bbox_max],
		"indices": indices,
		"positions": positions,
		"materials": materials,
		"corner_uv": corner_uv,
		"corner_smooth": corner_smooth,
		"corner_color": corner_color,
		"uvs": uvs,
		"face_normals": face_normals,
		"smooth": smooth,
		"corner_refs": corner_refs,
		"nodes": nodes,
		"child_refs": child_refs,
		"tracks": tracks,
		"skeleton": skeleton,
		"lightmaps": lightmaps,
		"sections": {
			"indices": [indices_start, indices_end],
			"positions": [positions_start, positions_end],
			"tris": [tris_start, tris_end],
			"uvs": [uvs_start, uvs_end],
		},
	}
