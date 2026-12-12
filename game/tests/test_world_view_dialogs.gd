# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Tests for the imported bankruptcy warning, are-you-sure, and banner history dialogs.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_bankruptcy_countdown_in_sim() -> void:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	session.clock.start()
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.new())
	var events: Array[int] = []
	sim.bankruptcy_changed.connect(func(days_left: int) -> void: events.append(days_left))

	session.ledger.charge(session.ledger.money + 100, "test")
	session.clock.advance(session.rules.day_length)
	check_eq(sim.bankruptcy_days_left, 3, "first negative day end starts 3-day countdown")
	check(not sim.bankrupt, "not lost with 3 days left")

	# Recovering above zero cancels the countdown.
	session.ledger.earn(500, "test")
	check_eq(sim.bankruptcy_days_left, -1, "recovering balance clears countdown")
	session.clock.advance(session.rules.day_length)
	check_eq(events, [3], "solvent day end does not warn")

	# Four consecutive negative day ends reach bankruptcy loss.
	session.ledger.charge(session.ledger.money + 100, "test")
	for _i in 4:
		session.clock.advance(session.rules.day_length)
	check_eq(events, [3, 3, 2, 1, 0], "countdown steps 3 -> 2 -> 1 -> 0")
	check_eq(sim.bankruptcy_days_left, 0, "0 days left at loss")
	check(sim.bankrupt, "sim marks school bankrupt at 0")
	session.free()


func test_bankruptcy_dialog_shows_when_money_goes_negative() -> void:
	var view := _load_world()
	if view == null:
		return
	var dialog := view.find_child("ingameui_bankrupcywarning", true, false) as UiScreen
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	check(dialog != null, "imported bankruptcy dialog is loaded")
	if dialog == null:
		view.free()
		return
	check(not dialog.visible, "bankruptcy dialog starts hidden")

	session.clock.start()
	session.ledger.charge(session.ledger.money + 500, "test")
	view.call("step", session.rules.day_length)
	check(dialog.visible, "bankruptcy dialog shows when money goes negative")
	check(dialog.widget("Background3").visible, "3 days left artwork is shown")
	check(not dialog.widget("Background0").visible, "lost artwork is hidden while days remain")
	check(dialog.widget("Continue").visible, "Continue is shown during countdown")
	check(dialog.text_label("message").text.contains("cut costs"), "warning message uses original text")
	check_eq(session.clock.speed, 0, "warning pauses the clock")

	dialog.widget("Continue").pressed.emit()
	check(not dialog.visible, "Continue closes the bankruptcy dialog")
	check_eq(session.clock.speed, 1, "Continue resumes the clock")

	# Step through 2 days left, 1 day left, and 0 (game lost).
	for expected_days in [2, 1]:
		view.call("step", session.rules.day_length)
		check(dialog.visible, "dialog reappears at %d days left" % expected_days)
		check(dialog.widget("Background%d" % expected_days).visible, "artwork matches %d days left" % expected_days)
		dialog.widget("Continue").pressed.emit()
	view.call("step", session.rules.day_length)
	check(dialog.visible, "dialog shows on bankruptcy loss")
	check(sim.bankrupt, "sim reaches bankrupt state")
	check(dialog.widget("Background0").visible, "lost artwork is shown at 0 days")
	check(not dialog.widget("Continue").visible, "Continue is hidden when lost")
	check(dialog.text_label("message").text.contains("lost the game"), "loss message uses original text")
	check_eq(session.clock.speed, 0, "loss pauses the clock")
	view.free()


func test_are_you_sure_for_sell_and_fire() -> void:
	var view := _load_world()
	if view == null:
		return
	var dialog := view.find_child("ingameui_areyousurescreen", true, false) as UiScreen
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var world: World = view.call("get_world")
	var staff_panel := view.find_child("StaffPanel", true, false) as StaffPanel
	check(dialog != null, "imported are-you-sure dialog is loaded")
	if dialog == null:
		view.free()
		return
	check(not dialog.visible, "are-you-sure dialog starts hidden")

	# Selling a building: No keeps the building, Yes sells it.
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	check(bool(view.call("begin_placement", "SodaMachineA")), "begin placement SodaMachineA")
	view.call("set_ghost_ground_point", mid)
	var placed_id := int(view.call("confirm_placement", false))
	check(placed_id > 0, "placed SodaMachineA")
	var money_after_build := session.ledger.money

	check(bool(view.call("request_bulldoze_at", mid)), "request_bulldoze_at opens confirmation")
	check(dialog.visible, "are-you-sure shows before selling building")
	check(session.def_of(placed_id) != null, "building remains placed while dialog is open")
	dialog.widget("No").pressed.emit()
	check(not dialog.visible, "No closes are-you-sure")
	check(session.def_of(placed_id) != null, "No keeps the building")
	check_eq(session.ledger.money, money_after_build, "No leaves money unchanged")

	check(bool(view.call("request_bulldoze_at", mid)), "request_bulldoze_at reopens confirmation")
	dialog.widget("Yes").pressed.emit()
	check(not dialog.visible, "Yes closes are-you-sure")
	check(session.def_of(placed_id) == null, "Yes sells the building")
	check(session.ledger.money > money_after_build, "Yes refunds money")

	# Firing staff: No keeps the staff member, Yes fires them.
	var teacher := staff_panel.current_candidate()
	check(teacher != null and sim.hire(teacher), "hired a teacher")
	if teacher != null:
		staff_panel.fire_requested.emit(teacher)
		check(dialog.visible, "firing staff opens are-you-sure")
		check(sim.staff.has(teacher), "teacher remains hired while dialog is open")
		dialog.widget("No").pressed.emit()
		check(not dialog.visible, "No closes are-you-sure on fire")
		check(sim.staff.has(teacher), "No keeps the staff member")

		staff_panel.fire_requested.emit(teacher)
		dialog.widget("Yes").pressed.emit()
		check(not dialog.visible, "Yes closes are-you-sure on fire")
		check(not sim.staff.has(teacher), "Yes fires the staff member")

	view.free()


