class_name Scenario
extends RefCounted
## Loads scenario metadata from imported levels.json and scenario KvText JSON files.

const _LEVELS_REL := "terrain/levels.json"
const _DEFAULT_MIN_FOV := 0.009
const _DEFAULT_MAX_FOV := 0.09
const _DEFAULT_FAR_CLIP := 1000.0
const _DEFAULT_FOG_START_ELEVATION := 0.0
const _DEFAULT_FOG_END_ELEVATION := 20.0
const _DEFAULT_ZERO_VISIBILITY_DISTANCE := 100000.0
const _DEFAULT_FOG_COLOR := Color(50.0 / 255.0, 50.0 / 255.0, 50.0 / 255.0, 1.0)


## Returns all levels listed in <import_dir>/terrain/levels.json.
## Each entry has keys: name, unique_name, description, scenario_path.
static func levels(import_dir: String) -> Array[Dictionary]:
	var root := _resolve_path(import_dir)
	var out: Array[Dictionary] = []
	if root.is_empty():
		return out
	var levels_path := root.path_join(_LEVELS_REL)
	if not FileAccess.file_exists(levels_path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(levels_path))
	if not parsed is Array:
		return out
	return parse_levels(parsed as Array, root)


## Parses a levels.json KvText array into level metadata dictionaries.
static func parse_levels(rows: Array, import_dir: String) -> Array[Dictionary]:
	var root := _resolve_path(import_dir)
	var out: Array[Dictionary] = []
	for row_var: Variant in rows:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section := _clean_string(String(row[0]))
		if section.to_lower() == "general":
			continue
		var kv := _pairs_to_dict(row[1] as Array)
		var raw_scenario := _clean_string(String(kv.get("scenarioname", "")))
		if raw_scenario.is_empty():
			continue
		var display_name := _clean_string(String(kv.get("name", section)))
		var unique := _clean_string(String(kv.get("uniquename", display_name)))
		var desc := _clean_string(String(kv.get("description", "")))
		out.append({
			"name": display_name,
			"unique_name": unique,
			"description": desc,
			"scenario_path": map_game_path(root, raw_scenario, ".json"),
		})
	return out


## Loads and parses a scenario's settings by unique_name.
## Pushes an error and returns {} if the scenario file cannot be found or parsed.
static func load_settings(import_dir: String, unique_name: String) -> Dictionary:
	var root := _resolve_path(import_dir)
	var target := _clean_string(unique_name).to_lower()
	if root.is_empty() or target.is_empty():
		push_error("Scenario: import_dir and unique_name must be non-empty")
		return {}

	var matched_level: Dictionary = {}
	for lvl in levels(root):
		if String(lvl["unique_name"]).to_lower() == target or String(lvl["name"]).to_lower() == target:
			matched_level = lvl
			break

	var scenario_path := ""
	if not matched_level.is_empty():
		scenario_path = String(matched_level["scenario_path"])
	else:
		scenario_path = root.path_join("scenario/%s.json" % target)

	if not FileAccess.file_exists(scenario_path):
		push_error("Scenario: missing scenario file for '%s' (%s)" % [unique_name, scenario_path])
		return {}

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(scenario_path))
	if not parsed is Array:
		push_error("Scenario: invalid JSON in %s" % scenario_path)
		return {}

	var settings := parse_scenario(parsed as Array, root)
	if not matched_level.is_empty():
		if String(settings["unique_name"]).is_empty():
			settings["unique_name"] = String(matched_level["unique_name"])
		if String(settings["name"]).is_empty():
			settings["name"] = String(matched_level["name"])
		if String(settings["description"]).is_empty():
			settings["description"] = String(matched_level["description"])
	elif String(settings["unique_name"]).is_empty():
		settings["unique_name"] = _clean_string(unique_name)
	return settings


