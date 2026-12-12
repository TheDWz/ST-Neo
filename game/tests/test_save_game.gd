# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Saving and loading (M7 phase B): the save file, each state holder's to_dict()/from_dict(), and a saved
## school carrying on exactly as the original run does.

const _WORLD := preload("res://scenes/world/world_view.tscn")


# Through the file's own text form: ints come back as floats, keys as strings, as a real load sees them.
func _through_json(d: Dictionary) -> Dictionary:
	return SaveGame.from_text(SaveGame.to_text(d))


func _scratch_saves() -> String:
	var dir := TestCase.tmp_dir().path_join("saves_%d" % Time.get_ticks_usec())
	SaveGame.dir = dir
	return dir


func test_save_file_round_trip_overwrite_and_list() -> void:
	var dir := _scratch_saves()
	check_eq(SaveGame.list().size(), 0, "no saves yet (and no folder is fine)")
	check_eq(SaveGame.save("Zed", "Farmland", 3, 1234, 7, {"a": [1, 2.5]}), OK, "save Zed")
	check_eq(SaveGame.save("alpha", "Beach", 9, -50, 0, {"a": []}), OK, "save alpha")
	var zed := SaveGame.load_save("Zed")
	check_eq(zed["format"], 1.0, "the file says its format")
	check_eq(zed["state"], {"a": [1.0, 2.5]}, "the state reads back")
	check_eq(zed["info"]["level"], "Farmland", "info keeps the level")
	check_eq(int(zed["info"]["money"]), 1234, "info keeps the money")
	check(int(zed["info"]["saved_at"]) > 0, "info has a time")
	check_eq(SaveGame.save("Zed", "Farmland", 4, 99, 8, {"a": 1}), OK, "saving under an existing name overwrites")
	check_eq(SaveGame.load_save("Zed")["info"]["day"], 4.0, "the overwrite is what loads")
	var names: Array = SaveGame.list().map(func(i: Dictionary) -> String: return i["name"])
	check_eq(names, ["alpha", "Zed"], "list is by name, ignoring case, one entry per save")
	var raw := FileAccess.open(dir.path_join("Zed.stsave"), FileAccess.READ)
	check(raw != null and raw.get_buffer(raw.get_length()).size() > 0, "one .stsave file per save")
	check(not FileAccess.file_exists(dir.path_join("Zed.stsave.tmp")), "no temp file is left behind")
	# A file that isn't ours, and a name with nothing usable, are refused quietly.
	var junk := FileAccess.open(dir.path_join("junk.stsave"), FileAccess.WRITE)
	junk.store_string("not a save")
	junk.close()
	check_eq(SaveGame.list().size(), 2, "a stray file is not listed")
	check_eq(SaveGame.load_save("junk"), {}, "a stray file does not load")
	check_eq(SaveGame.load_save("missing"), {}, "a missing save is empty")
	check_eq(SaveGame.save("   ", "x", 0, 0, 0, {}), ERR_INVALID_PARAMETER, "a blank name is refused")
	check_eq(SaveGame.save("a/b:c", "x", 0, 0, 0, {}), OK, "unsafe characters are cleaned from the file name")
	check_eq(SaveGame.list().size(), 3, "and the save still lists")
	ImportJob.remove_dir_recursive(dir)
	SaveGame.dir = "user://saves"


