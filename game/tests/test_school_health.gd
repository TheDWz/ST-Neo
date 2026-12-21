extends TestCase
## SchoolHealth: the fitted illness rates, the nurse and food poisoning (M5.5).


func _student() -> Person:
	var s := Person.new()
	s.obedience = 50.0
	s.academics = 50.0
	s.athletics = 50.0
	s.happiness = 50.0
	return s


# A sim on a bare session: a clock and the default rules, no buildings and no people catalog.
func _bare_sim(seed_value: int) -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, seed_value)
	return sim


func _count(sim: SchoolSim, illness: int) -> int:
	var n := 0
	for s: Person in sim.students:
		if s.illness == illness:
			n += 1
	return n


# 4 standard deviations of a binomial count, the margin the ticket allows.
func _spread(n: int, rate: float) -> float:
	return 4.0 * sqrt(n * rate * (1.0 - rate))


func test_catching_rates() -> void:
	var sim := _bare_sim(11)
	for i in 2000:
		sim.students.append(_student())
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	var lice := _count(sim, SchoolHealth.LICE)
	var flu := _count(sim, SchoolHealth.FLU)
	check(absf(lice - 0.004 * 2000) <= _spread(2000, 0.004),
			"lice onsets %d, expected about 8" % lice)
	check(absf(flu - 0.002 * 2000) <= _spread(2000, 0.002),
			"flu onsets %d, expected about 4" % flu)
	var infected := 0
	for s: Person in sim.students:
		if s.illness != 0:
			infected += 1
	check(infected > lice, "the rest also caught injuries: %d ill in all" % infected)
	sim.session.free()

	# Ten infested students lift the lice chance to 0.004 + 0.02 x 10.
	sim = _bare_sim(11)
	for i in 1990:
		sim.students.append(_student())
	for i in 10:
		var infested := _student()
		infested.illness = SchoolHealth.LICE
		sim.students.append(infested)
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	var caught := _count(sim, SchoolHealth.LICE) - 10
	check(absf(caught - 0.204 * 1990) <= _spread(1990, 0.204),
			"lice onsets %d with 10 infested, expected about 406" % caught)
	sim.session.free()


func test_nurse_cures_about_a_third() -> void:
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
	sim.setup(session, PeopleCatalog.load_from(import_dir), 2)
	sim.health.disable()
	sim.health.nurse_cure = SchoolHealth.NURSE_CURE
	check(session.place(session.catalog.by_unique_name("NursesOfficeSmall"),
			session.grid.size / 2, 0) > 0, "nurse's office placed")
	for i in 1000:
		var s := _student()
		s.illness = SchoolHealth.FLU
		sim.students.append(s)
	session.clock.advance(100.0)
	var cured := _count(sim, 0)
	check(absf(cured - 0.3 * 1000) <= _spread(1000, 0.3), "nurse cured %d of 1000" % cured)
	session.free()
	world.free()

	world = World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland again")
	session = BuildSession.new()
	session.setup(import_dir, world)
	session.unlocks_enforced = false
	sim = SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 2)
	sim.health.disable()
	sim.health.nurse_cure = SchoolHealth.NURSE_CURE
	check(session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0) > 0,
			"a classroom, not a nurse's office")
	for i in 1000:
		var s := _student()
		s.illness = SchoolHealth.FLU
		sim.students.append(s)
	session.clock.advance(100.0)
	check_eq(_count(sim, 0), 0, "without a nurse nobody is cured")
	session.free()
	world.free()


func test_food_poisoning_empties_the_cafe() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.clock.day0_length = session.clock.day_length  # the timings below assume 100-second days from the start
	session.unlocks_enforced = false
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 4)
	sim.health.disable()
	sim.health.food_poisoning_chance = 1.0
	var mid := session.grid.size / 2
	check(session.place(session.catalog.by_unique_name("MathSmall"), mid, 0) > 0, "classroom")
	var cafe := session.place(session.catalog.by_unique_name("Classic"), mid + Vector2i(20, 0), 0)
	var potty := session.place(session.catalog.by_unique_name("Port_o_potty"), mid + Vector2i(-20, 0), 0)
	check(cafe > 0 and potty > 0, "cafe and restroom placed")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 5
	sim.hire(teacher)
	for t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(sim.students.size(), 10, "students enrolled")
	var outbreaks: Array[int] = []
	var leavers: Array[Person] = []
	sim.health.food_poisoning.connect(func(id: int) -> void: outbreaks.append(id))
	sim.left.connect(func(s: Person) -> void: leavers.append(s))
	for s: Person in sim.students:
		s.bladder = 0.9
		s.hunger = 0.6
	sim.students[0].bladder = 0.0
	sim.students[1].bladder = 0.0
	while session.clock.phase() != "break":
		session.clock.advance(1.0)
		sim.advance(1.0)
	sim.advance(0.01)
	check_eq(sim.students[0].goal_kind, "eat", "the hungry one goes to the cafe")
	check_eq(sim.students[2].goal_kind, "wee", "the rest go to the restroom")
	var eaters: Array[Person] = [sim.students[0], sim.students[1]]
	while session.clock.phase() == "break":
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(outbreaks.size(), 1, "one outbreak")
	check_eq(outbreaks[0] if not outbreaks.is_empty() else 0, cafe, "the outbreak is at the cafe")
	for s: Person in eaters:
		check_eq(s.illness, SchoolHealth.FOOD_POISONING, "the eaters are poisoned")
	check_eq(_count(sim, 0), 8, "the restroom visitors are untouched")
	session.clock.advance(100.0)
	for s: Person in eaters:
		check(not sim.students.has(s), "gone at the next day end")
	check_eq(leavers.size(), 2, "they left through SchoolSim")
	session.free()
	world.free()


