# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Challenges (M7 phase D, docs/challenges.md): the objectives and their ticking, the time limit, best times, the
## Challenge screen, starting each of the 24, the result panels, bankruptcy, saves and autosave.

const _WORLD := preload("res://scenes/world/world_view.tscn")
const _SHELL := preload("res://scenes/shell/shell.tscn")


# The challenge loops below are split in parts so tools/test_parallel.sh spreads them over its shards (each part
# starts a share of the 24 challenges; the whole loop took about 8 minutes on one shard).
const _PARTS := 6


func _import() -> String:
	return OS.get_environment("ST_IMPORT")


# A bare sim: enough for the objectives that read students, money and the clock.
func _fake_sim() -> SchoolSim:
	var sim := SchoolSim.new()
	sim.session = BuildSession.new()
	sim.rules = SimRules.new()
	return sim


func _run(specs: Array, limit := 100.0) -> ChallengeRun:
	var run := ChallengeRun.new()
	run.key = "data/challenges/easy/test.ini"
	run.time_limit = limit
	for spec: Array in specs:
		run.objectives.append({"type": spec[0], "value": str(spec[1]), "how_many": 1, "sustain": spec.size() > 2 and spec[2]})
		run.states.append(ChallengeRun.UNMET)
	return run


func _scratch_progress() -> void:
	ChallengeProgress.path = tmp_dir().path_join("progress_%d.cfg" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(tmp_dir())


func _students(sim: SchoolSim, n: int) -> void:
	sim.students.clear()
	for i in n:
		sim.students.append(Person.new())


func test_best_time_rule() -> void:
	_scratch_progress()
	var key := "data/challenges/easy/001.ini"
	check_eq(ChallengeProgress.best_time(key), -1.0, "no best before a pass")
	check(ChallengeProgress.record(key, 5.3), "the first pass is written")
	check_eq(ChallengeProgress.best_time(key.to_upper()), 5.3, "the key ignores case")
	# Only the whole day number is compared: 5 < 5.30, so a worse 5.80 replaces it.
	check(ChallengeProgress.record(key, 5.8), "5.80 beats 5.30 by day number")
	check_eq(ChallengeProgress.best_time(key), 5.8, "and is what is stored")
	check(not ChallengeProgress.record(key, 6.1), "day 6 is not below 5.80")
	check(ChallengeProgress.record(key, 4.9), "day 4 is")
	check(ChallengeProgress.record("data/challenges/easy/002.ini", 9.0), "another challenge has its own best")
	check_eq(ChallengeProgress.best_time(key), 4.9, "the first one is untouched")
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_objectives_sustain_and_the_win() -> void:
	_scratch_progress()
	var sim := _fake_sim()
	# Without sustain, ticking off stays even when the value falls back.
	var run := _run([["enrollment", 3], ["cash", 5000]])
	sim.session.ledger.money = 100
	check(not run.tick(sim) and run.states == [0, 0], "nothing met yet")
	_students(sim, 3)
	run.tick(sim)
	check_eq(run.states, [ChallengeRun.MET, ChallengeRun.UNMET], "enrollment is ticked off")
	_students(sim, 0)
	sim.session.ledger.money = 9000
	check(run.tick(sim), "the win comes on the tick the last one is met")
	check_eq(run.result, ChallengeRun.PASS, "even though enrollment fell back")
	check(not run.tick(sim), "a finished challenge is never checked again")
	# One sustained objective visited before an unmet one: when it fails it lapses, yet that tick still counts it.
	run = _run([["cash", 5000, true], ["enrollment", 2]])
	sim.session.ledger.money = 6000
	run.tick(sim)
	check_eq(run.states, [ChallengeRun.MET, ChallengeRun.UNMET], "cash met, enrollment not")
	sim.session.ledger.money = 100
	_students(sim, 2)
	check(run.tick(sim), "the lapse tick still counts the sustained objective as met: the challenge is won")
	run = _run([["cash", 5000, true], ["enrollment", 3]])
	sim.session.ledger.money = 6000
	run.tick(sim)
	sim.session.ledger.money = 100
	_students(sim, 1)
	run.tick(sim)  # lapses; enrollment is still unmet
	check_eq(run.states, [ChallengeRun.LAPSED, ChallengeRun.UNMET], "a failed sustained objective lapses")
	_students(sim, 3)
	check(not run.tick(sim), "lapsed, it counts as unmet from the next tick")
	sim.session.ledger.money = 5000
	check(run.tick(sim) and run.result == ChallengeRun.PASS, "and the challenge is won when all hold at once")
	# Negative money never meets a cash target, and cash compares whole dollars.
	run = _run([["cash", 0]])
	sim.session.ledger.money = -5
	check(not run.tick(sim), "negative money never meets a cash goal")
	# Types are matched exactly; anything else, including the retail aliases, is met at once.
	for odd in ["academics", "Cash", "nonsense"]:
		run = _run([[odd, 80]])
		check(run.tick(sim) and run.result == ChallengeRun.PASS, "%s is met from the first tick" % odd)
	# No students: the stat goals are false.
	_students(sim, 0)
	run = _run([["academic", 0]])
	check(not run.tick(sim), "a stat goal is false with no students")
	sim.session.free()
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_time_left_counts_from_day_one() -> void:
	# docs/challenges.md "Day 0": Time Left reads the limit until the bus comes, then 19.99 a second into Day 1.
	var clock := SchoolClock.new()
	clock.set_level("Beach")
	check_eq("%.2f" % (21.0 - ChallengeRun.elapsed(clock)), "21.00", "the limit on Day 0 before the first building")
	clock.start()
	clock.advance(clock.day0_length + 1.0)
	check_eq(clock.day, 1, "Day 1")
	check_eq("%.2f" % (21.0 - ChallengeRun.elapsed(clock)), "19.99", "one second into Day 1")
	clock.advance(98.0)
	check_eq("%.2f" % (21.0 - ChallengeRun.elapsed(clock)), "19.01", "Day 1 is a full 100 s")


func _part(rows: Array, part: int) -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return rows.find(row) % _PARTS == part)


