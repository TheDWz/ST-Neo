# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern School window against a loaded school: its rows are the original lists' rows (same function), a tap
## selects the person or building, and the averages and thoughts are the original's.

const _WORLD := preload("res://scenes/world/world_view.tscn")
const _StatsLists := preload("res://scenes/world/stats_lists.gd")
const _StatsPanels := preload("res://scenes/world/stats_panels.gd")


func _load_world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", "chunky")
	return view


# A school with every kind of person and some buildings of different groups.
func _populate(view: Control) -> SchoolSim:
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	session.ledger.earn(1000000, "test")
	for type in ["Principal", "Teacher", "Teacher", "Coach", "Janitor", "Food", "Maintainance", "Landscaper"]:
		var member := sim.candidates(type, 1)[0]
		member.name = "%s %d" % [type, 9 - sim.staff.size()]  # candidates are unnamed
		if not sim.hire(member):  # the office-bound types need an office: add them without one
			member.id = 900 + sim.staff.size()
			sim.staff.append(member)
	for i in 5:
		var student := Person.roll_student(sim.people.students()[0], sim.rng)
		student.name = "Student %d" % (9 - i)
		sim._enrol(student)
	var cell := session.grid.size / 2
	for def_id in ["Math_Small", "Art_Large", "SodaMachineA", "Fountain2", "Math_Small"]:
		var def := session.catalog.get_def(def_id)
		var placed := 0
		for k in 40:  # the first free spot along a diagonal
			placed = session.place(def, cell + Vector2i(k * 6 - 80, k * 4 - 60), 0)
			if placed > 0:
				break
		check(placed > 0, "%s placed" % def_id)
	return sim


func _action(view: Control, id: String) -> void:
	view.call("_on_modern_report_action", id)


func _school(view: Control) -> ModernSchoolWindow:
	return (view.find_child("ModernHud", true, false) as ModernHud).window() as ModernSchoolWindow


func _names(window: ModernSchoolWindow) -> PackedStringArray:
	var out := PackedStringArray()
	for row: Array in window.row_texts():
		out.append(row[0])
	return out


func test_every_filter_lists_what_the_original_lists() -> void:
	var view := _load_world()
	if view == null:
		return
	var _sim := _populate(view)
	var original := {}
	for key in ["allstaffmenu", "allstudentsmenu", "buildinglistmenu", "allbuildingsmenu"]:
		original[key] = view.find_child("ingameui_" + key, true, false) as UiScreen
	var hud: UiScreen = view.find_child("ingameui_hud", true, false) as UiScreen
	var buttons := ["StaffStatsButton", "StudentStatsButton", "StructureStatsButton"]
	check(bool(view.call("_open_modern_report", "school")), "the School window opens")
	var shown := 0
	for tab in ModernSchoolWindow.COLUMNS.size():
		var column: String = ModernSchoolWindow.COLUMNS[tab]
		var pages: Array = ModernSchoolWindow.FILTERS[tab]
		_action(view, "tab:%d" % tab)
		hud.widget(buttons[tab]).pressed.emit()  # the original's column
		var list: UiScreen = original["allbuildingsmenu" if tab == 2 else column]
		var keys: Array = _StatsLists.pages(column)
		for p in pages.size():
			_action(view, "page:%d" % p)
			(original[column] as UiScreen).widget(keys[p]).pressed.emit()
			var window := _school(view)
			var tag := "%s / %s" % [pages[p], column]
			if tab == 1 and p == 1:  # Personalities
				for i in 6:
					check(is_equal_approx(window.trait_bar(i).fraction(), list.widget("graph", i).fill_fraction),
							tag + ": average %d is _draw_averages'" % i)
			elif tab == 1 and p == 2:
				var lines: PackedStringArray = list.text_label("thoughts_rows").text.split("\n") \
						if not list.text_label("thoughts_rows").text.is_empty() else PackedStringArray()
				check_eq(_names(window).size(), lines.size(), tag + ": a line per remark")
			else:
				var expected: PackedStringArray = list.text_label("list_rows").text.split("\n") \
						if not list.text_label("list_rows").text.is_empty() else PackedStringArray()
				check_eq(_names(window), expected, tag + ": the original's rows, in its order")
				shown += expected.size()
	check(shown > 20, "the lists were not all empty (%d rows compared)" % shown)
	view.free()


