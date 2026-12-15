extends TestCase
## SchoolSim against numbers measured in the original (docs/plans/m5-people.md, "Oracle findings").


func _student(obedience: float, academics: float, athletics: float, happiness: float) -> Person:
	var s := Person.new()
	s.obedience = obedience
	s.academics = academics
	s.athletics = athletics
	s.happiness = happiness
	return s


# One school day: `class_s` seconds of class with `teacher`, then the rest of 100 s without.
func _day(s: Person, teacher: Person, idle: bool, class_s := 70) -> void:
	var r := SimRules.new()
	for t in 100:
		SchoolSim.step_student(s, teacher if t < class_s else null, idle, r, 1.0)


func test_untaught_day_is_pure_decay() -> void:
	# Chris Alexander, Day 20 -> 21 of the second run (classroom no longer teaching).
	var s := _student(55.049, 27.571, 53.065, 53.249)
	_day(s, null, true)
	check(absf(s.obedience - 50.048) < 0.05, "obedience -5.00 a day (got %.3f)" % s.obedience)
	check(absf(s.academics - 20.069) < 0.05, "academics -7.50 a day (got %.3f)" % s.academics)
	check(absf(s.athletics - 46.061) < 0.05, "athletics -7.00 a day (got %.3f)" % s.athletics)
	check(absf(s.happiness - 34.448) < 0.5, "happiness about -18.8 a day (got %.3f)" % s.happiness)


func test_taught_day_matches_the_original() -> void:
	# Erin Rogers, Day 2 -> 3 of the second run: teacher skill 3, strictness 8, fun 1.
	var t := Person.new()
	t.skill = 3
	t.strictness = 8
	t.fun = 1
	var s := _student(59.969, 53.325, 42.249, 57.576)
	_day(s, t, false)
	check(absf(s.obedience - 74.008) < 2.0, "obedience %.2f, original 74.01" % s.obedience)
	check(absf(s.academics - 83.777) < 2.0, "academics %.2f, original 83.78" % s.academics)
	check(absf(s.athletics - 36.994) < 1.0, "athletics %.2f, original 36.99" % s.athletics)
	check(absf(s.happiness - 56.266) < 1.5, "happiness %.2f, original 56.27" % s.happiness)


func test_dropping_out_and_rolls() -> void:
	var s := _student(50.0, 50.0, 0.0, 50.0)
	check(s.wants_to_leave(), "a stat at 0 means leaving")
	s.athletics = 1.0
	check(not s.wants_to_leave(), "all stats above 0 means staying")
	var type := PersonType.new()
	type.traits = {"iq": Vector2i(2, 7), "athletic": Vector2i(2, 7), "friendly": Vector2i(2, 7),
			"cute": Vector2i(3, 7), "clutz": Vector2i(3, 7), "rowdy": Vector2i(3, 7)}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 50:
		var p := Person.roll_student(type, rng)
		check(p.traits[0] >= 2 and p.traits[0] <= 7 and p.traits[3] >= 3, "traits within the ranges")
		check(p.academics >= 0.0 and p.academics <= 100.0 and p.happiness == 55.0, "arrival stats in range")
	var teacher_type := PersonType.new()
	teacher_type.type = "Teacher"
	var teacher := Person.roll_staff(teacher_type, rng)
	check(teacher.is_staff and teacher.salary >= 100 and teacher.skill <= 10, "staff roll")


func test_facilities_wear_down_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var math := session.catalog.by_unique_name("MathSmall")
	check(session.place(math, session.grid.size / 2, 0) > 0, "portable classroom placed")
	check_eq(sim.facilities(), 100, "a new building scores 100")
	session.clock.advance(400.0)
	check(absf(sim.facilities() - 89) <= 1, "four days of wear read %d" % sim.facilities())
	session.free()
	world.free()


func test_report_card_truncates_percentages() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	# 100 x sqrt(0.50) = 70.71: the card shows 70, not 71.
	sim.students.append(_student(50.0, 50.0, 50.0, 50.0))
	var card := sim.report_card()
	check_eq(card["academics"], 70, "academics truncates 70.71 to 70")
	check_eq(card["athletics"], 70, "athletics truncates 70.71 to 70")
	check_eq(card["obedience"], 70, "obedience truncates 70.71 to 70")
	check_eq(card["happiness"], 70, "happiness truncates 70.71 to 70")
	session.free()
	world.free()


