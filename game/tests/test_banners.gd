extends TestCase
## The banner ticker and when the school posts each banner (docs/banners.md). Sim tests run on a bare
## session; text lookups run against the import and skip without ST_IMPORT.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


# A sim on a bare session: a started clock, default rules, no catalog. Illness and fires are off.
func _bare_sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	sim.events.fire_chance_per_day = 0.0
	return sim


# Puts a def on the books as a placed building (no node, no lot).
func _inject(sim: SchoolSim, def: BuildingDef, id: int) -> void:
	sim.session._placed[id] = {"def": def, "node": null, "built_at": sim.session.clock.total_seconds, "rot": 0}
	sim.session.placed.emit(id)


func _def(def_id: String, group: String, decoration: bool, decay: float) -> BuildingDef:
	var d := BuildingDef.new()
	d.id = def_id
	d.unique_name = def_id
	d.group = group
	d.is_decoration = decoration
	d.decay = decay
	return d


# A building that never wears, so the build-a-classroom advice stays out of the way.
func _stand(sim: SchoolSim) -> void:
	_inject(sim, _def("Shed", "administration", false, 0.0), 99)


func _count(sim: SchoolSim, key: String) -> int:
	var n := 0
	for line in sim.banners.ticker.history:
		if line == key:
			n += 1
	return n


# Runs `seconds` one-second steps of calendar plus sim; returns the second `key` first reached the history.
func _run_until(sim: SchoolSim, key: String, seconds: int) -> int:
	for t in range(1, seconds + 1):
		sim.session.clock.advance(1.0)
		sim.advance(1.0)
		if _count(sim, key) > 0:
			return t
	return -1


func test_ticker_drops_droppable_while_busy_and_forced_replaces() -> void:
	var t := BannerTicker.new()
	check(t.show("first", false), "a droppable message shows on a blank ticker")
	check(not t.show("dropped", false), "a droppable message is thrown away while a banner is up")
	check_eq(t.history, PackedStringArray(["first"]), "a dropped message never reaches the history")
	check(t.show("forced"), "a forced message shows over the banner")
	check_eq(t.current, "forced", "the forced message replaced the banner")
	check_eq(t.history, PackedStringArray(["forced", "first"]), "history is newest first")
	check(not t.show("", true), "an empty message shows nothing")


func test_ticker_banner_lasts_ten_seconds_and_pause_freezes_it() -> void:
	var t := BannerTicker.new()
	t.show("a")
	t.advance(9.9)
	check_eq(t.current, "a", "still up after 9.9 s")
	t.advance(0.0)
	check_eq(t.current, "a", "no game time, no change (paused)")
	t.advance(0.2)
	check_eq(t.current, "", "blank after 10 s")
	check_eq(t.history.size(), 1, "expiry leaves the history alone")
	check(t.show("b", false), "a droppable message shows again once blank")


func test_welcome_then_newspaper_at_start() -> void:
	var sim := _bare_sim()
	sim.banners.begin()
	check_eq(sim.banners.ticker.history,
			PackedStringArray([SchoolBanners.NEWSPAPER, SchoolBanners.WELCOME]), "welcome, then the newspaper")
	sim.session.free()


func test_newspaper_on_days_4_7_10_13() -> void:
	var sim := _bare_sim()
	sim.session.clock.start()
	for day in 13:
		sim.session.clock.advance(100.0)
	check_eq(sim.session.clock.day, 13, "thirteen days passed")
	check_eq(_count(sim, SchoolBanners.NEWSPAPER), 4, "newspaper on days 4, 7, 10 and 13 only")
	sim.session.free()


func test_build_a_classroom_shows_ten_on_ten_off_until_a_building() -> void:
	var sim := _bare_sim()
	sim.banners.begin()
	var shown_at: Array[int] = []
	for t in range(1, 71):
		sim.advance(1.0)  # game time passes though the calendar waits for the first building
		if _count(sim, SchoolBanners.BUILD_CLASSROOM) > shown_at.size():
			shown_at.append(t)
	check_eq(shown_at, [20, 40, 60] as Array[int], "every other 10 s try lands on a blank ticker")
	check_eq(sim.session.clock.day, 0, "the calendar hasn't moved")
	check_eq(sim.banners.ticker.current, SchoolBanners.BUILD_CLASSROOM, "still up through its 10th second")
	sim.advance(1.0)
	check_eq(sim.banners.ticker.current, "", "blank at 71 s")
	# A decoration doesn't end it; a building does.
	_inject(sim, _def("Tree1", "decorative/trees", true, 0.0007), 1)
	sim.advance(9.0)
	check_eq(_count(sim, SchoolBanners.BUILD_CLASSROOM), 4, "a tree changes nothing")
	_inject(sim, _def("MathSmall", "academic", false, 0.0005), 2)
	sim.advance(40.0)
	check_eq(_count(sim, SchoolBanners.BUILD_CLASSROOM), 4, "no more once a building stands")
	sim.session.free()


