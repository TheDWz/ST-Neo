# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern HUD's report windows against a loaded school: each opens from its HUD button, shows what the
## original's screen shows (the same functions feed both), and its buttons call the original's game functions.
## With `ui/theme = original` nothing changes (the original screens' own tests cover them).

const _WORLD := preload("res://scenes/world/world_view.tscn")


func _import() -> String:
	return OS.get_environment("ST_IMPORT")


func _load_world(theme_id := "glass") -> Control:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", theme_id)
	return view


func _hud(view: Control) -> ModernHud:
	return view.find_child("ModernHud", true, false) as ModernHud


func _press(hud: ModernHud, tooltip: String) -> void:
	for button in hud.find_children("*", "Button", true, false):
		if (button as Button).tooltip_text == tooltip:
			(button as Button).pressed.emit()
			return
	check(false, "the HUD has a button '%s'" % tooltip)


func _send(view: Control, code: Key) -> bool:
	var ke := InputEventKey.new()
	ke.keycode = code
	ke.pressed = true
	return bool(view.call("handle_key_input", ke))


func test_finances_window_is_the_original_graphs_data() -> void:
	var view := _load_world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var teacher := sim.candidates("Teacher", 1)[0]
	check(sim.hire(teacher), "teacher hired")
	check(session.place(session.catalog.get_def("Math_Small"), session.grid.size / 2, 0) > 0, "classroom built")
	view.call("step", session.rules.day_length)
	view.call("step", session.rules.day_length)
	var hud := _hud(view)
	_press(hud, "Finances")
	var win := hud.window() as ModernFinancesWindow
	check(win != null, "the Finances button opens the modern window")
	if win == null:
		view.free()
		return
	var graphs: Node = view.find_child("GraphsMenu", true, false)
	var original: UiScreen = view.find_child("ingameui_financesmenu", true, false)
	check(not view.find_child("ingameui_graphsmenu", true, false).visible, "the original column stays closed")
	check_eq(graphs.get("history").size(), 2, "two days ended")
	var staff_values: PackedStringArray = original.text_label("staff_expenses_values").text.split("\n")
	var lines := win.summary_lines("staff")
	for i in staff_values.size():
		check_eq(lines[i][1], staff_values[i], "staff line %d is the original's amount" % i)
	check_eq(lines[0][0], "Teachers:", "with the original's wording")
	check_eq(lines[3][0], "Maintenance", "(no colon on that row)")
	var building_values: PackedStringArray = original.text_label("building_expenses_values").text.split("\n")
	check_eq(win.summary_lines("buildings")[0][1], building_values[0], "the Academic line is the original's")
	check_eq(win.total("profit")[1], original.text_label("profit_total").text, "profit is the original's")
	check_eq(win.total("expenses")[0] + " " + win.total("expenses")[1], original.text_label("total_expenses").text,
			"total expenses read the same")
	win.select_page(1)
	var day: Array = graphs.get("history")
	check_eq(win.chart().series[0], day.map(func(d: Dictionary) -> float: return float(d["income"])),
			"the chart's income is the history's")
	check_eq(win.chart().series[1], day.map(func(d: Dictionary) -> float: return float(d["expense"])), "and its expense")
	check_eq(win.chart().top_label, original.text_label("history_y_axis").text, "the chart's top is the original's axis")
	check_eq(win.cell_text("balance"), Ledger.format_money(session.ledger.money), "the balance is the ledger's")
	win.select_page(2)
	check_eq(win.chart().series[0], day.map(func(d: Dictionary) -> float: return float(d["academics"])),
			"Academics is the report card's samples")
	# The window follows the game: another day ends, the balance changes.
	session.ledger.earn(500, "test")
	view.call("step", session.rules.day_length)
	view.call("_sync_modern_report", true)  # the window refreshes four times a second at most
	check_eq(win.cell_text("balance"), Ledger.format_money(session.ledger.money), "a day later the balance follows")
	check_eq(win.page(), 2, "on the same tab")
	# The button toggles it, as the original's does; Escape closes it too.
	_press(hud, "Finances")
	check(hud.window() == null, "the button again closes it")
	_press(hud, "Finances")
	check(hud.window() is ModernFinancesWindow, "and opens it again")
	check(_send(view, KEY_ESCAPE) and hud.window() == null, "Escape closes it")
	view.free()


