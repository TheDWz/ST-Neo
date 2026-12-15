# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern UI (docs/modern_ui.md): its four themes, the icons and fonts, and the HUD's numbers.


func test_each_theme_loads() -> void:
	check_eq(ModernTheme.ids.size(), 4, "four themes")
	for id in ModernTheme.ids:
		for scale in [1.0, 1.5, 3.0]:
			for accent in 3:
				var theme := ModernTheme.make(id, accent, scale)
				check(theme != null, "%s loads at x%s" % [id, scale])
		var theme := ModernTheme.make(id, 0, 2.0)
		check(theme.get_font("font", "Label").get_height(28) > 0.0, id + ": its font loads")
		check(theme.has_stylebox("panel", "ModernPanel"), id + ": has a panel style")
		check(theme.has_stylebox("normal", "AccentButton"), id + ": has an accent button")
		check_eq(theme.get_font_size("font_size", "HeadingLabel"), roundi(int(ModernTheme.tokens(id)["title"]) * 2.0 * 0.75),
				id + ": heading size scales")
		check_eq(ModernTheme.accent_color(id, 0), ModernTheme.tokens(id)["accents"][0], id + ": default accent is the first")
		check_eq((ModernTheme.tokens(id)["accents"] as Array).size(), 3, id + ": three accents")
	check_eq(ModernTheme.normalize("Glass"), "glass", "a setting value normalises")
	check_eq(ModernTheme.normalize("whatever"), ModernTheme.ORIGINAL, "an unknown value is the original UI")


func test_theme_setting_defaults_to_original() -> void:
	var saved := UserSettings.path
	UserSettings.path = tmp_dir().path_join("settings_none.cfg")
	check_eq(ModernTheme.setting(), ModernTheme.ORIGINAL, "no file: original")
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "theme", "Aero")
	cfg.set_value("ui", "accent", 2)
	cfg.save(UserSettings.path)
	check_eq(ModernTheme.setting(), "aero", "ui/theme is read")
	check_eq(ModernTheme.accent_setting(), 2, "ui/accent is read")
	UserSettings.path = saved


func test_fonts_and_licences_are_bundled() -> void:
	for file in ["Inter", "NotoSans", "Fredoka", "Kalam", "Nunito"]:
		check(FileAccess.file_exists("res://ui/modern/fonts/OFL-%s.txt" % file), file + ": licence is next to the font")
	for id in ModernTheme.ids:
		var t := ModernTheme.tokens(id)
		check(ModernTheme.font(t["body_font"], t["regular"]) != null, id + ": body font")
		check(ModernTheme.font(t["heading_font"], t["bold"]) != null, id + ": heading font")


func test_icons_render() -> void:
	for icon_name: String in ModernIcons.SHAPES:
		var tex := ModernIcons.texture(icon_name, 48)
		check(tex != null and tex.get_width() == 48, icon_name + ": renders at 48 px")
		var img := tex.get_image()
		var ink := false
		for y in 48:
			for x in 48:
				if img.get_pixel(x, y).a > 0.5:
					ink = true
		check(ink, icon_name + ": draws something")


func test_hud_shows_the_state_it_is_given() -> void:
	for id in ModernTheme.ids:
		var hud := _hud(id)
		hud.show_state({"school": "Test School", "stars": 2.5, "money": 12345, "money_change": -250, "day": 7,
				"students": 18, "capacity": 24, "speed": 2, "ticker": "Hello"})
		check_eq(hud.text_of("school"), "Test School", id + ": school name")
		check_eq(hud.text_of("stars"), "2.50", id + ": star rating")
		check_eq(hud.text_of("money"), "$12,345", id + ": money")
		check_eq(hud.text_of("money_change"), "-$250 today", id + ": today's change")
		check_eq(hud.text_of("day"), "Day 7", id + ": day")
		check_eq(hud.text_of("students"), "18 / 24", id + ": students over capacity")
		check_eq(hud.text_of("ticker"), "Hello", id + ": ticker")
		hud.free()


func test_switching_theme_keeps_what_the_hud_shows() -> void:
	var hud := _hud("chunky")
	hud.show_state({"school": "Keep Me", "money": 99, "day": 3, "students": 1, "capacity": 2})
	for id in ModernTheme.ids:
		hud.apply_theme(id, 1)
		check_eq(hud.theme_id, id, "theme is " + id)
		check_eq(hud.text_of("school"), "Keep Me", id + ": school kept")
		check_eq(hud.text_of("money"), "$99", id + ": money kept")
	hud.free()