func test_a_challenge_school_pays_its_day_end_income_0() -> void: _day_end_income(0)
func test_a_challenge_school_pays_its_day_end_income_1() -> void: _day_end_income(1)
func test_a_challenge_school_pays_its_day_end_income_2() -> void: _day_end_income(2)
func test_a_challenge_school_pays_its_day_end_income_3() -> void: _day_end_income(3)
func test_a_challenge_school_pays_its_day_end_income_4() -> void: _day_end_income(4)
func test_a_challenge_school_pays_its_day_end_income_5() -> void: _day_end_income(5)


func _day_end_income(part: int) -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	for row in _part(ChallengeRun.list(_import()), part):
		var run := ChallengeRun.load_from(_import(), row["key"], row["game"])
		check(run != null and bool(view.call("start_challenge", run)), "%s starts" % row["name"])
		var session: BuildSession = view.call("get_build_session")
		var sim: SchoolSim = view.call("get_school_sim")
		sim.health.disable()
		sim.events.fire_chance_per_day = 0.0
		session.clock.started = true
		while session.clock.day == 0:  # a built school's Day 0 -> 1 change pays nothing
			session.clock.advance(0.5)
		var n := sim.students.size()
		var before := session.ledger.entries.size()
		var day_len := session.clock.day_length
		session.clock.advance(day_len - session.clock.time_of_day - 0.01)
		var want := 0 if n == 0 else roundi(sim.rules.base_daily_income + n * sim.rules.daily_income_per_student
				* (0.25 + sim.star_rating() / sim.rules.points_for_one_star))  # buildings wear as the day runs
		session.clock.advance(0.02)
		var got := 0
		for e: Dictionary in session.ledger.entries.slice(before):
			if e["kind"] == "income":
				got += int(e["amount"])
		check_eq(got, want, "%s: %d students are paid by the rule at the next day end" % [row["name"], n])
	view.free()
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_time_limit_and_elapsed_time() -> void:
	_scratch_progress()
	var sim := _fake_sim()
	var clock := sim.session.clock
	var run := _run([["enrollment", 99]], 21.0)
	clock.day = 5
	clock.time_of_day = 30.7
	check_eq(ChallengeRun.elapsed(clock), 5.3, "elapsed is the day plus whole seconds in hundredths")
	clock.day = 0
	clock.time_of_day = 99.9
	check(not run.tick(sim), "Day 0 is free time")
	clock.day = 21
	clock.time_of_day = 99.0
	check(not run.tick(sim), "the last day of the limit is still playable")
	clock.day = 22
	clock.time_of_day = 0.0
	check(not run.tick(sim), "the clock must pass the limit, not reach it")
	clock.time_of_day = 1.0
	check(run.tick(sim), "just past 21 days fails")
	check_eq(run.result, ChallengeRun.FAIL, "the result is a fail")
	check_eq(run.shown_time(clock), 21.0, "the panel first says the limit")
	run.panel_closed = true
	check_eq(run.shown_time(clock), 22.01, "after PLAY the time is live")
	check_eq(run.best_time, -1.0, "a fail writes no best time")
	check(not run.tick(sim), "no late win after a fail")
	sim.session.free()
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_spawn_modifiers_apply_to_new_students_only() -> void:
	var sim := _fake_sim()
	var type := PersonType.new()
	type.traits = {"iq": Vector2i(4, 4), "athletic": Vector2i(4, 4), "friendly": Vector2i(4, 4),
			"cute": Vector2i(4, 4), "clutz": Vector2i(4, 4), "rowdy": Vector2i(4, 4)}
	sim.create_student(type, "Old", PackedInt32Array(), 0)
	var base := sim.students[0]
	var mods := ChallengeModifiers.new()
	mods.spawn_knowledge = 0.5
	mods.spawn_fitness = 1000.0
	mods.spawn_obedience = 0.0
	mods.spawn_happiness = 2.0
	sim.spawn_modifiers = mods
	sim.create_student(type, "New", PackedInt32Array(), 0)
	var fresh := sim.students[1]
	var old_stats := [base.academics, base.athletics, base.obedience, base.happiness]
	check_eq([base.academics, base.athletics, base.obedience, base.happiness], old_stats,
			"students made before keep their stats")
	check_eq(fresh.athletics, 100.0, "a huge multiplier is capped at 100")
	check_eq(fresh.obedience, 0.0, "a zero multiplier zeroes the stat")
	check_eq(fresh.happiness, minf(55.0 * 2.0, 100.0), "happiness is doubled from 55")
	sim.session.free()


