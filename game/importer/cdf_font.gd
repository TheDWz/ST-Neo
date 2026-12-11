# SPDX-License-Identifier: GPL-3.0-or-later
class_name CdfFont
## Decodes a Windows-1252 bitmap font from Data/FONTS. See docs/formats.md, "Fonts (.cdf)".

const SLOT_COUNT := 256
const GLYPH_BYTES := 32
const PAIR_BYTES := 8


## Returns a FontFile with a single texture atlas, or null after reporting a decode error.
static func decode(bytes: PackedByteArray) -> FontFile:
	if bytes.size() < 18 or bytes.decode_u16(0) != 0:
		return _fail("invalid header version")
	var name_end := bytes.find(0, 2)
	var header := name_end + 1
	if name_end <= 2 or header + 14 > bytes.size():
		return _fail("invalid face name or header length")
	var bold := bytes[header + 4]
	var italic := bytes[header + 5]
	var height := bytes.decode_float(header + 6)
	var nominal_size := bytes.decode_float(header + 10)
	if bytes.decode_u32(header) != 1 or bold > 1 or italic > 1 \
			or not is_finite(height) or not is_finite(nominal_size) \
			or nominal_size <= 0.0 or nominal_size > height or height < 1.0 or height > 4096.0:
		return _fail("invalid character set, style or font size")

	var offsets := PackedInt32Array()
	var pos := header + 14
	for slot in SLOT_COUNT:
		if pos + GLYPH_BYTES > bytes.size():
			return _fail("truncated glyph %d" % slot)
		var count := bytes.decode_u32(pos + 28)
		if count > SLOT_COUNT or pos + GLYPH_BYTES + PAIR_BYTES * count > bytes.size():
			return _fail("invalid kerning table for glyph %d" % slot)
		offsets.append(pos)
		pos += GLYPH_BYTES + PAIR_BYTES * count

	var atlas := TexDecoder.decode(bytes.slice(pos))
	if atlas == null:
		return null
	if atlas.get_format() != Image.FORMAT_RGBA8:
		return _fail("expected an RGBA atlas")
	var atlas_size := Vector2(atlas.get_size())
	var rects: Array[Rect2i] = []
	for slot in SLOT_COUNT:
		var offset := offsets[slot]
		var begin := Vector2(bytes.decode_float(offset), bytes.decode_float(offset + 4)) * atlas_size
		var end := Vector2(bytes.decode_float(offset + 8), bytes.decode_float(offset + 12)) * atlas_size
		if not begin.is_finite() or not end.is_finite() or begin.x < 0 or begin.y < 0 \
				or end.x >= atlas_size.x + 0.5 or end.y >= atlas_size.y + 0.5:
			return _fail("invalid atlas UVs for glyph %d" % slot)
		if begin == Vector2.ZERO and end == Vector2.ZERO:
			rects.append(Rect2i())
			continue
		var rect := Rect2i(Vector2i(begin.round()), Vector2i(end.round() - begin.round()))
		var ink_width := bytes.decode_float(offset + 20) * height
		if rect.size.x <= 0 or rect.size.y <= 0 or absf(end.x - begin.x - ink_width - 2) > 0.01 \
				or absf(end.y - begin.y - height - 2) > 0.01:
			return _fail("invalid atlas cell size for glyph %d" % slot)
		rects.append(rect)

	# The cell starts one pixel above the line. H's last solid row estimates the baseline.
	var ascent := _ascent(atlas, rects[0x48], nominal_size)
	var size := roundi(height)
	var cell_size := Vector2i(size, 0)
	var font := FontFile.new()
	font.fixed_size = size
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	font.allow_system_fallback = false
	font.modulate_color_glyphs = true
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.hinting = TextServer.HINTING_NONE
	font.set_cache_ascent(0, size, ascent)
	font.set_cache_descent(0, size, height - ascent)
	font.set_texture_image(0, cell_size, 0, atlas)

	for slot in range(32, SLOT_COUNT):
		var offset := offsets[slot]
		var glyph := _codepoint(slot)
		var left := bytes.decode_float(offset + 16)
		var width := bytes.decode_float(offset + 20)
		var right := bytes.decode_float(offset + 24)
		var advance := (left + width + right) * height
		if not is_finite(left) or not is_finite(advance) or not is_finite(width) \
				or width < 0 or advance < 0:
			return _fail("invalid horizontal metrics for glyph %d" % slot)
		font.set_glyph_advance(0, size, glyph, Vector2(advance, 0))
		var rect := rects[slot]
		if rect.has_area():
			font.set_glyph_offset(0, cell_size, glyph, Vector2(left * height - 1, -ascent - 1))
			font.set_glyph_size(0, cell_size, glyph, Vector2(width * height + 2, height + 2))
			font.set_glyph_uv_rect(0, cell_size, glyph, Rect2(rect))
			font.set_glyph_texture_idx(0, cell_size, glyph, 0)

		var seen := {}
		var pair := offset + GLYPH_BYTES
		for i in bytes.decode_u32(offset + 28):
			var next := bytes.decode_u16(pair)
			var adjustment := bytes.decode_float(pair + 4) * height
			if next >= SLOT_COUNT or seen.has(next) or not is_finite(adjustment):
				return _fail("invalid kerning pair for glyph %d" % slot)
			seen[next] = true
			font.set_kerning(0, size, Vector2i(glyph, _codepoint(next)), Vector2(adjustment, 0))
			pair += PAIR_BYTES
	font.set_font_name(TextDecode.cp1252(bytes.slice(2, name_end)))
	font.set_font_style(bold * TextServer.FONT_BOLD | italic * TextServer.FONT_ITALIC)
	return font


static func _ascent(atlas: Image, cap: Rect2i, nominal_size: float) -> float:
	for y in range(cap.end.y - 2, cap.position.y, -1):
		for x in range(cap.position.x, cap.end.x):
			if atlas.get_pixel(x, y).a >= 0.5:
				return y - cap.position.y
	return nominal_size


static func _codepoint(slot: int) -> int:
	if slot >= 0x80 and slot < 0xA0:
		return TextDecode.CP1252_HIGH[slot - 0x80]
	return slot


static func _fail(reason: String) -> FontFile:
	push_error("CdfFont: " + reason)
	return null
