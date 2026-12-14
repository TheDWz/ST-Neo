class_name StringTable
extends RefCounted
## Shared string lookup loaded from imported UI JSON files with a "strings" dictionary.

## Every string keyed exactly as given in the source files.
var _strings: Dictionary = {}


## Loads every relative path, with later files overriding strings from earlier ones.
static func load_from(import_dir: String, rel_paths: PackedStringArray) -> StringTable:
	var table := StringTable.new()
	var root := _resolve_path(import_dir)
	var files := PackedStringArray()
	for rel: String in rel_paths:
		files.append(root.path_join(rel))
		files.append_array(ModContent.mod_files(rel))  # a mod's strings override the import's
	for full in files:
		if not FileAccess.file_exists(full):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
		if not parsed is Dictionary:
			continue
		var strings: Variant = (parsed as Dictionary).get("strings")
		if not strings is Dictionary:
			continue
		for key: Variant in strings as Dictionary:
			table._strings[String(key)] = String((strings as Dictionary)[key])
	return table


## Returns the string for key, or fallback when absent; an empty fallback returns the key itself.
func lookup(key: String, fallback: String = "") -> String:
	if _strings.has(key):
		return String(_strings[key])
	return key if fallback.is_empty() else fallback


## Returns the number of loaded strings.
func size() -> int:
	return _strings.size()


## Returns every key, in the table's file order.
func keys() -> Array:
	return _strings.keys()


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