func test_small_holders_round_trip() -> void:
	# Ledger
	var ledger := Ledger.new()
	ledger.spend(300, "build", "Math_Small")
	ledger.earn(40, "income")
	var ledger2 := Ledger.new()
	ledger2.from_dict(_through_json(ledger.to_dict()))
	check_eq(ledger2.to_dict(), ledger.to_dict(), "ledger round trip")
	check_eq(ledger2.money, 7740, "ledger money")
	# Clock
	var clock := SchoolClock.new()
	clock.start()
	clock.speed = 4
	clock.advance(133.3)
	var clock2 := SchoolClock.new()
	clock2.from_dict(_through_json(clock.to_dict()))
	check_eq(clock2.to_dict(), clock.to_dict(), "clock round trip")
	check(clock2.day == 6 and clock2.started and clock2.speed == 4, "clock fields")
	# LotGrid: held cells with their ids; the blocked ones belong to the scenario, not the save.
	var grid := LotGrid.create(Rect2(0, 0, 12, 10))
	grid.block_rect(Rect2(0, 0, 2, 2))
	var cells: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 4)]
	var id := grid.take(cells)
	var more: Array[Vector2i] = [Vector2i(8, 8)]
	grid.take(more)
	grid.release(id)
	var fresh := LotGrid.create(Rect2(0, 0, 12, 10))
	fresh.block_rect(Rect2(0, 0, 2, 2))
	check(fresh.from_dict(_through_json(grid.to_dict())), "grid loads")
	check_eq(fresh.to_dict(), grid.to_dict(), "grid round trip")
	check_eq(fresh.state(Vector2i(8, 8)), 2, "the second object keeps its id")
	check_eq(fresh.state(Vector2i(0, 0)), LotGrid.BLOCKED, "scenario blocks stay")
	var next: Array[Vector2i] = [Vector2i(6, 6)]
	check_eq(fresh.take(next), 3, "ids carry on where they were")
	check(not LotGrid.create(Rect2(0, 0, 5, 5)).from_dict(grid.to_dict()), "a grid of another size refuses")
	# GroundTiles
	var ground := GroundTiles.new()
	ground.setup("", grid, 0.0)
	check(ground.set_tile(Vector2i(3, 3), GroundTiles.PATH, 5), "path painted")
	check(ground.set_tile(Vector2i(3, 4), GroundTiles.GRASS), "grass painted")
	ground.set_path_conditions({Vector2i(3, 3): 0.4})
	var ground2 := GroundTiles.new()
	ground2.setup("", grid, 0.0)
	ground2.from_dict(_through_json(ground.to_dict()))
	check_eq(ground2.to_dict(), ground.to_dict(), "ground round trip")
	check_eq(ground2.tile_at(Vector2i(3, 3)), {"kind": "path", "style": 5}, "path tile and style")
	ground.free()
	ground2.free()
	# Ticker
	var ticker := BannerTicker.new()
	ticker.show("one")
	ticker.show("two")
	ticker.advance(3.0)
	var ticker2 := BannerTicker.new()
	ticker2.from_dict(_through_json(ticker.to_dict()))
	check_eq(ticker2.to_dict(), ticker.to_dict(), "ticker round trip")
	check_eq(Array(ticker2.history), ["two", "one"], "ticker history")


func test_person_round_trip() -> void:
	var type := PersonType.new()
	type.id = "Teacher1"
	type.type = "Teacher"
	var catalog := PeopleCatalog.new()
	catalog._by_id["teacher1"] = type
	var p := Person.new()
	p.id = 12
	p.type = type
	p.name = "Ada Lovelace"
	p.is_staff = true
	p.traits = PackedInt32Array([1, 2, 3, 4, 5, 6])
	p.obedience = 12.345678901234567
	p.hunger = 0.123
	p.illness = 3
	p.goal_building = 4
	p.goal_kind = "eat"
	p.remarks = {5: 100.5, 13: 7.25}
	p.history = [{"kind": "TeachNoWork", "wording": 2, "time": 31.5}]
	p.fun = 4
	p.salary = 320
	p.path_sum = 3.5
	p.path_count = 4
	var q := Person.from_dict(_through_json(p.to_dict()), catalog)
	check_eq(q.to_dict(), p.to_dict(), "person round trip")
	check(q.type == type, "the type comes back from its id")
	check_eq(q.remarks, p.remarks, "remarks keep their integer categories")
	check_eq(Person.from_dict(p.to_dict(), null).type, null, "no catalog, no type")


# A school with no lot: a clock, a ledger and the sim's rolls, which is where the dice are.
func _bare_school(seed_value: int, catalog: PeopleCatalog) -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, catalog, seed_value)
	session.clock.start()
	return sim


func _run(sim: SchoolSim, seconds: float) -> void:
	for i in int(seconds / 2.0):
		sim.session.clock.advance(2.0)
		sim.advance(2.0)


