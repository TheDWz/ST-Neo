# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## WorldView with the modern HUD: it shows the game's own numbers, its buttons drive the same actions as the
## original HUD's, and switching theme (also back to the original) keeps the school.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_modern_hud_follows_the_game() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	session.unlocks_enforced = false
	var original := view.find_child("ingameui_hud", true, false) as Control
	check_eq(view.call("get_ui_theme"), ModernTheme.ORIGINAL, "a fresh world view shows the original HUD")
	check(original.visible, "the original HUD is showing")
	check(view.find_child("ModernHud", true, false) == null, "no modern HUD until asked for")

	view.call("set_ui_theme", "chunky")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	check(hud != null and hud.visible, "the modern HUD shows")
	check(not original.visible, "the original HUD gives way")
	view.call("step", 0.0)
	check_eq(hud.text_of("money"), Ledger.format_money(session.ledger.money), "money is the ledger's")
	check_eq(hud.text_of("day"), "Day %d" % session.clock.day, "day is the clock's")
	check_eq(hud.text_of("students"), "%d / %d" % [sim.students.size(), sim.capacity()], "students are the sim's")
	check_eq(hud.text_of("stars"), "%.2f" % sim.star_rating(), "stars are the sim's")
	session.ledger.earn(1234, "test")
	view.call("step", 0.0)
	check_eq(hud.text_of("money"), "$9,234", "money follows a ledger change")
	check_eq(hud.text_of("money_change"), "+$1,234 today", "today's change counts from the start of the day")

	hud.speed_requested.emit(2)
	check_eq(session.clock.speed, 2, "a speed button sets the clock")
	hud.pause_requested.emit()
	check_eq(session.clock.speed, 0, "pause stops the clock")
	hud.pause_requested.emit()
	check_eq(session.clock.speed, 2, "pause again resumes the speed")

	hud.open_category("academic")
	var def := hud.current_def()
	check(def != null, "a category opens on a building")
	if def != null:
		check_eq(hud.text_of("cost"), Ledger.format_money(def.cost), "the card shows the building's cost")
		check_eq(hud.text_of("upkeep"), Ledger.format_money(def.operating_cost), "the card shows its upkeep")
		check_eq(hud.text_of("seats"), str(sim.seats(def)) if sim.seats(def) > 0 else "-", "the card shows its seats")
		(hud.find_child("PlaceButton", true, false) as Button).pressed.emit()
		check(view.get("_placing_def") == def, "Place building starts placing it")
		check(not hud.find_child("BuildingCard", true, false).visible, "the card closes once placing starts")
		view.call("cancel_placement")

	# A building and a different day, then every theme in turn: the school stays the same.
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid := Vector3(mid_2d.x, view.call("get_world").start_point().y, mid_2d.y)
	check(bool(view.call("begin_placement", "SodaMachineA")), "begin SodaMachineA")
	view.call("set_ghost_ground_point", mid)
	check(int(view.call("confirm_placement", false)) > 0, "place it")
	var money := session.ledger.money
	var built := session.placed_ids().size()
	for id in ["glass", "aero", "notebook", ModernTheme.ORIGINAL, "chunky"]:
		view.call("set_ui_theme", id)
		check_eq(view.call("get_build_session"), session, id + ": same session")
		check_eq(session.ledger.money, money, id + ": money kept")
		check_eq(session.placed_ids().size(), built, id + ": buildings kept")
		check_eq(original.visible, id == ModernTheme.ORIGINAL, id + ": only one HUD shows")
		check_eq(hud.visible, id != ModernTheme.ORIGINAL, id + ": modern HUD shows for modern themes")
	view.call("step", 0.0)
	check_eq(hud.text_of("money"), Ledger.format_money(money), "the HUD still shows the money after the switches")
	view.free()


func _load_world(theme_id := "glass") -> Control:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", theme_id)
	return view


func _original(view: Control, key: String) -> UiScreen:
	return view.find_child("ingameui_" + key, true, false) as UiScreen