func test_banner_history_lists_messages_newest_first_and_scrolls() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var dialog := view.find_child("ingameui_bannerhistorymenu", true, false) as UiScreen
	var sim: SchoolSim = view.call("get_school_sim")
	check(hud != null and dialog != null, "imported HUD and banner history dialog are loaded")
	if hud == null or dialog == null:
		view.free()
		return
	check(not dialog.visible, "banner history starts hidden")
	check(not dialog.widget("HistoryButton").visible, "duplicate history button inside dialog stays hidden")

	sim.health.food_poisoning.emit(1)
	sim.events.fire_started.emit(1)
	hud.widget("HistoryButton").pressed.emit()
	check(dialog.visible, "HistoryButton opens banner history")
	check(hud.widget("HistoryButton").selected, "HUD HistoryButton stays selected while open")
	var lines := dialog.text_label("messages").text.split("\n")
	check_eq(lines.slice(0, 2), PackedStringArray(["Fire!!", "Food poisoning in the cafeteria!"]),
			"banner history lists the two ticker messages newest first, above the start's two")
	check_eq(lines.size(), 4, "the welcome and newspaper banners of the start are in the history")
	check(dialog.widget("scrollUp").disabled, "scrollUp disabled at top")
	check(dialog.widget("scrollDown").disabled, "scrollDown disabled when all messages fit")

	for i in 30:
		sim.banners.post("Notice %d" % i)
	check(not dialog.widget("scrollDown").disabled, "scrollDown enables when history overflows the list")
	check_eq(dialog.text_label("messages").text.split("\n")[0], "Notice 29", "newest message sits at the top")
	dialog.widget("scrollDown").pressed.emit()
	check_eq(dialog.text_label("messages").text.split("\n")[0], "Notice 28", "scrollDown advances the list by one row")
	check(not dialog.widget("scrollUp").disabled, "scrollUp enables after scrolling down")
	check(dialog.widget("nub").canvas_offset.y > 0.0, "scroll nub moves down along the track")
	dialog.widget("scrollUp").pressed.emit()
	check_eq(dialog.text_label("messages").text.split("\n")[0], "Notice 29", "scrollUp returns to the newest message")
	check(dialog.widget("scrollUp").disabled, "scrollUp disables again at the top")

	dialog.widget("close").pressed.emit()
	check(not dialog.visible, "close button hides banner history")
	check(not hud.widget("HistoryButton").selected, "HUD HistoryButton deselects when closed")
	view.free()


func test_imported_hud_fills_the_window() -> void:
	var view := _load_world()
	if view == null:
		return
	var margins := view.get_node("MarginContainer") as MarginContainer
	for side: String in ["left", "top", "right", "bottom"]:
		check_eq(margins.get_theme_constant("margin_" + side), 0, "no %s inset around the imported HUD" % side)
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	check(hud.widget("expand").get_index() > hud.widget("reportcard").get_index(),
			"the Full Screen icon draws over the report card's corner")
	view.free()


func test_focus_arrow_lights_for_a_located_message_and_centres_the_camera() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	var camera: GameCamera = view.call("get_camera")
	view.call("step", 0.0)
	check(hud.widget("FocusInactive").visible and not hud.widget("FocusNormal").visible, "the arrow starts grey")
	check(bool(view.call("begin_placement", "SodaMachineA")), "place a building")
	var mid := session.grid.corner_of(session.grid.size / 2)
	view.call("set_ghost_ground_point", Vector3(mid.x, 0.0, mid.y))
	var id: int = int(view.call("confirm_placement", false))
	check(id > 0, "placed")
	sim.health.food_poisoning.emit(id)
	view.call("step", 0.0)
	check(hud.widget("FocusNormal").visible and not hud.widget("FocusInactive").visible,
			"a message with a location lights the arrow")
	check_eq(hud.widget("FocusNormal").popup_text, "Focus (F)", "its tooltip comes from the import")
	camera.focus(camera.target + Vector3(40.0, 0.0, 40.0))
	var far := camera.target
	check(bool(view.call("focus_ticker_location")), "Focus centres the camera")
	var at := session.node_of(id).position
	check(Vector2(camera.target.x - at.x, camera.target.z - at.z).length() < Vector2(far.x - at.x, far.z - at.z).length(),
			"the camera moved to the building")
	sim.events.fire_started.emit(id)  # no location measured for "Fire!!"
	view.call("step", 0.0)
	check(hud.widget("FocusInactive").visible and not hud.widget("FocusNormal").visible,
			"a message without a location puts the arrow out")
	check(not bool(view.call("focus_ticker_location")), "and Focus does nothing")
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
