class_name MobReader
## Splits a School Tycoon .mob texture container into its named blobs.
## Layout: docs/formats.md, "Textures .tex and .mob"; reference: tools/tex2png.py mob_entries().


static func _fail(reason: String) -> Array[Dictionary]:
	push_error("MobReader: " + reason)
	var empty: Array[Dictionary] = []
	return empty


static func _u32(bytes: PackedByteArray, offset: int) -> int:
	return bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)


## Returns [{"name": String, "blob": PackedByteArray}, ...], or [] after push_error().
static func entries(bytes: PackedByteArray) -> Array[Dictionary]:
	if bytes.size() < 8:
		return _fail("file too short for the header")
	if _u32(bytes, 0) != 1:
		return _fail("unknown .mob version %d" % _u32(bytes, 0))
	var count := _u32(bytes, 4)
	if count > (bytes.size() - 8) / 76:
		return _fail("%d entries do not fit in the file" % count)
	var pos := 8 + 76 * count
	var out: Array[Dictionary] = []
	for i in count:
		var e := 8 + 76 * i
		var index := _u32(bytes, e + 64)
		var offset := _u32(bytes, e + 68)
		var size := _u32(bytes, e + 72)
		if index != i:
			return _fail("entry %d has index %d" % [i, index])
		if offset != pos:
			return _fail("entries are not contiguous")
		if offset + size > bytes.size():
			return _fail("entry %d data past end of file" % i)
		var nul := -1
		for j in range(e, bytes.size()):
			if bytes[j] == 0:
				nul = j
				break
		if nul < 0:
			return _fail("unterminated entry name")
		out.append({
			"name": bytes.slice(e, nul).get_string_from_ascii(),
			"blob": bytes.slice(offset, offset + size),
		})
		pos = offset + size
	if pos != bytes.size():
		return _fail("trailing bytes")
	return out
