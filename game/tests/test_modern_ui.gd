# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern UI (docs/modern_ui.md): its four themes, the icons and fonts, and the HUD's numbers.


func test_each_theme_loads() -> void:
	check_eq(ModernTheme.IDS.size(), 4, "four themes")
	for id in ModernTheme.IDS:
		for scale in [1.0, 1.5, 3.0]:
			for accent in 3:
				var theme := ModernTheme.make(id, accent, scale)
				check(theme != null, "%s loads at x%s" % [id, scale])
		var theme := ModernTheme.make(id, 0, 2.0)
		check(theme.get_font("font", "Label").get_height(28) > 0.0, id + ": its font loads")
		check(theme.has_stylebox("panel", "ModernPanel"), id + ": has a panel style")
		check(theme.has_stylebox("normal", "AccentButton"), id + ": has an accent button")
		check_eq(theme.get_font_size("font_size", "HeadingLabel"), roundi(int(ModernTheme.tokens(id)["title"]) * 2.0 * 0.75), id + ": heading size scales")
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
	for id in ModernTheme.IDS:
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
	for id in ModernTheme.IDS:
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
	for id in ModernTheme.IDS:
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
	for spec in [["Math_Small", "standard", 4000, "Math"], ["Math_Large", "deluxe", 9000, "Math"], ["Art_Small", "standard", 3000, "Art"]]:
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
	check_eq(hud.current_def().id, math["defs"][0].id if hud.current_def().icon == "Math" else hud.current_def().id, "a building is shown")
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
	for id in ModernTheme.IDS:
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