func test_maintenance_at_the_building_break() -> void:
	var sim := _bare_sim()
	sim.session.clock.start()
	_inject(sim, _def("MathSmall", "academic", false, 0.0005), 1)
	check_eq(_run_until(sim, SchoolBanners.NEED_MAINTENANCE, 1400), 1340, "0.0005 a second reaches 0.33 at 1340 s")
	sim.session.free()


func test_maintenance_message_is_used_up_even_when_dropped() -> void:
	var sim := _bare_sim()
	sim.session.clock.start()
	_inject(sim, _def("MathSmall", "academic", false, 0.0005), 1)
	sim.session.clock.advance(1339.5)
	sim.banners.post("busy")  # a banner is up as the building breaks
	sim.session.clock.advance(1.0)
	sim.advance(1.0)
	sim.advance(30.0)
	check_eq(_count(sim, SchoolBanners.NEED_MAINTENANCE), 0, "dropped, and not tried again")
	sim.session.free()


func test_school_full_once_per_capacity_ten_seconds_after_intake() -> void:
	var sim := _bare_sim()
	_stand(sim)
	sim.banners.intake_done(10, 10)
	sim.advance(9.0)
	check_eq(sim.banners.ticker.current, "", "not before 10 s")
	sim.advance(1.5)
	check_eq(sim.banners.ticker.current, SchoolBanners.SCHOOL_FULL, "10 s after the intake")
	sim.advance(20.0)
	sim.banners.intake_done(10, 10)
	sim.advance(20.0)
	check_eq(_count(sim, SchoolBanners.SCHOOL_FULL), 1, "same capacity: once")
	sim.banners.intake_done(9, 10)
	sim.banners.intake_done(20, 20)
	sim.advance(11.0)
	check_eq(_count(sim, SchoolBanners.SCHOOL_FULL), 2, "a new capacity says it again")
	sim.banners.intake_done(5, 30)
	sim.advance(11.0)
	check_eq(_count(sim, SchoolBanners.SCHOOL_FULL), 2, "not full: nothing")
	sim.session.free()


func test_school_full_attempt_while_busy_is_dropped_and_used_up() -> void:
	var sim := _bare_sim()
	_stand(sim)
	sim.banners.intake_done(10, 10)
	sim.advance(9.0)
	sim.banners.post("busy")
	sim.advance(1.5)
	check_eq(_count(sim, SchoolBanners.SCHOOL_FULL), 0, "dropped while a banner was up")
	sim.banners.intake_done(10, 10)
	sim.advance(15.0)
	check_eq(_count(sim, SchoolBanners.SCHOOL_FULL), 0, "and the chance for this capacity is gone")
	sim.session.free()


func test_teacher_needed_every_twelve_seconds_until_a_teacher_arrives() -> void:
	var sim := _bare_sim()
	var room := _def("MathSmall", "academic", false, 0.0005)
	_inject(sim, room, 1)
	sim._seats[room.id] = 10
	for i in 5:
		var student := Person.new()
		student.obedience = 50.0
		student.academics = 50.0
		student.athletics = 50.0
		student.happiness = 50.0
		sim.students.append(student)
	sim.advance(11.0)
	check_eq(_count(sim, SchoolBanners.NEED_TEACHER), 0, "not before the first 12 s check")
	sim.advance(1.5)
	check_eq(_count(sim, SchoolBanners.NEED_TEACHER), 1, "first message at 12 s")
	check_eq(sim.banners.ticker.location, 1, "it points at the classroom without a teacher (the Focus arrow)")
	sim.advance(24.0)
	check_eq(_count(sim, SchoolBanners.NEED_TEACHER), 3, "again at 24 s and 36 s, each on a blank ticker")
	var teacher := Person.new()
	teacher.type = PersonType.new()
	teacher.type.type = "Teacher"
	teacher.is_staff = true
	sim.staff.append(teacher)
	sim.advance(40.0)
	check_eq(_count(sim, SchoolBanners.NEED_TEACHER), 3, "a teacher in the room stops it")
	sim.session.free()