# First free cell along a row from `start`, so tests don't depend on the Farmland layout.
static func _place_first_free(session: BuildSession, def: BuildingDef, start: Vector2i) -> int:
	for dx in range(0, 24):
		var c := start + Vector2i(dx, 0)
		if session.check(def, c, 0).is_empty():
			return session.place(def, c, 0)
	return 0


func test_facilities_pool_buildings_and_wearing_decorations() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var center := session.grid.size / 2
	check(session.place(session.catalog.by_unique_name("MathSmall"), center, 0) > 0, "classroom placed")
	var tree := _place_first_free(session, session.catalog.get_def("Tree1"), center + Vector2i(6, 0))
	check(tree > 0, "tree placed")
	# Buildings and decorations pool: (1.0 + 0.5) / 2 = 0.75, and 100 x sqrt(0.75) = 86.6 shows 86.
	sim.grounds.set_decoration_condition(tree, 0.5)
	check_eq(sim.facilities(), 86, "a worn tree pools with the classroom (truncated 86.6)")
	# Fountains never wear, so they don't count even when placed.
	var fountain := _place_first_free(session, session.catalog.get_def("Fountain2"), center + Vector2i(-6, 0))
	check(fountain > 0, "fountain placed")
	check_eq(sim.facilities(), 86, "a fountain does not change facilities")
	session.free()
	world.free()


func test_school_day_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var math := session.catalog.by_unique_name("MathSmall")
	check(session.place(math, session.grid.size / 2, 0) > 0, "portable classroom placed")
	check_eq(sim.capacity(), 10, "Portable Math seats 10, as the original's info panel says")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 3
	teacher.strictness = 8
	teacher.fun = 1
	teacher.salary = 533
	sim.hire(teacher)
	for t in int(session.clock.day0_length):  # Day 0: the bus trip
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(sim.students.size(), 10, "students arrive when the bus does, up to capacity")
	check_eq(session.ledger.money, 8000 - 1500 - 30 - 533, "Day 0: classroom, running cost, salary, no income")
	var before := session.ledger.money
	var acad := 0.0
	for s in sim.students:
		acad += s.academics
	for t in 99:  # Day 1, up to the last second
		session.clock.advance(1.0)
		sim.advance(1.0)
	var stars := sim.star_rating()
	session.clock.advance(1.0)  # the day change; the school is as it stood a moment ago
	var income := session.ledger.money - before + 30 + 533
	check_eq(income, roundi(2000.0 + 10 * 250.0 * (0.25 + stars / 5.0)),
			"a day's income for 10 students at %.2f stars" % stars)
	sim.advance(1.0)
	var gained := 0.0
	for s in sim.students:
		gained += s.academics
	check(gained > acad, "the class learned")
	session.free()
	world.free()


func test_break_errands_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 3)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var mid := session.grid.size / 2
	check(session.place(session.catalog.by_unique_name("MathSmall"), mid, 0) > 0, "classroom")
	var potty := session.place(session.catalog.by_unique_name("Port_o_potty"), mid + Vector2i(20, 0), 0)
	var soda := session.place(session.catalog.by_unique_name("SodaMachineA"), mid + Vector2i(-20, 0), 0)
	check(potty > 0 and soda > 0, "restroom and food placed")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 5
	sim.hire(teacher)
	for t in int(session.clock.day0_length):  # the bus trip
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(sim.students.size(), 10, "students enrolled")
	for s in sim.students:
		s.bladder = 0.9
		s.hunger = 0.6
	sim.students[0].bladder = 0.0
	while session.clock.phase() != "break":
		session.clock.advance(1.0)
		sim.advance(1.0)
	sim.advance(0.01)
	check(sim.students[1].goal_kind == "wee" and sim.students[1].goal_building == potty, "the fullest need wins")
	check(sim.students[0].goal_kind == "eat" and sim.students[0].goal_building == soda, "hungry goes to food")
	var happy := sim.students[1].happiness
	while session.clock.phase() == "break":
		session.clock.advance(1.0)
		sim.advance(1.0)
	sim.advance(0.01)
	check(sim.students[1].bladder < 0.01 and sim.students[1].goal_kind.is_empty(), "the need is met after break")
	check(sim.students[1].happiness > happy, "meeting a need cheers a student up")
	session.free()
	world.free()


