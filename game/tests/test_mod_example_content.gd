extends TestCase
## The example content mod (mods/examples/example-content) in a running school: its building is on the rail and
## places, seats students and teaches its subject; its new job can be hired; its student type enrols; save and load
## keep it all.

const EXAMPLE := "res://../mods/examples/example-content"


func _world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	ModContent.dirs = PackedStringArray([ProjectSettings.globalize_path(EXAMPLE).simplify_path()])
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	tree.root.add_child(view)
	check(bool(view.call("select_level", "Farmland")), "Farmland loads")
	view.call("set_ui_theme", "glass")
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	return view


func _free_spot(session: BuildSession, def: BuildingDef) -> Vector2i:
	for x in range(4, session.grid.size.x - 12, 2):
		for y in range(4, session.grid.size.y - 12, 2):
			if session.check(def, Vector2i(x, y), 0).is_empty():
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_the_example_mod_runs_in_a_school() -> void:
	var view: Control = await _world()
	if view == null:
		ModContent.dirs = PackedStringArray()
		return
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var def := session.catalog.get_def("ExampleRoboticsLab")
	check(def != null, "the mod's building is in the catalog")
	if def == null:
		view.queue_free()
		ModContent.dirs = PackedStringArray()
		return
	check_eq([def.seats, def.subject, def.footprint_size], [8, "Robotics", Vector2(7, 6)], "its mod keys")
	var model := ModernBuildModel.new(session, sim, view.get("_resolved_import_dir"))
	var names := model.families("academic").map(func(f: Dictionary) -> String: return f["name"])
	check("Robotics Lab" in names, "on the Academic tab, named from the mod's strings: %s" % [names])
	check(not BuildingCatalog.glb_path(session.import_dir, def.mesh_exterior).begins_with(session.import_dir),
			"its model is the mod's own")
	var cell := _free_spot(session, def)
	check(cell.x >= 0, "somewhere to place it")
	var id := session.place(def, cell, 0)
	check(id > 0, "it places")
	check_eq(sim.seats(def), 8, "Seats= gives its seats")
	check(id in sim.classrooms(), "it is a classroom")
	check_eq(sim.subject_gains("Robotics"), {"academics": 0.02, "happiness": 0.01}, "the subject's gains")
	# The new job: a Guard does a janitor's work and has its own hire tab.
	check_eq(StaffRoles.extra_jobs(sim.people), PackedStringArray(["Guard"]), "Guard is a new job")
	var guard := sim.candidates("Guard", 1)
	check(guard.size() == 1 and guard[0].type.role == "Janitor", "a guard is rolled with the janitor's role")
	check(sim.people.get_type("ExampleTinkerer") != null and
			sim.people.get_type("ExampleTinkerer").traits.has("iq"), "the new student type has its trait ranges")

	# The robot club story: a student's wish on Day 2, the lab (built above) brings a popup, funding it costs $500.
	var stories: ModStories = view.get("_stories")
	check(stories != null and "robot-club" in stories.story_ids(), "the mod's story runs: %s" % [
			stories.errors if stories != null else "none"])
	for i in 3:
		var kid := Person.new()
		kid.type = sim.people.students()[0]
		kid.id = 9000 + i
		kid.name = "Kid %d" % i
		sim.students.append(kid)
	session.clock.day = 2
	session.clock.day_ended.emit(2)
	check("robot" in String(view.call("get_ticker_text")).to_lower(),
			"Day 2's ticker line: %s" % view.call("get_ticker_text"))
	session.clock.day = 3
	session.clock.day_ended.emit(3)
	var popup := view.find_child("StoryPopup", true, false) as ModernWindow
	check(popup != null, "the lab brings the popup")
	if popup != null:
		var money := session.ledger.money
		var fund: Button = null
		for b in popup.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with("Fund"):
				fund = b
		check(fund != null, "with the Fund choice")
		if fund != null:
			fund.pressed.emit()
			check_eq(session.ledger.money, money - 500, "funding costs $500")
	view.queue_free()
	ModContent.dirs = PackedStringArray()