# A tiny import: two challenges with the oddities of the retail files.
func _synthetic_import() -> String:
	var dir := tmp_dir().path_join("chal_import_%d" % Time.get_ticks_usec())
	for sub in ["challenges/easy", "challenges/medium", "ui"]:
		DirAccess.make_dir_recursive_absolute(dir.path_join(sub))
	var write := func(rel: String, data: Variant) -> void:
		var f := FileAccess.open(dir.path_join(rel), FileAccess.WRITE)
		f.store_string(JSON.stringify(data))
	write.call("challenges/challenges.json", [
		["CHALLENGE00", [["ObjectiveFile", "data/challenges/easy/001.ini"], ["GameFile", "data/challenges/games/e001.sts"]]],
		["CHALLENGE01",
				[["ObjectiveFile", "data/challenges/medium/001.ini"], ["GameFile", "data/challenges/games/m001.sts"]]]])
	write.call("challenges/easy/001.json", [
		["Friendly", [["Name", "Moral Crisses"], ["Description", "d1"], ["StartingCash", "777"]]],
		["Objectives", [["Difficulty", "0"], ["ObjectiveCount", "1"], ["ObjectiveTimeLimit", "14"]]],
		["Objective1", [["type", "academics"], ["value", "80"], ["sustain", "1"]]],
		["Objective2", [["type", "enrollment"], ["value", "5"]]],
		["ChallengeSpawnModifiers", [["Knowledge", "2"]]],
		["HealthModifiers", [["HealthScalar", "1.5"], ["HealthSpreadScalar", "0.5"]]],
		["DisasterModifiers", [["DisasterScalar", ".2"]]]])
	write.call("challenges/medium/001.json", [
		["Objectives", [["Difficulty", "1"], ["ObjectiveCount", "2"]]],
		["Objective1", [["type", "build"], ["value", "TennisCourtLarge"], ["howMany", "3"]]],
		["Objective2", [["type", "rating"], ["value", "2"]]]])
	write.call("ui/challenge_title_text.json", {"version": "2", "strings": {"Moral Crisses": "Moral Crisis"}})
	write.call("ui/challenge_description_text.json", {"version": "2", "strings": {"d1": "Description one."}})
	return dir