func test_thoughts_and_averages_are_the_originals() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim := _populate(view)
	var comments := sim.banners.comments
	for i in 3:
		comments.remark(sim.students[i], SchoolComments.GOOD_TEACHERS)
	comments.remark(sim.students[0], SchoolComments.LUNCH)
	check(bool(view.call("_open_modern_report", "school")), "opens")
	_action(view, "tab:1")
	_action(view, "page:2")
	var good := sim.banners.texts.lookup(SchoolComments.KEYS[SchoolComments.GOOD_TEACHERS])
	var lunch := sim.banners.texts.lookup(SchoolComments.KEYS[SchoolComments.LUNCH])
	check_eq(_names(_school(view)), PackedStringArray(["%s (3)" % good, "%s (1)" % lunch]), "remark (count) lines")
	_action(view, "page:1")
	var sums := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for student in sim.students:
		var traits := _StatsPanels.personality(student)
		for i in 6:
			sums[i] += traits[i]
	for i in 6:
		check(is_equal_approx(_school(view).trait_bar(i).fraction(), sums[i] / sim.students.size()), "average %d" % i)
	view.free()


func test_tapping_a_row_selects_it() -> void:
	var view := _load_world()
	if view == null:
		return
	var _sim := _populate(view)
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var panels = view.get("_stats_panels")
	check(bool(view.call("_open_modern_report", "school")), "opens")
	_action(view, "tab:0")
	_action(view, "page:2")  # Teachers
	check_eq(_school(view).row_texts().size(), 2, "two teachers")
	var teacher: Person = view.get("_modern_school_items")[1]
	_action(view, "row:1")
	check(panels.person == teacher, "the tapped teacher is selected")
	check(hud.window() is ModernPersonWindow, "their window replaces the list")
	check_eq(view.get("_modern_report"), "", "the report is closed")
	check(bool(view.call("_open_modern_report", "school")), "reopens")
	_action(view, "tab:1")
	_action(view, "page:0")
	var student: Person = view.get("_modern_school_items")[0]
	_action(view, "row:0")
	check(panels.person == student and not student.is_staff, "a student is selected")
	check(bool(view.call("_open_modern_report", "school")), "reopens again")
	_action(view, "tab:2")
	_action(view, "page:1")  # Academic
	var id: int = view.get("_modern_school_items")[0]
	_action(view, "row:0")
	check_eq(view.get("_selected_building_id"), id, "the tapped building is selected")
	check(hud.window() is ModernBuildingWindow, "its window opens")
	view.free()


func test_button_and_l_key_toggle_the_window() -> void:
	var view := _load_world()
	if view == null:
		return
	_populate(view)
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var ke := InputEventKey.new()
	ke.keycode = KEY_L
	ke.pressed = true
	check(bool(view.call("handle_key_input", ke)) and hud.window() is ModernSchoolWindow, "L opens the window")
	check(bool(view.call("handle_key_input", ke)) and hud.window() == null, "and closes it")
	hud.open_dialog(ModernWindow.new("Test", "A dialog"))  # stands in for Options, Save or Hire
	view.call("handle_key_input", ke)
	check(not (hud.window() is ModernSchoolWindow), "L does not open the window under an open dialog")
	hud.close_dialog()
	for button in hud.find_children("*", "Button", true, false):
		if (button as Button).tooltip_text == "School (L)":
			(button as Button).pressed.emit()
	check(hud.window() is ModernSchoolWindow, "the School button opens it")
	view.call("step", 0.5)
	check(_school(view).row_texts().size() > 0, "and it fills from the school")
	view.free()
