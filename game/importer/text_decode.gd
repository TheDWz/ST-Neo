class_name TextDecode
## Decodes the byte encodings used by the game's text files.

## Code points for bytes 0x80-0x9F in Windows-1252. The five undefined bytes map to themselves.
const CP1252_HIGH: Array[int] = [
	0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
	0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F,
	0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
	0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
]


## Windows-1252: 0x00-0x7F and 0xA0-0xFF keep their code point, 0x80-0x9F use the cp1252 table.
static func cp1252(bytes: PackedByteArray) -> String:
	var out := ""
	for b in bytes:
		if b >= 0x80 and b <= 0x9F:
			out += String.chr(CP1252_HIGH[b - 0x80])
		else:
			out += String.chr(b)
	return out


## Text for .ini, .psys and .sndt: UTF-16LE when the file starts with a BOM, cp1252 otherwise.
static func game_text(bytes: PackedByteArray) -> String:
	if _has_bom(bytes):
		return _utf16le(bytes.slice(2))
	return cp1252(bytes)


## Text for .eng string tables. Without a BOM the file went through Windows text mode, which
## doubled every 0x0A byte into 0x0D 0x0A; undo that before decoding the UTF-16LE.
static func eng(bytes: PackedByteArray) -> String:
	if _has_bom(bytes):
		return _utf16le(bytes.slice(2))
	var restored := PackedByteArray()
	var i := 0
	while i < bytes.size():
		if i + 1 < bytes.size() and bytes[i] == 0x0D and bytes[i + 1] == 0x0A:
			restored.append(0x0A)
			i += 2
		else:
			restored.append(bytes[i])
			i += 1
	return _utf16le(restored)


static func _has_bom(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 2 and bytes[0] == 0xFF and bytes[1] == 0xFE


static func _utf16le(bytes: PackedByteArray) -> String:
	if bytes.size() % 2 != 0:
		push_error("UTF-16LE text has an odd byte length (%d)" % bytes.size())
		return ""
	var out := ""
	var i := 0
	while i < bytes.size():
		var unit := int(bytes[i]) | (int(bytes[i + 1]) << 8)
		i += 2
		if unit >= 0xD800 and unit <= 0xDBFF and i + 1 < bytes.size():
			var low := int(bytes[i]) | (int(bytes[i + 1]) << 8)
			if low >= 0xDC00 and low <= 0xDFFF:
				i += 2
				unit = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
		out += String.chr(unit)
	return out
