class_name PeopleCatalog
extends RefCounted
## Catalog of student models and staff entries loaded from <import_dir>/people/.

const _STUDENTS_FILE := "people/students.json"
const _STAFF_FILE := "people/staff.json"
const _TRAITS_FILE := "people/studenttraits.json"

var _students: Array[PersonType] = []
var _staff: Array[PersonType] = []
var _by_id: Dictionary = {}
var _staff_by_type: Dictionary = {}


## Loads students, staff and student trait ranges from <import_dir>/people/.
## Missing or unreadable JSON files are skipped with push_warning.
static func load_from(import_dir: String) -> PeopleCatalog:
	var catalog := PeopleCatalog.new()
	var root := _resolve_path(import_dir)
	catalog._load_people(root.path_join(_STUDENTS_FILE), false)
	catalog._load_people(root.path_join(_STAFF_FILE), true)

	var traits := catalog._load_traits(root.path_join(_TRAITS_FILE))
	for student: PersonType in catalog._students:
		var type_key := student.type.strip_edges().to_lower()
		if traits.has(type_key):
			student.traits = traits[type_key]
		else:
			push_warning("PeopleCatalog: no trait ranges for student %s (type '%s')" % [student.id, student.type])
	return catalog


## Returns all loaded student models in file order.
func students() -> Array[PersonType]:
	return _students.duplicate()


## Returns all loaded staff entries in file order.
func staff() -> Array[PersonType]:
	return _staff.duplicate()


## Looks up a student or staff entry by section id (case-insensitive), or null if absent.
func get_type(id: String) -> PersonType:
	return _by_id.get(id.strip_edges().to_lower(), null) as PersonType


## Returns all staff entries whose Type matches (e.g. all "Teacher" entries).
func staff_of_type(type: String) -> Array[PersonType]:
	var key := type.strip_edges().to_lower()
	if not _staff_by_type.has(key):
		return []
	var bucket: Array[PersonType] = _staff_by_type[key]
	return bucket.duplicate()


## Maps a person's game mesh path to the imported .glb path, like BuildingCatalog.glb_path.
static func glb_path(import_dir: String, person: PersonType) -> String:
	if person == null or person.mesh.is_empty():
		return ""
	return Scenario.map_game_path(import_dir, person.mesh, ".glb")


func _load_people(path: String, is_staff: bool) -> void:
	if not FileAccess.file_exists(path):
		push_warning("PeopleCatalog: missing file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("PeopleCatalog: invalid JSON in %s" % path)
		return

	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var person := PersonType.from_pairs(String(row[0]), row[1] as Array)
		if person.id.is_empty():
			continue
		var id_key := person.id.to_lower()
		if _by_id.has(id_key):
			push_warning("PeopleCatalog: duplicate id %s in %s" % [person.id, path])
		_by_id[id_key] = person
		if not is_staff:
			_students.append(person)
			continue
		_staff.append(person)
		var type_key := person.type.strip_edges().to_lower()
		var bucket: Array[PersonType] = []
		if _staff_by_type.has(type_key):
			bucket = _staff_by_type[type_key]
		_staff_by_type[type_key] = bucket
		bucket.append(person)


## Loads trait ranges keyed by lower-case student type, warning about declared types without one.
func _load_traits(path: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(path):
		push_warning("PeopleCatalog: missing file %s" % path)
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("PeopleCatalog: invalid JSON in %s" % path)
		return out

	var declared := PackedStringArray()
	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section_key := String(row[0]).strip_edges().to_lower()
		var pairs := row[1] as Array
		if section_key == "studenttypes":
			for pair_var: Variant in pairs:
				if not pair_var is Array:
					continue
				var pair := pair_var as Array
				if pair.size() >= 1 and pair[0] is String:
					declared.append(String(pair[0]).strip_edges())
			continue
		out[section_key] = PersonType.parse_traits(pairs)

	for type_name: String in declared:
		if not out.has(type_name.to_lower()):
			push_warning("PeopleCatalog: StudentTypes lists '%s' but studenttraits.json has no ranges for it" % type_name)
	return out


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