func test_cook_needed_only_for_a_kitchen_not_a_vending_machine() -> void:
	var sim := _bare_sim()
	_inject(sim, _def("SodaMachineA", "food", false, 0.0), 1)
	var student := Person.new()
	student.goal_kind = "eat"
	sim.students.append(student)
	sim.banners._check_staff()
	check_eq(_count(sim, SchoolBanners.NEED_COOK), 0, "a soda machine needs no cook")
	var kitchen := _def("BurgerJoint", "food", false, 0.0)
	kitchen.mesh_interior = "Data\\Buildings\\Food\\BurgerJoint\\BurgerJoint_Interior.mesh"
	_inject(sim, kitchen, 2)
	sim.banners._check_staff()
	check_eq(_count(sim, SchoolBanners.NEED_COOK), 1, "a burger joint does")
	check_eq(sim.banners.ticker.location, 2, "and the message points at the kitchen")
	sim.session.free()


func test_cannot_hire_without_the_building_is_forced() -> void:
	var sim := _bare_sim()
	var janitor := Person.new()
	janitor.type = PersonType.new()
	janitor.type.type = "Janitor"
	sim.banners.post("busy")
	check(not sim.hire(janitor), "no janitors office, no janitor")
	check_eq(sim.banners.ticker.current, SchoolBanners.CANNOT_HIRE, "the refusal replaces the banner")
	sim.session.free()


func test_decorations_ask_for_upkeep_at_033_and_fences_never_wear() -> void:
	var sim := _bare_sim()
	_stand(sim)
	_inject(sim, _def("Statue1", "decorative/statues", true, 0.001), 1)
	check_eq(_run_until(sim, SchoolBanners.NEED_JANITOR, 800), 670, "a statue wears out in 670 s")
	sim.session.free()
	sim = _bare_sim()
	_stand(sim)
	_inject(sim, _def("Tree1", "decorative/trees", true, 0.0007), 1)
	var at := _run_until(sim, SchoolBanners.NEED_LANDSCAPER, 1100)
	check(at >= 957 and at <= 958, "a tree wears out in about 957 s (got %d)" % at)
	sim.session.free()
	sim = _bare_sim()
	_stand(sim)
	_inject(sim, _def("Fence1", "decorative/fences", true, 0.001), 1)
	_inject(sim, _def("Fountain1", "decorative/fountains", true, 0.001), 2)
	for t in 1500:
		sim.advance(1.0)
	check_eq(_count(sim, SchoolBanners.NEED_JANITOR), 0, "fences and fountains never ask")
	check_eq(sim.grounds.decoration_condition(1), 1.0, "a fence keeps its condition")
	sim.session.free()


func test_decorations_wear_before_the_first_building() -> void:
	var sim := _bare_sim()
	_inject(sim, _def("Statue1", "decorative/statues", true, 0.001), 1)
	sim.advance(100.0)
	check(absf(sim.grounds.decoration_condition(1) - 0.9) < 1e-6, "Day 0 game time wears a statue")
	sim.session.free()


func test_banner_keys_exist_in_the_import_text_table() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var table := StringTable.load_from(imp_dir, ["ui/banner_messages_text.json"])
	var keys: Array[String] = []
	var constants := (SchoolBanners as GDScript).get_script_constant_map()
	for k: Variant in constants:
		if constants[k] is String and k != "STUDENT_LEAVES" and k != "UNLOCKED":
			keys.append(constants[k])
	for kind: String in SchoolBanners.DISASTERS:
		keys.append(SchoolBanners.DISASTERS[kind])
	for event_id: int in SchoolBanners.EVENT_OFFERS:
		keys.append(SchoolBanners.EVENT_OFFERS[event_id])
	for reason in ["Expelled", "Low academics", "Low athletics", "Unhappy", "Too sick"]:
		keys.append(SchoolBanners.STUDENT_LEAVES % reason)
	keys.append(SchoolBanners.UNLOCKED)
	for key in keys:
		check(table.lookup(key, "\u0000missing") != "\u0000missing", "text table has: %s" % key)
	check(keys.size() > 25, "checked the keys (%d)" % keys.size())


