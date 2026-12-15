# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern UI's report windows (docs/modern_ui.md, "Windows"): finances, newspaper, objectives and message
## history, each in all four themes and at two sizes, showing the state they are given, reporting their buttons,
## surviving a theme switch, sounding like the original's widgets, and opened by the HUD's own buttons. States
## are made by hand (no game data); test_world_view_modern_reports.gd runs them against a loaded school.

var _heard: Array[String] = []


func _hud(id: String, scale_height := 720) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = Vector2(scale_height * 16 / 9, scale_height)
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	hud.apply_theme(id)
	return hud


func _listen() -> void:
	_heard.clear()
	UiSounds.sink = func(sound: String) -> void: _heard.append(sound)


func _finances() -> Dictionary:
	return {
		"staff_header": "Staff Expenses", "building_header": "Building Expenses",
		"staff": [["Teachers:", "$400"], ["Coaches:", "$0"], ["Cooks:", "$0"], ["Maintenance", "$0"],
				["Janitors:", "$120"], ["Landscapers:", "$0"]],
		"buildings": [["Academic", "$3,300"], ["Administrative", "$0"], ["Athletic", "$0"], ["Entertainment", "$0"],
				["Food:", "$50"], ["Restrooms:", "$0"]],
		"total_expenses": ["Total Expenses:", "$3,870"], "total_income": ["Total Income:", "$4,000"], "profit": "$130",
		"income": [1000.0, 2000.0, 4000.0], "expense": [500.0, 1000.0, 3870.0], "top": 10000,
		"first_day": "Day 1", "mid_day": "Day 2", "last_day": "Day 3",
		"legend_income": "Daily Income", "legend_expense": "Daily Expense", "balance": "$8,130",
		"ratings": {"academics": [10.0, 20.0, 30.0], "athletics": [40.0, 40.0, 40.0], "happiness": [90.0, 80.0, 70.0],
				"obedience": [0.0, 0.0, 0.0], "facilities": [55.0, 60.0, 61.0]},
	}


func _paper() -> Dictionary:
	var stories: Array[Dictionary] = []
	for i in 5:
		stories.append({"headline": "Headline %d" % i, "article": "Article %d." % i})
	var coupons: Array[Dictionary] = []
	for slot in 4:
		coupons.append({"event_id": 3 if slot == 1 or slot == 3 else 0, "label": "Pep Rally = $200",
				"description": "A rally for the students."})
	return {"day": 12, "school": "Test School", "stars": 3.5, "stories": stories, "can_prev": true, "can_next": false,
			"coupons": coupons}


func test_finances_window_shows_its_state_in_every_theme() -> void:
	for id in ModernTheme.ids:
		for height: int in [720, 1080]:
			var hud := _hud(id, height)
			var win := ModernFinancesWindow.new()
			hud.open_window(win, true)
			win.set_state(_finances())
			var s := height / 720.0
			var tag := "%s@%d" % [id, height]
			check_eq(win.title(), "Finances", tag + ": title")
			check_eq(win.kicker(), "SCHOOL REPORT", tag + ": kicker")
			check(is_equal_approx(win.size.x, 820.0 * s), tag + ": 820 px wide at 720p, got %s" % win.size.x)
			check_eq(win.page(), 0, tag + ": opens on the summary")
			check_eq(win.summary_lines("staff")[0], ["Teachers:", "$400"], tag + ": a staff line")
			check_eq(win.summary_lines("staff")[3], ["Maintenance", "$0"], tag + ": the original's wording (no colon)")
			check_eq(win.summary_lines("buildings")[4], ["Food:", "$50"], tag + ": a building line")
			check_eq(win.total("income"), ["Total Income:", "$4,000"], tag + ": total income")
			check_eq(win.total("expenses"), ["Total Expenses:", "$3,870"], tag + ": total expenses")
			check_eq(win.total("profit"), ["Profit", "$130"], tag + ": profit")
			win.select_page(1)
			check_eq(win.cell_text("balance"), "$8,130", tag + ": balance")
			check_eq(win.legend(), PackedStringArray(["● Daily Income", "● Daily Expense"]), tag + ": the legend")
			check_eq(win.chart().series.size(), 2, tag + ": income and expense")
			check_eq(win.chart().top_label, "$10,000", tag + ": the top value")
			check_eq(win.chart().days, PackedStringArray(["Day 1", "Day 2", "Day 3"]), tag + ": three day labels")
			win.select_page(4)  # Morale
			check_eq(win.chart().series, [[90.0, 80.0, 70.0]], tag + ": morale is the happiness samples")
			check_eq(win.chart().top_label, "100", tag + ": ratings run to 100")
			check_eq(win.cell_text("latest"), "70", tag + ": the latest rating")
			check_eq(win.cell_text("balance"), "$8,130", tag + ": balance on the rating pages too")
			win.select_page(6)  # Condition
			check_eq(win.chart().series, [[55.0, 60.0, 61.0]], tag + ": condition is the facilities samples")
			hud.free()