func test_challenge_files_are_read_with_the_originals_defaults() -> void:
	_scratch_progress()
	var dir := _synthetic_import()
	var rows := ChallengeRun.list(dir)
	check_eq(rows.size(), 2, "two challenges in file order")
	check_eq([rows[0]["name"], rows[0]["description"], rows[0]["difficulty"], rows[0]["starting_cash"], rows[0]["game"]],
			["Moral Crisis", "Description one.", 0, 777, "e001"], "the first row: typo fixed by the title table")
	check_eq([rows[1]["name"], rows[1]["description"], rows[1]["difficulty"], rows[1]["starting_cash"]],
			["nameless objectives", "failed to load objectives", 1, 0], "missing Friendly keys take the defaults")
	var run := ChallengeRun.load_from(dir, rows[0]["key"], "x/e001.sts")
	check_eq(run.objectives.size(), 1, "only ObjectiveCount objectives are read")
	check_eq(run.time_limit, 14.0, "the time limit")
	check(run.objectives[0]["sustain"], "sustain is on")
	check_eq(run.modifiers.spawn_knowledge, 2.0, "modifiers come along")
	var second := ChallengeRun.load_from(dir, rows[1]["key"])
	check_eq(second.time_limit, 100000.0, "no limit means 100000 days")
	check_eq([second.objectives[0]["how_many"], second.objectives[1]["how_many"]], [3, 1], "howMany defaults to 1")
	check(ChallengeRun.load_from(dir, "data/challenges/easy/zzz.ini") == null, "a missing objective file is null")
	check_eq(ChallengeRun.from_dict(run.to_dict(), dir).key, run.key, "the objective file is what is saved")
	var sim := _fake_sim()
	run.apply_to(sim)
	check_eq([sim.rules.health_scalar, sim.rules.health_spread_scalar, sim.rules.disaster_scalar], [1.5, 0.5, 0.2],
			"health and disaster scalars replace the rules'")
	check(sim.spawn_modifiers == run.modifiers, "and the spawn multipliers reach the sim")
	check(run.tick(sim) and run.result == ChallengeRun.PASS, "Spread Thin's alias: 'academics' is met at once")
	sim.session.free()
	ImportJob.remove_dir_recursive(dir)
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


# ---- with the player's import ----

func test_the_import_lists_24_challenges() -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var rows := ChallengeRun.list(_import())
	check_eq(rows.size(), 24, "24 challenges")
	for tab in 3:
		var names := rows.filter(func(r: Dictionary) -> bool: return r["difficulty"] == tab).map(
				func(r: Dictionary) -> String: return r["name"])
		check_eq(names.size(), 8, "eight in tab %d" % tab)
	check_eq(rows[0]["name"], "Relaxing 1st Day On The Job", "file order starts with Relaxing 1st Day")
	check_eq(rows[7]["name"], "Moral Crisis", "the title table fixes Moral Crisses")
	check(String(rows[0]["description"]).begins_with("You Rule the School!"), "descriptions come from their table")
	check_eq([rows[3]["starting_cash"], rows[3]["name"]], [1000, "Cheapskate Challenge"], "Cheapskate starts with $1000")
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


# Puts the school into a state where every objective of `run` is true.
func _force(view: Control, run: ChallengeRun) -> void:
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	for o in run.objectives:
		var target := String(o["value"]).to_float()
		match String(o["type"]):
			"cash":
				session.ledger.money = int(target) + 1
			"enrollment":
				while sim.students.size() < int(target):
					sim.students.append(Person.new())
			"rating":
				sim.rules.points_for_one_star = 0.001  # any points at all give the top rating
				if sim.students.is_empty():
					sim.students.append(Person.new())
				for s in sim.students:
					s.academics = 100.0
			"teacherCount":
				var type := PersonType.new()
				type.type = "Teacher"
				while (sim.staff.filter(
						func(p: Person) -> bool: return p.type != null and p.type.type == "Teacher").size() < int(target)):
					var t := Person.new()
					t.type = type
					t.is_staff = true
					sim.staff.append(t)
			"build":
				var def := session.catalog.by_unique_name(String(o["value"]))
				check(def != null, "%s names a building" % o["value"])
				for i in int(o["how_many"]):
					session._placed[100000 + session._placed.size()] = {"def": def, "node": null, "built_at": 0.0,
							"cell": Vector2i.ZERO, "rot": 0}
			"condition":
				for id: int in session.placed_ids():
					sim._repaired_at[id] = session.age_of(id)
				sim._damage.clear()
				for id in sim.grounds.decoration_ids():
					sim.grounds.set_decoration_condition(id, 1.0)
			"academic", "athletic", "happiness", "obedience":
				if sim.students.is_empty():
					sim.students.append(Person.new())
				for s in sim.students:
					s.academics = 100.0
					s.athletics = 100.0
					s.happiness = 100.0
					s.obedience = 100.0


