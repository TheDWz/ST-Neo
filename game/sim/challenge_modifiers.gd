class_name ChallengeModifiers
extends IniValues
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


## Loads the challenge JSON at json_path. A missing or invalid file keeps every default.
static func load_from(json_path: String) -> ChallengeModifiers:
	var modifiers := ChallengeModifiers.new()
	modifiers._load_file(Paths.absolute(json_path))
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


func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		return  # every default is the original's Instant Action value
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		push_warning("ChallengeModifiers: invalid JSON in %s" % path)
		return
	add_rows(parsed)