func test_gym_day_matches_the_original() -> void:
	var r := SimRules.new()
	var coach := Person.new()
	coach.type = PersonType.new()
	coach.type.type = "Coach"
	coach.strictness = 7
	coach.skill = 4
	var s := Person.new()
	s.athletics = 40.0
	s.obedience = 40.0
	s.academics = 40.0
	s.happiness = 40.0
	for t in 70:
		SchoolSim.step_student(s, coach, false, r, 1.0)
	for t in 30:
		SchoolSim.step_student(s, null, false, r, 1.0)
	# The original's full gym days: athletics +30.5, obedience +15.4, academics -2.0, happiness -0.2.
	check(absf(s.athletics - 70.5) < 1.5, "athletics %.1f" % s.athletics)
	check(absf(s.obedience - 55.4) < 1.5, "obedience %.1f" % s.obedience)
	check(absf(s.academics - 38.0) < 1.0, "academics %.1f" % s.academics)
	check(absf(s.happiness - 39.8) < 1.0, "happiness %.1f" % s.happiness)


func test_gym_repairs_and_offices_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 5)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var mid := session.grid.size / 2
	var room := session.place(session.catalog.by_unique_name("MathSmall"), mid, 0)
	var gym := session.place(session.catalog.by_unique_name("GenericGym"), mid + Vector2i(25, 0), 0)
	check(room > 0 and gym > 0, "classroom and gym placed")
	check_eq(sim.seats(session.def_of(gym)), 12, "the gym's active spots, not its bleachers")
	for staff_type in ["Teacher", "Coach"]:
		var p := Person.new()
		p.type = sim.people.staff_of_type(staff_type)[0]
		check(sim.hire(p), "hire " + staff_type)
	check_eq(sim.capacity(), 22, "classroom 10 + gym 12, as the original filled")
	var worker := Person.new()
	worker.type = sim.people.staff_of_type("Maintainance")[0]
	check(not sim.hire(worker), "no maintenance office, no maintenance worker")
	var office := session.place(session.catalog.by_unique_name("MaintenanceSmall"), mid + Vector2i(0, 25), 0)
	check(office > 0, "office placed")
	check_eq(sim.office_slots("Maintainance"), 2, "small office: 2 slots")
	check(sim.hire(worker), "hired once there is an office")
	for t in 1000:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check(sim.students.size() == 22, "students fill both rooms: %d" % sim.students.size())
	for id in [room, gym, office]:
		check(sim.condition(id) > 0.9, "repaired: %.2f" % sim.condition(id))
	var in_gym := 0
	for s in sim.students:
		if sim.classroom_of(s) == gym:
			in_gym += 1
	check_eq(in_gym, 12, "twelve students in the gym")
	session.free()
	world.free()


func test_support_staff_keep_ini_stats() -> void:
	var t := PersonType.new()
	t.type = "Maintainance"
	t.skill = 8
	t.salary = 200
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in 20:
		var p := Person.roll_staff(t, rng)
		check(p.skill == 8 and p.fun == 0 and p.salary >= 200 and p.salary <= 300, "INI stats, salary %d" % p.salary)


func _staffer(kind: String, fun: int, strictness: int, skill: int) -> Person:
	var p := Person.new()
	p.type = PersonType.new()
	p.type.type = kind
	p.fun = fun
	p.strictness = strictness
	p.skill = skill
	return p


func _class_of(n: int, obedience: float, academics: float, athletics: float, happiness: float) -> Array[Person]:
	var out: Array[Person] = []
	for i in n:
		var s := Person.new()
		s.obedience = obedience
		s.academics = academics
		s.athletics = athletics
		s.happiness = happiness
		out.append(s)
	return out


