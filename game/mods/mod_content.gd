class_name ModContent
extends RefCounted
## Mod data over the import: every loader that reads an imported file asks here, so an enabled mod's
## `content/<rel>` can add to or replace it. ModLoader fills `dirs` at start, in load order (tests set it directly).
##
## INI-style files (`[[section, [[key, value]...]]...]`) merge: a mod's new section is added after the import's, and
## a section the import already has gets the mod's keys (section and key names match case-insensitively). Any other
## file a mod ships (a model, a texture, a sound, a layout) replaces the import's.

## Each enabled mod's folder (absolute, with mod.json and content/), first loaded first.
static var dirs := PackedStringArray()
## The import dir `overlay` maps paths from (the game's own; tests point it at theirs).
static var import_root := ProjectSettings.globalize_path("user://import")


## The file for `rel` (a path inside the import dir, like "buildings/academic.json"): the last enabled mod's
## `content/<rel>` if one ships it, else `root/<rel>`.
static func find(root: String, rel: String) -> String:
	for i in range(dirs.size() - 1, -1, -1):
		var path := _mod_file(dirs[i], rel)
		if not path.is_empty():
			return path
	return root.path_join(rel)


## `path` (an absolute path inside the import dir) or the last enabled mod's file for the same place.
static func overlay(path: String) -> String:
	if dirs.is_empty() or not path.begins_with(import_root + "/"):
		return path
	return find(import_root, path.substr(import_root.length() + 1))


## The rows of an INI-style file `root/<rel>` with every enabled mod's `content/<rel>` merged in, or null when
## neither the import nor any mod has it (or it is not a JSON array).
static func rows(root: String, rel: String) -> Variant:
	var out: Variant = _parse_rows(root.path_join(rel))
	for dir in dirs:
		var path := _mod_file(dir, rel)
		if path.is_empty():
			continue
		var extra: Variant = _parse_rows(path)
		if extra == null:
			push_warning("ModContent: %s is not a list of sections" % path)
			continue
		out = merge_rows(out if out != null else [], extra as Array)
	return out


## Every enabled mod's `content/<rel>` (absolute), first loaded first: for files that merge by their own rules.
static func mod_files(rel: String) -> PackedStringArray:
	var out := PackedStringArray()
	for dir in dirs:
		var path := _mod_file(dir, rel)
		if not path.is_empty():
			out.append(path)
	return out


## Each enabled mod's own folder `sub` (e.g. "stories"), first loaded first, for those that have one.
static func mod_folders(sub: String) -> PackedStringArray:
	var out := PackedStringArray()
	for dir in dirs:
		if DirAccess.dir_exists_absolute(dir.path_join(sub)):
			out.append(dir.path_join(sub))
	return out


## `base` with `extra` merged in: extra's sections are added, or their keys set in the section base already has.
static func merge_rows(base: Array, extra: Array) -> Array:
	var out := base.duplicate(true)
	var index := {}
	for i in out.size():
		if _is_section(out[i]):
			index[String(out[i][0]).strip_edges().to_lower()] = i
	for row: Variant in extra:
		if not _is_section(row):
			continue
		var key := String(row[0]).strip_edges().to_lower()
		if not index.has(key):
			index[key] = out.size()
			out.append((row as Array).duplicate(true))
			continue
		var pairs: Array = out[index[key]][1]
		for pair: Variant in row[1]:
			if not (pair is Array and (pair as Array).size() >= 2):
				continue
			var name := String(pair[0]).strip_edges().to_lower()
			var at := -1
			for j in pairs.size():
				if pairs[j] is Array and String(pairs[j][0]).strip_edges().to_lower() == name:
					at = j
			if at < 0:
				pairs.append((pair as Array).duplicate())
			else:
				pairs[at] = [pairs[at][0]] + (pair as Array).slice(1)  # keep the import's spelling of the key
	return out


static func _is_section(row: Variant) -> bool:
	return row is Array and (row as Array).size() >= 2 and row[0] is String and row[1] is Array


static func _parse_rows(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Array else null


static func _mod_file(dir: String, rel: String) -> String:
	var base := dir.path_join("content")
	for candidate in [rel, rel.to_lower()]:  # the import is lower-case; a mod may keep its own case
		var path := base.path_join(candidate)
		if FileAccess.file_exists(path):
			return path
	return ""
