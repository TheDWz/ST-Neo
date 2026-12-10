extends TestCase
## Compares all 5688 textures under ST_DATA (loose .tex and entries inside .mob) with the
## tex2png.py --manifest oracle. Also unit-tests the .mob container splitter.


func _md5(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _mob_container(names: Array[String], blobs: Array[PackedByteArray]) -> PackedByteArray:
	var count := names.size()
	var table_end := 8 + 76 * count
	var data_pos := table_end
	var bytes := PackedByteArray()
	bytes.resize(table_end)
	bytes.encode_u32(0, 1)
	bytes.encode_u32(4, count)
	for i in count:
		var e := 8 + 76 * i
		var name := names[i].to_ascii_buffer()
		for j in name.size():
			bytes[e + j] = name[j]
		bytes.encode_u32(e + 64, i)
		bytes.encode_u32(e + 68, data_pos)
		bytes.encode_u32(e + 72, blobs[i].size())
		data_pos += blobs[i].size()
	for blob in blobs:
		bytes.append_array(blob)
	return bytes


func test_mob_reader() -> void:
	var names: Array[String] = ["a.map", "b.map"]
	var blobs: Array[PackedByteArray] = [
		PackedByteArray([1, 2, 3]),
		PackedByteArray([4, 5, 6, 7]),
	]
	var entries := MobReader.entries(_mob_container(names, blobs))
	check_eq(entries.size(), 2, "entry count")
	if entries.size() == 2:
		check_eq(entries[0]["name"], "a.map", "first name")
		check_eq(entries[0]["blob"], blobs[0], "first blob")
		check_eq(entries[1]["name"], "b.map", "second name")
		check_eq(entries[1]["blob"], blobs[1], "second blob")


func test_mob_reader_rejects_bad_version() -> void:
	expected_errors = 1  # MobReader reports the unknown version
	var bytes := _mob_container(["a.map"], [PackedByteArray([1])])
	bytes.encode_u32(0, 2)
	check(MobReader.entries(bytes).is_empty(), "unknown version must fail")


func test_all_textures_match_manifest() -> void:
	var root := TestCase.st_data()
	if root == "":
		skip("ST_DATA is not set")
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/tex2png.py")
	var output: Array = []
	var code := OS.execute("python3", ["-I", script, "--manifest", root], output)
	check_eq(code, 0, "tex2png.py --manifest failed")
	var raw := ""
	for part in output:
		raw += str(part)
		if not raw.ends_with("\n"):
			raw += "\n"
	var rows: Array[Dictionary] = []
	for text in raw.split("\n"):
		if text.strip_edges() == "":
			continue
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			check(false, "cannot parse manifest line: %s" % text.left(120))
			continue
		rows.append(parsed)
	check_eq(rows.size(), 5688, "number of manifest rows")
	var counts := {"DXT3": 0, "PAL8": 0, "BGRA8": 0}
	var files := {}
	var mobs := {}
	var usec := 0
	for row in rows:
		var rel: String = row["file"]
		var index: int = row["index"]
		var format: String = row["format"]
		counts[format] = counts.get(format, 0) + 1
		var blob := PackedByteArray()
		if rel.to_lower().ends_with(".tex"):
			if not files.has(rel):
				files[rel] = FileAccess.get_file_as_bytes(root.path_join(rel))
			blob = files[rel]
		else:
			if not mobs.has(rel):
				mobs[rel] = MobReader.entries(FileAccess.get_file_as_bytes(root.path_join(rel)))
			var entries: Array = mobs[rel]
			if index >= entries.size():
				check(false, "%s: no entry %d" % [rel, index])
				continue
			blob = entries[index]["blob"]
		var label := "%s[%d]" % [rel, index]
		var before := Time.get_ticks_usec()
		var info := TexDecoder.decode_payload(blob)
		var image := TexDecoder.decode(blob)
		usec += Time.get_ticks_usec() - before
		check(not info.is_empty(), label + ": decode_payload failed")
		if info.is_empty():
			continue
		check_eq(info["width"], row["width"], label + ": width")
		check_eq(info["height"], row["height"], label + ": height")
		check_eq(info["format"], format, label + ": format")
		check_eq(_md5(info["payload"]), row["payload_md5"], label + ": payload md5")
		check(image != null, label + ": decode failed")
		if image == null:
			continue
		if format == "DXT3":
			check_eq(image.get_format(), Image.FORMAT_DXT3, label + ": DXT3 format")
		elif row.has("rgba_md5"):
			check_eq(_md5(image.get_data()), row["rgba_md5"], label + ": rgba md5")
	check_eq(counts["DXT3"], 5177, "DXT3 rows")
	check_eq(counts["PAL8"], 351, "PAL8 rows")
	check_eq(counts["BGRA8"], 160, "BGRA8 rows")
	print("TexDecoder decoded %d textures in %d ms" % [rows.size(), usec / 1000])


func test_blend_mode_from_state_byte() -> void:
	var b := PackedByteArray()
	b.resize(0x80)
	check_eq(TexDecoder.blend_mode(b), "", "plain texture")
	b[0x4C] = 0x20
	check_eq(TexDecoder.blend_mode(b), "mul", "detail map")
	b[0x4C] = 0x10
	check_eq(TexDecoder.blend_mode(b), "add", "glow")
	check_eq(TexDecoder.blend_mode(PackedByteArray([1, 2])), "", "short blob")
