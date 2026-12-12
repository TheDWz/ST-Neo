# SPDX-License-Identifier: GPL-3.0-or-later
class_name ChallengeRun
extends RefCounted
## A challenge in play, as docs/challenges.md measured it: the objectives of its INI, ticked off on every sim
## tick, the win, and the time limit. Built from the import's challenge JSON; only the objective file's name
## is saved (objective states restart unmet on a load, as in the original).

const UNMET := 0
const MET := 1
## Met once, but its sustained condition has failed since.
const LAPSED := 2
const PASS := "pass"
const FAIL := "fail"
const _OBJECTIVES_DIR := "data/challenges/"

## The objective file as challenges.ini writes it (data/challenges/easy/001.ini): the key of its best time.
var key := ""
var game := ""  # the starting school's file name, without extension
var name := ""
var description := ""
var difficulty := 0
var starting_cash := 0
## In days (ObjectiveTimeLimit, 100000 when the file has none).
var time_limit := 100000.0
## {type: String, value: String, how_many: int, sustain: bool}
var objectives: Array[Dictionary] = []
var states: Array[int] = []
var modifiers: ChallengeModifiers
## "" while playing, then PASS or FAIL for good.
var result := ""
## Elapsed time at the result (a fail reads as the limit: the original's panel showed Your Time 21.00 at 21 days).
var result_time := 0.0
## The best time of this challenge (-1 when none), as stored once the result is known.
var best_time := -1.0
## True once the player has closed the result panel. A fail then shows the live time (observed in the original).
var panel_closed := false