func test_chart_maps_values_to_its_plot() -> void:
	var hud := _hud("glass")
	var win := ModernFinancesWindow.new()
	hud.open_window(win, true)
	win.set_state(_finances())
	win.select_page(1)
	var chart := win.chart()
	chart.size = Vector2(600, 230)
	var plot := chart.plot_rect()
	var pts := chart.points(0)
	check_eq(pts.size(), 3, "a point per day")
	check(is_equal_approx(pts[0].x, plot.position.x) and is_equal_approx(pts[2].x, plot.end.x),
			"first and last day span the plot")
	check(is_equal_approx(pts[2].y, plot.end.y - plot.size.y * 0.4), "$4,000 of $10,000 is 40 % up")
	check(is_equal_approx(chart.points(1)[0].y, plot.end.y - plot.size.y * 0.05), "$500 is 5 % up")
	# Empty, single-day and flat series are drawn without error (a flat one has no fill to triangulate).
	for series: Array in [[], [[]], [[5.0]], [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]]:
		chart.set_data(series, 10.0, "$10", "$0", PackedStringArray())
	win.select_page(3)
	hud.free()


func test_chart_draws_in_a_frame() -> void:
	var hud := _hud("aero", 1080)
	var win := ModernFinancesWindow.new()
	hud.open_window(win, true)
	win.set_state(_finances())
	win.select_page(1)
	win.chart().set_data([[0.0, 0.0], [10.0]], 0.0, "$0", "$0", PackedStringArray(["a"]))  # top 0: no division by zero
	await (Engine.get_main_loop() as SceneTree).process_frame
	check(win.chart().is_inside_tree(), "the chart stayed up through a frame's draw")
	hud.free()


func test_newspaper_window_shows_its_state_and_reports_buttons() -> void:
	for id in ModernTheme.ids:
		for height: int in [720, 1080]:
			var hud := _hud(id, height)
			var win := ModernNewspaperWindow.new()
			hud.open_window(win, true)
			var asked: Array[String] = []
			win.action_requested.connect(func(a: String) -> void: asked.append(a))
			win.set_state(_paper())
			var tag := "%s@%d" % [id, height]
			check_eq(win.kicker(), "NEWSPAPER", tag + ": kicker")
			check(is_equal_approx(win.size.x, 700.0 * height / 720.0), tag + ": 700 px wide at 720p")
			check_eq(win.masthead(), "Day 12  ·  Test School  ·  3.50 stars", tag + ": masthead: day, school, stars")
			check_eq(win.story(0), PackedStringArray(["Headline 0", "Article 0."]), tag + ": the lead")
			check_eq(win.story(4), PackedStringArray(["Headline 4", "Article 4."]), tag + ": the last story")
			check(win.events_visible(), tag + ": the event box shows with coupons")
			check_eq(win.coupon_text(0), "", tag + ": an empty slot has no row")
			check_eq(win.coupon_text(1), "Pep Rally = $200", tag + ": a coupon")
			check(win.nav_button("next").disabled, tag + ": no newer issue")
			check(not win.nav_button("prev").disabled, tag + ": an older issue")
			win.coupon_button(3).pressed.emit()
			win.coupon_button(1).pressed.emit()
			win.nav_button("prev").pressed.emit()
			check_eq(asked, ["buy3", "buy1", "prev"] as Array[String], tag + ": the buttons report their ids")
			var blank := _paper()
			blank["day"] = -1
			blank["stories"] = []
			var none: Array[Dictionary] = []
			for slot in 4:
				none.append({"event_id": 0, "label": "No Coupon Available.", "description": ""})
			blank["coupons"] = none
			win.set_state(blank)
			check_eq(win.masthead(), "", tag + ": a blank page has no masthead")
			check_eq(win.story(0), PackedStringArray(["", ""]), tag + ": and no stories")
			check(not win.events_visible(), tag + ": the event box hides when no day has an event")
			hud.free()