func test_a_reloaded_bare_school_carries_on_identically() -> void:
	var student_type := PersonType.new()
	student_type.id = "Kid"
	student_type.type = "Normal"
	student_type.traits = {"iq": Vector2i(2, 7), "athletic": Vector2i(2, 7), "friendly": Vector2i(2, 7),
			"cute": Vector2i(3, 7), "clutz": Vector2i(3, 7), "rowdy": Vector2i(3, 7)}
	var teacher_type := PersonType.new()
	teacher_type.id = "Teacher1"
	teacher_type.type = "Teacher"
	var catalog := PeopleCatalog.new()
	catalog._by_id["kid"] = student_type
	catalog._by_id["teacher1"] = teacher_type

	var a := _bare_school(21, catalog)
	for i in 30:
		a.create_student(student_type, "Kid %d" % i, PackedInt32Array(), 0)
	var teacher := Person.roll_staff(teacher_type, a.rng)
	check(a.hire(teacher), "hired")
	a.banners.begin()
	a.news.begin()
	_run(a, 60.0)  # the bus (21 s) and then some: mid-Day 1
	check(a.session.clock.day == 1, "the school is in its second day")
	var saved := _through_json({"clock": a.session.clock.to_dict(), "ledger": a.session.ledger.to_dict(),
			"sim": a.to_dict()})

	var b := _bare_school(999, catalog)  # another seed: only the load can make it match
	b.session.clock.from_dict(saved["clock"])
	b.session.ledger.from_dict(saved["ledger"])
	b.from_dict(saved["sim"])
	check_eq(b.to_dict(), a.to_dict(), "a loaded school is the saved one")

	_run(a, 420.0)
	_run(b, 420.0)
	check(a.session.clock.day >= 5, "four more days ran")
	check(a.to_dict() != saved["sim"], "and the school moved on")
	check_eq(b.to_dict(), a.to_dict(), "both schools end identical, every stat, dice and timer")
	check_eq(b.session.ledger.to_dict(), a.session.ledger.to_dict(), "and their books")
	check_eq(b.session.clock.to_dict(), a.session.clock.to_dict(), "and their calendars")
	a.session.free()
	b.session.free()


func _import_dir() -> String:
	return OS.get_environment("ST_IMPORT")


func _open_world() -> Control:
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import_dir())
	if not bool(view.call("select_level", "Farmland")):
		view.free()
		return null
	return view


func _build_school(view: Control) -> void:
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	session.ledger.earn(100000, "test_grant")
	var mid := session.grid.size / 2
	check(session.place(session.catalog.get_def("Math_Small"), mid, 0) > 0, "classroom built")
	var tree := session.catalog.get_def("Tree1")
	for r in range(6, 20):
		var cell := mid + Vector2i(r, 0)
		if session.place(tree, cell, 1) > 0:
			break
	for x in 10:
		session.paint(mid + Vector2i(-14 - x, 0), GroundTiles.PATH, 2)
	check(sim.hire(sim.candidates("Teacher", 1)[0]), "teacher hired")
	for t in ["Janitor", "Maintainance"]:
		var office := "Jantitor" if t == "Janitor" else "Maintenance"
		for def in session.catalog.all():
			if def.unique_name.begins_with(office) and session.place(def, mid + Vector2i(0, 14), 0) > 0:
				sim.hire(sim.candidates(t, 1)[0])
				break


func test_two_new_games_are_different_schools() -> void:
	if _import_dir().is_empty():
		skip("ST_IMPORT is not set")
		return
	var seen: Array = []
	for i in 2:
		var view := _open_world()
		if view == null:
			check(false, "load Farmland")
			return
		var sim: SchoolSim = view.call("get_school_sim")
		var crowd: Crowd = view.call("get_crowd")
		seen.append([sim.candidates("Teacher", 5).map(func(p: Person) -> Dictionary: return p.to_dict()),
				crowd.to_dict()["rng"]])
		view.free()
	check(seen[0][0] != seen[1][0], "the first two new games offer different teachers")
	check(seen[0][1] != seen[1][1], "and seed the crowd differently")