func test_newspaper_window_pauses_and_buys_like_the_original() -> void:
	var view := _load_world("chunky")
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	session.clock.start()
	session.clock.speed = 2
	sim.news.issues.clear()  # the school's first issue is made at its start; these checks make their own
	var hud := _hud(view)
	_press(hud, "Newspaper")
	var win := hud.window() as ModernNewspaperWindow
	check(win != null, "the Newspaper button opens the modern window")
	if win == null:
		view.free()
		return
	check(bool(view.call("is_newspaper_open")), "the newspaper counts as open")
	check_eq(session.clock.speed, 0, "the game pauses while it is open")
	check(not (view.call("get_newspaper") as NewspaperView).is_open(), "the original's paper stays shut")
	check_eq(win.masthead(), "", "no issue before the first newspaper day")
	view.call("close_newspaper")
	check(hud.window() == null, "close_newspaper closes it")
	check_eq(session.clock.speed, 2, "and the game resumes at its speed")
	# An issue and coupons: the window shows them as the original's paper would.
	sim.news.issues.append({"day": 7, "types": [0, 1, 2, 3, 4]})
	sim.offers.slots[1] = SchoolOffers.PEP_RALLY
	sim.offers.slots[3] = SchoolOffers.SCHOOL_DANCE
	for i in 6:
		sim.create_student(sim.people.students()[0], "Pupil %d" % i, PackedInt32Array([2, 3, 4, 5, 6, 7]), 0)
	_press(hud, "Newspaper")
	win = hud.window() as ModernNewspaperWindow
	check_eq(win.masthead(), "Day 7  ·  %s  ·  %.2f stars" % [view.get("_school_title"), sim.star_rating()],
			"masthead: day, school and stars")
	var paper := view.call("get_newspaper") as NewspaperView
	var stories := \
			NewspaperView.stories_of(StringTable.load_from(_import(), NewspaperView.STORY_FILES), sim.news.issues.back())
	check_eq(win.story(0), PackedStringArray([stories[0]["headline"], stories[0]["article"]]),
			"the lead story is the original's text")
	check(not stories[0]["headline"].is_empty(), "(which isn't empty)")
	paper.open(sim.news, sim.offers)  # the original's paper on the same data, to compare with
	var button_text: String = paper.paper_screen().text_label("event_button_2").text
	paper.close()
	check_eq(win.coupon_text(1), button_text, "the coupon reads as the original's coupon button")
	check_eq(win.coupon_text(0), "", "an empty slot has no coupon")
	check(win.events_visible(), "the event box shows")
	var price := sim.offers.price(SchoolOffers.PEP_RALLY)
	session.ledger.money = price + 1000
	var before := session.ledger.money
	win.coupon_button(1).pressed.emit()
	check_eq(session.ledger.money, before - price, "Purchase charges the coupon's price (SchoolOffers.buy)")
	check_eq(sim.offers.slots[1], 0, "and uses up the coupon")
	check_eq(win.coupon_text(1), "", "the window drops the coupon")
	check(win.nav_button("prev").disabled and win.nav_button("next").disabled, "one issue: nowhere to turn")
	sim.news.issues.append({"day": 8, "types": [5, 6, 7, 8, 9]})
	sim.news.issued.emit(sim.news.issues[-1])
	check_eq(win.masthead().split("  ·  ")[0], "Day 8", "a new issue while open goes on the page, as in the original")
	win.nav_button("prev").pressed.emit()
	check_eq(win.masthead().split("  ·  ")[0], "Day 7", "Earlier issue turns back")
	check(win.nav_button("next").disabled == false, "and Later issue is possible")
	# Too little money: the purchase is refused as in the original.
	session.ledger.money = 0
	win.coupon_button(3).pressed.emit()
	check_eq(sim.offers.slots[3], SchoolOffers.SCHOOL_DANCE, "a refused purchase keeps the coupon")
	check(_send(view, KEY_SPACE), "keys other than Escape are swallowed while it is open")
	check_eq(session.clock.speed, 0, "(Space doesn't unpause)")
	check(_send(view, KEY_ESCAPE), "Escape")
	check(hud.window() == null and session.clock.speed == 2, "closes it and resumes the game")
	view.free()


func test_objectives_and_history_windows() -> void:
	var view := _load_world("notebook")
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var hud := _hud(view)
	_press(hud, "Objectives (O)")
	var win := hud.window() as ModernObjectivesWindow
	check(win != null, "the Objectives button opens the modern window")
	if win == null:
		view.free()
		return
	var dialog = view.get("_objectives_dialog")
	check(not dialog.is_open(), "the original dialog stays shut")
	check_eq(win.goal(), dialog.panel_state()["description"], "Instant Action's goal is the original's text")
	check(not win.goal().is_empty(), "(which isn't empty)")
	check(_send(view, KEY_O) and hud.window() == null, "O closes it")
	check(_send(view, KEY_O) and hud.window() is ModernObjectivesWindow, "and opens it")
	_press(hud, "Objectives (O)")
	check(hud.window() == null, "the button toggles it")
	# Message history: the ticker's click, and the H key.
	sim.banners.ticker.history = PackedStringArray(["Newest message", "Older message"])
	hud.action_requested.emit("history")
	var history := hud.window() as ModernHistoryWindow
	check(history != null, "the ticker opens the message history")
	if history != null:
		check_eq(history.messages(), view.call("get_ticker_history"), "with the ticker's own history")
	check(_send(view, KEY_H) and hud.window() == null, "H closes it")
	check(_send(view, KEY_H) and hud.window() is ModernHistoryWindow, "and opens it")
	hud.window().find_child("Close", true, false).pressed.emit()
	check(hud.window() == null, "its close button closes it")
	view.free()