func test_objectives_window_shows_goal_times_and_the_result_panel() -> void:
	for id in ModernTheme.ids:
		var hud := _hud(id)
		var win := ModernObjectivesWindow.new()
		hud.open_window(win, true)
		var asked: Array[String] = []
		win.action_requested.connect(func(a: String) -> void: asked.append(a))
		var tag := id
		win.set_state({"kind": "instant", "description": "Have fun.", "time_limit": "", "time_left": "", "best_time": ""})
		check_eq(win.goal(), "Have fun.", tag + ": Instant Action's goal")
		check_eq(win.time_text("time_left"), "", tag + ": no time strip in Instant Action")
		check(win.closable(), tag + ": it can be closed")
		check(not win.action_button("play").get_parent().visible, tag + ": no Play or Quit while playing")
		win.set_state({"kind": "playing", "description": "Enrol 50 students.", "time_limit": "20", "time_left": "12.72",
				"best_time": "9.50"})
		check_eq(win.goal(), "Enrol 50 students.", tag + ": the challenge's goal")
		check_eq([win.time_text("time_limit"), win.time_text("time_left"), win.time_text("best_time")],
				["20", "12.72", "9.50"], tag + ": the time strip")
		check_eq(win.caption("time_left"), "Time left", tag + ": caption while playing")
		win.set_state({"kind": "pass", "description": "", "time_limit": "", "time_left": "12.00", "best_time": "12.00"})
		check_eq(win.title(), "Challenge passed", tag + ": the pass panel")
		check_eq(win.caption("time_left"), "Your time", tag + ": your time on a result")
		check(not win.closable(), tag + ": a result panel has no close button")
		check(win.action_button("play").get_parent().visible, tag + ": Play and Quit show")
		win.action_button("play").pressed.emit()
		win.action_button("quit").pressed.emit()
		check_eq(asked, ["play", "quit"] as Array[String], tag + ": the buttons report their ids")
		win.set_state({"kind": "fail", "description": "", "time_limit": "", "time_left": "20.00", "best_time": ""})
		check_eq(win.title(), "Challenge failed", tag + ": the fail panel")
		hud.free()


func test_history_window_lists_messages_in_a_scroll() -> void:
	for id in ModernTheme.ids:
		var hud := _hud(id, 1080)
		var win := ModernHistoryWindow.new()
		hud.open_window(win, true)
		check_eq(win.messages(), PackedStringArray(), id + ": no messages yet")
		var lines := PackedStringArray()
		for i in 80:
			lines.append("Message %d" % i)
		win.set_state({"messages": lines})
		check_eq(win.messages(), lines, id + ": the messages as given, newest first")
		check_eq(win.scroll().get_child(0).get_child_count(), 80, id + ": a line each")
		check(is_equal_approx(win.scroll().custom_minimum_size.y, 360.0 * 1.5), id + ": the list scrolls in a fixed box")
		check_eq(win.kicker(), "MESSAGES", id + ": kicker")
		win.set_state({"messages": lines})
		check_eq(win.scroll().get_child(0).get_child_count(), 80, id + ": an unchanged list isn't rebuilt")
		hud.free()


func test_the_huds_buttons_and_ticker_ask_for_the_reports() -> void:
	var hud := _hud("notebook")
	var asked: Array[String] = []
	hud.action_requested.connect(func(a: String) -> void: asked.append(a))
	var buttons := {}
	for button in hud.find_children("*", "Button", true, false):
		buttons[(button as Button).tooltip_text] = button
	for item_name: String in ["Newspaper", "Finances", "Objectives (O)"]:
		(buttons[item_name] as Button).pressed.emit()
	check_eq(asked, ["newspaper", "finances", "objectives"] as Array[String], "the round buttons ask for their reports")
	hud.show_state({"ticker": "School is open", "speed": 1})
	_listen()
	var ticker := hud.find_child("Ticker", true, false) as Control
	ticker.mouse_entered.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	ticker.gui_input.emit(click)
	check_eq(asked.back(), "history", "a click on the ticker asks for the message history")
	check_eq(_heard, ["alt_rollover_c", "downclick"] as Array[String], "and sounds like the original's HistoryButton")
	UiSounds.sink = Callable()
	hud.free()


