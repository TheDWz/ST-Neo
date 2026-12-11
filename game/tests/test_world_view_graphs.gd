# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Tests for the imported Graphs column: finance summary, finance history, and rating graphs.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_finance_summary_follows_the_ledger() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := _screen(view, "hud")
	var menu := _screen(view, "graphsmenu")
	var finances := _screen(view, "financesmenu")
	var graphs := view.find_child("GraphsMenu", true, false)
	if hud == null or menu == null or finances == null or graphs == null:
		view.free()
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session := sim.session
	var start_money := session.ledger.money
	check(not menu.visible, "graphs column starts hidden")
	hud.widget("GraphsButton").pressed.emit()
	check(menu.visible, "HUD Graphs button opens the column")
	check(hud.widget("GraphsButton").selected, "HUD Graphs button shows pressed")
	check(not finances.visible, "no finance panel until one is chosen")
	menu.widget("Summary").pressed.emit()
	check(finances.visible and finances.widget("summary_background").visible, "Summary opens the finance summary")
	check(not finances.widget("summary").visible, "the finance screen's own column stays hidden")
	check(not menu.widget("Summary_Background").visible, "graphsmenu's older panel stays hidden")
	check(not finances.widget("time_background").visible, "history panel stays hidden")
	check_eq(finances.text_label("profit_total").text, "$0", "no day ended yet")

	var teacher := sim.candidates("Teacher", 1)[0]
	check(sim.hire(teacher), "teacher hired")
	var def := session.catalog.get_def("Math_Small")
	check(session.place(def, session.grid.size / 2, 0) > 0, "classroom built")
	view.call("step", session.rules.day_length)
	check_eq(graphs.get("history").size(), 1, "one sample per ended day")
	var staff_values := finances.text_label("staff_expenses_values").text.split("\n")
	check_eq(staff_values[0], Ledger.format_money(teacher.salary), "Teachers line is the teacher's salary")
	var building_values := finances.text_label("building_expenses_values").text.split("\n")
	check_eq(building_values[0], Ledger.format_money(def.cost + def.operating_cost),
			"Academic line has the classroom's construction and running cost")
	check_eq(finances.text_label("staff_expenses_labels").text.split("\n")[0], "Teachers:", "row labels from the text table")
	check_eq(finances.text_label("profit_total").text, Ledger.format_money(session.ledger.money - start_money),
			"profit is the ledger's change over the day")
	check(finances.text_label("total_expenses").text.begins_with("Total Expenses: $"), "total expenses in the original's wording")

	menu.widget("History").pressed.emit()
	check(finances.widget("time_background").visible, "History opens the finance graph")
	check(not finances.widget("summary_background").visible, "summary closes")
	check(not finances.text_label("profit_total").visible, "summary text hides with its panel")
	check_eq(finances.text_label("history_x_axis").text, "Day 1", "x axis starts at the first recorded day")
	check_eq(finances.text_label("history_y_axis").text, "$10,000", "y axis rounds the top up to $10,000")
	finances.widget("time_close").pressed.emit()
	check(not finances.visible, "close hides the panel")
	check(menu.visible, "the column stays open")
	hud.widget("GraphsButton").pressed.emit()
	check(not menu.visible, "HUD Graphs button closes the column")
	view.free()


func test_rating_graph_has_a_point_per_day() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := _screen(view, "hud")
	var menu := _screen(view, "graphsmenu")
	var dialog := _screen(view, "graphsdialog")
	var graphs := view.find_child("GraphsMenu", true, false)
	if hud == null or menu == null or dialog == null or graphs == null:
		view.free()
		return
	var session: BuildSession = view.call("get_build_session")
	session.clock.start()
	for _i in 3:
		view.call("step", session.rules.day_length)
	hud.widget("GraphsButton").pressed.emit()
	check(not dialog.visible, "rating dialog hidden until chosen")
	menu.widget("academic_button").pressed.emit()
	check(dialog.visible, "Academics opens the rating graph")
	check(dialog.widget("Academic").visible, "academic panel shown")
	check(not dialog.widget("Morale").visible, "other rating panels hidden")
	check(menu.widget("academic_button").selected, "chosen graph's button shows pressed")
	var history: Array = graphs.get("history")
	check_eq(history.size(), 3, "three days recorded")
	var pts: PackedVector2Array = graphs.call("points", "academics", 100.0)
	check_eq(pts.size(), history.size(), "one point per recorded day")
	menu.widget("morale_button").pressed.emit()
	check(dialog.widget("Morale").visible and not dialog.widget("Academic").visible, "switching graphs swaps panels")
	dialog.widget("Close").pressed.emit()
	check(not dialog.visible, "Close hides the rating graph")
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