func test_hud_scales_with_the_window_height() -> void:
	var hud := _hud("aero")
	check(is_equal_approx(hud.ui_scale, 1.0), "720 px high is scale 1")
	hud.size = Vector2(1920, 1080)
	hud.apply_theme("aero")
	check(is_equal_approx(hud.ui_scale, 1.5), "1080 px high is scale 1.5")
	var bar_1080 := (hud.find_child("TopBar", true, false) as Control).size
	hud.size = Vector2(3840, 2160)
	hud.apply_theme("aero")
	check(is_equal_approx(hud.ui_scale, 3.0), "2160 px high is scale 3")
	var bar_4k := (hud.find_child("TopBar", true, false) as Control).size
	check(is_equal_approx(bar_4k.y, 64.0 * 3.0), "the top bar is 64 px x the scale")
	check(is_equal_approx(bar_1080.y, 96.0), "the top bar is 96 px at 1080p")
	hud.free()


func test_rail_and_actions_emit() -> void:
	var hud := _hud("notebook")
	var seen: Array = []
	hud.action_requested.connect(func(a: String) -> void: seen.append(a))
	hud.speed_requested.connect(func(s: int) -> void: seen.append(s))
	hud.pause_requested.connect(func() -> void: seen.append("pause"))
	for button in hud.find_children("*", "Button", true, false):
		if (button as Button).tooltip_text == "Newspaper":
			(button as Button).pressed.emit()
		elif (button as Button).tooltip_text == "Speed 3x (3)":
			(button as Button).pressed.emit()
		elif (button as Button).tooltip_text == "Pause (Space)":
			(button as Button).pressed.emit()
	check_eq(seen.size(), 3, "three presses reported")
	check("newspaper" in seen and 4 in seen and "pause" in seen, "the buttons report what was pressed: %s" % [seen])
	hud.open_category("staff")
	check_eq(seen.back(), "staff", "Staff asks WorldView for the hire menu")
	hud.free()


func test_card_lists_buildings_of_a_category() -> void:
	var catalog := BuildingCatalog.new()
	var session := BuildSession.new()
	session.catalog = catalog
	var defs: Array[BuildingDef] = []
	for spec in [["Math_Small", "standard", 4000, "Math"], ["Math_Large", "deluxe", 9000, "Math"],
			["Art_Small", "standard", 3000, "Art"]]:
		var def := BuildingDef.from_pairs(spec[0], "academic", false, [["Cost", str(spec[2])], ["OperatingCost", "50"],
				["ClassificationIconName", spec[1]], ["CategoryIconName", spec[3]], ["MaxStaff", "1"]])
		defs.append(def)
		catalog._defs.append(def)
		catalog._by_id[def.id.to_lower()] = def
		if not catalog._by_group.has("academic"):
			var bucket: Array[BuildingDef] = []
			catalog._by_group["academic"] = bucket
		(catalog._by_group["academic"] as Array[BuildingDef]).append(def)
	var model := ModernBuildModel.new(session, null, "")
	var families := model.families("academic")
	check_eq(families.size(), 2, "Math and Art are two families")
	var math: Dictionary = families.filter(func(f: Dictionary) -> bool: return f["key"] == "Math")[0]
	check_eq((math["defs"] as Array).size(), 2, "Math has two sizes")
	var card := model.card(math["defs"][0], math)
	check_eq(card["cost"], 4000, "card cost")
	check_eq(card["upkeep"], 50, "card upkeep")
	check_eq(card["needs"], "1 staff", "card needs")
	check_eq((card["sizes"] as Array).size(), 2, "size choice")
	check_eq(card["sizes"][0]["label"], "Medium", "standard is Medium")
	var hud := _hud("glass")
	hud.set_model(model)
	hud.open_category("academic")
	check(hud.find_child("BuildingCard", true, false).visible, "the card opens")
	check_eq(hud.current_def().id, math["defs"][0].id if hud.current_def().icon == "Math" else hud.current_def().id,
			"a building is shown")
	check(hud.text_of("cost") != "", "the card shows a cost")
	var pinned := true  # Place building must not sit in a scrolling part of the card
	var node: Node = hud.find_child("PlaceButton", true, false)
	while node != hud.find_child("BuildingCard", true, false):
		pinned = pinned and not node is ScrollContainer
		node = node.get_parent()
	check(pinned, "Place building is outside the card's scrolling part")
	var placed := []
	hud.place_requested.connect(func(id: String) -> void: placed.append(id))
	(hud.find_child("PlaceButton", true, false) as Button).pressed.emit()
	check_eq(placed.size(), 1, "Place building asks to place")
	hud.open_category("academic")
	check(not hud.find_child("BuildingCard", true, false).visible, "the open category closes again")
	hud.free()
	session.free()