## Every challenge of the import in challenges.ini order, as {index, key, game, name, description, difficulty,
## starting_cash, best_time}. Empty without an import.
static func list(import_dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index := ChallengeModifiers.load_from(import_dir.path_join("challenges/challenges.json"))
	var titles := StringTable.load_from(import_dir, ["ui/challenge_title_text.json"])
	var descriptions := StringTable.load_from(import_dir, ["ui/challenge_description_text.json"])
	var i := 0
	while index.has_section("CHALLENGE%02d" % i):
		var section := "CHALLENGE%02d" % i
		var run := _load(import_dir, index.get_string(section, "ObjectiveFile"), index.get_string(section, "GameFile"),
				titles, descriptions)
		out.append({"index": i, "key": run.key, "game": run.game, "name": run.name, "description": run.description,
				"difficulty": run.difficulty, "starting_cash": run.starting_cash, "best_time": run.best_time})
		i += 1
	return out


## The run for the objective file `objective_file` (as challenges.ini writes it), or null if the import lacks it.
static func load_from(import_dir: String, objective_file: String, game_file := "") -> ChallengeRun:
	var run := _load(import_dir, objective_file, game_file, StringTable.load_from(import_dir,
			["ui/challenge_title_text.json"]), StringTable.load_from(import_dir, ["ui/challenge_description_text.json"]))
	return run if run.modifiers.has_section("Objectives") else null


## Back from to_dict(): {} or a file the import lacks gives null.
static func from_dict(d: Dictionary, import_dir: String) -> ChallengeRun:
	return load_from(import_dir, String(d["key"])) if d.has("key") else null


func to_dict() -> Dictionary:
	return {"key": key}


## Sets the modifiers' scalars and spawn multipliers on a freshly loaded school.
func apply_to(sim: SchoolSim) -> void:
	modifiers.apply_to(sim.rules)
	sim.spawn_modifiers = modifiers


## Elapsed time as the Objectives panel shows it: the day plus the whole seconds into it, hundredths.
static func elapsed(clock: SchoolClock) -> float:
	return clock.day + floorf(clock.time_of_day) / 100.0


## What the panel's Your Time field shows now.
func shown_time(clock: SchoolClock) -> float:
	return result_time if result == PASS or (result == FAIL and not panel_closed) else elapsed(clock)


## Checks the objectives once (call it on every sim tick). True on the tick that ends the challenge.
func tick(sim: SchoolSim) -> bool:
	if not result.is_empty():
		return false
	var all_met := true
	for i in objectives.size():
		var o := objectives[i]
		if states[i] == MET:
			if o["sustain"] and not _passes(o, sim):
				states[i] = LAPSED  # this tick still counts as met
		elif _passes(o, sim):
			states[i] = MET
		else:
			all_met = false
	var clock := sim.session.clock
	if all_met:
		result = PASS
		result_time = elapsed(clock)
		if ChallengeProgress.record(key, result_time):
			best_time = ChallengeProgress.best_time(key)
		return true
	# The clock runs from Day 1 at sim time 0; Day 0 is free time.
	var sim_time := maxi(clock.day - 1, 0) * clock.day_length + clock.time_of_day
	if sim_time > time_limit * clock.day_length:
		result = FAIL
		result_time = time_limit
		return true
	return false


# The measured value against its target, as the table of types in docs/challenges.md has it.
func _passes(o: Dictionary, sim: SchoolSim) -> bool:
	var session := sim.session
	var target := String(o["value"]).to_float()
	match String(o["type"]):
		"enrollment":
			return sim.students.size() >= target
		"rating":
			return sim.star_rating() >= target
		"cash":
			return session.ledger.money >= 0 and session.ledger.money >= target
		"academic":
			return sim.stat_percent("academics") >= target and not sim.students.is_empty()
		"athletic":
			return sim.stat_percent("athletics") >= target and not sim.students.is_empty()
		"happiness":
			return sim.stat_percent("happiness") >= target and not sim.students.is_empty()
		"obedience":
			return sim.stat_percent("obedience") >= target and not sim.students.is_empty()
		"condition":
			return sim.facilities() >= target
		"teacherCount":
			return sim.staff.filter(func(p: Person) -> bool:
				return p.type != null and p.type.type in ["Teacher", "Coach"]).size() >= target
		"build":
			var def := session.catalog.by_unique_name(String(o["value"]))
			return def != null and session.built_count(def) >= int(o["how_many"])
		"buildDecorations":
			# shortcut: every decoration counts; which objects are the original's decoration class isn't known.
			return session.placed_ids().filter(func(id: int) -> bool:
				return session.def_of(id).is_decoration).size() >= int(o["how_many"])
		"health":
			# shortcut: Person has no health value; the share of students without an illness stands in.
			return not sim.students.is_empty() and 100.0 * sim.students.filter(func(s: Person) -> bool:
				return s.illness == 0).size() / sim.students.size() >= target
		"allBuildings":
			var standing := {}
			for id: int in session.placed_ids():
				standing[session.def_of(id).id] = true
			return session.catalog.all().all(func(d: BuildingDef) -> bool: return d.is_decoration or standing.has(d.id))
		"event":
			return sim.offers.slots.has(int(target))
	return true  # any other type is met from the first tick


static func _load(import_dir: String, objective_file: String, game_file: String, titles: StringTable,
		descriptions: StringTable) -> ChallengeRun:
	var run := ChallengeRun.new()
	run.key = objective_file
	run.game = game_file.get_file().get_basename()
	var rel := objective_file
	if rel.to_lower().begins_with(_OBJECTIVES_DIR):
		rel = rel.substr(_OBJECTIVES_DIR.length())
	var m := ChallengeModifiers.load_from(import_dir.path_join("challenges").path_join(rel.get_basename() + ".json"))
	run.modifiers = m
	run.name = titles.lookup(m.get_string("Friendly", "Name", "nameless objectives"))
	run.description = descriptions.lookup(m.get_string("Friendly", "Description", "failed to load objectives"))
	run.starting_cash = int(m.get_value("Friendly", "StartingCash", 0.0))
	run.difficulty = int(m.get_value("Objectives", "Difficulty", 0.0))
	run.time_limit = m.get_value("Objectives", "ObjectiveTimeLimit", 100000.0)
	for n in int(m.get_value("Objectives", "ObjectiveCount", 0.0)):  # sections past the count are ignored
		var section := "Objective%d" % (n + 1)
		run.objectives.append({"type": m.get_string(section, "type"), "value": m.get_string(section, "value", "0"),
				"how_many": int(m.get_value(section, "howMany", 1.0)), "sustain": m.get_value(section, "sustain", 0.0) != 0.0})
		run.states.append(UNMET)
	run.best_time = ChallengeProgress.best_time(objective_file)
	return run
