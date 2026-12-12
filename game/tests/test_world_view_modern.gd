# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## WorldView with the modern HUD: it shows the game's own numbers, its buttons drive the same actions as the
## original HUD's, and switching theme (also back to the original) keeps the school.


func test_modern_hud_follows_the_game() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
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