func test_slider_track_and_fill_have_height() -> void:
	for id in ModernTheme.ids:
		var theme := ModernTheme.make(id, 0, 1.0)
		for box_name in ["slider", "grabber_area"]:
			var box := theme.get_stylebox(box_name, "HSlider")
			check(box.get_minimum_size().y > 0.0, "%s: HSlider %s is visible (has a height)" % [id, box_name])


func test_star_row_drops_slivers() -> void:
	# Ratings 0.00-0.05 used to clip the first star to a sliver the engine rejects ("triangulation failed").
	var star_row := ModernHud.StarRow
	var star := ModernHud.StarRow._star(Vector2(7.5, 7.0), 7.0)
	for n in 11:
		var value := n * 0.005
		var polys := star_row.fill_polygons(star, 15.0, 14.0, 0, value)
		check(polys.is_empty(), "rating %.3f draws no sliver" % value)
	var full := star_row.fill_polygons(star, 15.0, 14.0, 0, 0.5)
	check(not full.is_empty(), "a half-filled first star still draws")
	for poly: PackedVector2Array in full:
		check(not Geometry2D.triangulate_polygon(poly).is_empty(), "a half-filled star's polygon triangulates")


func _hud(id: String) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = Vector2(1280, 720)
	hud.apply_theme(id)
	return hud


func test_paths_card_swatches_report_and_highlight() -> void:
	for id in ModernTheme.ids:
		var hud := _hud(id)
		var ids: Array[String] = []
		var actions: Array[String] = []
		hud.paint_requested.connect(func(swatch: String) -> void: ids.append(swatch))
		hud.action_requested.connect(func(a: String) -> void: actions.append(a))
		var rail: Array[String] = []
		for cat in ModernBuildModel.CATEGORIES:
			rail.append(cat["id"])
		check_eq(rail.slice(rail.size() - 3), ["grounds", "paths", "staff"] as Array[String],
				id + ": Paths sits between Grounds and Staff")
		check(hud.find_child("Paths", true, false) is Button, id + ": the rail has a Paths button")
		var state := {"path_cost": 5, "grass_cost": 6, "flower_cost": 12, "paint": ""}
		hud.show_state(state)
		hud.open_category("paths")
		var card := hud.find_child("PathsWindow", true, false) as ModernPathsWindow
		check(card.visible and not hud.find_child("BuildingCard", true, false).visible, id + ": Paths opens its own card")
		check_eq(card.path_title(), "Paths, $5 each", id + ": the title has the path cost")
		for style in ModernPathsWindow.PATH_COUNT:
			check(card.swatch("path%d" % style) != null, "%s: swatch %d is there, plain without an import" % [id, style])
			card.swatch("path%d" % style).pressed.emit()
		check_eq(ids.size(), 16, id + ": every path swatch reports")
		check_eq(ids[3], "path3", id + ": a path swatch names its style")
		ids.clear()
		card.set_segment(1)
		card.swatch("grass").pressed.emit()
		card.swatch("flowers").pressed.emit()
		check_eq(ids, ["grass", "flowers"] as Array[String], id + ": the lawn swatches")
		check_eq(card.caption("flowers"), "Flowers, $12", id + ": a lawn swatch shows its cost")
		ids.clear()
		card._tabs.select(2)  # Clear Area
		check_eq(ids, ["erase"] as Array[String], id + ": Clear Area starts erasing")
		state["paint"] = "grass"
		hud.show_state(state)
		check_eq(card.swatch("grass").theme_type_variation, &"SwatchSelectedButton",
				id + ": the swatch in use is highlighted")
		check_eq(card.swatch("flowers").theme_type_variation, &"SwatchButton", id + ": the others are not")
		state["paint"] = ""
		hud.show_state(state)
		check_eq(card.swatch("grass").theme_type_variation, &"SwatchButton", id + ": the highlight goes when painting ends")
		hud.free()


