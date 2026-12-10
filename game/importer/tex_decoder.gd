class_name TexDecoder
## Decodes a School Tycoon texture blob (loose .tex or an entry inside a .mob).
## Layout: docs/formats.md, "Textures .tex and .mob"; reference: tools/tex2png.py texture_payload().


const F_DXT3 := 0x1000
const F_PALETTE := 0x2000


static func _fail(reason: String) -> Dictionary:
	push_error("TexDecoder: " + reason)
	return {}


static func _fail_image(reason: String) -> Image:
	push_error("TexDecoder: " + reason)
	return null


static func _has(bytes: PackedByteArray, offset: int, length: int) -> bool:
	return offset >= 0 and length >= 0 and offset + length <= bytes.size()


static func _u32(bytes: PackedByteArray, offset: int) -> int:
	return bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)


static func _is_signature(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 6 and bytes[0] == 0x07 and bytes[1] == 0x10 \
			and bytes[2] == 0 and bytes[3] == 0 and bytes[4] == 0 and bytes[5] == 0


static func _is_marker(bytes: PackedByteArray, offset: int) -> bool:
	return _has(bytes, offset, 4) and bytes[offset] == 0x01 \
			and bytes[offset + 1] == 0 and bytes[offset + 2] == 0 and bytes[offset + 3] == 0x30


## Decodes one blob's mip 0. Returns name, width, height, format, payload and (PAL8 only) palette,
## or {} after push_error(). Format is "BGRA8", "DXT3" or "PAL8".
static func decode_payload(bytes: PackedByteArray) -> Dictionary:
	if not _is_signature(bytes):
		return _fail("not a texture")
	var found := false
	var t := 0
	var width := 0
	var height := 0
	var bpp := 0
	var flags := 0
	var levels := 0
	var size0 := 0
	var ends_at := 0
	var palette := PackedByteArray()
	# Animated textures insert extra data before the header tail, so search for its marker.
	var m := 0x72
	while m + 4 <= bytes.size():
		if _is_marker(bytes, m):
			t = m - 0x72
			if _has(bytes, t + 0xA6, 0):  # all header fields through mip size 0 are readable
				width = _u32(bytes, t + 0x76)
				height = _u32(bytes, t + 0x7A)
				bpp = _u32(bytes, t + 0x7E)
				flags = _u32(bytes, t + 0x92)
				levels = _u32(bytes, t + 0x9E)
				size0 = _u32(bytes, t + 0xA2)
				if width > 0 and width <= 4096 and height > 0 and height <= 4096 \
						and levels > 0 and levels <= 16:
					ends_at = t + 0xAA
					palette = PackedByteArray()
					var ok := true
					if flags & F_PALETTE:
						if not _has(bytes, ends_at, 4):
							ok = false
						else:
							var count := _u32(bytes, ends_at)
							if not _has(bytes, ends_at + 4, 4 * count):
								ok = false
							else:
								palette = bytes.slice(ends_at + 4, ends_at + 4 + 4 * count)
								ends_at += 4 + 4 * count
					if ok:
						if not _has(bytes, ends_at, 4 * levels):
							ok = false
						else:
							var base := ends_at + 4 * levels
							if base == bytes.size() - _u32(bytes, ends_at + 4 * (levels - 1)):
								found = true
								break
		m += 1
	if not found:
		return _fail("unexpected header layout")
	var base := ends_at + 4 * levels
	var first := _u32(bytes, ends_at)
	if first <= 0 or first > bytes.size() - base:
		return _fail("mip 0 past end of data")
	var format := ""
	if flags & F_PALETTE:
		if bpp != 1 or size0 != width * height:
			return _fail("bad paletted layout")
		format = "PAL8"
	elif flags & F_DXT3:
		if bpp != 1 or size0 != width * height or width % 4 != 0 or height % 4 != 0:
			return _fail("bad DXT3 layout")
		format = "DXT3"
	else:
		if bpp != 4 or size0 != width * height * 4:
			return _fail("bad BGRA8 layout")
		format = "BGRA8"
	var payload := Lzo1x.decompress(bytes.slice(base, base + first), size0)
	if payload.is_empty():
		return {}  # Lzo1x already reported the problem
	var nul := -1
	for i in range(6, bytes.size()):
		if bytes[i] == 0:
			nul = i
			break
	if nul < 0:
		return _fail("unterminated source name")
	var result := {
		"name": bytes.slice(6, nul).get_string_from_ascii(),
		"width": width,
		"height": height,
		"format": format,
		"payload": payload,
	}
	if format == "PAL8":
		result["palette"] = palette
	return result


## Blend mode from the header's state byte at 0x4C: "mul" (bit 0x20: only the terrain detail maps carry
## it), "add" (bit 0x10: glows, light beams, lasers) or "" for the normal alpha/opaque path.
static func blend_mode(bytes: PackedByteArray) -> String:
	if bytes.size() <= 0x4C:
		return ""
	var state := bytes[0x4C]
	if state & 0x20:
		return "mul"
	if state & 0x10:
		return "add"
	return ""


## Returns mip 0 as an image (RGBA8 for BGRA8/PAL8, the raw blocks for DXT3), or null on failure.
static func decode(bytes: PackedByteArray) -> Image:
	var info := decode_payload(bytes)
	if info.is_empty():
		return null
	var width: int = info["width"]
	var height: int = info["height"]
	var format: String = info["format"]
	var payload: PackedByteArray = info["payload"]
	if format == "DXT3":
		return Image.create_from_data(width, height, false, Image.FORMAT_DXT3, payload)
	var pixels := width * height
	var rgba := PackedByteArray()
	rgba.resize(pixels * 4)
	if format == "PAL8":
		var palette: PackedByteArray = info["palette"]
		for i in pixels:
			var entry: int = payload[i] * 4
			if entry + 4 > palette.size():
				return _fail_image("palette index out of range")
			rgba[i * 4] = palette[entry + 2]
			rgba[i * 4 + 1] = palette[entry + 1]
			rgba[i * 4 + 2] = palette[entry]
			rgba[i * 4 + 3] = palette[entry + 3]
	else:
		for i in range(0, pixels * 4, 4):
			rgba[i] = payload[i + 2]
			rgba[i + 1] = payload[i + 1]
			rgba[i + 2] = payload[i]
			rgba[i + 3] = payload[i + 3]
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba)
