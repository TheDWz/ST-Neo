class_name SimRules
extends RefCounted
## Game-rule numbers loaded from the imported simulation.json and groundskeeping.json.

const _SIMULATION_FILE := "simulation.json"
const _GROUNDSKEEPING_FILE := "groundskeeping.json"

## Length of a class period in seconds (TIME_VARS/LengthOfClasses).
var class_length := 70.0
## Length of a break period in seconds (TIME_VARS/LengthOfBreaks).
var break_length := 30.0
## Length of a school day in seconds (TIME_VARS/LengthOfDay).
var day_length := 100.0
## Base daily income (INCOME_VARS/BaseDailyIncome). The original pays none at 0 students (oracle), so it
## needs students: M5.
var base_daily_income := 2000.0
## Additional daily income per student (INCOME_VARS/DailyIncomePerStudent).
var daily_income_per_student := 250.0
## Multiplier applied to building sales (INCOME_VARS/BuildingSalesScalar).
var building_sales_scalar := 0.5
## Cost in dollars to paint one path tile (COSTS/PathCost).
var path_cost := 5
## Cost in dollars to paint one grass tile (COSTS/GrassCost).
var grass_cost := 5
## Cost in dollars to paint one flower tile (COSTS/FlowerCost).
var flower_cost := 10

## Every value keyed by lowercased section, then lowercased key.
var _values: Dictionary = {}


## Loads both rule files from import_dir. Missing or invalid files keep the defaults and warn.
static func load_from(import_dir: String) -> SimRules:
	var rules := SimRules.new()
	var root := _resolve_path(import_dir)
	rules._load_file(root.path_join(_SIMULATION_FILE))
	rules._load_file(root.path_join(_GROUNDSKEEPING_FILE))

	rules.class_length = rules.get_value("TIME_VARS", "LengthOfClasses", rules.class_length)
	rules.break_length = rules.get_value("TIME_VARS", "LengthOfBreaks", rules.break_length)
	rules.day_length = rules.get_value("TIME_VARS", "LengthOfDay", rules.day_length)
	rules.base_daily_income = rules.get_value("INCOME_VARS", "BaseDailyIncome", rules.base_daily_income)
	rules.daily_income_per_student = rules.get_value("INCOME_VARS", "DailyIncomePerStudent", rules.daily_income_per_student)
	rules.building_sales_scalar = rules.get_value("INCOME_VARS", "BuildingSalesScalar", rules.building_sales_scalar)
	rules.path_cost = int(rules.get_value("COSTS", "PathCost", float(rules.path_cost)))
	rules.grass_cost = int(rules.get_value("COSTS", "GrassCost", float(rules.grass_cost)))
	rules.flower_cost = int(rules.get_value("COSTS", "FlowerCost", float(rules.flower_cost)))
	return rules


## Returns the number at section/key (case-insensitive), or default when it is absent.
func get_value(section: String, key: String, default: float = 0.0) -> float:
	var section_key := section.strip_edges().to_lower()
	var key_key := key.strip_edges().to_lower()
	if not _values.has(section_key):
		return default
	var bucket: Dictionary = _values[section_key]
	if not bucket.has(key_key):
		return default
	return BuildingDef.parse_float(String(bucket[key_key]))


func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("SimRules: missing file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("SimRules: invalid JSON in %s" % path)
		return
	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section_key := String(row[0]).strip_edges().to_lower()
		var bucket: Dictionary = _values.get(section_key, {})
		for pair_var: Variant in row[1] as Array:
			if not pair_var is Array or (pair_var as Array).size() < 2:
				continue
			var pair := pair_var as Array
			if pair[0] is String and pair[1] is String:
				bucket[String(pair[0]).strip_edges().to_lower()] = String(pair[1])
		_values[section_key] = bucket


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