func _rating_sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	var principal := _staffer("Principal", 9, 9, 9)  # the principal's stats must not count
	sim.staff.append(principal)
	return sim


# A placed object for the rating: a StarRatingBonus of 1 and no model.
func _place_fake(sim: SchoolSim, decoration: bool, id: int) -> void:
	var def := BuildingDef.new()
	def.is_decoration = decoration
	def.bonuses["star_rating"] = 1.0
	sim.session._placed[id] = {"def": def, "node": null, "built_at": 0.0, "cell": Vector2i.ZERO, "rot": 0}
	if decoration:
		sim.grounds._deco_cond[id] = 1.0


# One day change with `n` students in a school rated `stars` (only the buildings' part counts, via one object);
# returns what the ledger earned. The principal is not paid, so nothing else moves money.
func _income_after_day_change(n: int, stars: float) -> int:
	var sim := _rating_sim()
	sim.staff.clear()
	for s in _class_of(n, 100.0, 100.0, 100.0, 100.0):
		sim.students.append(s)
	sim.rules.student_stats_limit = 0.0  # a limit of 0 makes a part 0
	sim.rules.teacher_stats_limit = 0.0
	sim.rules.building_stats_scaler = 1.0
	sim.rules.building_stats_limit = 1000.0
	var def := BuildingDef.new()
	def.bonuses["star_rating"] = stars * sim.rules.points_for_one_star / 0.85  # a new object counts 0.85 x its bonus
	sim.session._placed[1] = {"def": def, "node": null, "built_at": 0.0, "cell": Vector2i.ZERO, "rot": 0}
	check(absf(sim.star_rating() - stars) < 1e-6, "rated %.2f stars (got %.4f)" % [stars, sim.star_rating()])
	var before := sim.session.ledger.money
	sim.session.clock.day_ended.emit(1)
	var got := sim.session.ledger.money - before
	sim.session._placed.clear()
	sim.session.free()
	return got


func test_daily_income_rule() -> void:
	# docs/star_rating.md "Daily income": 2000 + n x 250 x (0.25 + stars / 5) = 2000 + 62.5 n + 50 n stars.
	for case: Array in [[1, 0.29], [10, 0.42], [50, 2.0], [127, 3.81]]:
		var n: int = case[0]
		var stars: float = case[1]
		check_eq(_income_after_day_change(n, stars), roundi(2000.0 + 62.5 * n + 50.0 * n * stars),
				"%d students at %.2f stars" % [n, stars])
	check_eq(_income_after_day_change(0, 2.0), 0, "no students: no income at all, not even the base")


func test_star_rating_parts() -> void:
	var sim := _rating_sim()
	check_eq(sim.star_rating(), 0.0, "an empty school with only a principal rates 0")
	for s in _class_of(100, 100.0, 100.0, 100.0, 100.0):
		sim.students.append(s)
	# 140 x sqrt(1) x (0.025 + 0.025 + 0.01 + 0.025) = 11.9 points over 5.
	check(absf(sim.star_rating() - 11.9 / 5.0) < 1e-4, "100 students at 100%%: %.4f" % sim.star_rating())
	sim.staff.append(_staffer("Teacher", 10, 10, 10))  # (30 / 10) x 2 / 2 staff = 3 points
	check(absf(sim.star_rating() - 14.9 / 5.0) < 1e-4,
			"a teacher adds the average over all staff: %.4f" % sim.star_rating())
	sim.staff[0].fun = 0  # the principal's stats never matter
	sim.staff[0].skill = 0
	check(absf(sim.star_rating() - 14.9 / 5.0) < 1e-4, "the principal's stats do not matter")
	sim.rules.student_stats_limit = 0.0
	sim.rules.teacher_stats_limit = 0.0
	check_eq(sim.star_rating(), 0.0, "a limit of 0 makes the part 0")
	sim.session.free()


