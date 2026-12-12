extends TestCase
## Illness emitters over sick students and the ticker messages (M5.5).
## The world cases need ST_IMPORT: they place a classroom through WorldView and run the day.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _healthy() -> Person:
	var s := Person.new()
	s.obedience = 50.0
	s.academics = 50.0
	s.athletics = 50.0
	s.happiness = 50.0
	return s


static func _emitters(root: Node, stem: String) -> Array[PsysEmitter]:
	var out: Array[PsysEmitter] = []
	for child in root.find_children("*", "PsysEmitter", true, false):
		var em := child as PsysEmitter
		if em != null and em.name == stem:
			out.append(em)
	return out


func test_leave_reason_per_stat() -> void:
	var s := _healthy()
	check_eq(Person.leave_reason(s), "", "no stat at 0: no reason")
	check(not s.wants_to_leave(), "no stat at 0: stays")

	s.academics = 0.0
	check_eq(Person.leave_reason(s), "Low academics", "academics at 0")
	check(s.wants_to_leave(), "academics at 0: leaves")
	s.academics = 50.0

	s.athletics = 0.0
	check_eq(Person.leave_reason(s), "Low athletics", "athletics at 0")
	check(s.wants_to_leave(), "athletics at 0: leaves")
	s.athletics = 50.0

	s.happiness = 0.0
	check_eq(Person.leave_reason(s), "Unhappy", "happiness at 0")
	check(s.wants_to_leave(), "happiness at 0: leaves")
	s.happiness = 50.0

	s.obedience = 0.0
	check_eq(Person.leave_reason(s), "Expelled", "obedience at 0")
	check(s.wants_to_leave(), "obedience at 0: leaves")


func test_illness_emitters_in_the_crowd_and_the_interior() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return
	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var crowd: Crowd = view.call("get_crowd")
	check(session != null and sim != null and crowd != null, "session, sim and crowd exist")
	if session == null or sim == null or crowd == null:
		view.free()
		return
	sim.health.disable()
	session.ledger.earn(100000, "test_grant")
	var math_id := session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0)
	check(math_id > 0, "placed MathSmall")
	var teachers := sim.candidates("Teacher", 1)
	check(not teachers.is_empty(), "rolled a Teacher")
	if teachers.is_empty() or math_id <= 0:
		view.free()
		return
	check(sim.hire(teachers[0]), "hired the Teacher")

	# Day 0 runs out and the classroom fills on Day 1's class.
	var guard := 0
	while (sim.students.size() < 10 or session.clock.phase() != "class") and guard < 200:
		view.call("step", 1.0)
		guard += 1
	check_eq(sim.students.size(), 10, "10 students enrolled")
	check_eq(session.clock.phase(), "class", "Day 1 class phase")

	var sick := sim.students[0]
	var sv := crowd.view_of(sick)
	check(sv != null, "the student has a world view")
	if sv == null:
		view.free()
		return
	check(_emitters(sv, "flu").is_empty(), "a healthy student has no illness emitter")

	# A flu: the crowd view grows a flu emitter above the head.
	sick.illness = SchoolHealth.FLU
	view.call("step", 0.5)
	var flu := _emitters(sv, "flu")
	check_eq(flu.size(), 1, "flu gives the crowd view one flu emitter")
	if not flu.is_empty():
		check_eq(flu[0].get_parent(), sv, "the flu emitter hangs on the student")
		check(flu[0].position.y > 1.0, "the flu emitter sits above the head (y=%.2f)" % flu[0].position.y)
		check(flu[0].get_particle_count() > 0, "the flu emitter has live particles")

	# A different illness swaps the emitter.
	sick.illness = SchoolHealth.LICE
	view.call("step", 0.1)
	check(_emitters(sv, "flu").is_empty(), "the flu emitter goes when the illness changes")
	check_eq(_emitters(sv, "lice").size(), 1, "lice replaces flu")

	# Cured: the emitter is gone.
	sick.illness = 0
	view.call("step", 0.1)
	check(_emitters(sv, "lice").is_empty(), "the emitter goes when the student is cured")

	# The open interior keeps its own emitter in step with the same student.
	check(bool(view.call("open_interior", math_id)), "open MathSmall's interior")
	var iview: InteriorView = view.call("get_interior_view")
	view.call("step", 0.2)
	sick.illness = SchoolHealth.FLU
	view.call("step", 0.2)
	var occupants_root := iview.get_occupants_root()
	check_eq(_emitters(occupants_root, "flu").size(), 1, "the open interior gives the student a flu emitter")
	sick.illness = 0
	view.call("step", 0.2)
	check(_emitters(occupants_root, "flu").is_empty(), "the interior emitter goes when the student is cured")

	view.free()


func test_food_poisoning_and_leaving_ticker_messages() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return
	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	session.clock.day0_length = session.clock.day_length  # the timings below assume 100-second days from the start
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	check(session != null and sim != null, "session and sim exist")
	if session == null or sim == null:
		view.free()
		return
	sim.health.disable()
	sim.health.food_poisoning_chance = 1.0
	session.ledger.earn(100000, "test_grant")
	var mid := session.grid.size / 2
	check(session.place(session.catalog.by_unique_name("MathSmall"), mid, 0) > 0, "classroom placed")
	var cafe := session.place(session.catalog.by_unique_name("Classic"), mid + Vector2i(20, 0), 0)
	var potty := session.place(session.catalog.by_unique_name("Port_o_potty"), mid + Vector2i(-20, 0), 0)
	check(cafe > 0 and potty > 0, "cafe and restroom placed")
	var teachers := sim.candidates("Teacher", 1)
	check(not teachers.is_empty(), "rolled a Teacher")
	if teachers.is_empty():
		view.free()
		return
	check(sim.hire(teachers[0]), "hired the Teacher")
	for _i in 100:
		view.call("step", 1.0)
	check_eq(sim.students.size(), 10, "10 students enrolled")

	# Two students are hungrier than they need the restroom: they go to the cafe.
	for s: Person in sim.students:
		s.bladder = 0.9
		s.hunger = 0.6
	sim.students[0].bladder = 0.0
	sim.students[1].bladder = 0.0
	var guard := 0
	while session.clock.phase() != "break" and guard < 200:
		view.call("step", 1.0)
		guard += 1
	check_eq(session.clock.phase(), "break", "break started")
	check_eq(sim.students[0].goal_kind, "eat", "the hungry one goes to the cafe")
	var eater := sim.students[0]
	check(view.call("get_ticker_text") != "Food poisoning in the cafeteria!", "no outbreak message during the break")

	guard = 0
	while session.clock.phase() == "break" and guard < 100:
		view.call("step", 1.0)
		guard += 1
	check_eq(session.clock.phase(), "class", "the break ended")
	check_eq(eater.illness, SchoolHealth.FOOD_POISONING, "the eater is poisoned")
	check_eq(view.call("get_ticker_text"), "Food poisoning in the cafeteria!", "the outbreak is on the ticker")

	# A sick student who leaves gets no line of their own...
	var drop := sim.students[2]
	check_eq(drop.illness, 0, "the third student is healthy")
	var shown: int = view.call("get_ticker_history").size()
	sim.expel(eater)
	check_eq(view.call("get_ticker_history").size(), shown, "a student leaving with food poisoning gets no message")

	# ...a healthy dropout names the stat that hit 0.
	drop.happiness = -5.0  # below 0: one class step of gains cannot lift it back
	view.call("step", 0.5)
	check(not sim.students.has(drop), "the unhappy student left")
	check_eq(view.call("get_ticker_text"), "Student leaves school:  Unhappy.", "the dropout reason is on the ticker")

	view.free()