func test_every_challenge_starts_and_can_be_passed_0() -> void: _starts_and_passes(0)
func test_every_challenge_starts_and_can_be_passed_1() -> void: _starts_and_passes(1)
func test_every_challenge_starts_and_can_be_passed_2() -> void: _starts_and_passes(2)
func test_every_challenge_starts_and_can_be_passed_3() -> void: _starts_and_passes(3)
func test_every_challenge_starts_and_can_be_passed_4() -> void: _starts_and_passes(4)
func test_every_challenge_starts_and_can_be_passed_5() -> void: _starts_and_passes(5)


func _starts_and_passes(part: int) -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	for row in _part(ChallengeRun.list(_import()), part):
		var label := String(row["name"])
		var run := ChallengeRun.load_from(_import(), row["key"], row["game"])
		check(run != null and bool(view.call("start_challenge", run)), "%s starts" % label)
		var session: BuildSession = view.call("get_build_session")
		var sim: SchoolSim = view.call("get_school_sim")
		check_eq(session.ledger.money, int(row["starting_cash"]), "%s: money is StartingCash" % label)
		check_eq([session.clock.day, session.clock.total_seconds], [0, 0.0], "%s: day 0, sim time 0" % label)
		check(view.call("get_challenge") == run and not run.objectives.is_empty(), "%s: its own objectives" % label)
		check_eq(sim.rules.health_scalar, run.modifiers.health_scalar, "%s: health scalar applied" % label)
		check_eq(sim.rules.disaster_scalar, run.modifiers.disaster_scalar, "%s: disaster scalar applied" % label)
		check(sim.spawn_modifiers == run.modifiers, "%s: spawn multipliers applied" % label)
		for id: int in session.placed_ids():
			check(session.age_of(id) >= 0.0, "%s: no building is from the future" % label)
		_force(view, run)
		run.tick(sim)
		check_eq(run.result, ChallengeRun.PASS, "%s: forcing every objective true passes" % label)
		check(ChallengeProgress.best_time(run.key) >= 0.0, "%s: its best time is recorded" % label)
	view.free()
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_pass_fail_bankruptcy_panels_and_saves() -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var saves := tmp_dir().path_join("saves_challenge_%d" % Time.get_ticks_usec())
	SaveGame.dir = saves
	var rows := ChallengeRun.list(_import())
	var cheapskate: Dictionary = rows[3]  # limit 14 days, one cash goal
	var run := ChallengeRun.load_from(_import(), cheapskate["key"], cheapskate["game"])
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	view.autosave = true
	check(bool(view.call("start_challenge", run)), "Cheapskate starts")
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	var dialog = view.get("_objectives_dialog")
	var screen: UiScreen = view.get("_objectives_screen")
	run.objectives[0]["value"] = "99999999"  # out of reach, so the school keeps running for the steps below

	# The objectives panel: description, limit, time left and no best time yet.
	dialog.set_open(true)
	dialog._process(0.0)
	check_eq(screen.text_label("time_limit").text, "14", "Time Limit is the limit in days")
	check_eq(screen.text_label("time_left").text, "14.00", "Time Left at the start")
	check(not screen.text_label("best_time").visible, "Best Time is blank")
	check_eq(screen.text_label("description").text, run.description, "the challenge's own description")
	check(screen.widget("backgroundInGame").visible and screen.widget("close").visible
			and not screen.widget("quit").visible,
			"the in-game panel has Close, not Quit and Play")
	dialog.set_open(false)

	# Autosave: not at Day 0 -> 1, then at each day change after that.
	session.clock.speed = 4
	for p in sim.staff:  # Cheapskate's wages put it in debt on Day 1; the Bankruptcy Notice would stop the clock
		p.salary = 0
	for i in 10:
		view.call("step", 10.0)
	check(session.clock.day >= 2, "days pass")
	check(SaveGame.list().any(func(i: Dictionary) -> bool: return i["name"] == "autosave"), "an autosave is written")
	var auto := SaveGame.load_save("autosave")
	check(auto["state"].has("challenge"), "and it names the challenge")
	check_eq(int(auto["info"]["day"]), session.clock.day, "at the day change")

	session.ledger.money = 5000

	# A mid-challenge save resumes the run (objective states start unmet again).
	run.states[0] = ChallengeRun.MET
	check_eq(view.call("save_game", "Mid"), OK, "saves mid-challenge")
	var money := session.ledger.money
	var day := session.clock.day
	var resumed: Control = _WORLD.instantiate()
	resumed.call("set_import_dir", _import())
	check(bool(resumed.call("load_game", SaveGame.load_save("Mid"))), "the save loads")
	var back: ChallengeRun = resumed.call("get_challenge")
	check(back != null and back.key == run.key, "the same challenge is running")
	check_eq(back.states, [ChallengeRun.UNMET], "its objectives start unmet again")
	check_eq([resumed.call("get_build_session").ledger.money, resumed.call("get_build_session").clock.day], [money, day],
			"with the day and money it had")
	check(resumed.call("get_school_sim").spawn_modifiers != null, "and its modifiers")
	resumed.free()

	# Time runs out: the fail panel opens by itself and the game waits.
	run.states[0] = ChallengeRun.UNMET
	session.clock.speed = 1
	session.clock.day = 15
	session.clock.time_of_day = 0.0
	run.result = ""
	view.call("step", 1.0)
	check_eq(run.result, ChallengeRun.FAIL, "past 14 days the challenge fails")
	check(dialog.is_forced() and screen.visible and screen.widget("backgroundLose").visible, "the fail panel is up")
	check(screen.widget("quit").visible and screen.widget("continue").visible and not screen.widget("close").visible,
			"with QUIT and PLAY")
	check_eq(session.clock.speed, 0, "paused")
	check_eq(screen.text_label("time_left").text, "14.00", "Your Time reads the limit at first")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	check(view.call("handle_key_input", key), "keys are swallowed while the panel is up")
	check_eq(session.clock.speed, 0, "Space does not resume play")
	screen.widget("continue").pressed.emit()
	check(not screen.visible and session.clock.speed > 0, "PLAY closes the panel and play continues")
	check_eq(run.result, ChallengeRun.FAIL, "the challenge stays failed")
	dialog.set_open(true)
	check(screen.widget("backgroundLose").visible, "opening Objectives again shows the fail panel")
	dialog.set_open(false)
	check_eq(ChallengeProgress.best_time(run.key), -1.0, "a fail writes no best time")

	# Bankruptcy is a loss of the school, not a challenge result; QUIT leaves while the challenge is still running.
	var quit_with_challenge := []
	view.quit_requested.connect(func() -> void: quit_with_challenge.append(view.call("get_challenge") != null))
	session.ledger.money = -500
	for i in 4:
		sim._check_bankruptcy()
	check(sim.bankrupt, "four day changes in debt lose the school")
	check(view.get("_bankruptcy_dialog").is_open(), "the Bankruptcy Notice is up")
	check_eq(run.result, ChallengeRun.FAIL, "(the time-limit fail from before is unchanged)")
	view.get("_bankruptcy_screen").widget("Quit").pressed.emit()
	check_eq(quit_with_challenge, [true], "QUIT leaves, and the shell can still see the challenge")

	# A pass: Best Time and Your Time, written once.
	view.free()
	view = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	run = ChallengeRun.load_from(_import(), cheapskate["key"], cheapskate["game"])
	check(bool(view.call("start_challenge", run)), "Cheapskate starts again")
	sim = view.call("get_school_sim")
	session = view.call("get_build_session")
	dialog = view.get("_objectives_dialog")
	screen = view.get("_objectives_screen")
	session.clock.day = 3
	session.clock.time_of_day = 12.5
	session.ledger.money = 20000
	view.call("step", 1.0)
	check_eq(run.result, ChallengeRun.PASS, "enough cash passes")
	check(screen.widget("backgroundWin").visible and dialog.is_forced(), "the pass panel is up")
	check_eq([screen.text_label("time_left").text, screen.text_label("best_time").text], ["3.13", "3.13"],
			"Best Time and Your Time")
	check_eq(ChallengeProgress.best_time(run.key), 3.13, "the best time is stored")
	screen.widget("quit").pressed.emit()  # QUIT with nobody listening just clears the school
	view.free()
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = "user://saves"
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_challenge_screen() -> void:
	var import_dir := _import()
	if import_dir.is_empty() or not FileAccess.file_exists(import_dir.path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var rows := ChallengeRun.list(import_dir)
	ChallengeProgress.record(String(rows[1]["key"]), 7.25)  # "Hire Your Teachers!!" has been passed
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	UserSettings.path = tmp_dir().path_join("challenge_settings.cfg")
	var shell := _SHELL.instantiate()
	shell.import_dir = import_dir
	tree.root.add_child(shell)
	UserSettings.path = "user://settings.cfg"
	(shell.get_node("shell_main") as UiScreen).widget("Play").pressed.emit()
	(shell.get_node("shell_playselect") as UiScreen).widget("Challenge").pressed.emit()
	var screen := shell.get_node_or_null("shell_challenge") as UiScreen
	check(screen != null, "the Challenge screen opens")
	if screen == null:
		shell.free()
		return
	var names: PackedStringArray = screen.text_label("challenge_list_rows").text.split("\n")
	check_eq(names.size(), 8, "eight rows in the first tab")
	check_eq(names[0], "Relaxing 1st Day On The Job", "in file order")
	check(screen.widget("hilite", 0).selected and screen.widget("Difficulty1").selected, "row 1 and tab 1 start selected")
	check(screen.text_label("description").text.begins_with("You Rule the School!"), "its description shows")
	check(screen.widget("Check", 1).selected and not screen.widget("Check", 0).selected,
			"a check mark where a best time exists")
	screen.widget("hilite", 1).pressed.emit()
	check(screen.text_label("description").text.ends_with("\n\nBest time:  7.25"), "the best time follows a blank line")
	screen.widget("Difficulty3").pressed.emit()
	check_eq(screen.text_label("challenge_list_rows").text.split("\n")[1], "Fast Cash Challenge",
			"tab 17-24 lists the advanced challenges")
	check(screen.widget("hilite", 1).selected and not screen.widget("Check", 1).selected,
			"the row index survives a tab change")
	screen.widget("Difficulty2").pressed.emit()
	screen.widget("hilite", 3).pressed.emit()
	check(screen.widget("hilite", 3).selected and not screen.widget("hilite", 1).selected, "one row is selected at a time")
	# START starts the selected challenge; QUIT from it returns here with the first row selected.
	screen.widget("Start").pressed.emit()
	for frame in 4:
		await tree.process_frame
	var view := shell.get_node_or_null("WorldView")
	check(view != null and view.call("get_challenge") != null, "START opens the challenge")
	if view != null:
		check_eq(view.call("get_challenge").name, rows[11]["name"], "the selected one (row 4 of tab 2)")
		check(bool(view.get("autosave")), "play from the shell autosaves")
		view.call("_on_bankruptcy_quit")
		var back := shell.get_node_or_null("shell_challenge") as UiScreen
		check(back != null and back.widget("hilite", 0).selected, "QUIT goes to the Challenge screen, first row selected")
	shell.free()
	DirAccess.remove_absolute(ChallengeProgress.path)
	ChallengeProgress.path = "user://progress.cfg"


func test_a_built_challenge_school_moves_no_money_at_its_day_0_end() -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	_scratch_progress()
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	for row in ChallengeRun.list(_import()):
		if not String(row["game"]).contains("e004"):  # Cheapskate Challenge, measured in the original
			continue
		var run := ChallengeRun.load_from(_import(), row["key"], row["game"])
		check(bool(view.call("start_challenge", run)), "Cheapskate starts")
		var session: BuildSession = view.call("get_build_session")
		var sim: SchoolSim = view.call("get_school_sim")
		sim.health.disable()
		sim.events.fire_chance_per_day = 0.0
		while session.clock.day == 0:
			view.call("step", 0.5)
		check_eq(session.ledger.money, 1000, "no salaries, running costs or income at the Day 0 -> 1 change")
		check(not sim.bankrupt, "so no bankruptcy notice on Day 1")
		while session.clock.day == 1:
			view.call("step", 0.5)
		check(session.ledger.money < -14000 and session.ledger.money > -18000,
				"Day 1 -> 2 is charged as an 11-student day (the original: -$14,739): %d" % session.ledger.money)
	view.free()