func test_star_rating_buildings() -> void:
	var sim := _rating_sim()
	_place_fake(sim, false, 1)
	_place_fake(sim, true, 2)
	# 0.9 x (1 x 0.85 + 1 x 0.85) over 5.
	check(absf(sim.star_rating() - 0.9 * 1.7 / 5.0) < 1e-4, "new objects: %.4f" % sim.star_rating())
	var before := sim.star_rating()
	sim.grounds._deco_cond[2] = 0.0  # a rotten decoration counts -0.15
	check(sim.star_rating() < before, "a rotten decoration lowers the total")
	check(absf(sim.star_rating() - 0.9 * (0.85 - 0.15) / 5.0) < 1e-4, "rotten decoration: %.4f" % sim.star_rating())
	sim.grounds._deco_cond[2] = 0.0
	sim.session._placed.erase(1)
	check_eq(sim.star_rating(), 0.0, "only the total is floored at 0")
	sim.session._placed.clear()
	sim.session.free()


func test_star_rating_matches_the_original() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if TestCase.st_data().is_empty() or import_dir.is_empty():
		skip("ST_DATA or ST_IMPORT is not set")
		return
	var games := import_dir.path_join("challenges/games")
	# Imports before 15 hold the challenge fences at 1.0 instead of their stored condition.
	if ImportJob._current_manifest(import_dir).is_empty():
		skip("this import predates importer version 15")
		return
	# The original's tooltip readings (docs/star_rating.md).
	var want := {"e002": 1.27, "e004": 1.59, "e006": 0.40, "h001": 2.49, "h003": 3.54, "h004": 0.52}
	for school: String in want:
		var view: Control = preload("res://scenes/world/world_view.tscn").instantiate()
		view.call("set_import_dir", import_dir)
		check(bool(view.call("load_game", SaveGame.load_file(games.path_join(school + SaveGame.EXTENSION)))),
				"%s loads" % school)
		var sim: SchoolSim = view.call("get_school_sim")
		var parts := sim.star_parts()
		check(absf(sim.star_rating() - float(want[school])) < 0.03,
				"%s: %.3f, want %.2f (students %.2f, teachers %.2f, buildings %.2f)" % [school, sim.star_rating(),
				want[school], parts["students"], parts["teachers"], parts["buildings"]])
		view.free()


func test_disasters_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 9)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var room := session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0)
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	sim.hire(teacher)
	for t in 213:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check(absf(sim.condition(room) - 0.894) < 0.002, "worn as in the original: %.3f" % sim.condition(room))
	var happy := sim.students[0].happiness
	check(sim.events.start("earthquake"), "earthquake starts")
	check(not sim.events.start("tornado"), "one disaster at a time")
	for t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)
	# The original: 0.894 -> 0.405 over the earthquake's day.
	check(absf(sim.condition(room) - 0.405) < 0.01, "earthquake damage: %.3f" % sim.condition(room))
	check(sim.events.kind.is_empty(), "the earthquake is over")
	check(sim.students.is_empty() or sim.students[0].happiness < happy, "students upset")
	check(sim.events.start("hurricane"), "hurricane starts")
	for t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(sim.condition(room), 0.0, "past the wear floor to 0, as the original's hurricane did")
	check(not room in sim.classrooms(), "a wrecked classroom stops teaching")
	var worker := Person.new()
	worker.type = sim.people.staff_of_type("Maintainance")[0]
	session.place(session.catalog.by_unique_name("MaintenanceSmall"), session.grid.size / 2 + Vector2i(0, 25), 0)
	check(sim.hire(worker), "maintenance hired")
	for t in 40:
		sim.advance(1.0)
	check(sim.condition(room) > 0.9, "repairs clear disaster damage: %.2f" % sim.condition(room))
	session.free()
	world.free()


func test_tornado_wrecks_what_it_passes() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var room := session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0)
	check(sim.events.start("tornado"), "tornado starts")
	var node := session.node_of(room)
	# Aim it straight through the classroom.
	sim.events.tornado_xz = Vector2(node.position.x - 40.0, node.position.z)
	sim.events.tornado_dir = Vector2.RIGHT
	for t in 40:
		sim.advance(1.0)
	check_eq(sim.condition(room), 0.0, "a direct hit wrecks it")
	check(sim.events.kind.is_empty(), "the tornado is gone")
	session.free()
	world.free()


