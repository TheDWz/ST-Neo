class_name PersonType
extends RefCounted
## One student model or staff entry loaded from the imported people JSON.

## Section name from the source INI/JSON (e.g. "MaleNormal", "Teacher1").
var id := ""
## Display name or string-table key, stored as given in the source data.
var name := ""
## Shared type string (e.g. "Teacher", "Jock"); student traits are keyed by it. Staff of one type share a hire tab.
var type := ""
## Staff only: the job this type does (Teacher, Coach, Food, Janitor, Landscaper, Maintainance, Nurse or
## Principal). The original's types do their own; a mod's new type names one with `Role=` (StaffRoles).
var role := "":
	get:
		return role if not role.is_empty() else type
## "Male" or "Female".
var gender := ""
## Game-relative model path (e.g. "data\\people\\Students\\jock\\jock.mesh").
var mesh := ""
## Walking speed in metres per second.
var walk_speed := 0.0
## Running speed in metres per second.
var run_speed := 0.0
## Student only: lower-case trait name -> inclusive (min, max) roll range.
var traits: Dictionary = {}
## Staff only: strictness rating.
var strictness := 0
## Staff only: skill rating.
var skill := 0
## Staff only: fun rating.
var fun := 0
## Staff only: salary in dollars per day.
var salary := 0
## Staff only: influence radius in metres.
var range_of_influence := 0.0
## Staff only: UI face image ids from the comma-separated UIFaceID.
var face_ids := PackedInt32Array()
## Every key-value pair from the section, with keys lowercased.
var raw: Dictionary = {}


## Builds a PersonType from a section name and [[key, value], ...] pairs.
static func from_pairs(section_id: String, pairs: Array) -> PersonType:
	var person := PersonType.new()
	person.id = section_id.strip_edges()

	var kv: Dictionary = {}
	for pair_var: Variant in pairs:
		if not pair_var is Array or (pair_var as Array).size() < 2:
			continue
		var pair := pair_var as Array
		if pair[0] is String and pair[1] is String:
			kv[String(pair[0]).strip_edges().to_lower()] = String(pair[1])
	person.raw = kv

	person.name = String(kv.get("name", ""))
	person.type = String(kv.get("type", ""))
	person.role = StaffRoles.normalize(String(kv.get("role", "")))
	person.gender = String(kv.get("gender", ""))
	person.mesh = String(kv.get("mesh", ""))
	person.walk_speed = BuildingDef.parse_float(String(kv.get("walkspeed", "")))
	person.run_speed = BuildingDef.parse_float(String(kv.get("runspeed", "")))
	person.strictness = BuildingDef.parse_int(String(kv.get("strictness", "")))
	person.skill = BuildingDef.parse_int(String(kv.get("skill", "")))
	person.fun = BuildingDef.parse_int(String(kv.get("fun", "")))
	person.salary = BuildingDef.parse_int(String(kv.get("salary", "")))
	person.range_of_influence = BuildingDef.parse_float(String(kv.get("rangeofinfluence", "")))
	person.face_ids = parse_face_ids(String(kv.get("uifaceid", "")))
	return person


## Parses a comma-separated UIFaceID list; empty items are skipped.
static func parse_face_ids(value: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for part: String in value.split(","):
		var item := part.strip_edges()
		if not item.is_empty():
			out.append(BuildingDef.parse_int(item))
	return out


## Parses a studenttraits.json section's "min,max" values into trait -> Vector2i.
static func parse_traits(pairs: Array) -> Dictionary:
	var out: Dictionary = {}
	for pair_var: Variant in pairs:
		if not pair_var is Array or (pair_var as Array).size() < 2:
			continue
		var pair := pair_var as Array
		if not (pair[0] is String and pair[1] is String):
			continue
		var parts := String(pair[1]).strip_edges().split(",")
		if parts.size() != 2:
			push_warning("PersonType: bad trait range '%s' for %s" % [String(pair[1]), String(pair[0])])
			continue
		var trait_name := String(pair[0]).strip_edges().to_lower()
		out[trait_name] = Vector2i(BuildingDef.parse_int(parts[0]), BuildingDef.parse_int(parts[1]))
	return out
