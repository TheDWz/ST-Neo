class_name BuildingCatalog
extends RefCounted
## Catalog of all buildable buildings and decorations loaded from an imported game directory.

const _BUILDING_GROUPS: PackedStringArray = [
	"academic",
	"administration",
	"athletic",
	"entertainment",
	"food",
	"restrooms",
]

const _DECORATION_GROUPS: PackedStringArray = [
	"decorative/trees",
	"decorative/statues",
	"decorative/fountains",
	"decorative/signs",
	"decorative/other",
	"decorative/fences",
	"decorative/bushes",
]

var _defs: Array[BuildingDef] = []
var _by_id: Dictionary = {}
var _by_unique_name: Dictionary = {}
var _by_group: Dictionary = {}


## Loads all building and decoration definitions from <import_dir>/buildings/.
## Missing or unreadable JSON files are skipped with push_warning.
static func load_from(import_dir: String) -> BuildingCatalog:
	var catalog := BuildingCatalog.new()
	var root := _resolve_path(import_dir)
	for group: String in _BUILDING_GROUPS:
		catalog._load_group(root, group, false)
	for group: String in _DECORATION_GROUPS:
		catalog._load_group(root, group, true)
	return catalog


## Returns all loaded BuildingDef entries in load order.
func all() -> Array[BuildingDef]:
	return _defs.duplicate()


## Looks up a BuildingDef by section id (case-insensitive), or null if absent.
func get_def(id: String) -> BuildingDef:
	var key := id.strip_edges().to_lower()
	return _by_id.get(key, null) as BuildingDef


## Looks up a BuildingDef by UniqueName (case-insensitive), or null if absent.
func by_unique_name(name: String) -> BuildingDef:
	var key := name.strip_edges().to_lower()
	return _by_unique_name.get(key, null) as BuildingDef


## Returns all BuildingDef entries in the given group (e.g. "academic", "decorative/trees").
func in_group(group: String) -> Array[BuildingDef]:
	var key := group.strip_edges().replace("\\", "/").to_lower()
	if not _by_group.has(key):
		return []
	var bucket: Array[BuildingDef] = _by_group[key]
	return bucket.duplicate()


## Maps a game mesh path such as "Data\\Buildings\\X\\Y.mesh" to the imported .glb path.
static func glb_path(import_dir: String, game_path: String) -> String:
	return Scenario.map_game_path(import_dir, game_path, ".glb")


func _load_group(root: String, group: String, is_decoration: bool) -> void:
	var path := root.path_join("buildings").path_join(group + ".json")
	if not FileAccess.file_exists(path):
		push_warning("BuildingCatalog: missing file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("BuildingCatalog: invalid JSON in %s" % path)
		return

	var group_key := group.to_lower()
	var bucket: Array[BuildingDef] = []
	if _by_group.has(group_key):
		bucket = _by_group[group_key]
	else:
		_by_group[group_key] = bucket

	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var def := BuildingDef.from_pairs(String(row[0]), group, is_decoration, row[1] as Array)
		_defs.append(def)
		bucket.append(def)
		if not def.id.is_empty():
			_by_id[def.id.to_lower()] = def
		if not def.unique_name.is_empty():
			_by_unique_name[def.unique_name.to_lower()] = def


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