## Parses a scenario KvText JSON array into typed settings with resolved asset paths.
static func parse_scenario(rows: Array, import_dir: String) -> Dictionary:
	var root := _resolve_path(import_dir)
	var settings := {
		"name": "",
		"unique_name": "",
		"description": "",
		"terrain_meshes": PackedStringArray(),
		"sky_mesh": "",
		"min_fov": _DEFAULT_MIN_FOV,
		"max_fov": _DEFAULT_MAX_FOV,
		"far_clip": _DEFAULT_FAR_CLIP,
		"fog_color": _DEFAULT_FOG_COLOR,
		"fog_inside_color": _DEFAULT_FOG_COLOR,
		"fog_outside_color": _DEFAULT_FOG_COLOR,
		"fog_start_elevation": _DEFAULT_FOG_START_ELEVATION,
		"fog_end_elevation": _DEFAULT_FOG_END_ELEVATION,
		"fog_constant": false,
		"fog_zero_visibility_distance": _DEFAULT_ZERO_VISIBILITY_DISTANCE,
		"light_multiplier": Color.WHITE,
		"music": "",  # the map's music ("city", "farm" or "beach") from [AUDIO] InGameSound "DM_<map>_music"
	}

	var has_num_terrain := false
	var num_terrain := 0
	var terrain_by_index: Dictionary = {}

	for row_var: Variant in rows:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not row[0] is String:
			continue
		var key := _clean_string(String(row[0]))
		var key_lower := key.to_lower()
		var val: Variant = row[1]

		if val is Array:
			if key_lower == "fog":
				_parse_fog_block(settings, val as Array)
			elif key_lower == "audio":
				var call := _clean_string(String(_pairs_to_dict(val as Array).get("ingamesound", "")))
				settings["music"] = call.to_lower().trim_prefix("dm_").trim_suffix("_music")
			continue
		if not val is String:
			continue

		var raw_val := String(val)
		match key_lower:
			"scenarioname":
				settings["name"] = _clean_string(raw_val)
			"scenariodescription":
				settings["description"] = _clean_string(raw_val)
			"numterrainmeshes":
				has_num_terrain = true
				num_terrain = int(_parse_float(raw_val))
			"skymesh":
				settings["sky_mesh"] = map_game_path(root, raw_val, ".glb")
			"minzoomfov":
				settings["min_fov"] = _parse_float(raw_val)
			"maxzoomfov":
				settings["max_fov"] = _parse_float(raw_val)
			"lightmultiplier":
				settings["light_multiplier"] = _parse_color_unit(raw_val)
			_:
				if key_lower.begins_with("terrainmesh"):
					var idx_str := key_lower.substr("terrainmesh".length())
					if idx_str.is_valid_int():
						terrain_by_index[int(idx_str)] = map_game_path(root, raw_val, ".glb")

	var terrain_meshes := PackedStringArray()
	if has_num_terrain:
		for i in num_terrain:
			if terrain_by_index.has(i):
				var path := String(terrain_by_index[i])
				if not path.is_empty():
					terrain_meshes.append(path)
	else:
		var indices: Array = terrain_by_index.keys()
		indices.sort()
		for idx: Variant in indices:
			var path := String(terrain_by_index[idx])
			if not path.is_empty():
				terrain_meshes.append(path)
	settings["terrain_meshes"] = terrain_meshes
	return settings


## Maps a game data path such as "data/terrain/Beach/terrain.mesh" to
## "<import_dir>/terrain/beach/terrain.glb" (or another target extension).
static func map_game_path(import_dir: String, game_path: String, new_ext: String = ".glb") -> String:
	var norm := _clean_string(game_path).replace("\\", "/").to_lower()
	if norm.is_empty():
		return ""
	if norm.begins_with("data/"):
		norm = norm.substr(5)
	if not new_ext.is_empty():
		var dot := norm.rfind(".")
		var slash := norm.rfind("/")
		if dot > slash:
			norm = norm.substr(0, dot) + new_ext
		else:
			norm = norm + new_ext
	var root := _resolve_path(import_dir)
	if root.is_empty():
		return norm
	return root.path_join(norm)


static func _parse_fog_block(settings: Dictionary, rows: Array) -> void:
	var has_outside := false
	var has_inside := false
	for row_var: Variant in rows:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is String):
			continue
		var key_lower := _clean_string(String(row[0])).to_lower()
		var raw_val := String(row[1])
		match key_lower:
			"farclipplane":
				settings["far_clip"] = _parse_float(raw_val)
			"fogstartelevation":
				settings["fog_start_elevation"] = _parse_float(raw_val)
			"fogendelevation":
				settings["fog_end_elevation"] = _parse_float(raw_val)
			"constantfog":
				settings["fog_constant"] = _parse_bool(raw_val)
			"zerovisibilitydistance":
				settings["fog_zero_visibility_distance"] = _parse_float(raw_val)
			"insidefogcolor":
				settings["fog_inside_color"] = _parse_color_255(raw_val)
				has_inside = true
			"outsidefogcolor":
				settings["fog_outside_color"] = _parse_color_255(raw_val)
				has_outside = true
	if has_outside:
		settings["fog_color"] = settings["fog_outside_color"]
	elif has_inside:
		settings["fog_color"] = settings["fog_inside_color"]


static func _pairs_to_dict(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	for row_var: Variant in rows:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if row[0] is String and row[1] is String:
			out[_clean_string(String(row[0])).to_lower()] = String(row[1])
	return out


static func _clean_string(raw: String) -> String:
	var s := raw.strip_edges()
	if s.length() >= 2 and s.begins_with("\"") and s.ends_with("\""):
		s = s.substr(1, s.length() - 2).strip_edges()
	return s


static func _parse_float(raw: String) -> float:
	var s := _clean_string(raw)
	if s.ends_with("f") or s.ends_with("F"):
		s = s.left(s.length() - 1).strip_edges()
	return s.to_float()


static func _parse_bool(raw: String) -> bool:
	var s := _clean_string(raw).to_lower()
	return s == "true" or s == "1"


static func _parse_color_255(raw: String) -> Color:
	var parts := _clean_string(raw).split(",")
	var r := _parse_float(parts[0]) / 255.0 if parts.size() > 0 else 0.0
	var g := _parse_float(parts[1]) / 255.0 if parts.size() > 1 else 0.0
	var b := _parse_float(parts[2]) / 255.0 if parts.size() > 2 else 0.0
	var a := _parse_float(parts[3]) / 255.0 if parts.size() > 3 else 1.0
	return Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0), clampf(a, 0.0, 1.0))


static func _parse_color_unit(raw: String) -> Color:
	var parts := _clean_string(raw).split(",")
	var r := _parse_float(parts[0]) if parts.size() > 0 else 1.0
	var g := _parse_float(parts[1]) if parts.size() > 1 else 1.0
	var b := _parse_float(parts[2]) if parts.size() > 2 else 1.0
	var a := _parse_float(parts[3]) if parts.size() > 3 else 1.0
	return Color(r, g, b, a)


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
