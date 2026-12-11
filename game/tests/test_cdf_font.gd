# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase


func test_bitmap_glyph_and_kerning() -> void:
	var font := CdfFont.decode(_tiny_font())
	check(font != null, "synthetic font decodes")
	if font == null:
		return
	var cell := Vector2i(2, 0)
	check_eq(font.get_font_name(), "Test", "face name")
	check_eq(font.fixed_size, 2, "size from line height")
	check(font.has_char(65), "slot 65 is A")
	check(font.has_char(0x20AC), "slot 128 maps to Euro")
	check_eq(font.get_glyph_advance(0, 2, 65), Vector2(2, 0), "advance is A + B + C")
	check_eq(font.get_glyph_advance(0, 2, 32), Vector2(1, 0), "space advances without ink")
	check_eq(font.get_glyph_offset(0, cell, 65), Vector2(-1.5, -3), "offset includes atlas padding")
	check_eq(font.get_glyph_uv_rect(0, cell, 65), Rect2(0, 0, 4, 4), "glyph UVs in texels")
	check_eq(font.get_kerning(0, 2, Vector2i(65, 0x20AC)), Vector2(-0.5, 0), "kerning uses mapped code points")
	var texture := font.get_texture_image(0, cell, 0)
	check_eq(texture.get_pixel(1, 1).to_html(), "3c281480", "BGRA becomes RGBA")


func test_truncated_glyph_table() -> void:
	expected_errors = 1
	check(CdfFont.decode(_tiny_font().slice(0, 25)) == null, "reject a truncated record")


func _tiny_font() -> PackedByteArray:
	var bytes := PackedByteArray([0, 0])
	bytes.append_array("Test".to_ascii_buffer())
	bytes.append(0)
	var header := bytes.size()
	var glyphs := header + 14
	var pair := glyphs + 66 * 32
	bytes.resize(glyphs + 256 * 32 + 8)
	bytes.encode_u32(header, 1)
	bytes.encode_float(header + 6, 2.0)
	bytes.encode_float(header + 10, 2.0)
	bytes.encode_float(glyphs + 32 * 32 + 24, 0.5)  # Space
	for start in [glyphs + 65 * 32, glyphs + 128 * 32 + 8]:
		bytes.encode_float(start + 8, 1.0)
		bytes.encode_float(start + 12, 1.0)
		bytes.encode_float(start + 16, -0.25)
		bytes.encode_float(start + 20, 1.0)
		bytes.encode_float(start + 24, 0.25)
	bytes.encode_u32(pair - 4, 1)
	bytes.encode_u16(pair, 128)
	bytes.encode_float(pair + 4, -0.25)

	# 4×4 BGRA atlas, one LZO literal run and the end marker.
	var atlas := PackedByteArray()
	atlas.resize(0xAE)
	atlas.encode_u16(0, 0x1007)
	atlas.encode_u32(0x72, 0x30000001)
	atlas.encode_u32(0x76, 4)
	atlas.encode_u32(0x7A, 4)
	atlas.encode_u32(0x7E, 4)
	atlas.encode_u32(0x9E, 1)
	atlas.encode_u32(0xA2, 64)
	atlas.encode_u32(0xA6, 64)
	atlas.encode_u32(0xAA, 68)
	atlas.append(17 + 64)
	for pixel in 16:
		atlas.append_array(PackedByteArray([20, 40, 60, 128] if pixel == 5 else [0, 0, 0, 0]))
	atlas.append_array(PackedByteArray([17, 0, 0]))
	bytes.append_array(atlas)
	return bytes
