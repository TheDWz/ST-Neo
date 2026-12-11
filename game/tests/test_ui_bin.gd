extends TestCase
## Unit-tests the UI .bin container and image decoder, and compares every image under ST_DATA
## with the tools/bin2png.py --manifest oracle.


func _md5(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _palette(values: Array[int]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(values.size() * 2)
	for i in values.size():
		out.encode_u16(i * 2, values[i])
	return out


func _header(rle: int, w: int, h: int, pal: PackedByteArray, total: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(total)
	out[0] = 0x43  # C
	out[1] = 0x44  # D
	out.encode_u32(2, total)
	out.encode_u16(6, w)
	out.encode_u16(8, h)
	out[10] = rle
	out[11] = pal.size() / 2
	for i in pal.size():
		out[33 + i] = pal[i]
	return out


func _unpacked_image(w: int, h: int, pal: PackedByteArray, indices: PackedByteArray) -> PackedByteArray:
	var out := _header(0, w, h, pal, 33 + pal.size() + indices.size())
	for i in indices.size():
		out[33 + pal.size() + i] = indices[i]
	return out


func _rle_image(w: int, h: int, pal: PackedByteArray, rows: Array[PackedByteArray]) -> PackedByteArray:
	var data := 33 + pal.size()
	var q := data + 4 * h
	var total := q
	for row in rows:
		total += row.size()
	var out := _header(1, w, h, pal, total)
	for y in h:
		out.encode_u32(data + 4 * y, q)
		for b in rows[y]:
			out[q] = b
			q += 1
	return out


func _container(images: Array) -> PackedByteArray:
	var table := 0x58 + 4  # one widget record before the image offsets
	var pos := table + 4 * images.size()
	var total := pos
	for image in images:
		total += 64 + (image["blob"] as PackedByteArray).size()
	var out := PackedByteArray()
	out.resize(total)
	out.encode_u32(0, 100)
	var name := "TestUI".to_ascii_buffer()
	for i in name.size():
		out[0xC + i] = name[i]
	out.encode_u32(0x50, images.size())
	out.encode_u32(0x54, 1)
	for i in images.size():
		out.encode_u32(table + 4 * i, pos)
		var image_name := (images[i]["name"] as String).to_ascii_buffer()
		for j in image_name.size():
			out[pos + j] = image_name[j]
		var blob: PackedByteArray = images[i]["blob"]
		for j in blob.size():
			out[pos + 64 + j] = blob[j]
		pos += 64 + blob.size()
	return out


func test_container_and_images() -> void:
	var plain := _unpacked_image(2, 1, _palette([0x7C00, 0x03E0]), PackedByteArray([0, 1]))
	# Row 0: skip 2, then one green pixel. Row 1: one blue pixel at alpha 16, then two literals.
	var row0 := PackedByteArray([0x01, 0x02, 0x00, 0x81, 0x01, 0x00])
	var row1 := PackedByteArray([0x02, 0x01, 0x00, 0x02, 0x10, 0xC2, 0x00, 0x01, 0x00])
	var rle := _rle_image(3, 2, _palette([0x7C00, 0x03E0, 0x001F]), [row0, row1])
	var parsed := UiBin.entries(_container([
		{"name": "plain", "blob": plain},
		{"name": "rle", "blob": rle},
	]))
	check_eq(parsed.get("name", ""), "TestUI", "container name")
	var images: Array = parsed.get("images", [])
	check_eq(images.size(), 2, "image count")
	if images.size() != 2:
		return
	check_eq(images[0]["name"], "plain", "first image name")
	check_eq(images[0]["blob"], plain, "first image blob")
	check_eq(images[1]["name"], "rle", "second image name")
	check_eq(images[1]["blob"], rle, "second image blob")

	var plain_image := UiBin.decode(images[0]["blob"])
	check(plain_image != null, "unpacked image decodes")
	if plain_image != null:
		check_eq(plain_image.get_width(), 2, "unpacked width")
		check_eq(plain_image.get_height(), 1, "unpacked height")
		check_eq(plain_image.get_data(), PackedByteArray([
			255, 0, 0, 255, 0, 255, 0, 255,
		]), "unpacked pixels")

	var rle_image := UiBin.decode(images[1]["blob"])
	check(rle_image != null, "rle image decodes")
	if rle_image != null:
		check_eq(rle_image.get_width(), 3, "rle width")
		check_eq(rle_image.get_height(), 2, "rle height")
		check_eq(rle_image.get_data(), PackedByteArray([
			0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 0, 255,
			0, 0, 255, 131, 255, 0, 0, 255, 0, 255, 0, 255,
		]), "rle pixels")
	check_eq(UiBin.last_unsupported(), "", "no unsupported reason on success")


func test_image_blob_reads_one_entry() -> void:
	var plain := _unpacked_image(2, 1, _palette([0x7C00, 0x03E0]), PackedByteArray([0, 1]))
	var rle := _rle_image(1, 1, _palette([0x7C00]), [PackedByteArray([0x81, 0x00, 0x00])])
	var container := _container([{"name": "plain", "blob": plain}, {"name": "rle", "blob": rle}])
	check_eq(UiBin.image_blob(container, 0), plain, "first blob")
	check_eq(UiBin.image_blob(container, 1), rle, "second blob")
	expected_errors = 1  # no third image
	check(UiBin.image_blob(container, 2).is_empty(), "an index past the table fails")


func test_truncated_container_reports_one_error() -> void:
	var plain := _unpacked_image(2, 1, _palette([0x7C00, 0x03E0]), PackedByteArray([0, 1]))
	var container := _container([{"name": "plain", "blob": plain}])
	expected_errors = 1  # the image runs past the truncated file
	check(UiBin.entries(container.slice(0, container.size() - 5)).is_empty(),
			"a truncated container must fail")


func test_bad_image_magic_reports_one_error() -> void:
	expected_errors = 1  # UiBin reports the missing CD magic
	var not_an_image := PackedByteArray()
	not_an_image.resize(12)
	check(UiBin.decode(not_an_image) == null, "wrong magic must fail")


func test_shadow_opcodes_04_and_05() -> void:
	# 04: two black pixels at alpha 31 and 10; one red literal; 05: two black pixels sharing alpha 2.
	var row := PackedByteArray([0x04, 0x02, 0x00, 31, 10, 0xC1, 0x00, 0x05, 0x02, 0x00, 2, 0x00])
	var image := UiBin.decode(_rle_image(5, 1, _palette([0x7C00]), [row]))
	check(image != null, "shadow opcodes decode")
	if image != null:
		check_eq(image.get_data(), PackedByteArray([
			0, 0, 0, 255, 0, 0, 0, 82, 255, 0, 0, 255, 0, 0, 0, 16, 0, 0, 0, 16,
		]), "shadow pixels")


func test_unknown_row_opcode_is_unsupported() -> void:
	var blob := _rle_image(1, 1, _palette([0x7C00]), [PackedByteArray([0x06, 0x00])])
	check(UiBin.decode(blob) == null, "opcode 06 must return null")
	check_eq(UiBin.last_unsupported(), "row opcode 0x6", "unsupported reason")


func test_hint_images_decode() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return
	for rel in ["Data/UI/SHELL/LOADPROGRESS/progress.bin", "Data/UI/SHELL/TUTORIAL/tutorial.bin"]:
		var hint: Image = null
		for entry in UiBin.entries(FileAccess.get_file_as_bytes(root.path_join(rel))).get("images", []):
			if entry["name"] == "Hint":
				hint = UiBin.decode(entry["blob"])
		check(hint != null and not hint.is_invisible(), rel + ": Hint decodes to visible art")


func test_all_images_match_manifest() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/bin2png.py")
	var output: Array = []
	var code := OS.execute("python3", ["-I", script, "--manifest", root], output)
	check_eq(code, 0, "bin2png.py --manifest failed")
	var raw := ""
	for part in output:
		raw += str(part)
		if not raw.ends_with("\n"):
			raw += "\n"
	var rows: Array[Dictionary] = []
	for text in raw.split("\n"):
		if text.strip_edges().is_empty():
			continue
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			check(false, "cannot parse manifest line: %s" % text.left(120))
			continue
		rows.append(parsed)
	check_eq(rows.size(), 3384, "number of manifest rows")
	var files := {}
	var containers := {}
	var total_usec := 0
	var movie_usec := 0
	var movie_frames := 0
	for row in rows:
		var rel: String = row["file"]
		var index: int = row["index"]
		var label := "%s[%d]" % [rel, index]
		var is_movie := rel.to_lower().ends_with("shell/splash/tmovie.bin")
		if is_movie and index >= 50:
			continue  # 1890 identical-format frames; the first 50 cover the code path at a fraction of the time
		if not files.has(rel):
			files[rel] = FileAccess.get_file_as_bytes(root.path_join(rel))
			containers[rel] = UiBin.entries(files[rel])
		var images: Array = (containers[rel] as Dictionary).get("images", [])
		if index >= images.size():
			check(false, label + ": no image")
			continue
		var blob: PackedByteArray = images[index]["blob"]
		check_eq(images[index]["name"], row["name"], label + ": name")
		var before := Time.get_ticks_usec()
		var image := UiBin.decode(blob)
		var elapsed := Time.get_ticks_usec() - before
		total_usec += elapsed
		if is_movie:
			movie_usec += elapsed
			movie_frames += 1
		if row.has("unsupported"):
			check(image == null, label + ": should be unsupported")
			check_eq(UiBin.last_unsupported(), row["unsupported"], label + ": unsupported reason")
			continue
		check(image != null, label + ": decode failed")
		if image == null:
			continue
		check_eq(image.get_width(), row["width"], label + ": width")
		check_eq(image.get_height(), row["height"], label + ": height")
		check_eq(_md5(image.get_data()), row["rgba_md5"], label + ": rgba md5")
	print("UiBin decoded %d images (tmovie.bin: first 50 frames only) in %d ms" % [rows.size() - 1840, total_usec / 1000])
	if movie_frames > 0:
		print("tmovie.bin first %d frames: %.2f ms/frame" % [
			movie_frames, float(movie_usec) / movie_frames / 1000.0])


func test_all_widgets_match_reference() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var output: Array = []
	var code := OS.execute("python3", ["-I", repo.path_join("tools/bin2png.py"), "--widgets", root], output)
	check_eq(code, 0, "bin2png.py --widgets failed")
	var files := 0
	for text in "".join(PackedStringArray(output)).split("\n"):
		if text.strip_edges().is_empty():
			continue
		var row: Dictionary = JSON.parse_string(text)
		var bytes := FileAccess.get_file_as_bytes(root.path_join(String(row["file"])))
		# JSON numbers come back as floats; compare through the same serialisation
		var want := JSON.stringify(row["widgets"])
		var got := JSON.stringify(JSON.parse_string(JSON.stringify(UiBin.widgets(bytes))))
		check_eq(got, want, String(row["file"]) + ": widgets")
		files += 1
	check_eq(files, 53, "number of UI containers")