func test_modern_student_window_is_the_original_panels_data_and_actions() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var panels: Node = view.get("_stats_panels")
	sim.create_student(sim.people.students()[0], "Test Student", PackedInt32Array([2, 3, 4, 5, 6, 7]), 0)
	var student := sim.students[0]
	student.illness = SchoolHealth.FLU
	sim.banners.comments.remark(student, SchoolComments.LUNCH)
	check(bool(view.call("select_person", student)), "the student is selected")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var win := hud.window() as ModernPersonWindow
	check(win != null and win.kind() == "student", "the modern window opens for the selection")
	if win == null:
		view.free()
		return
	check(not _original(view, "studentstats").visible, "the original's panel stays hidden under a modern theme")
	check_eq(win.title(), "Test Student", "name")
	check_eq(win.row_text("health"), panels.call("status_text"), "health is the original's word for it")
	var values := [student.academics, student.athletics, student.obedience, student.happiness]
	for i in values.size():
		check(is_equal_approx(win.bar(i).fraction(), values[i] / 100.0), "stat bar %d is the student's" % i)
	var traits: PackedFloat32Array = panels.call("personality", student)
	for i in traits.size():
		check(is_equal_approx(win.trait_row(i).value, traits[i]), "trait %d is the original's personality bar" % i)
	check_eq(win.thought(), sim.banners.texts.lookup(SchoolComments.KEYS[SchoolComments.LUNCH]),
			"the latest remark is the thought")
	check(win.action_button("cmd0").disabled, "no nurse: Send to nurse is off, as in the original's menu")
	check(win.action_button("cmd3") != null and not win.action_button("cmd3").disabled, "Expel is on")
	check(not hud.find_child("BuildingCard", true, false).visible, "the window takes the card's place")
	# Same game function as the original's command menu: the sim expels the student, the window closes.
	win.action_button("cmd3").pressed.emit()
	check(not sim.students.has(student), "Expel removes the student")
	check(hud.window() == null, "and the window closes")
	view.free()


func test_modern_staff_and_building_windows_call_the_original_actions() -> void:
	var view := _load_world("aero")
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var teacher := sim.candidates("Teacher", 1)[0]
	check(sim.hire(teacher), "teacher hired")
	check(bool(view.call("select_person", teacher)), "the teacher is selected")
	var win := hud.window() as ModernPersonWindow
	check(win != null and win.kind() == "staff", "staff opens the person window")
	if win != null:
		check_eq(win.title(), teacher.name, "name")
		check_eq(win.row_text("salary"), Ledger.format_money(teacher.salary), "salary")
		check(is_equal_approx(win.bar(2).fraction(), teacher.skill / 10.0), "skill bar")
		win.action_button("fire").pressed.emit()
		check(sim.staff.has(teacher), "Fire asks first, as the original does")
		check(hud.dialog() is ModernPopupWindow, "the question is the modern pop-up")
		(hud.dialog() as ModernPopupWindow).action_button("yes").pressed.emit()
		check(not sim.staff.has(teacher), "Yes fires the teacher")
		check(hud.window() == null and hud.dialog() == null, "and the window closes")
	var id := session.place(session.catalog.get_def("Math_Small"), session.grid.size / 2, 0)
	check(id > 0, "classroom placed")
	check(bool(view.call("select_building", id)), "the classroom is selected")
	var building := hud.window() as ModernBuildingWindow
	check(building != null, "a building opens the building window")
	if building != null:
		check(is_equal_approx(building.condition_bar().fraction(), sim.condition(id)), "condition is the sim's")
		check_eq(building.row_text("value"), Ledger.format_money(session.sale_value(id)), "sale value")
		check_eq(building.row_text("seats"), str(sim.seats(session.def_of(id))), "seats")
		var stats: Node = view.get("_stats_panels")
		check_eq(building.lines("staff"), stats.call("occupants")["staff"], "occupants are the original's")
		# Switching to the original UI and back keeps the selection, and shows it in the right place.
		view.call("set_ui_theme", ModernTheme.ORIGINAL)
		check(_original(view, "buildingstats").visible and not hud.visible, "the original's panel shows again")
		(_original(view, "buildingstats") as UiScreen).widget("tab2").pressed.emit()  # Occupants, then back to modern
		view.call("set_ui_theme", "notebook")
		check(not _original(view, "buildingstats").visible and hud.visible and hud.window() != null,
				"and the modern one after")
		building = hud.window() as ModernBuildingWindow
		building.action_button("sell").pressed.emit()
		check(session.placed_ids().has(id), "Sell asks first")
		check(hud.dialog() is ModernPopupWindow, "the question is the modern pop-up")
		(hud.dialog() as ModernPopupWindow).action_button("yes").pressed.emit()
		check(not session.placed_ids().has(id), "Yes sells it")
		check(hud.window() == null and hud.dialog() == null, "and the window closes")
	view.free()


func _press_key(view: Control, code: Key) -> bool:
	var ke := InputEventKey.new()
	ke.keycode = code
	ke.pressed = true
	return bool(view.call("handle_key_input", ke))


