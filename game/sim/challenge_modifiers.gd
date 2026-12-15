class_name ChallengeModifiers
extends RefCounted
## Rule multipliers an imported challenge JSON applies on top of SimRules (docs/challenges.md, "Modifiers"):
## apply_to() sets the health and disaster scalars, the spawn multipliers scale each newly created student.
##
## A challenge file is a KvText-style JSON array of [section, [[key, value], ...]] rows, the
## same shape as the other imported INIs. Missing files, sections and keys keep the Instant
## Action default of 1.0 with no errors.

## Disaster multiplier ([DisasterModifiers] DisasterScalar).
var disaster_scalar := 1.0
## Health multiplier ([HealthModifiers] HealthScalar).
var health_scalar := 1.0
## Health spread multiplier ([HealthModifiers] HealthSpreadScalar).
var health_spread_scalar := 1.0
## Multiplier on the knowledge of students who arrive ([ChallengeSpawnModifiers] Knowledge).
var spawn_knowledge := 1.0
## Multiplier on the fitness of students who arrive ([ChallengeSpawnModifiers] Fitness).
var spawn_fitness := 1.0
## Multiplier on the obedience of students who arrive ([ChallengeSpawnModifiers] Obedience).
var spawn_obedience := 1.0
## Multiplier on the happiness of students who arrive ([ChallengeSpawnModifiers] Happiness).
var spawn_happiness := 1.0

## Every value keyed by lowercased section, then lowercased key.
var _values: Dictionary = {}


## Loads the challenge JSON at json_path. A missing or invalid file keeps every default.
static func load_from(json_path: String) -> ChallengeModifiers:
	var modifiers := ChallengeModifiers.new()
	modifiers._load_file(_resolve_path(json_path))
	modifiers.disaster_scalar = modifiers.get_value("DisasterModifiers", "DisasterScalar", modifiers.disaster_scalar)
	modifiers.health_scalar = modifiers.get_value("HealthModifiers", "HealthScalar", modifiers.health_scalar)
	modifiers.health_spread_scalar = \
			modifiers.get_value("HealthModifiers", "HealthSpreadScalar", modifiers.health_spread_scalar)
	modifiers.spawn_knowledge = modifiers.get_value("ChallengeSpawnModifiers", "Knowledge", modifiers.spawn_knowledge)
	modifiers.spawn_fitness = modifiers.get_value("ChallengeSpawnModifiers", "Fitness", modifiers.spawn_fitness)
	modifiers.spawn_obedience = modifiers.get_value("ChallengeSpawnModifiers", "Obedience", modifiers.spawn_obedience)
	modifiers.spawn_happiness = modifiers.get_value("ChallengeSpawnModifiers", "Happiness", modifiers.spawn_happiness)
	return modifiers


## Sets the health and disaster scalars of `rules`, replacing simulation.ini's values.
func apply_to(rules: SimRules) -> void:
	rules.health_scalar = health_scalar
	rules.health_spread_scalar = health_spread_scalar
	rules.disaster_scalar = disaster_scalar


## True if the file has a section of that name (case-insensitive).
func has_section(section: String) -> bool:
	return _values.has(section.strip_edges().to_lower())


## The text at section/key (case-insensitive), or default when it is absent.
func get_string(section: String, key: String, default := "") -> String:
	var bucket: Dictionary = _values.get(section.strip_edges().to_lower(), {})
	return String(bucket.get(key.strip_edges().to_lower(), default))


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
		return  # every default is the original's Instant Action value
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("ChallengeModifiers: invalid JSON in %s" % path)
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
