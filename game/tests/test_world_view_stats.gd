# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_building_click_shows_name_condition_and_preview() -> void:
	var view := _load_world()
	if view == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	# The original's canvas size: the headless root window is too small for the HUD's minimum sizes.
	var holder := SubViewport.new()
	holder.size = Vector2i(800, 600)
	tree.root.add_child(holder)
	holder.add_child(view)
	await tree.process_frame
	var sim: SchoolSim = view.call("get_school_sim")
	var session := sim.session
	var cell := session.grid.size / 2
	var definition := session.catalog.get_def("Math_Small")
	var id := session.place(definition, cell, 0)
	check(id > 0, "classroom placed on Farmland")
	if id == 0:
		holder.free()
		return
	var corner := session.grid.corner_of(cell)
	var point := Vector3(corner.x + 2.5, session.world.start_point().y, corner.y + 2.5)
	var camera: GameCamera = view.call("get_camera")
	camera.focus(point)
	var camera_viewport: SubViewport = view.call("get_viewport_node")
	var viewport_container := camera_viewport.get_parent() as Control
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = camera.unproject_position(point) * viewport_container.size / Vector2(camera_viewport.size)
	viewport_container.gui_input.emit(click)

	var stats := _screen(view, "buildingstats")
	if stats != null:
		check(stats.visible, "map click opens the building notebook")
		check_eq(stats.text_label("name").text, "Portable Math", "building name from the string table")
		check(not view.find_child("BuildingInfoPanel", true, false).visible, "imported panel takes over")
		sim.damage(id, 0.35)
		view.call("step", 0.0)
		check(is_equal_approx(stats.widget("graph").fill_fraction, sim.condition(id)), "live condition bar")
		check(bool(view.call("is_preview_interior_active")), "first tab shows the live preview")
		var card := _screen(view, "hud").widget("reportcard")
		check_eq((view.call("get_preview_interior_view") as Control).get_global_rect().position,
				card.get_global_rect().position,
				"the live preview sits over the report card")
		stats.widget("tab2").pressed.emit()
		check(stats.widget("tab2").selected, "occupants tab is selected")
		check(not bool(view.call("is_preview_interior_active")), "occupants tab restores the report card")
		stats.widget("tab1").pressed.emit()
		check(bool(view.call("is_preview_interior_active")), "first tab restores the live preview")
	holder.free()


func test_stats_panels_draw_over_the_lists_and_graphs() -> void:
	var view := _load_world()
	if view == null:
		return
	var panels: Array[int] = []
	for key in ["buildingstats", "decorationstats", "staffstats", "studentstats", "commandstudentmenu"]:
		panels.append(_screen(view, key).get_index())
	var lowest: int = panels.min()
	for key in ["allbuildingsmenu", "allstaffmenu", "allstudentsmenu", "graphsmenu", "financesmenu", "buildinglistmenu"]:
		var other := view.find_child("ingameui_" + key, true, false) as UiScreen
		check(other != null and other.get_index() < lowest, "%s draws under the stats panels" % key)
	view.free()


func test_hired_staff_list_opens_staff_panel_and_fires() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var teacher := sim.candidates("Teacher", 1)[0]
	check(sim.hire(teacher), "Teacher hired")
	var hud := _screen(view, "hud")
	var list := _screen(view, "allstaffmenu")
	var stats := _screen(view, "staffstats")
	if hud != null and list != null and stats != null:
		hud.widget("StaffStatsButton").pressed.emit()
		check(list.visible, "HUD opens the staff list column")
		list.widget("list").pressed.emit()
		check_eq(list.text_label("list_rows").text, teacher.name, "the staff list displays the hire")
		list.widget("highlight", 0).pressed.emit()
		check(stats.visible, "staff row opens their stats")
		check_eq(stats.text_label("salary").text, Ledger.format_money(teacher.salary), "staff salary")
		stats.widget("fire").pressed.emit()
		check(sim.staff.has(teacher), "Fire asks before firing")
		var confirm := _screen(view, "areyousurescreen")
		if confirm != null:
			confirm.widget("Yes").pressed.emit()
		check(not sim.staff.has(teacher), "Yes fires the hire")
		check(not stats.visible and list.text_label("list_rows").text.is_empty(), "panel and list reflect firing")
	view.free()