func test_fire_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	var room := session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0)
	check(room > 0, "classroom placed")
	var fired: Array[int] = []
	sim.events.fire_started.connect(func(id: int) -> void: fired.append(id))
	check(sim.events.start_fire(room), "fire starts")
	check_eq(sim.condition(room), 0.0, "the fire takes the condition to 0")
	check(fired.has(room) and fired.size() == 1, "fire_started names the building")
	check(not sim.events.start_fire(room), "already burning: refused")
	check(not sim.events.start_fire(12345), "unknown id: refused")
	var money := session.ledger.money
	session.clock.advance(100.0)
	check(not room in session.placed_ids(), "gone at the next day end")
	check(session.ledger.money <= money, "no sale refund: %d -> %d" % [money, session.ledger.money])
	session.free()
	world.free()


func test_certain_fire_burns_every_building() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	var mid := session.grid.size / 2
	var ids := [session.place(session.catalog.by_unique_name("MathSmall"), mid, 0),
			session.place(session.catalog.by_unique_name("Port_o_potty"), mid + Vector2i(20, 0), 0),
			session.place(session.catalog.by_unique_name("SodaMachineA"), mid + Vector2i(-20, 0), 0)]
	check(not 0 in ids, "three buildings placed")
	sim.events.fire_chance_per_day = 0.1
	check_eq(sim.events.fire_chance(ids[0]), 0.1, "a sound building has the base chance")
	sim.damage(ids[0], 1.0 - Ledger.WORN_OUT)
	check(absf(sim.events.fire_chance(ids[0]) - 0.6) < 1e-6, "a worn-out building is six times as likely")
	sim.events.fire_chance_per_day = 1.0
	session.clock.advance(100.0)
	check_eq(sim.events.burning.size(), ids.size(), "every building caught fire at the first day end")
	for id: int in ids:
		check(sim.events.burning.has(id), "building %d is burning" % id)
		check_eq(sim.condition(id), 0.0, "building %d is at condition 0" % id)
	session.clock.advance(100.0)
	check_eq(session.placed_ids().size(), 0, "all burnt down at the next day end")
	check(sim.events.burning.is_empty(), "nothing is left burning")
	session.free()
	world.free()


func test_detention_sets_obedience() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	for ob: float in [20.0, 60.0, 100.0]:
		var st := Person.new()
		st.obedience = ob
		st.happiness = 50.0
		sim.students.append(st)
	sim.detention_rate = 100.0
	check_eq(sim.send_to_detention(), 0, "no detention building, nobody sent")
	var det := session.catalog.by_unique_name("DetentionCenterSmall")
	check(session.place(det, session.grid.size / 2, 0) > 0, "portable detention placed")
	check_eq(sim.send_to_detention(), 2, "the two disobedient students were sent")
	for st: Person in sim.students:
		check_eq(st.obedience, 100.0, "back fully obedient")
		check_eq(st.happiness, 50.0, "no happiness cost")
	sim.detention_rate = SchoolSim.DETENTION_RATE
	sim.students.clear()
	for i in 2000:
		var st := Person.new()
		st.obedience = 50.0
		sim.students.append(st)
	var sent := sim.send_to_detention()
	check(sent > 70 and sent < 130, "about 5%% of half-obedient students sent: %d of 2000" % sent)
	session.free()
	world.free()


func test_arcade_cheers_students_at_break() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var mid := session.grid.size / 2
	check(session.place(session.catalog.by_unique_name("Port_o_potty"), mid, 0) > 0, "potty placed")
	check_eq(sim.entertainment(), 0.0, "a potty is no entertainment")
	check(session.place(session.catalog.by_unique_name("Arcade"), mid + Vector2i(20, 0), 0) > 0, "arcade placed")
	check(absf(sim.entertainment() - 0.5) < 1e-6, "the arcade's bonus counts")
	var st := Person.new()
	st.happiness = 50.0
	st.obedience = 50.0
	st.academics = 50.0
	st.athletics = 50.0
	sim.students.append(st)
	var before := st.happiness
	sim.advance(70.0)  # class: no teacher, only decay
	var after_class := st.happiness
	session.clock.advance(session.clock.day0_length + 70.0)  # Day 0 ends, then 70 s into Day 1: the break
	sim.advance(30.0)  # break
	var decay := (sim.rules.base_happiness_degradation_factor + SchoolSim.HAPPINESS_IDLE_DRAIN) * 30.0  # untaught day
	check(absf(st.happiness - (after_class - decay + 0.5 * SchoolSim.HAPPINESS_PER_ENTERTAINMENT * 30.0)) < 1.0,
			"a break with the arcade adds ~5 happiness (got %.2f from %.2f, start %.1f)" % [st.happiness, after_class, before])
	session.free()
	world.free()