func test_the_summary_totals_are_pinned_and_a_four_digit_profit_reads_with_a_comma() -> void:
	var win := ModernFinancesWindow.new()
	var state := _finances()
	check_eq(Ledger.format_money(3663 - 903), "$2,760", "the ledger's four-digit amounts have a comma")
	state["profit"] = Ledger.format_money(3663 - 903)
	win.set_state(state)
	check_eq(win.total("profit")[1], "$2,760", "the profit shows as given, comma and all")
	check(win.footer.visible and win.footer.get_child(0).get_child_count() == 3,
			"income, expenses and profit sit in the footer, outside the scrolling body")
	win.select_page(1)
	check(not win.footer.visible, "the chart pages have no footer")
	win.free()


func test_a_report_is_modal_and_the_selection_leaves_it_alone() -> void:
	var hud := _hud("chunky")
	var win := ModernHistoryWindow.new()
	hud.open_window(win, true)
	check(hud.find_child("Dim", true, false) != null, "the world is dimmed behind a report")
	var bar := hud.find_child("TopBar", true, false) as Control
	check(win.position.y >= bar.position.y + bar.size.y, "it starts below the top bar, not over it")
	hud.close_selection()
	check(hud.window() == win, "the selection going away doesn't close a report")
	var closed := []
	hud.window_closed.connect(func() -> void: closed.append(true))
	win.find_child("Close", true, false).pressed.emit()
	check_eq(closed.size(), 1, "its close button closes it and tells the host")
	check(hud.window() == null, "and the HUD drops it")
	hud.free()


func test_switching_theme_with_a_report_open_keeps_it() -> void:
	var hud := _hud("glass", 1080)
	var win := ModernFinancesWindow.new()
	hud.open_window(win, true)
	win.set_state(_finances())
	win.select_page(1)
	var news := ModernNewspaperWindow.new()
	for id in ["aero", "chunky", "notebook", "glass"]:
		hud.apply_theme(id, 1)
		check(hud.window() == win, id + ": the window stays")
		check_eq(win.page(), 1, id + ": on its tab")
		check_eq(win.cell_text("balance"), "$8,130", id + ": with its state")
		check(is_equal_approx(win.size.x, 820.0 * 1.5), id + ": at the window's scale")
		win.set_state(_finances())
		check_eq(win.legend()[0], "● Daily Income", id + ": and updates in place")
	hud.open_window(news, true)
	news.set_state(_paper())
	for id in ["notebook", "aero"]:
		hud.apply_theme(id)
		check_eq(news.masthead(), "Day 12  ·  Test School  ·  3.50 stars", id + ": the paper keeps its page")
	hud.free()


func test_report_buttons_sound_like_the_originals() -> void:
	var hud := _hud("aero")
	_listen()
	var fin := ModernFinancesWindow.new()
	hud.open_window(fin, true)
	fin.set_state(_finances())
	var tabs := fin.find_children("*", "Button", true, false).filter(
			func(b: Node) -> bool: return (b as Button).text in ModernFinancesWindow.PAGES)
	check_eq(tabs.size(), 7, "seven tabs")
	var morale: Button = tabs[4]
	morale.mouse_entered.emit()
	morale.pressed.emit()
	check_eq(_heard, ["alt_rollover_b", "ingame_downclick_b"] as Array[String],
			"Morale is the Graphs column's morale_button")
	_heard.clear()
	(tabs[0] as Button).pressed.emit()
	check(_heard.is_empty(), "Summary has no sound in the original, so none here")

	var news := ModernNewspaperWindow.new()
	hud.open_window(news, true)
	news.set_state(_paper())
	_heard.clear()
	news.nav_button("prev").mouse_entered.emit()
	news.nav_button("prev").pressed.emit()
	check_eq(_heard, ["alt_rollover", "turn_newspaper"] as Array[String], "Earlier issue is the paper's Prev")
	_heard.clear()
	news.coupon_button(1).mouse_entered.emit()
	news.coupon_button(1).pressed.emit()
	check_eq(_heard, ["alt_rollover", "downclick"] as Array[String], "a coupon is the paper's EventButton")
	_heard.clear()
	news.find_child("Close", true, false).mouse_entered.emit()
	news.find_child("Close", true, false).pressed.emit()
	check_eq(_heard, ["ingame_rollover", "back"] as Array[String], "the paper's Close")

	var objectives := ModernObjectivesWindow.new()
	hud.open_window(objectives, true)
	objectives.set_state({"kind": "pass", "description": "", "time_limit": "", "time_left": "1.00", "best_time": ""})
	_heard.clear()
	objectives.action_button("play").pressed.emit()
	objectives.action_button("quit").pressed.emit()
	objectives.find_child("Close", true, false).pressed.emit()
	check(_heard.is_empty(), "the objectives' own widgets are silent in the original")

	var history := ModernHistoryWindow.new()
	hud.open_window(history, true)
	_heard.clear()
	history.find_child("Close", true, false).pressed.emit()
	check(_heard.is_empty(), "the message history's close is silent in the original")
	UiSounds.sink = Callable()
	hud.free()


