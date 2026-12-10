class_name TexDecoder
## Decodes a School Tycoon .tex texture (LZO1X-compressed BGRA mip 0 plus header).
## Offset table: docs/formats.md, "Textures .tex"; reference: tools/tex2png.py.


static func _fail(reason: String) -> Image:
	push_error("TexDecoder: " + reason)
	return null


## Returns mip 0 as an RGBA8 image, or null after push_error() on a broken header or stream.
static func decode(bytes: PackedByteArray) -> Image:
	if bytes.size() < 0xA2:
		return _fail("file too short for the header")
	var w := bytes.decode_u32(0x76)
	var h := bytes.decode_u32(0x7A)
	if w == 0 or h == 0 or w > 65535 or h > 65535:
		return _fail("implausible dimensions %dx%d" % [w, h])
	if bytes.decode_u32(0x7E) != 4:
		return _fail("unsupported bytes per pixel %d" % bytes.decode_u32(0x7E))
	var levels := bytes.decode_u32(0x9E)
	if levels == 0:
		return _fail("no mip levels")
	var table_end := 0xAA + 4 * levels
	if table_end > bytes.size():
		return _fail("mip offset table past end of file")
	var prev := 0
	for i in levels:
		var end := bytes.decode_u32(0xAA + 4 * i)
		if end <= prev:
			return _fail("mip offsets not increasing")
		prev = end
	var base := bytes.size() - prev
	if base != table_end:
		return _fail("compressed data does not start at 0x%X" % table_end)
	var first := bytes.decode_u32(0xAA)
	var out_len := w * h * 4
	var bgra := Lzo1x.decompress(bytes.slice(base, base + first), out_len)
	if bgra.is_empty():
		return null
	var rgba := PackedByteArray()
	rgba.resize(out_len)
	for i in range(0, out_len, 4):
		rgba[i] = bgra[i + 2]
		rgba[i + 1] = bgra[i + 1]
		rgba[i + 2] = bgra[i]
		rgba[i + 3] = bgra[i + 3]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