func test_earthquake_day_injures_a_third() -> void:
	var sim := _bare_sim(3)
	sim.health.leave_sick = {}  # leaving would hide some of the injured
	for i in 1000:
		sim.students.append(_student())
	check(sim.events.start("earthquake"), "earthquake starts")
	sim.session.clock.start()
	for t in 100:
		sim.session.clock.advance(1.0)
		sim.advance(1.0)
	var hurt := _count(sim, SchoolHealth.INJURED)
	check(absf(hurt - 0.31 * 1000) <= _spread(1000, 0.31),
			"%d injured on an earthquake day, expected about 310" % hurt)
	sim.session.free()


func test_sick_students_gain_no_academics() -> void:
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
	sim.setup(session, PeopleCatalog.load_from(import_dir), 6)
	sim.health.disable()
	check(session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0) > 0,
			"classroom placed")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 5
	sim.hire(teacher)
	var sick := _student()
	sick.illness = SchoolHealth.FLU
	var well := _student()
	sim.students.append(sick)
	sim.students.append(well)
	for t in 70:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check(sick.academics < 50.0, "the sick student only decays: %.2f" % sick.academics)
	check(well.academics > 50.0, "the healthy classmate with the same teacher learns: %.2f" % well.academics)
	session.free()
	world.free()


# Sent to the nurse or detention, a student is away VISIT_SECONDS (through a break) and the cure or obedience
# comes at the end; a sold building ends its visit with no effect.
func test_sent_students_are_away_then_cured_or_obedient() -> void:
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
	sim.health.disable()
	sim.detention_rate = 0.0
	var nurse_id := session.place(session.catalog.by_unique_name("NursesOfficeSmall"), session.grid.size / 2, 0)
	var jail_id := session.place(session.catalog.by_unique_name("DetentionCenterSmall"),
			session.grid.size / 2 + Vector2i(14, 0), 0)
	check(nurse_id > 0 and jail_id > 0, "nurse's office and detention center placed")
	var sick := _student()
	sick.illness = SchoolHealth.FLU
	var rowdy := _student()
	rowdy.obedience = 20.0
	sim.students.append(sick)
	sim.students.append(rowdy)
	session.clock.advance(session.clock.day0_length + 60.0)
	sim.advance(60.0)

	check(sim.health.can_treat(sick), "a sick student can be sent")
	sim.health.treat(sick)
	sim.detain(rowdy)
	check_eq([sick.goal_kind, sick.goal_building, rowdy.goal_kind, rowdy.goal_building],
			["nurse", nurse_id, "detention", jail_id], "both are sent to their building")
	check(not sim.health.can_treat(sick), "no second send while away")
	for t in int(SchoolSim.VISIT_SECONDS) - 1:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check_eq(session.clock.phase(), "break", "the visits run into the break")
	check_eq([sick.illness, sick.goal_kind, rowdy.obedience < 50.0], [SchoolHealth.FLU, "nurse", true],
			"still sick and rowdy, and the break didn't take the visit")
	session.clock.advance(2.0)
	sim.advance(2.0)
	check_eq([sick.illness, rowdy.obedience > 99.0, sick.goal_kind, rowdy.goal_kind, sick.visit_left],
			[0, true, "", "", 0.0], "cured and obedient once back")

	sick.illness = SchoolHealth.LICE
	sim.health.treat(sick)
	session.remove(nurse_id)
	sim.advance(1.0)
	check_eq([sick.illness, sick.goal_kind], [SchoolHealth.LICE, ""], "the office sold: the visit ends, no cure")
	session.free()
	world.free()