func test_modern_paths_card_paints_like_the_original_menus() -> void:
	var view := _load_world("chunky")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	view.call("step", 0.0)
	check(_press_key(view, KEY_P), "P is handled")
	var card := hud.find_child("PathsWindow", true, false) as ModernPathsWindow
	check(card.visible and card.segment() == 0, "P opens the Paths card on Paths")
	check_eq(card.path_title(), "Paths, %s each" % Ledger.format_money(session.rules.path_cost),
			"the title has the rules' cost")
	check(_press_key(view, KEY_T) and card.visible and card.segment() == 1, "T switches it to Lawns")
	check(_press_key(view, KEY_D) and hud.category() == "grounds" and not card.visible, "D still opens Grounds")
	check(_press_key(view, KEY_P) and card.visible and card.segment() == 0, "P opens it again")

	var bar := hud.find_child("PaintBar", true, false) as ModernPaintBar
	view.call("step", 0.0)
	check(not bar.visible, "no bar before painting")
	card.swatch("path5").pressed.emit()
	check_eq(view.get("_paint_kind"), GroundTiles.PATH, "a path swatch paints paths")
	check_eq(view.get("_paint_style"), 5, "in its style")
	view.call("step", 0.0)
	check(bar.visible, "the paint bar shows")
	check_eq(card.swatch("path5").theme_type_variation, &"SwatchSelectedButton", "the swatch stays highlighted")
	var c := session.grid.size / 2
	view.call("_paint_stroke_to", c)
	view.call("_paint_stroke_to", c + Vector2i(1, 0))
	view.call("step", 0.0)
	check_eq(hud.text_of("paint"), "Path: 2 tiles, $%d" % (2 * session.rules.path_cost),
			"the bar's text follows the stroke")
	bar.done.pressed.emit()
	check_eq(view.get("_paint_kind"), "", "Done ends painting")
	view.call("step", 0.0)
	check(not bar.visible, "the bar goes")
	check_eq(card.swatch("path5").theme_type_variation, &"SwatchButton", "and so does the highlight")

	card.set_segment(1)
	card.swatch("grass").pressed.emit()
	check_eq(view.get("_paint_kind"), GroundTiles.GRASS, "Grass paints grass")
	card.swatch("flowers").pressed.emit()
	check_eq(view.get("_paint_kind"), GroundTiles.FLOWERS, "Flowers paints flowers")
	check_eq(card.caption("flowers"), "Flowers, " + Ledger.format_money(session.rules.flower_cost), "with the rules' cost")
	card._tabs.select(2)
	check_eq(view.get("_paint_kind"), "erase", "Clear Area erases")
	check(_press_key(view, KEY_ESCAPE) and view.get("_paint_kind") == "", "Esc ends painting")
	view.free()


func test_modern_ticker_pin_follows_the_ticker_location() -> void:
	var view := _load_world("glass")
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var pin: Button = null
	for button in hud.find_children("*", "Button", true, false):
		if (button as Button).tooltip_text == "Show where (F)":
			pin = button
	check(bool(view.call("begin_placement", "SodaMachineA")), "place a building")
	var mid := session.grid.corner_of(session.grid.size / 2)
	view.call("set_ghost_ground_point", Vector3(mid.x, 0.0, mid.y))
	var id: int = int(view.call("confirm_placement", false))
	sim.health.food_poisoning.emit(id)
	view.call("step", 0.0)
	check(pin.visible, "the pin shows for a located message")
	var camera: GameCamera = view.call("get_camera")
	camera.focus(camera.target + Vector3(40.0, 0.0, 40.0))
	var far := camera.target
	pin.pressed.emit()
	var at := session.node_of(id).position
	check(Vector2(camera.target.x - at.x, camera.target.z - at.z).length() < Vector2(far.x - at.x, far.z - at.z).length(),
			"the pin centres the camera on the building")
	sim.events.fire_started.emit(id)
	view.call("step", 0.0)
	check(not pin.visible, "it goes when the message has no location")
	sim.health.food_poisoning.emit(id)
	view.call("step", 0.0)
	camera.focus(camera.target + Vector3(40.0, 0.0, 40.0))
	far = camera.target
	check(_press_key(view, KEY_F), "F is handled under a modern theme")
	check(Vector2(camera.target.x - at.x, camera.target.z - at.z).length() < Vector2(far.x - at.x, far.z - at.z).length(),
			"and centres the camera")
	view.free()
