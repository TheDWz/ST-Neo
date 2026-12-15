class_name UiBin
## Decodes a School Tycoon UI image container (Data/UI/**/*.bin and Data/main.bin).
## Layout: docs/formats.md, "UI containers"; reference: tools/bin2png.py entries() and image().


static var _unsupported: String = ""


static func _fail(reason: String) -> Dictionary:
	push_error("UiBin: " + reason)
	return {}


static func _fail_image(reason: String) -> Image:
	push_error("UiBin: " + reason)
	return null


static func _u16(bytes: PackedByteArray, offset: int) -> int:
	return bytes[offset] | (bytes[offset + 1] << 8)


static func _u32(bytes: PackedByteArray, offset: int) -> int:
	return bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)


## The reason the last decode() returned an unsupported variant, or "" otherwise.
static func last_unsupported() -> String:
	return _unsupported


## Returns {"name": String, "images": [{"name": String, "blob": PackedByteArray}, ...]},
## or {} after push_error(). See widgets() for the widget records.
static func entries(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 0x58:
		return _fail("file too short for the header")
	var version := _u32(bytes, 0)
	if version != 0 and version != 100:
		return _fail("unknown .bin version %d" % version)
	var nimg := _u32(bytes, 0x50)
	var nrec := _u32(bytes, 0x54)
	var table := 0x58 + 4 * nrec
	if table + 4 * nimg > bytes.size():
		return _fail("image table")
	var name_end := -1
	for i in range(0xC, bytes.size()):
		if bytes[i] == 0:
			name_end = i
			break
	if name_end < 0:
		return _fail("unterminated container name")
	var images: Array[Dictionary] = []
	for i in nimg:
		var o := _u32(bytes, table + 4 * i)
		if o < table + 4 * nimg or o + 70 > bytes.size():
			return _fail("image table")
		var size := _u32(bytes, o + 66)
		if o + 64 + size > bytes.size():
			return _fail("image past end of file")
		var image_end := -1
		for j in range(o, bytes.size()):
			if bytes[j] == 0:
				image_end = j
				break
		if image_end < 0:
			return _fail("unterminated image name")
		images.append({
			"name": bytes.slice(o, image_end).get_string_from_ascii(),
			"blob": bytes.slice(o + 64, o + 64 + size),
		})
	return {
		"name": bytes.slice(0xC, name_end).get_string_from_ascii(),
		"images": images,
	}


## The blob of image `index` alone, or [] after push_error(). Unlike entries() it copies nothing else,
## for tmovie.bin (1890 entries, about 120 MB as separate copies) decoded one frame at a time.
static func image_blob(bytes: PackedByteArray, index: int) -> PackedByteArray:
	if bytes.size() < 0x58:
		_fail("file too short for the header")
		return PackedByteArray()
	var nimg := _u32(bytes, 0x50)
	var table := 0x58 + 4 * _u32(bytes, 0x54)
	if index < 0 or index >= nimg or table + 4 * nimg > bytes.size():
		_fail("image %d is not in the table" % index)
		return PackedByteArray()
	var o := _u32(bytes, table + 4 * index)
	if o + 70 > bytes.size() or o + 64 + _u32(bytes, o + 66) > bytes.size():
		_fail("image past end of file")
		return PackedByteArray()
	return bytes.slice(o + 64, o + 64 + _u32(bytes, o + 66))


## Returns the widget records' frames and layers, or [] after push_error():
## [{"name", "frames": [{"rect": [x0, y0, x1, y1], "ms": float, "layers": [{"src": [x0, y0, x1, y1],
## "dst": [x, y], "image": image index}]}]}]. Frame rects and layer src rects are inclusive coordinates.
## Layout: docs/formats.md, "UI containers"; reference: tools/bin2png.py widgets().
static func widgets(bytes: PackedByteArray) -> Array:
	if bytes.size() < 0x58:
		_fail("file too short for the header")
		return []
	var nimg := _u32(bytes, 0x50)
	var nrec := _u32(bytes, 0x54)
	if 0x58 + 4 * (nrec + nimg) > bytes.size():
		_fail("record table")
		return []
	var image_at := {}
	for i in nimg:
		var off := _u32(bytes, 0x58 + 4 * (nrec + i))
		if not image_at.has(off):  # shared offsets resolve to the first entry
			image_at[off] = i
	var out: Array = []
	for k in nrec:
		var o := _u32(bytes, 0x58 + 4 * k)
		if o + 68 > bytes.size():
			_fail("widget record past end of file")
			return []
		var nframes := _u32(bytes, o + 64)
		if o + 68 + 4 * nframes > bytes.size():
			_fail("frame table past end of file")
			return []
		var frames: Array = []
		for j in nframes:
			var f := _u32(bytes, o + 68 + 4 * j)
			if f + 28 > bytes.size() or _u32(bytes, f + 24) != 0:
				_fail("frame record")
				return []
			var nlayers := _u32(bytes, f + 20)
			if f + 28 + 4 * nlayers > bytes.size():
				_fail("frame layer table past end of file")
				return []
			var layers: Array = []
			for line in nlayers:
				var lo := _u32(bytes, f + 28 + 4 * line)
				if lo + 28 > bytes.size():
					_fail("layers past end of file")
					return []
				var img := _u32(bytes, lo + 24)
				if not image_at.has(img):
					_fail("layer image offset")
					return []
				layers.append({
					"src": [bytes.decode_s32(lo), bytes.decode_s32(lo + 4), bytes.decode_s32(lo + 8), bytes.decode_s32(lo + 12)],
					"dst": [bytes.decode_s32(lo + 16), bytes.decode_s32(lo + 20)],
					"image": image_at[img],
				})
			frames.append({
				"rect": [bytes.decode_s32(f), bytes.decode_s32(f + 4), bytes.decode_s32(f + 8), bytes.decode_s32(f + 12)],
				"ms": bytes.decode_float(f + 16),
				"layers": layers,
			})
		var name_end := o
		while name_end < o + 64 and bytes[name_end] != 0:
			name_end += 1
		out.append({"name": bytes.slice(o, name_end).get_string_from_ascii(), "frames": frames})
	return out


## Returns the tight inclusive non-transparent bounding box [x0, y0, x1, y1] stored at image header
## offset 17..32, or [] if the blob is too short or lacks the CD magic.
static func image_bounds(blob: PackedByteArray) -> Array[int]:
	if blob.size() < 33 or blob[0] != 0x43 or blob[1] != 0x44:
		return []
	return [
		blob.decode_s32(17),
		blob.decode_s32(21),
		blob.decode_s32(25),
		blob.decode_s32(29),
	]


## Decodes one image blob to RGBA8, or null. Unsupported variants set last_unsupported()
## and do not report an error; broken images report one.
static func decode(blob: PackedByteArray) -> Image:
	_unsupported = ""
	if blob.size() < 2 or blob[0] != 0x43 or blob[1] != 0x44:
		return _fail_image("image magic")
	if blob.size() < 12:
		return _fail_image("image header")
	var size := _u32(blob, 2)
	var w := _u16(blob, 6)
	var h := _u16(blob, 8)
	var rle := blob[10]
	var npal := blob[11]
	if size != blob.size() or (rle != 0 and rle != 1):
		return _fail_image("image header")
	var data := 33 + 2 * npal
	if data > size:
		return _fail_image("image header")
	# Expand the RGB555 palette once to RGBA quadruples (opaque alpha; opcode 02 overrides it).
	var palette := PackedByteArray()
	palette.resize(npal * 4)
	var p := 33
	for i in npal:
		var c := _u16(blob, p)
		p += 2
		@warning_ignore("integer_division")
		var r := ((c >> 10) & 31) * 255 / 31
		@warning_ignore("integer_division")
		var g := ((c >> 5) & 31) * 255 / 31
		@warning_ignore("integer_division")
		var b := (c & 31) * 255 / 31
		var e := i * 4
		palette[e] = r
		palette[e + 1] = g
		palette[e + 2] = b
		palette[e + 3] = 0xFF
	var out := PackedByteArray()
	out.resize(4 * w * h)
	if rle == 0:
		if size != data + w * h:
			return _fail_image("unpacked image size")
		var pos := data
		var o := 0
		for i in w * h:
			var e := blob[pos] * 4
			out[o] = palette[e]
			out[o + 1] = palette[e + 1]
			out[o + 2] = palette[e + 2]
			out[o + 3] = palette[e + 3]
			pos += 1
			o += 4
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)
	if h == 0 or data + 4 * h > size:
		return _fail_image("image row table")
	if _u32(blob, data) != data + 4 * h:
		_unsupported = "compressed animation frame"
		return null
	for y in h:
		var q := _u32(blob, data + 4 * y)
		var end := size
		if y + 1 < h:
			end = _u32(blob, data + 4 * (y + 1))
		var x := y * w
		var check_x := (y + 1) * w
		while true:
			if q >= end:
				return _fail_image("row %d has no terminator" % y)
			var op := blob[q]
			q += 1
			if op == 0:
				break
			elif op == 1:
				if q + 2 > size:
					return _fail_image("row %d is truncated" % y)
				x += _u16(blob, q)
				q += 2
			elif op == 2:
				if q + 2 > size:
					return _fail_image("row %d is truncated" % y)
				var n := _u16(blob, q)
				if q + 2 + 2 * n > size:
					return _fail_image("row %d is truncated" % y)
				var o := 4 * x
				var rp := q + 2
				for i in n:
					var e := blob[rp] * 4
					@warning_ignore("integer_division")
					var a := blob[rp + 1] * 255 / 31
					out[o] = palette[e]
					out[o + 1] = palette[e + 1]
					out[o + 2] = palette[e + 2]
					out[o + 3] = a
					o += 4
					rp += 2
				x += n
				q += 2 + 2 * n
			elif op == 4 or op == 5:
				# Black pixels with alpha 0-31 (drop shadows): 04 has one alpha byte per pixel, 05 one for all.
				if q + 3 > size:
					return _fail_image("row %d is truncated" % y)
				var n := _u16(blob, q)
				if op == 4 and q + 2 + n > size:
					return _fail_image("row %d is truncated" % y)
				var o := 4 * x
				for i in n:
					@warning_ignore("integer_division")
					var a := blob[q + 2 + (i if op == 4 else 0)] * 255 / 31
					out[o] = 0
					out[o + 1] = 0
					out[o + 2] = 0
					out[o + 3] = a
					o += 4
				x += n
				q += 2 + (n if op == 4 else 1)
			elif op >= 0xC0:
				var n := op - 0xC0
				if q + n > size:
					return _fail_image("row %d is truncated" % y)
				var o := 4 * x
				for i in n:
					var e := blob[q + i] * 4
					out[o] = palette[e]
					out[o + 1] = palette[e + 1]
					out[o + 2] = palette[e + 2]
					out[o + 3] = palette[e + 3]
					o += 4
				x += n
				q += n
			elif op >= 0x80:
				var n := op - 0x80
				if q >= size:
					return _fail_image("row %d is truncated" % y)
				var e := blob[q] * 4
				var o := 4 * x
				for i in n:
					out[o] = palette[e]
					out[o + 1] = palette[e + 1]
					out[o + 2] = palette[e + 2]
					out[o + 3] = palette[e + 3]
					o += 4
				x += n
				q += 1
			else:
				_unsupported = "row opcode 0x%x" % op
				return null
			if x > check_x:
				return _fail_image("row %d overflows" % y)
		if q != end:
			return _fail_image("row %d length" % y)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)
