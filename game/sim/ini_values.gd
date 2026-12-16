# SPDX-License-Identifier: GPL-3.0-or-later
class_name IniValues
extends RefCounted
## An imported INI's values, looked up by section and key (both case-insensitive). The importer saves an INI as a
## JSON array of [section, [[key, value], ...]] rows; a later row for the same section adds to it.

var _values: Dictionary = {}  # lower-case section -> {lower-case key: text}


## Adds parsed rows; anything that isn't a list of [String, Array] rows is skipped.
func add_rows(rows: Variant) -> void:
	if not rows is Array:
		return
	for row_var: Variant in rows as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section_key := String(row[0]).strip_edges().to_lower()
		var bucket: Dictionary = _values.get(section_key, {})
		bucket.merge(KvText.pairs_to_dict(row[1] as Array), true)
		_values[section_key] = bucket


## True if there is a section of that name.
func has_section(section: String) -> bool:
	return _values.has(section.strip_edges().to_lower())


## The text at section/key, or `default` when it is absent.
func get_text(section: String, key: String, default := "") -> String:
	var bucket: Dictionary = _values.get(section.strip_edges().to_lower(), {})
	return String(bucket.get(key.strip_edges().to_lower(), default))


## The number at section/key, or `default` when it is absent.
func get_value(section: String, key: String, default: float = 0.0) -> float:
	var bucket: Dictionary = _values.get(section.strip_edges().to_lower(), {})
	var key_key := key.strip_edges().to_lower()
	return BuildingDef.parse_float(String(bucket[key_key])) if bucket.has(key_key) else default
