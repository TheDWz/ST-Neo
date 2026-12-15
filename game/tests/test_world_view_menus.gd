# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_build_menu_card_and_placement() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_buildmenu", true, false) as UiScreen
	var fallback := view.find_child("BuildPanel", true, false) as BuildPanel
	check(hud != null and menu != null, "imported build menu and HUD are available")
	if hud == null or menu == null:
		view.free()
		return

	hud.widget("StucturesButton").pressed.emit()
	check(menu.visible and menu.widget("academic_button").visible, "Buildings opens the group column")
	check(not fallback.visible, "imported art replaces the build placeholder")
	check(not menu.widget("Acad_English").visible, "icons stay hidden until a group opens")
	menu.widget("academic_button").pressed.emit()
	check(menu.widget("Acad_English").visible and menu.widget("Acad_Math").visible, "Academic opens its icons")
	check(not menu.widget("Admin_Janitor").visible, "other groups remain closed")
	menu.widget("Acad_English").mouse_entered.emit()
	check(menu.widget("build_small").visible and menu.widget("locked_size", 1).visible, "hover opens the size variants")
	menu.widget("locked_size", 1).mouse_entered.emit()
	check(menu.widget("locked").visible, "missing prerequisites show the original lock card")
	check(not menu.widget("build_button").visible, "the locked card has no placement action")
	var card := menu.text_label("card_description").text
	check(card.begins_with("To unlock this building, you must first build a ") and " and a " in card,
			"the locked card lists what is missing: " + card)
	check(not bool(view.call("begin_placement", "English_Medium")), "a locked building can't be placed")
	menu.widget("build_small").mouse_entered.emit()
	check(menu.widget("English_Portable").visible, "hovering a size previews the card")
	menu.widget("build_small").pressed.emit()
	menu.widget("Acad_Math").mouse_entered.emit()
	check(menu.widget("English_Portable").visible, "clicking a size pins the card")
	var session: BuildSession = view.call("get_build_session")
	var definition := session.catalog.get_def("English_Small")
	check(menu.text_label("card_title").visible, "the selected card has a title")
	check(menu.text_label("card_description").visible, "the card has its description")
	check_eq(menu.text_label("card_cost").text, Ledger.format_money(definition.cost),
			"card cost matches construction rules")
	menu.widget("build_button").pressed.emit()
	var world: World = view.call("get_world")
	check(world.get_node_or_null("PlacementGhost") != null, "Build starts placement")
	check(not menu.visible, "the menu closes for placement")
	view.free()


func test_hire_menu_salary_and_hire() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	var staff := view.find_child("StaffPanel", true, false) as StaffPanel
	check(hud != null and menu != null, "imported hire menu and HUD are available")
	if hud == null or menu == null:
		view.free()
		return

	hud.widget("HireStaffButton").pressed.emit()
	check(menu.visible and menu.widget("teacher_button").visible, "Hire Staff opens the role column")
	check(not staff.visible, "imported art replaces the staff placeholder")
	menu.widget("teacher_button").pressed.emit()
	var candidate := staff.current_candidate()
	var stats := menu.text_label("candidate_stats")
	check(candidate != null, "Teachers rolls a candidate")
	if candidate == null:
		view.free()
		return
	check(stats.visible and menu.widget("faces").visible, "the card shows stats and a face")
	check(candidate.type.face_ids.has(menu.widget("faces").frame), "the portrait belongs to the candidate type")
	check(stats.text.contains(Ledger.format_money(candidate.salary)), "salary matches the displayed candidate")
	menu.widget("scroll_right").pressed.emit()
	var next := staff.current_candidate()
	check(next != null and next != candidate, "next selects a different candidate")
	if next == null:
		view.free()
		return
	check(stats.text.contains(Ledger.format_money(next.salary)), "salary updates for the next candidate")
	menu.widget("hire").pressed.emit()
	var world: World = view.call("get_world")
	check(world.get_node_or_null("HireGhost") != null, "Hire starts drop-to-hire")
	var session: BuildSession = view.call("get_build_session")
	var nav: NavGrid = view.call("get_nav_grid")
	var cell := nav.nearest_walkable(session.grid.size / 2)
	var point := session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	check(view.call("confirm_hire_at", Vector3(point.x, world.start_point().y, point.y)), "drop hires the candidate")
	var sim: SchoolSim = view.call("get_school_sim")
	check(sim.staff.has(next), "the displayed candidate joins the staff")
	view.free()


func test_hire_menu_create_student_and_havoc() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	var sim: SchoolSim = view.call("get_school_sim")
	var student := view.find_child("ingameui_spawnstudentmenu", true, false) as UiScreen
	var havoc := view.find_child("ingameui_havokmenu", true, false) as UiScreen
	check(hud != null and menu != null and student != null and havoc != null, "all imported hire submenus load")
	if hud == null or menu == null or student == null or havoc == null:
		view.free()
		return

	hud.widget("HireStaffButton").pressed.emit()
	menu.widget("createStudent_button").pressed.emit()
	check(student.visible, "Create Student opens its original page")
	student.widget("BlueArrowRight").pressed.emit()
	student.widget("OrangeArrowRight").pressed.emit()
	student.widget("Next").pressed.emit()
	check(student.widget("IQPlus").visible, "Next opens the personality page")
	student.widget("IQPlus").pressed.emit()
	student.widget("Create_Button").pressed.emit()
	check_eq(sim.students.size(), 1, "Create Student enrols a student")
	if not sim.students.is_empty():
		check_eq(sim.students[0].traits[0], 6, "the chosen IQ carries into the sim")
		check_eq(sim.students[0].type.id, "FemaleNormal", "the chosen body type carries into the sim")
		check_eq(sim.students[0].appearance, 1, "the selected portrait appearance is retained")
	check(not student.visible, "creation closes the student page")

	menu.widget("Havok_Button").pressed.emit()
	check(havoc.visible, "Create Havoc opens the disaster row")
	havoc.widget("earthquake").pressed.emit()
	check_eq(sim.events.kind, "earthquake", "the imported action starts the existing disaster")
	check(not menu.visible, "starting the disaster closes Hire Staff")
	view.free()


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