func test_paint_bar_follows_painting_and_done_ends_it() -> void:
	var hud := _hud("chunky")
	var actions: Array[String] = []
	hud.action_requested.connect(func(a: String) -> void: actions.append(a))
	var bar := hud.find_child("PaintBar", true, false) as ModernPaintBar
	check(bar != null and not bar.visible, "the paint bar is hidden while not painting")
	hud.show_state({"paint": "path2", "paint_text": "Path: 12 tiles, $60"})
	check(bar.visible, "it shows while painting")
	check_eq(hud.text_of("paint"), "Path: 12 tiles, $60", "its text is the stroke's")
	hud.show_state({"paint": "path2", "paint_text": "money"})
	check_eq(hud.text_of("paint"), "money", "it follows a refusal")
	bar.done.pressed.emit()
	check_eq(actions, ["paint_done"] as Array[String], "Done reports it")
	hud.show_state({"paint": ""})
	check(not bar.visible, "the bar goes when painting ends")
	hud.free()


func test_paths_card_opens_on_the_asked_segment() -> void:
	var hud := _hud("glass")
	var card := hud.find_child("PathsWindow", true, false) as ModernPathsWindow
	hud.open_category("paths", 1)
	check(card.visible and card.segment() == 1, "T opens it on Lawns")
	hud.open_category("paths", 0)
	check(card.visible and card.segment() == 0, "P switches the open card to Paths")
	hud.open_category("paths", 0)
	check(not card.visible, "P again closes it")
	hud.open_category("paths", 0)
	hud.open_category("grounds")
	check(not card.visible and hud.category() == "grounds", "another category takes its place")
	hud.free()


func test_ticker_pin_shows_only_with_a_location() -> void:
	var hud := _hud("aero")
	var actions: Array[String] = []
	hud.action_requested.connect(func(a: String) -> void: actions.append(a))
	var pin: Button = null
	for button in hud.find_children("*", "Button", true, false):
		if (button as Button).tooltip_text == "Show where (F)":
			pin = button
	hud.show_state({"ticker": "Fire!!", "ticker_focus": true})
	check(pin.visible, "the pin shows for a located message")
	pin.pressed.emit()
	check_eq(actions, ["focus"] as Array[String], "it asks for the focus")
	hud.show_state({"ticker": "Fire!!", "ticker_focus": false})
	check(not pin.visible, "it goes when the message points nowhere")
	hud.free()


# A HUD of `size` in the scene tree (the panels fit their scroll areas there), after a few frames of layout.
func _hud_in_tree(id: String, size: Vector2) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = size
	hud.apply_theme(id)
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	return hud


func _frames(n: int) -> void:
	for i in n:
		await (Engine.get_main_loop() as SceneTree).process_frame


func test_rail_fits_without_scrolling_at_1080_and_1200() -> void:
	for id in ModernTheme.ids:
		for height in [1080.0, 1200.0]:
			var hud := _hud_in_tree(id, Vector2(1920, height))
			await _frames(3)
			var rail := hud.find_child("BuildRail", true, false) as ModernPanel
			var scroll := rail.get_child(0) as ScrollContainer
			var content := scroll.get_child(0) as Control
			check(scroll.size.y >= content.get_combined_minimum_size().y - 0.5,
					"%s at 1920x%d: all %d rail buttons show without scrolling (%s of %s px)" % [id, height,
					ModernBuildModel.CATEGORIES.size(), scroll.size.y, content.get_combined_minimum_size().y])
			hud.free()


func test_a_window_keeps_its_height_under_the_ticker_on_a_phone() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	var hud := _hud_in_tree("chunky", Vector2(2400, 1080))
	hud.show_state({"ticker": ""})
	var win := ModernHireWindow.new()
	hud.open_window(win, true)
	await _frames(4)
	var before := win.max_height
	hud.show_state({"ticker": "Food poisoning in the cafeteria!"})
	await _frames(4)
	var ticker := hud.find_child("Ticker", true, false) as Control
	check(ticker.visible, "the ticker shows")
	check_eq(win.max_height, before, "a message does not shrink the open window")
	hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0


