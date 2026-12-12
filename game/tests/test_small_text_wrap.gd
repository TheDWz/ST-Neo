# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## With ST_IMPORT: the small text fields break lines after the same words as the original's shots
## (uiref newspapermenu*, allstudentsmenu_recent_thoughts, objectives_*, buildmenu_*_card*, tutorial_step*).
## The strings come from the import's text tables; only the measured words-per-line are kept here.
## A case: screen, field, text table, an exact key or (a word the text holds), text appended, words per line.

const _CASES := [
	["shell/tutorial", "dialog_text", "ui/tutorial.json", "screen001", "", [6, 7, 4, 5]],
	["shell/tutorial", "dialog_text", "ui/tutorial.json", "screen004", "", [7]],
	["ingameui/objectives", "description", "ui/challenge_description_text.json", "e001", "", [8, 10, 9, 8, 4]],
	["ingameui/objectives", "description_instant_action", "ui/random_dialog_pupup_text.json", "word:Instant", "", [9, 7]],
	["ingameui/buildmenu", "card_description", "ui/building_description_text.json", "Portable_English_Desc", "", [4, 6]],
	["ingameui/buildmenu", "card_description", "ui/building_description_text.json", "Generic_Gym_Desc", "", [5, 4, 1]],
	["ingameui/allstudentsmenu", "thoughts_rows", "ui/general_comments_text.json", "word:lunch", " (2)", [6, 3]],
	["ingameui/allstudentsmenu", "thoughts_rows", "ui/general_comments_text.json", "word:entertainment", " (21)", [4, 2]],
	["ingameui/allstudentsmenu", "thoughts_rows", "ui/general_comments_text.json", "word:strict", " (8)", [6]],
	["ingameui/newspapermenu", "article_col1", "ui/newspaper_text.json", "word:flu", "", [6, 6, 3]],
	["ingameui/newspapermenu", "article_col1", "ui/newspaper_text.json", "word:million", "", [8, 1]],
	["ingameui/newspapermenu", "article_col2", "ui/newspaper_text.json", "word:million", "", [7, 2]],
	["ingameui/newspapermenu", "article_col2", "ui/newspaper_text.json", "word:tornado", "", [7, 4]],
	["ingameui/newspapermenu", "article_col3", "ui/newspaper_text.json", "word:itchy", "", [6, 7, 6]],
	["ingameui/newspapermenu", "article_col3", "ui/newspaper_text.json", "word:birthday", "", [7, 4]],
]


func test_lines_break_after_the_originals_words() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty() or not FileAccess.file_exists(root.path_join("ui/ingameui/objectives/layout.json")):
		skip("ST_IMPORT is not set")
		return
	var screens := {}
	for c: Array in _CASES:
		if not screens.has(c[0]):
			screens[c[0]] = UiScreen.load_screen(root, c[0])
		var label: Label = (screens[c[0]] as UiScreen).text_label(c[1])
		if label == null or (c[0] != "shell/tutorial" and not label.get_theme_font("font") is FontVariation):
			skip("ST_IMPORT predates importer version 16")
			break
		var text := _text(root, c[2], c[3])
		check(not text.is_empty(), "%s: a text for %s" % [c[2], c[3]])
		check_eq(_words_per_line(label, text + c[4]), c[5], "%s %s: %s" % [c[0], c[1], c[3]])
	for screen: UiScreen in screens.values():
		screen.free()


## The table's string for an exact key, or for "word:x" the first string holding x.
func _text(root: String, table: String, selector: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(table)))
	var strings: Dictionary = parsed["strings"] if parsed is Dictionary else {}
	if not selector.begins_with("word:"):
		return String(strings.get(selector, ""))
	for value: String in strings.values():
		if value.contains(selector.trim_prefix("word:")):
			return value
	return ""


# The label's word-smart wrap, as the number of words on each line.
func _words_per_line(label: Label, text: String) -> Array:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | TextServer.BREAK_MANDATORY
	paragraph.width = label.size.x
	paragraph.add_string(text, label.get_theme_font("font"), label.get_theme_font_size("font_size"))
	var counts := []
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)
		counts.append(text.substr(span.x, span.y - span.x).split(" ", false).size())
	return counts
