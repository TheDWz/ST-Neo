# SPDX-License-Identifier: GPL-3.0-or-later
class_name TutorialStages
extends RefCounted
## The tutorial's pages, read from the import's Tutorial.ini (ui/shell/tutorial/tutorial.json) and its
## texts (ui/tutorial.json), in the order the original shows them. Each page is a Dictionary with:
## key ("000"), background (frame), append (TextAppend), text (this page's own line), sprites (lowercase
## widget names shown), dialog (box origin), arrow, arrow_frame, arrow_at (its tip), hint, hint_text,
## hint_at. Hint and arrow positions are canvas points; the screen moves its art from the default.

const _PATH := "ui/shell/tutorial/tutorial.json"


## The pages in shown order; empty when the import has no tutorial.
static func load_from(import_dir: String) -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var path := import_dir.path_join(_PATH)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_ARRAY:
		return pages
	var texts := StringTable.load_from(import_dir, ["ui/tutorial.json"])
	var sections: Array = []
	for section: Variant in parsed:
		if String(section[0]).is_valid_int():
			sections.append(section)
	sections.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	for section: Array in sections:
		var key := String(section[0])
		var kv := {}
		for pair: Array in section[1]:
			kv[String(pair[0])] = String(pair[1])
		var hint: bool = kv.get("ShowHint", "0") == "1"
		pages.append({
			"key": key,
			"background": int(kv.get("Background", "0")),
			"append": kv.get("TextAppend", "0") == "1",
			"text": texts.lookup("screen" + key, "").replace("<BR>", "\n"),
			"sprites": _names(kv.get("Sprites", "")),
			"dialog": Vector2i(int(kv.get("DialogXCoord", "0")), int(kv.get("DialogYCoord", "0"))),
			"arrow": kv.get("ShowArrow", "0") == "1",
			"arrow_frame": int(kv.get("ArrowFrame", "0")),
			"arrow_at": Vector2i(int(kv.get("ArrowXCoord", "0")), int(kv.get("ArrowYCoord", "0"))),
			"hint": hint,
			"hint_text": texts.lookup("hint" + key, "") if hint else "",
			"hint_at": Vector2i(int(kv.get("HintXCoord", "0")), int(kv.get("HintYCoord", "0"))),
		})
	return pages


## The text box's content on page `index`: a TextAppend page adds its line below the lines before it.
static func text_at(pages: Array[Dictionary], index: int) -> String:
	var start := index
	while start > 0 and pages[start]["append"]:
		start -= 1
	var lines := PackedStringArray()
	for i in range(start, index + 1):
		lines.append(String(pages[i]["text"]))
	return "\n".join(lines)


static func _names(value: String) -> PackedStringArray:
	var out := PackedStringArray()
	for item in value.split(","):
		var widget_name := item.strip_edges().to_lower()
		if not widget_name.is_empty():
			out.append(widget_name)
	return out