func test_posts_read_the_text_table_not_the_key() -> void:
	var dir := tmp_dir().path_join("banner_table")
	DirAccess.make_dir_recursive_absolute(dir.path_join("ui"))
	var f := FileAccess.open(dir.path_join("ui/banner_messages_text.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"strings": {SchoolBanners.FIRE: "FEUER", SchoolBanners.UNLOCKED: "Neu: "}}))
	f.close()
	var sim := _bare_sim()
	sim.banners.texts = StringTable.load_from(dir, ["ui/banner_messages_text.json"])
	sim.banners.post(SchoolBanners.FIRE)
	check_eq(sim.banners.ticker.current, "FEUER", "the table's wording is shown")
	sim.banners.post(SchoolBanners.WELCOME)
	check_eq(sim.banners.ticker.current, SchoolBanners.WELCOME, "a missing key falls back to the key")
	sim.session.free()


func test_world_view_day_zero_ticker_and_pause() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	if session == null or sim == null:
		view.free()
		return
	check_eq(view.call("get_ticker_text"), "A new newspaper has been released.", "the start's newspaper is up")
	check_eq(view.call("get_ticker_history").size(), 2, "welcome and newspaper are in the history")
	for i in 11:
		view.call("step", 1.0)
	check_eq(view.call("get_ticker_text"), "", "blank after 10 s of Day 0")
	check_eq(session.clock.day, 0, "the calendar waits for the first building")
	for i in 9:
		view.call("step", 1.0)
	check_eq(view.call("get_ticker_text"), "Build a classroom to attract students.",
			"the build-a-classroom advice at 20 s")
	view.call("_select_speed", 0)
	view.call("step", 60.0)
	check_eq(view.call("get_ticker_text"), "Build a classroom to attract students.", "pause freezes the banner")
	view.call("_select_speed", 1)
	# A tree leaves the calendar stopped; a classroom starts it, and unlocks what it unlocks.
	session.ledger.earn(50000, "test")
	var tree := session.catalog.get_def("Tree1")
	var tree_id := _place_near(session, tree, session.grid.size / 2)
	check(tree_id > 0, "placed a tree")
	check(not session.clock.started, "a decoration doesn't end Day 0")
	check(_place_near(session, session.catalog.by_unique_name("Port_o_potty"),
			session.grid.size / 2 + Vector2i(10, 0)) > 0,
			"placed a Port_o_potty")
	check(session.clock.started, "a building ends Day 0")
	var unlocked := false
	for line in view.call("get_ticker_history"):
		unlocked = unlocked or String(line).begins_with("Unlocked New Building: ")
	check(unlocked, "placing it announced what it unlocked")
	# Selling the prerequisite re-locks silently; building it again announces again.
	var unlocks := func() -> int:
		var n := 0
		for line in view.call("get_ticker_history"):
			n += int(String(line).begins_with("Unlocked New Building: "))
		return n
	var before: int = unlocks.call()
	for id: int in session.placed_ids():
		if session.def_of(id).unique_name == "Port_o_potty":
			session.remove(id)
			break
	check_eq(unlocks.call(), before, "selling it announces nothing")
	_place_near(session, session.catalog.by_unique_name("Port_o_potty"), session.grid.size / 2 + Vector2i(10, 0))
	check(unlocks.call() > before, "building it again unlocks again")
	view.free()


static func _place_near(session: BuildSession, def: BuildingDef, start_cell: Vector2i) -> int:
	if def == null:
		return 0
	for r in range(0, 28, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := start_cell + Vector2i(dx, dy)
				if session.check(def, c, 0).is_empty():
					return session.place(def, c, 0)
	return 0


func test_ticker_location_outlives_the_banner_until_the_next_one() -> void:
	var t := BannerTicker.new()
	check(t.show("located", true, 7), "a banner with a location shows")
	check_eq(t.location, 7, "the ticker points at its building")
	t.advance(BannerTicker.LIFETIME + 1.0)
	check_eq(t.current, "", "the banner went blank")
	check_eq(t.location, 7, "the location stays until the next banner")
	t.reset()
	check(t.show("located", true, 7), "again")
	check(t.show("plain"), "a banner without a location replaces it")
	check_eq(t.location, 0, "and the arrow goes out")
	var copy := BannerTicker.new()
	t.show("located", true, 5)
	copy.from_dict(t.to_dict())
	check_eq(copy.location, 5, "saved and loaded")
	var old := t.to_dict()
	old.erase("location")
	copy.from_dict(old)
	check_eq(copy.location, 0, "a save from before has none")