func test_original_text_logic_is_shared_with_the_newspaper_window() -> void:
	var texts := StringTable.new()
	texts._strings = {"No Coupon Available.": "None today", "No_Event_Desc": "Nothing", "DIALOG_COST": "Cost:"}
	var none := NewspaperView.coupons(texts, null)
	check_eq(none.size(), NewspaperView.SLOT_COUNT, "a coupon per slot")
	check_eq(none[0]["label"], "None today", "an empty slot says so")
	check_eq(none[0]["event_id"], 0, "and has no event")
	check_eq(none[0]["cost"], "Cost: $0", "with no cost")
	var stories := StringTable.new()
	stories._strings = {}
	for i in 10:
		stories._strings["k%d" % i] = "text %d" % i
	var issue := {"day": 3, "types": [0, 1, 2, 3, 4]}
	var out := NewspaperView.stories_of(stories, issue)
	check_eq(out.size(), 5, "five story slots")
	check_eq(out[0], {"headline": "text 0", "article": "text 1"}, "the lead is the first pair in the file")
	check_eq(out[1], {"headline": "text 2", "article": "text 3"}, "then the next types' pairs")
	check_eq(NewspaperView.stories_of(stories, {})[0], {"headline": "", "article": ""}, "a blank page has no stories")


func test_report_window_shows_the_report_card_panels_values() -> void:
	var card := {"academics": 74, "athletics": 91, "obedience": 59, "happiness": 80, "facilities": 65}
	var panel := ReportCardPanel.new()
	panel.update_card(card)
	for id in ModernTheme.ids:
		var hud := _hud(id, 1080)
		var win := ModernReportWindow.new()
		hud.open_window(win)
		win.set_state({"school": "Test School", "card": card})
		check_eq(win.kicker(), "SCHOOL REPORT", id + ": kicker")
		check_eq(win.title(), "Test School", id + ": the school's name is the title")
		for stat: String in ReportCardPanel.STATS:
			check_eq(win.value_text(stat), panel.stat_text(stat), id + ": " + stat + " as the panel shows it")
		check_eq(win.value_text("academics"), "74% (C)", id + ": academics")
		check_eq(win.value_text("athletics"), "91% (A)", id + ": athletics")
		check_eq(win.value_text("obedience"), "59% (F)", id + ": obedience")
		check_eq(win.total_grade(), "C", id + ": total 369 / 5 = 74 is a C")
		hud.free()
	panel.free()


func test_report_window_with_no_card_is_all_zero() -> void:
	var panel := ReportCardPanel.new()
	panel.clear()
	var hud := _hud("glass")
	var win := ModernReportWindow.new()
	hud.open_window(win)
	win.set_state({"school": "", "card": {}})
	for stat: String in ReportCardPanel.STATS:
		check_eq(win.value_text(stat), panel.stat_text(stat), stat + ": as the panel's reset shows it")
	check_eq(win.value_text("facilities"), "0% (F)", "0% (F) with no card")
	check_eq(win.total_grade(), "F", "the total is F")
	hud.free()
	panel.free()


func test_school_block_of_the_top_bar_asks_for_the_report() -> void:
	var hud := _hud("chunky")
	var asked: Array[String] = []
	hud.action_requested.connect(func(action: String) -> void: asked.append(action))
	var block := hud.find_child("SchoolButton", true, false) as Button
	check(block != null and block.flat, "the school name and stars are a flat button")
	if block != null:
		block.pressed.emit()
	check(asked.size() == 1 and asked[0] == "report", "a click on it asks for the report")
	hud.free()