func test_teacher_fun_and_room_condition_drive_happiness() -> void:
	# Fitted on the original's saves: gross +0.27 + 0.75 x fun + 2.86 x condition a day; strictness no part.
	var r := SimRules.new()
	for c: Array in [[4, 5, 0.81, 0.65], [0, 4, 0.725, -2.73], [1, 8, 0.674, -2.01], [3, 10, 0.38, -1.79]]:
		var t := Person.new()
		t.fun = c[0]
		t.strictness = c[1]
		var s := _student(50.0, 50.0, 50.0, 50.0)
		for k in 100:
			SchoolSim.step_student(s, t if k < 70 else null, false, r, 1.0, c[2])
		check(absf(s.happiness - 50.0 - c[3]) < 0.6, "fun %d strictness %d: %.2f a day, original %.2f"
				% [c[0], c[1], s.happiness - 50.0, c[3]])


func _name_set() -> Array:
	var names: Array = []
	for i in SchoolSim.MALE_FIRST_NAMES:
		names.append("M%d" % i)
	for i in SchoolSim.FEMALE_FIRST_NAMES:
		names.append("F%d" % i)
	for i in SchoolSim.SURNAMES:
		names.append("S%d" % i)
	return names


## Checks "<first> <surname>": the first name from `prefix` ("M"/"F"), the surname from the trailing group.
func _check_named(s: Person, prefix: String) -> void:
	var parts: PackedStringArray = s.name.split(" ")
	check(parts.size() == 2 and parts[0].begins_with(prefix) and parts[1].begins_with("S"),
			"name '%s' is %s first name + surname" % [s.name, prefix])


func test_enrolled_students_get_names() -> void:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.student_names = _name_set()
	sim.create_student(PersonType.new(), "Chosen", PackedInt32Array(), 0)
	check_eq(sim.students[0].name, "Chosen", "a chosen name is kept")
	var female := PersonType.new()
	female.gender = "Female"
	var male := PersonType.new()
	male.gender = "Male"
	for i in 20:
		var m := Person.new()
		m.type = male
		sim._enrol(m)
		var f := Person.new()
		f.type = female
		sim._enrol(f)
		_check_named(m, "M")
		_check_named(f, "F")
	session.free()


func test_imported_students_are_named() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var session := BuildSession.new()
	session.rules = SimRules.new()
	session.import_dir = import_dir
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	check_eq(sim.student_names.size(), 31, "the table loads in file order")
	# File order: first names, then surnames (Chuck first, Ellen the last first name, Clark the first surname).
	check_eq(sim.student_names[0], "Chuck", "first entry")
	check_eq(sim.student_names[20], "Ellen", "last first name")
	check_eq(sim.student_names[21], "Clark", "first surname")
	var male: Array = sim.student_names.slice(0, SchoolSim.MALE_FIRST_NAMES)
	var female: Array = sim.student_names.slice(SchoolSim.MALE_FIRST_NAMES, 21)
	var surnames: Array = sim.student_names.slice(21)
	for t in sim.people.students().size():
		for i in 5:
			sim._enrol(Person.roll_student(sim.people.students()[t], sim.rng))
	for s in sim.students:
		var parts: PackedStringArray = s.name.split(" ")
		var is_female := s.type.gender.to_lower() == "female"
		check(parts.size() == 2 and parts[0] in (female if is_female else male) and parts[1] in surnames,
				"'%s' is <first> <surname> from the right groups" % s.name)
	session.free()
