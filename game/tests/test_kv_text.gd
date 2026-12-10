extends TestCase


## Rules a, c: split on newline, drop "\r", trim, and skip blank/";"/"[]" lines.
func test_whitespace_and_skipped_lines() -> void:
	var text := "\r\n  key = value \r\n; comment\n[] banner\n\t\n"
	check_eq(KvText.parse(text), [["key", "value"]], "trims and skips decorative lines")


## Rule b: block and line comments outside quotes.
func test_comments() -> void:
	var text := "a = 1 // trailing\n/* block\ncomment */\nb = 2\n"
	check_eq(KvText.parse(text), [["a", "1"], ["b", "2"]], "comment forms are removed")


## Rule b: comment markers inside quoted values survive, including "//" and a block.
func test_comment_markers_inside_quotes() -> void:
	var text := "url = \"http://example.com/a/*b*/\" // trailing\n"
	check_eq(KvText.parse(text), [["url", "http://example.com/a/*b*/"]],
			"comment markers inside quotes are kept")


## Rule d: exactly one trailing ";" is removed.
func test_trailing_semicolon() -> void:
	check_eq(KvText.parse("a = 1;\n"), [["a", "1"]], "value semicolon removed")
	check_eq(KvText.parse("flag;\n"), [["flag", ""]], "bare flag semicolon removed")


## Rule e: sections start a top-level entry, entries before them stay top-level.
func test_sections() -> void:
	var text := "pre = 0\n[One]\na = 1\n[Two]\nb = 2\n"
	check_eq(KvText.parse(text), [
		["pre", "0"],
		["One", [["a", "1"]]],
		["Two", [["b", "2"]]],
	], "sections collect the following entries")


## Rule f: blocks nest; "}" closes one level.
func test_nested_blocks() -> void:
	var text := "Outer = {\n\tInner = {\n\t\tleaf = 1\n\t}\n\tother = 2\n}\n"
	check_eq(KvText.parse(text), [
		["Outer", [["Inner", [["leaf", "1"]]], ["other", "2"]]],
	], "blocks nest two deep")


## Rule f: a block may omit its "}" when a sibling block starts at the same indentation.
func test_missing_closer_before_sibling() -> void:
	var text := "A = {\n\tx = 1\nB = {\n\ty = 2\n}\n"
	check_eq(KvText.parse(text), [
		["A", [["x", "1"]]],
		["B", [["y", "2"]]],
	], "a sibling block closes the previous one")


## Rule f: a stray "}" without an open block is ignored (the shipped .psys files contain them).
func test_stray_closer_is_ignored() -> void:
	check_eq(KvText.parse("a = 1\n}\nb = 2\n"), [["a", "1"], ["b", "2"]],
			"stray closers are ignored")


## Rule f: a block still open at end of input is an error and yields no tree.
func test_unclosed_block_is_rejected() -> void:
	expected_errors = 1
	check_eq(KvText.parse("Outer = {\n\tInner = 1\n"), [], "unclosed block returns empty")


## Rule g: key/value splitting, quote removal and inline braces.
func test_values() -> void:
	var text := "a = \"quoted value\"\nb = {1}\nc=1;2;\n"
	check_eq(KvText.parse(text), [
		["a", "quoted value"],
		["b", "{1}"],
		["c", "1;2"],
	], "values are trimmed, unquoted as a whole, and keep inline braces")


## Rule h: lines without "=" are bare flags.
func test_bare_lines() -> void:
	check_eq(KvText.parse("AdditiveTextures\n1\nkey = value\n"), [
		["AdditiveTextures", ""],
		["1", ""],
		["key", "value"],
	], "bare lines become entries with an empty value")


## Duplicate keys are legal and kept in order.
func test_duplicate_keys() -> void:
	check_eq(KvText.parse("a = 1\na = 2\n[Sec]\na = 3\n"), [
		["a", "1"],
		["a", "2"],
		["Sec", [["a", "3"]]],
	], "duplicate keys are all kept")