func test_challenge_result_panel_in_the_modern_theme() -> void:
	if _import().is_empty() or not FileAccess.file_exists(_import().path_join("challenges/challenges.json")):
		skip("ST_IMPORT is not set or predates importer version 14")
		return
	ChallengeProgress.path = tmp_dir().path_join("progress_reports_%d.cfg" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	var row: Dictionary = ChallengeRun.list(_import())[3]
	var run := ChallengeRun.load_from(_import(), row["key"], row["game"])
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import())
	check(bool(view.call("start_challenge", run)), "the challenge starts")
	view.call("set_ui_theme", "aero")
	var session: BuildSession = view.call("get_build_session")
	var hud := _hud(view)
	run.objectives[0]["value"] = "99999999"
	_press(hud, "Objectives (O)")
	var win := hud.window() as ModernObjectivesWindow
	check(win != null, "the challenge's objectives open in the modern window")
	if win == null:
		view.free()
		return
	check_eq(win.goal(), run.description, "the challenge's own description")
	check_eq(win.time_text("time_limit"), str(int(run.time_limit)), "the time limit")
	check_eq(win.time_text("time_left"), "%.2f" % (run.time_limit - ChallengeRun.elapsed(session.clock)), "the time left")
	check(win.closable(), "it can be closed while playing")
	# Time runs out: the result panel comes up by itself, with Play and Quit and no way out but those.
	session.clock.speed = 1
	session.clock.day = 15
	session.clock.time_of_day = 0.0
	view.call("step", 1.0)
	check_eq(run.result, ChallengeRun.FAIL, "past the limit the challenge fails")
	win = hud.window() as ModernObjectivesWindow
	check(win != null and win.title() == "Challenge failed", "the fail panel opens in the modern window")
	check(not win.closable(), "with no close button")
	var screen: Control = view.get("_objectives_screen")
	check(not screen.visible, "the original's panel stays hidden (it would sit over the modern one and take its clicks)")
	check_eq(session.clock.speed, 0, "the game waits")
	check(_send(view, KEY_ESCAPE), "Escape is swallowed")
	check(hud.window() == win, "and doesn't close it")
	# Switching theme keeps the panel; switching to the original brings the original's panel instead.
	view.call("set_ui_theme", "glass")
	check(hud.window() == win and win.title() == "Challenge failed", "a theme switch keeps it")
	check(not screen.visible, "still without the original's panel")
	view.call("set_ui_theme", ModernTheme.ORIGINAL)
	check(screen.visible and view.get("_objectives_dialog").is_forced(),
			"the original theme shows the original's result panel")
	view.call("set_ui_theme", "glass")
	win = hud.window() as ModernObjectivesWindow
	check(win != null and win.title() == "Challenge failed" and not screen.visible, "and back to the modern one")
	win.action_button("play").pressed.emit()
	check(hud.window() == null, "Play closes it")
	check(session.clock.speed > 0, "and the game goes on")
	check(not view.get("_objectives_dialog").is_forced(), "the original dialog is released too")
	view.free()


func test_modern_hotkeys_and_escape() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := _hud(view)
	var session: BuildSession = view.call("get_build_session")
	check(_send(view, KEY_3) and session.clock.speed == 4, "3 sets 3x")
	check(_send(view, KEY_B) and hud.category() == "academic", "B opens the building cards")
	check(_send(view, KEY_ESCAPE) and hud.category() == "", "Esc closes the card first")
	check(_send(view, KEY_T) and hud.category() == "paths", "T opens the Paths card (on Lawns)")
	check(_send(view, KEY_D) and hud.category() == "grounds", "D opens Grounds")
	check(_send(view, KEY_D) and hud.category() == "", "D toggles it")
	check(_send(view, KEY_ESCAPE) and hud.dialog() != null, "Esc with nothing open opens Settings")
	check(_send(view, KEY_ESCAPE) and hud.dialog() == null, "and closes it")
	check(_send(view, KEY_S) and hud.dialog() != null, "S opens the hire window")
	view.free()


func test_school_report_from_the_top_bar_and_r() -> void:
	var view := _load_world("chunky")
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var panel: ReportCardPanel = view.get("_report_card_panel")
	panel.update_from_sim(sim)
	var hud := _hud(view)
	_press(hud, "School report (R)")
	var win := hud.window() as ModernReportWindow
	check(win != null, "the school name and stars open the modern school report")
	if win == null:
		view.free()
		return
	check_eq(win.title(), view.get("_school_title"), "its title is the school's name")
	for stat: String in ReportCardPanel.STATS:
		check_eq(win.value_text(stat), panel.stat_text(stat), "%s as the report card panel shows it" % stat)
	var card := sim.report_card()
	var total := 0
	for stat: String in ReportCardPanel.STATS:
		total += int(card[stat])
	check_eq(win.total_grade(), ReportCardPanel.grade_for(roundi(float(total) / ReportCardPanel.STATS.size())),
			"the total grade, as the HUD's")
	check(_send(view, KEY_R) and hud.window() == null, "R closes it")
	check(_send(view, KEY_R) and hud.window() is ModernReportWindow, "and opens it")
	hud.window().find_child("Close", true, false).pressed.emit()
	check(hud.window() == null, "its close button closes it")
	view.free()
