class_name ActionPointDef
extends RefCounted
## One action point definition loaded from an imported buildings/actionpoints/*.json file.

## What characters do at the point. The original also leaves values 18-26 unnamed (e.g. the
## soccer, tennis and world-exit points); those keep their number.
enum Kind {
	LEARN,
	TEACHER_TEACH,
	TEACHER_IDLE,
	COACH_TRAIN,
	COACH_IDLE,
	CAFETERIA_WORKER,
	ONE_SHOT_GOOF,
	ONE_SHOT_LEARN,
	ONE_SHOT_TEACH,
	EAT,
	BUY_FOOD,
	SOCIALIZE,
	GET_WHIPPED,
	HEAL,
	PISS,
	FIX,
	HAVE_FUN,
	CLEAN,
}

## Action point category (PointInfo/ActionPointType).
var kind: Kind = Kind.LEARN
## Time until the point breaks down (PointInfo/DecayRate).
var decay_rate := 0.0
## Animation list: each {"name": clip name, "weight": selection weight}.
var animations: Array[Dictionary] = []
## Lower-case game path of the source INI, as referenced by mesh nodes
## (e.g. "data/buildings/actionpoints/artlarge/learnbench.ini").
var path := ""
## Every PointInfo key-value pair, with keys lowercased.
var raw: Dictionary = {}


## One of the point's animations, picked by weight with `rng`; the first named one when none has a weight.
func pick_animation(rng: RandomNumberGenerator) -> String:
	var named := animations.filter(func(e: Dictionary) -> bool: return not String(e.get("name", "")).is_empty())
	var total := 0
	for e: Dictionary in named:
		total += maxi(0, int(e.get("weight", 0)))
	if total <= 0:
		return String(named[0]["name"]) if not named.is_empty() else ""
	var roll := rng.randi_range(0, total - 1)
	for e: Dictionary in named:
		roll -= maxi(0, int(e.get("weight", 0)))
		if roll < 0:
			return String(e["name"])
	return ""


## Loads every action point definition under <import_dir>/buildings/actionpoints, keyed by path.
static func load_all(import_dir: String) -> Dictionary:
	var defs: Dictionary = {}
	var root := Paths.absolute(import_dir)
	var ap_root := root.path_join("buildings").path_join("actionpoints")
	if not DirAccess.dir_exists_absolute(ap_root):
		push_warning("ActionPointDef: missing directory %s" % ap_root)
		return defs
	_collect(ap_root, root, defs)
	return defs


## Returns {"def_path", "use_position", "transform"} for every actionpoint node in a .nodes.json.
static func points_in(nodes_json_path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry_var: Variant in _read_nodes(nodes_json_path):
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		if String(entry.get("kind", "")) != "point":
			continue
		var fields := _parse_node_text(String(entry.get("text", "")))
		if not String(fields.get("head", "")).begins_with("actionpoint"):
			continue
		var xf: Variant = _entry_transform(entry, nodes_json_path)
		if xf == null:
			continue
		out.append({
			"def_path": _normalize_ini_path(String(fields.get("inifile", ""))),
			"use_position": String(fields.get("useposition", "")),
			"transform": xf,
		})
	return out


## Returns the transform of the first "gridentrance" point in a .nodes.json, or null.
static func entrance_of(nodes_json_path: String) -> Variant:
	for entry_var: Variant in _read_nodes(nodes_json_path):
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		if String(entry.get("kind", "")) != "point":
			continue
		var fields := _parse_node_text(String(entry.get("text", "")))
		if String(fields.get("head", "")).begins_with("gridentrance"):
			return _entry_transform(entry, nodes_json_path)
	return null


static func _collect(dir_path: String, root: String, defs: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("ActionPointDef: cannot read directory %s" % dir_path)
		return
	for file in dir.get_files():
		if not file.to_lower().ends_with(".json"):
			continue
		var full := dir_path.path_join(file)
		# The imported JSON replaces the original .ini, but nodes reference the .ini path.
		var rel := full.trim_prefix(root).trim_prefix("/").get_basename().replace("\\", "/").to_lower() + ".ini"
		var def := _load_file(full, "data/" + rel)
		if def != null:
			defs[def.path] = def
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), root, defs)


static func _load_file(path: String, def_path: String) -> ActionPointDef:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("ActionPointDef: invalid JSON in %s" % path)
		return null

	var def := ActionPointDef.new()
	def.path = def_path
	var point_info: Dictionary = {}
	var has_point_info := false
	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section := String(row[0]).strip_edges().to_lower()
		var kv := KvText.pairs_to_dict(row[1] as Array)
		if section == "pointinfo":
			point_info = kv
			has_point_info = true
		elif _is_animation_section(section):
			def.animations.append({
				"name": String(kv.get("animation", "")),
				"weight": BuildingDef.parse_int(String(kv.get("weight", ""))),
			})
	if not has_point_info:
		push_warning("ActionPointDef: no PointInfo section in %s" % path)
		return null

	def.raw = point_info
	def.kind = BuildingDef.parse_int(String(point_info.get("actionpointtype", "")))
	def.decay_rate = BuildingDef.parse_float(String(point_info.get("decayrate", "")))
	return def


static func _is_animation_section(section_lower: String) -> bool:
	if not section_lower.begins_with("animation"):
		return false
	return section_lower.trim_prefix("animation").is_valid_int()


## Splits a node's text into a lower-case head line plus lower-case key = value fields.
static func _parse_node_text(text: String) -> Dictionary:
	var fields: Dictionary = {}
	var first := true
	for line_var: String in text.split("\n"):
		var line := line_var.strip_edges()
		if line.is_empty():
			continue
		if first:
			first = false
			fields["head"] = line.to_lower()
			continue
		var eq := line.find("=")
		if eq > 0:
			fields[line.left(eq).strip_edges().to_lower()] = line.substr(eq + 1).strip_edges()
	return fields


static func _entry_transform(entry: Dictionary, nodes_json_path: String) -> Variant:
	var raw: Variant = entry.get("world")
	if not raw is Array or (raw as Array).size() != 12:
		push_warning("ActionPointDef: bad 'world' array in %s" % nodes_json_path)
		return null
	return MeshBuilder.local_to_transform(PackedFloat32Array(raw as Array))


static func _normalize_ini_path(value: String) -> String:
	var s := value.strip_edges().replace("\\", "/").to_lower()
	while s.begins_with("./"):
		s = s.substr(2)
	return s


static func _read_nodes(path: String) -> Array:
	if not FileAccess.file_exists(path):
		push_warning("ActionPointDef: missing nodes file %s" % path)
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("ActionPointDef: invalid JSON in %s" % path)
		return []
	return parsed as Array