func test_student_stats_and_commands() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	sim.create_student(sim.people.students()[0], "Test Student", PackedInt32Array([2, 3, 4, 5, 6, 7]), 0)
	var student := sim.students[0]
	var hud := _screen(view, "hud")
	var list := _screen(view, "allstudentsmenu")
	var stats := _screen(view, "studentstats")
	var commands := _screen(view, "commandstudentmenu")
	if hud != null and list != null and stats != null and commands != null:
		hud.widget("StudentStatsButton").pressed.emit()
		list.widget("list").pressed.emit()
		list.widget("highlight", 0).pressed.emit()
		check(stats.visible, "student row opens their stats")
		check_eq(stats.text_label("name").text, student.name, "student name")
		var values := [student.academics, student.athletics, student.obedience, student.happiness]
		for i in values.size():
			check(is_equal_approx(stats.widget("graph", i).fill_fraction, values[i] / 100.0), "student stat %d" % i)
		stats.widget("tab2").pressed.emit()
		check(is_equal_approx(stats.widget("graph", 4).fill_fraction, 0.3), "personality starts with athletics")
		stats.widget("tab1").pressed.emit()
		stats.widget("command").pressed.emit()
		check(commands.visible, "Commands opens the popup")
		commands.widget("selectable", 3).pressed.emit()
		check(not sim.students.has(student), "Expel removes the student")
		check(not commands.visible and not stats.visible, "student screens close after expulsion")
	view.free()


func test_student_thoughts_page() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var comments := sim.banners.comments
	for i in 4:
		sim._enrol(Person.roll_student(sim.people.students()[0], sim.rng))
	for i in 3:
		comments.remark(sim.students[i], SchoolComments.GOOD_TEACHERS)
	comments.remark(sim.students[0], SchoolComments.LUNCH)
	var hud := _screen(view, "hud")
	var list := _screen(view, "allstudentsmenu")
	if hud != null and list != null:
		hud.widget("StudentStatsButton").pressed.emit()
		list.widget("thoughts").pressed.emit()
		var good := sim.banners.texts.lookup(SchoolComments.KEYS[SchoolComments.GOOD_TEACHERS])
		var lunch := sim.banners.texts.lookup(SchoolComments.KEYS[SchoolComments.LUNCH])
		check_eq(list.text_label("thoughts_rows").text, "%s (3)\n%s (1)" % [good, lunch],
				"one line per remarked category with its count, in category order")
		list.widget("list").pressed.emit()
		check(list.text_label("thoughts_rows").text.is_empty(), "the list page has no thoughts")
	view.free()


func _screen(view: Control, key: String) -> UiScreen:
	var screen := view.find_child("ingameui_" + key, true, false) as UiScreen
	check(screen != null, "imported screen available: " + key)
	return screen


func _load_world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	var loaded := bool(view.call("select_level", "Farmland"))
	check(loaded, "load Farmland")
	if not loaded:
		view.free()
		return null
	return view


func test_staff_comment_history_tab() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var teacher := sim.candidates("Teacher", 1)[0]
	check(sim.hire(teacher), "Teacher hired")
	for i in 130:
		view.call("step", 1.0)
	check(teacher.history.size() >= 2, "an unemployed teacher complains about 2 game-minutes in")
	var stats := _screen(view, "staffstats")
	if stats != null:
		check(view.call("select_person", teacher), "teacher selected")
		stats.widget("tab2").pressed.emit()
		var first := sim.banners.comments.entry_key(teacher.history[0])
		var strings := StringTable.load_from(OS.get_environment("ST_IMPORT"), ["ui/staff_comments_text.json"])
		check(not strings.lookup(first).is_empty() and strings.lookup(first) != first, "the remark has text")
		check_eq(stats.text_label("comments").text.get_slice("\n", 0),
				strings.lookup(SchoolComments.entry_key(teacher.history[-1])), "newest remark on top")
		for i in 6:
			sim.banners.comments.remark_staff(teacher, SchoolComments.TEACH_TOO_BUSY)
		view.call("step", 0.1)
		check_eq(stats.text_label("comments").text.count("\n"), 4, "five newest shown")
		stats.widget("tab1").pressed.emit()
		check(stats.text_label("comments").text.is_empty(), "overview tab shows no history")
	view.free()
