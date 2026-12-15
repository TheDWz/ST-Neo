# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern School window (staff, student and building lists): its three tabs and their filters, the rows it
## shows, the actions it reports, and the HUD's School button. States are made by hand (no game data);
## test_world_view_modern_school.gd runs it against a loaded school.

const _StatsLists := preload("res://scenes/world/stats_lists.gd")


func _hud(id: String, height := 720, width := 0) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = Vector2(width if width > 0 else height * 16 / 9, height)
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	hud.apply_theme(id)
	return hud


func _state(tab := 0, page := 0) -> Dictionary:
	var rows := []
	for i in 12:
		rows.append({"name": "Person %d" % i, "detail": "Teacher", "value": 0.5 + i * 0.01})
	return {"school": "Test School", "tab": tab, "pages": [page, 0, 0] if tab == 0 else [0, page, page], "rows": rows,
			"averages": [0.1, 0.2, 0.3, 0.4, 0.5, 0.6], "thoughts": PackedStringArray(["Nice lunch (3)", "Hot (1)"])}


func test_filters_match_the_original_lists() -> void:
	for i in ModernSchoolWindow.COLUMNS.size():
		check_eq((ModernSchoolWindow.FILTERS[i] as Array).size(), _StatsLists.pages(ModernSchoolWindow.COLUMNS[i]).size(),
				"tab %d has a button for each of the original's filters" % i)


func test_window_shows_its_state_in_every_theme() -> void:
	for id in ModernTheme.ids:
		for height: int in [720, 1080]:
			var hud := _hud(id, height)
			var win := ModernSchoolWindow.new()
			hud.open_window(win, true)
			win.set_state(_state())
			var tag := "%s@%d" % [id, height]
			check_eq(win.kicker(), "SCHOOL", tag + ": kicker")
			check_eq(win.title(), "Test School", tag + ": the school's name")
			check_eq(win.row_texts().size(), 12, tag + ": a row each")
			check_eq(win.row_texts()[3], ["Person 3", "Teacher", "53%"], tag + ": name, job, happiness")
			check(win.scroll().custom_minimum_size.y > 0.0, tag + ": the rows scroll")
			win.set_state(_state(1, 1))  # Students / Personalities
			check_eq(win.tab(), 1, tag + ": Students")
			check_eq(win.trait_bar(0).caption(), "Athletics", tag + ": the original's trait names")
			check(is_equal_approx(win.trait_bar(5).fraction(), 0.6), tag + ": six bars")
			win.set_state(_state(1, 2))
			check_eq(win.row_texts(), [["Nice lunch (3)"], ["Hot (1)"]], tag + ": remark (count) lines")
			win.set_state({"tab": 2, "pages": [0, 0, 4],
					"rows": [{"name": "Portable Math", "detail": "Condition", "value": 0.97}]})
			check_eq(win.page(), 4, tag + ": the Other filter")
			check_eq(win.row_texts()[0], ["Portable Math", "Condition", "97%"], tag + ": building and condition")
			hud.free()


func test_window_reports_tabs_filters_and_rows() -> void:
	var hud := _hud("chunky")
	var win := ModernSchoolWindow.new()
	hud.open_window(win, true)
	win.set_state(_state())
	var asked: Array[String] = []
	win.action_requested.connect(func(a: String) -> void: asked.append(a))
	(win.find_child("Row2", true, false) as Button).pressed.emit()
	var tabs := \
			win.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return n is ModernWindow.Tabs)
	(tabs[0].find_children("*", "Button", true, false)[1] as Button).pressed.emit()
	(tabs[1].find_children("*", "Button", true, false)[3] as Button).pressed.emit()
	check_eq(asked, ["row:2", "tab:1", "page:3"] as Array[String], "a row, a tab and a filter report themselves")
	hud.free()


func test_refresh_keeps_the_scroll_position() -> void:
	var hud := _hud("glass", 1080)
	var win := ModernSchoolWindow.new()
	hud.open_window(win, true)
	win.set_state(_state())
	await (Engine.get_main_loop() as SceneTree).process_frame
	await (Engine.get_main_loop() as SceneTree).process_frame
	win.scroll().scroll_vertical = 40
	check_eq(win.scroll().scroll_vertical, 40, "the list is long enough to scroll")
	var state := _state()
	state["rows"][0]["value"] = 0.9
	win.set_state(state)
	check_eq(win.scroll().scroll_vertical, 40, "the window refreshes while open without losing its place")
	check_eq(win.row_texts()[0][2], "90%", "and shows the new value")
	hud.free()


func test_school_button_asks_for_the_window() -> void:
	var hud := _hud("aero")
	var asked: Array[String] = []
	hud.action_requested.connect(func(a: String) -> void: asked.append(a))
	var buttons := hud.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.tooltip_text == "School (L)")
	check_eq(buttons.size(), 1, "one School button")
	var school := buttons[0] as Button
	var newspaper := hud.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.tooltip_text == "Newspaper")[0] as Button
	check(school.get_index() < newspaper.get_index(), "before Newspaper")
	check(school.icon != null, "with its icon")
	school.pressed.emit()
	check_eq(asked, ["school"] as Array[String], "it asks for the School window")
	var heard: Array[String] = []
	UiSounds.sink = func(sound: String) -> void: heard.append(sound)
	school.mouse_entered.emit()
	check_eq(heard, [UiSounds.hover("ingameui/hud", "StaffStatsButton")] as Array[String],
			"it sounds like the staff list button")
	hud.free()


func test_every_filter_label_shows_in_full() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for id in ["chunky", "glass"]:
		for shape: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2400, 1080)]:
			var hud := _hud(id, shape.y, shape.x)
			var win := ModernSchoolWindow.new()
			hud.open_window(win, true)
			for tab in 3:
				win.set_state({"tab": tab, "pages": [0, 0, 0], "rows": []})
				await tree.process_frame
				await tree.process_frame
				for button in win.find_children("*", "Button", true, false):
					var b := button as Button
					if b.text.is_empty():
						continue
					var text_px := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
							b.get_theme_font_size("font_size")).x
					var tag := "%s %s tab %d: '%s'" % [id, shape, tab, b.text]
					check(b.size.x >= text_px, tag + " shows in full (%d px for %d px of text)" % [b.size.x, text_px])
					check(win.get_global_rect().encloses(b.get_global_rect()), tag + " is inside the window")
			hud.free()
