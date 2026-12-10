class_name EngText
## Parses the game's .eng string tables: lines of KEY="value" where TEXT belongs to the most
## recent FIELD_ID.


## Keys that carry metadata rather than strings and are ignored.
const IGNORED_KEYS: Array[String] = ["LAST_MODIFIED", "LOC_COMMENT"]


static func parse(text: String) -> Dictionary:
	var version := ""
	var strings := {}
	var field_id := ""
	var have_field := false
	for raw in text.split("\n"):
		var line := raw.trim_suffix("\r")
		if line.is_empty():
			continue
		var start := line.find("=\"")
		if start < 0:
			push_error("EngText: line is not KEY=\"value\": %s" % line.left(80))
			return {}
		var key := line.substr(0, start)
		var end := line.rfind("\"")
		if end <= start + 1:
			push_error("EngText: unterminated value for %s" % key)
			return {}
		var value := line.substr(start + 2, end - (start + 2))
		if key == "FILE_VERSION":
			version = value
		elif key == "FIELD_ID":
			field_id = value
			have_field = true
		elif key == "TEXT":
			if not have_field:
				push_error("EngText: TEXT appears before any FIELD_ID")
				return {}
			strings[field_id] = value
		elif not IGNORED_KEYS.has(key):
			push_error("EngText: unknown key %s" % key)
			return {}
	return {"version": version, "strings": strings}
