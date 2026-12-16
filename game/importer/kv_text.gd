class_name KvText
## Parses the key/value text grammar shared by the game's .ini, .psys and .sndt files.
##
## The result is a tree of entries: an entry is [key: String, value: String] or
## [key: String, children: Array]. INI sections and "key = {" blocks both hold children.
## The shipped .psys files are hand-edited and sometimes leave a stray "}" or omit the "}"
## that closes a block. A stray closer is ignored; a block is closed implicitly when a new
## block starts at the same or a shallower indentation. A block still open at end of input
## is an error.


static func parse(text: String) -> Array:
	var entries: Array = []
	var container: Array = entries
	var stack: Array = []
	for raw in _strip_comments(text).split("\n"):
		var line: String = raw.trim_suffix("\r")
		var indent := _indent(line)
		line = line.strip_edges()
		if line.is_empty() or line.begins_with(";") or line.begins_with("[]"):
			continue
		if line.ends_with(";"):
			line = line.substr(0, line.length() - 1).strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			var section: Array = [line.substr(1, line.length() - 2).strip_edges(), []]
			entries.append(section)
			container = section[1] as Array
			stack.clear()
			continue
		if line == "}":
			if not stack.is_empty():
				container = stack.pop_back()["container"] as Array
			continue
		if line.ends_with("{"):
			var before := line.substr(0, line.length() - 1)
			var key := before.strip_edges()
			var equals := before.find("=")
			if equals >= 0:
				key = before.substr(0, equals).strip_edges()
			while not stack.is_empty() and indent <= int(stack.back()["indent"]):
				container = stack.pop_back()["container"] as Array
			var block: Array = [key, []]
			container.append(block)
			stack.append({"container": container, "indent": indent})
			container = block[1] as Array
			continue
		var split := line.find("=")
		if split >= 0:
			var key := line.substr(0, split).strip_edges()
			var value := line.substr(split + 1).strip_edges()
			if value.length() >= 2 and value.begins_with("\"") and value.ends_with("\""):
				value = value.substr(1, value.length() - 2)
			container.append([key, value])
		else:
			container.append([line, ""])
	if not stack.is_empty():
		push_error("KvText: %d unterminated block(s)" % stack.size())
		return []
	return entries


## Removes block and line comments, but only outside double quotes. Newlines inside a block
## comment are kept so the surrounding line structure does not change.
## A section's [[key, value], ...] pairs (as the importer saves them) as key -> value, keys lower-cased and trimmed.
## Rows that aren't two strings are skipped.
static func pairs_to_dict(pairs: Array) -> Dictionary:
	var out: Dictionary = {}
	for pair_var: Variant in pairs:
		if not pair_var is Array or (pair_var as Array).size() < 2:
			continue
		var pair := pair_var as Array
		if pair[0] is String and pair[1] is String:
			out[String(pair[0]).strip_edges().to_lower()] = String(pair[1])
	return out


static func _strip_comments(text: String) -> String:
	var out := ""
	var i := 0
	var in_quotes := false
	while i < text.length():
		var c := text[i]
		if in_quotes:
			out += c
			if c == "\"":
				in_quotes = false
			i += 1
			continue
		if c == "\"":
			in_quotes = true
			out += c
			i += 1
			continue
		if c == "/" and i + 1 < text.length() and text[i + 1] == "/":
			var line_end := text.find("\n", i + 2)
			if line_end < 0:
				break
			i = line_end
			continue
		if c == "/" and i + 1 < text.length() and text[i + 1] == "*":
			var block_end := text.find("*/", i + 2)
			if block_end < 0:
				break
			for j in range(i, block_end + 2):
				if text[j] == "\n":
					out += "\n"
			i = block_end + 2
			continue
		out += c
		i += 1
	return out


static func _indent(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == " " or line[n] == "\t"):
		n += 1
	return n
