extends TestCase


func test_cp1252_ascii_and_latin1() -> void:
	check_eq(TextDecode.cp1252(PackedByteArray([0x41])), "A", "0x41 is A")
	check_eq(TextDecode.cp1252(PackedByteArray([0xE9])), "é", "0xE9 keeps its code point")


func test_cp1252_table() -> void:
	check_eq(TextDecode.cp1252(PackedByteArray([0x80])), "€", "0x80 is the euro sign")
	check_eq(TextDecode.cp1252(PackedByteArray([0x93])), "“", "0x93 is a left double quote")
	check_eq(TextDecode.cp1252(PackedByteArray([0x94])), "”", "0x94 is a right double quote")


func test_cp1252_undefined_bytes() -> void:
	for b in [0x81, 0x8D, 0x8F, 0x90, 0x9D]:
		check_eq(TextDecode.cp1252(PackedByteArray([b])), String.chr(b), "0x%02X maps to itself" % b)


func test_game_text() -> void:
	check_eq(TextDecode.game_text(PackedByteArray([0x41, 0x80])), "A€", "no BOM means cp1252")
	check_eq(TextDecode.game_text(PackedByteArray([0xFF, 0xFE]) + _utf16le("AB")), "AB",
			"BOM means UTF-16LE")


func test_eng_text_mode() -> void:
	var expected := "A=\"b\"\n\n"
	check_eq(TextDecode.eng(_text_mode(_utf16le(expected))), expected,
			"0D 0A pairs are undone before UTF-16LE decoding")


func test_eng_bom() -> void:
	var expected := "A=\"b\"\n"
	check_eq(TextDecode.eng(PackedByteArray([0xFF, 0xFE]) + _utf16le(expected)), expected,
			"BOM skips the text-mode undo")


## UTF-16LE bytes for s (the tests only use the BMP).
func _utf16le(s: String) -> PackedByteArray:
	var out := PackedByteArray()
	for i in s.length():
		var c := s.unicode_at(i)
		out.append(c & 0xFF)
		out.append((c >> 8) & 0xFF)
	return out


## Windows text mode: every 0x0A byte becomes 0x0D 0x0A.
func _text_mode(bytes: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	for b in bytes:
		if b == 0x0A:
			out.append(0x0D)
		out.append(b)
	return out
