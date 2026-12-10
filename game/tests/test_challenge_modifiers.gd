extends TestCase
## Unit tests for ChallengeModifiers fixtures, plus ST_IMPORT challenge data validation.

## The Instant Action value of every modifier.
const _DEFAULTS := {
	"disaster_scalar": 1.0,
	"health_scalar": 1.0,
	"health_spread_scalar": 1.0,
	"spawn_knowledge": 1.0,
	"spawn_fitness": 1.0,
	"spawn_obedience": 1.0,
	"spawn_happiness": 1.0,
}

## Values the fixture writes; every one differs from its default.
const _FIXTURE := {
	"disaster_scalar": 2.5,
	"health_scalar": 0.5,
	"health_spread_scalar": 0.25,
	"spawn_knowledge": 0.8,
	"spawn_fitness": 0.6,
	"spawn_obedience": 0.4,
	"spawn_happiness": 0.2,
}


func test_fixture_values() -> void:
	var modifiers := ChallengeModifiers.load_from("res://tests/fixtures/challenge_modifiers.json")
	for field: String in _FIXTURE:
		check_eq(modifiers.get(field), _FIXTURE[field], "%s loaded from the fixture" % field)


func test_missing_file_keeps_defaults() -> void:
	var dir := TestCase.tmp_dir().path_join("challenge_modifiers_missing")
	ImportJob.remove_dir_recursive(dir)

	var modifiers := ChallengeModifiers.load_from(dir.path_join("no_such_challenge.json"))
	for field: String in _DEFAULTS:
		check_eq(modifiers.get(field), _DEFAULTS[field], "%s default" % field)

	ImportJob.remove_dir_recursive(dir)


func test_missing_section_and_key_keep_defaults() -> void:
	var dir := TestCase.tmp_dir().path_join("challenge_modifiers_partial")
	ImportJob.remove_dir_recursive(dir)
	check(DirAccess.make_dir_recursive_absolute(dir) == OK, "make fixture directory")
	var f := FileAccess.open(dir.path_join("partial.json"), FileAccess.WRITE)
	check(f != null, "open partial.json")
	if f != null:
		f.store_string(JSON.stringify([
			["healthmodifiers", [["healthscalar", "0.5"]]],
			["DisasterModifiers", [["OtherKey", "9"]]],
		]))
		f.close()

	var modifiers := ChallengeModifiers.load_from(dir.path_join("partial.json"))
	check_eq(modifiers.health_scalar, 0.5, "health_scalar from a lowercased section")
	check_eq(modifiers.health_spread_scalar, 1.0, "missing key keeps its default")
	check_eq(modifiers.disaster_scalar, 1.0, "missing section key keeps its default")
	check_eq(modifiers.spawn_knowledge, 1.0, "missing section keeps its default")

	ImportJob.remove_dir_recursive(dir)


func test_imported_challenges() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var challenges := imp_dir.path_join("challenges")
	var loaded := 0
	for difficulty: String in ["easy", "medium", "hard"]:
		var dir := challenges.path_join(difficulty)
		check(DirAccess.dir_exists_absolute(dir), "%s exists" % dir)
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".json"):
				continue
			var modifiers := ChallengeModifiers.load_from(dir.path_join(file))
			check(modifiers != null, "%s/%s loads" % [difficulty, file])
			loaded += 1
	check(loaded > 0, "found challenge files under %s" % challenges)

	var easy_002 := ChallengeModifiers.load_from(challenges.path_join("easy/002.json"))
	check_eq(easy_002.disaster_scalar, 1.0, "easy/002.json DisasterScalar")