## A phone in landscape: the staff menu opens over the top bar, compact, and shows every candidate, the picked one's
## stats and Hire without scrolling. On a desktop screen it still opens under the bar.
func test_staff_menu_fits_a_phone_without_scrolling() -> void:
	var rows: Array = []
	for i in 5:
		rows.append({"name": "Candidate %d" % i, "shows_stats": true, "stats": [5, 6, 7], "wage": "$1,177 / day"})
	var state := {"type": "teacher", "candidates": rows, "selected": 0, "refusal": "", "can_hire": true}
	for phone in [true, false]:
		UiMetrics.touch_override = 1 if phone else 0
		UiMetrics.dpi_override = 420.0 if phone else 0.0
		for id in ["chunky", "glass"]:
			var label := "%s on a %s: " % [id, "phone" if phone else "desktop"]
			var hud := _hud_in_tree(id, Vector2(2400, 1080) if phone else Vector2(1920, 1080))
			hud.show_state({"ticker": "A new newspaper has been released."})
			var win := ModernHireWindow.new()
			hud.open_dialog(win)
			win.set_state(state)
			await _frames(5)
			var bar := hud.find_child("TopBar", true, false) as Control
			var box := win.get_global_rect().grow(0.5)
			if phone:
				check(win.is_compact() and win.position.y < bar.get_global_rect().end.y, label + "opens compact, over the top bar")
			else:
				check(not win.is_compact() and win.position.y >= bar.get_global_rect().end.y, label + "opens under the top bar")
			var all_in := true
			for r in win.row_count():
				all_in = all_in and box.encloses((win.get("_rows") as Control).get_child(r).get_global_rect())
			check(all_in, label + "all five candidates show")
			var hire := win.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Hire")
			check(hire.size() == 1 and box.encloses((hire[0] as Control).get_global_rect()), label + "Hire shows")
			hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0


## The Paths card on a phone: compact, eight swatches to a row, so all sixteen and the mode tabs show (with a message
## on the ticker, which the card stops above).
func test_paths_card_shows_every_swatch_on_a_phone() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	var hud := _hud_in_tree("glass", Vector2(2400, 1080))
	hud.show_state({"path_cost": 5, "grass_cost": 6, "flower_cost": 12, "paint": "",
			"ticker": "Food poisoning in the cafeteria!"})
	hud.open_category("paths")
	await _frames(5)
	var card := hud.find_child("PathsWindow", true, false) as ModernPathsWindow
	var box := card.get_global_rect().grow(0.5)
	check(card.is_compact(), "the card is compact")
	var all_in := true
	for i in ModernPathsWindow.PATH_COUNT:
		all_in = all_in and box.encloses(card.swatch("path%d" % i).get_global_rect())
	check(all_in, "all sixteen swatches show")
	check_eq(card.title(), "Paths, $5 each", "the title carries the cost")
	card.press_mode(2)
	check_eq(card.mode(), "box", "the Area tab picks the box mode")
	hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0


## The build card on a phone: the list beside the details, so the cost and Place show without scrolling.
func test_build_card_shows_cost_and_place_on_a_phone() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	var hud := _hud_in_tree("chunky", Vector2(2400, 1080))
	hud.show_state({"ticker": "A new newspaper has been released."})
	hud.open_category("academic")
	await _frames(5)
	var card := hud.find_child("BuildingCard", true, false) as Control
	var box := card.get_global_rect().grow(0.5)
	var cost := ((hud.get("_cells") as Dictionary)["cost"] as Control).get_parent() as Control
	check(box.encloses(cost.get_global_rect()), "the Cost cell shows")
	check(box.encloses((hud.find_child("PlaceButton", true, false) as Control).get_global_rect()), "Place shows")
	check(not (hud.get("_preview") as Control).visible, "the model preview makes room")
	hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0


func test_side_cards_stop_above_the_ticker_on_a_phone() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	for id in ["chunky", "glass"]:
		var hud := _hud_in_tree(id, Vector2(2400, 1080))
		var state := \
				{"path_cost": 5, "grass_cost": 6, "flower_cost": 12, "paint": "", "ticker": "Food poisoning in the cafeteria!"}
		hud.show_state(state)
		hud.open_category("paths")
		await _frames(4)
		var card := hud.find_child("PathsWindow", true, false) as ModernPathsWindow
		var ticker := hud.find_child("Ticker", true, false) as Control
		check(ticker.visible, id + ": the ticker shows")
		check(card.position.x < ticker.position.x + ticker.size.x and card.position.x + card.size.x > ticker.position.x,
				id + ": the phone's pill is under the card's columns")
		check(card.position.y + card.size.y <= ticker.position.y, id + ": the Paths card ends above the ticker pill")
		hud.show_state({"path_cost": 5, "grass_cost": 6, "flower_cost": 12, "paint": "", "ticker": ""})
		await _frames(2)
		check(card.max_height > ticker.position.y - card.position.y, id + ": without a message the card gets the height back")
		hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0