func test_a_reloaded_farmland_school_carries_on_identically() -> void:
	if _import_dir().is_empty():
		skip("ST_IMPORT is not set")
		return
	var dir := _scratch_saves()
	var view := _open_world()
	if view == null:
		check(false, "load Farmland")
		return
	_build_school(view)
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	for i in 230:  # two days and a bit: students arrived, wear and fires and illness happened
		view.call("step", 1.0)
	check(sim.students.size() > 0 and session.clock.day >= 2, "a school with students, mid-day")
	check(session.clock.time_of_day > 5.0 and session.clock.time_of_day < 95.0, "saved mid-day")
	check_eq(view.call("save_game", "mid day"), OK, "saved")

	var view2 := _open_world()
	var save := SaveGame.load_save("mid day")
	check(not save.is_empty() and bool(view2.call("load_game", save)), "loaded into a fresh world")
	var session2: BuildSession = view2.call("get_build_session")
	var sim2: SchoolSim = view2.call("get_school_sim")
	check_eq(session2.to_dict(), session.to_dict(), "the session loads as saved: money, calendar, lot, buildings")
	check_eq(sim2.to_dict(), sim.to_dict(), "the sim loads as saved")
	check_eq(session2.placed_ids(), session.placed_ids(), "buildings keep their ids and order")
	for id: int in session.placed_ids():
		check(session2.node_of(id) != null and session2.node_of(id).transform.is_equal_approx(session.node_of(id).transform),
				"building %d stands where it did" % id)
	var crowd: Crowd = view.call("get_crowd")
	var crowd2: Crowd = view2.call("get_crowd")
	check_eq(crowd2.student_views().size(), sim.students.size(), "every student is back on the lot")
	check_eq(crowd2.staff_views().size(), sim.staff.size(), "and every staff member")
	var moved := 0
	for p: Person in sim.students + sim.staff:
		var twin: Person = (sim2.staff if p.is_staff else sim2.students).filter(
				func(q: Person) -> bool: return q.id == p.id)[0]
		if crowd.view_of(p).current_xz().distance_to(crowd2.view_of(twin).current_xz()) > 0.01:
			moved += 1
	check_eq(moved, 0, "everyone stands where they stood")
	check_eq(view2.call("get_ticker_history"), view.call("get_ticker_history"), "the banner history carries over")
	check_eq(sim2.news.issues.size(), 1, "the newspaper archive restarts with one issue")
	check_eq(int(sim2.news.issues[0]["day"]), session.clock.day, "dated to the loaded day")

	# The one thing a reload can't repeat: the remark pass beside decorations reads where students walk, and
	# walking paths are rebuilt, not saved (so positions drift). Take it out of both runs.
	sim.banners.comments.outdoor_positions = Callable()
	sim2.banners.comments.outdoor_positions = Callable()
	for i in 400:  # four more days each
		view.call("step", 1.0)
		view2.call("step", 1.0)
	check(session.clock.day >= 6, "four more days ran")
	check_eq(session2.to_dict(), session.to_dict(), "the sessions stay identical")
	check_eq(sim2.to_dict(), sim.to_dict(), "the sims stay identical")
	view.free()
	view2.free()
	ImportJob.remove_dir_recursive(dir)
	SaveGame.dir = "user://saves"



func test_a_name_that_maps_to_an_existing_file_overwrites_that_save() -> void:
	if _import_dir().is_empty():
		skip("ST_IMPORT is not set")
		return
	var dir := _scratch_saves()
	var view := _open_world()
	if view == null:
		check(false, "load Farmland")
		return
	check_eq(view.call("save_game", "Spring:1"), OK, "saved as Spring:1")
	check_eq(SaveGame.path_of("Spring?1"), SaveGame.path_of("Spring:1"), "the two typed names share one file")
	# The Save dialog with "Spring?1" typed: it selects Spring:1 and saves over it.
	var dialog: Node = view.get("_save_dialog")
	dialog.set_open(true)
	dialog.set("_name", "Spring?1")
	dialog.call("_on_pressed", "save", 0)
	check(not bool(dialog.call("is_open")), "the dialog closes after the save")
	var saves := SaveGame.list()
	check_eq(saves.size(), 1, "still one save, not a second file")
	check(not saves.is_empty() and String(saves[0]["name"]) == "Spring:1", "the save keeps its own name")
	check_eq((dialog.get("_list") as SaveList).selected().get("name", ""), "Spring:1",
			"the list selected the save that was overwritten")
	view.free()
	SaveGame.dir = "user://saves"


func test_a_save_made_during_a_disaster_or_fire_restarts_its_visuals() -> void:
	if _import_dir().is_empty():
		skip("ST_IMPORT is not set")
		return
	var dir := _scratch_saves()
	var view := _open_world()
	if view == null:
		check(false, "load Farmland")
		return
	_build_school(view)
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	session.clock.start()
	check(bool(view.call("create_havoc", "tornado")), "a tornado starts")
	var id: int = session.placed_ids()[0]
	check(sim.events.start_fire(id), "a building catches fire")
	view.call("step", 1.0)
	check_eq(view.call("save_game", "in havoc"), OK, "saved during the tornado and the fire")

	var view2 := _open_world()
	check(bool(view2.call("load_game", SaveGame.load_save("in havoc"))), "loaded into a fresh world")
	var event_view: EventView = view2.call("get_event_view")
	check(event_view.get_disaster_node() != null, "the tornado's visual is back straight after the load")
	check(event_view.get_fire_node(id) != null, "the fire's visual is back straight after the load")
	var sounds: Node = view2.get_node("WorldSounds")
	check(is_instance_valid(sounds.get("_tornado")), "the tornado's sound is back straight after the load")
	view.free()
	view2.free()
	SaveGame.dir = "user://saves"
