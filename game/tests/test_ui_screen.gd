# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase


# 4x4 textures: "a" opaque red, "b" opaque green, "c" opaque blue, "t" left half transparent.
func _textures(path: String) -> Texture2D:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill({"a": Color.RED, "b": Color.GREEN, "c": Color.BLUE, "t": Color.WHITE}[path])
	if path == "t":
		img.fill_rect(Rect2i(0, 0, 2, 4), Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func _view(image: String, x: int, y: int) -> Dictionary:
	return {"layers": [{"image": image, "rect": [x, y, 4, 4], "src": [0, 0, 4, 4]}]}


func _layout(screen: String) -> Dictionary:
	return {"screen": screen, "widgets": [
		{"name": "Go", "kind": "button", "rect": [100, 50, 4, 4], "hit_rect": [100, 50, 4, 4],
			"frames": [_view("a", 100, 50), _view("b", 100, 50), _view("c", 100, 50)],
			"states": {"normal": _view("a", 100, 50), "hover": _view("b", 100, 50), "pressed": _view("c", 100, 50)}},
		{"name": "Corner", "kind": "image", "rect": [753, 5, 4, 4], "frames": [_view("t", 753, 5)]},
		{"name": "Speed", "kind": "toggle", "rect": [147, 580, 4, 4], "hit_rect": [147, 580, 4, 4],
			"instances": [[147, 580, 4, 4], [163, 580, 4, 4]],
			"frames": [_view("a", 147, 580), _view("b", 147, 580)]},
	], "texts": [{"name": "money", "rect": [331, 7, 136, 24], "size": 16, "color": "#2d1b8a", "align": "center"}]}


func _screen(key: String, size: Vector2) -> UiScreen:
	var s := UiScreen.new()
	s.build(_layout(key), _textures)
	s.size = size
	s.relayout()
	return s


func test_letterboxed_screen_scales_and_centres_the_canvas() -> void:
	var s := _screen("shell/main", Vector2(1920, 1080))
	var go := s.widget("Go")
	check_eq(go.scale, Vector2(1.8, 1.8), "scale fits the height")
	check_eq(go.position, Vector2(240 + 100 * 1.8, 50 * 1.8), "centred with side bars")
	s.free()


func test_relayout_all_applies_a_changed_scale_setting_to_screens_in_the_tree() -> void:
	var s := _screen("ingameui/hud", Vector2(1500, 900))
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	check_eq(s.widget("Go").scale, Vector2(1.5, 1.5), "scaled up to fit")
	UiScreen.whole_numbers = true
	UiScreen.relayout_all()
	check_eq(s.widget("Go").scale, Vector2(1, 1), "whole numbers only, with no relayout of its own")
	UiScreen.whole_numbers = false
	UiScreen.relayout_all()
	check_eq(s.widget("Go").scale, Vector2(1.5, 1.5), "and back")
	s.free()


func test_anchored_screen_pins_pieces_to_edges() -> void:
	var s := _screen("ingameui/hud", Vector2(1920, 1080))
	check_eq(s.widget("Go").position, Vector2(180, 90), "top-left piece stays left")
	check_eq(s.widget("Corner").position, Vector2(1920 - 47 * 1.8, 9), "top-right piece pins right")
	var speed := s.widget("Speed", 1)
	check(speed != null, "second instance of a repeated widget")
	check_eq(speed.canvas_origin, Vector2(163, 580), "instance at its own canvas spot")
	check_eq(speed.position, Vector2(960 + (163 - 400) * 1.8, 1080 - 20 * 1.8), "bottom-centre piece")
	s.free()


func _bar(wname: String, width: int) -> Dictionary:
	var v := {"layers": [{"image": "a", "rect": [0, 528, width, 4], "src": [0, 0, 4, 4]}]}
	return {"name": wname, "kind": "image", "rect": [0, 528, width, 4], "frames": [v], "states": {"normal": v},
		"position_source": "unused" if wname != "bg_center_bot" else "measured"}


func _hud_bars(size: Vector2) -> UiScreen:
	var s := UiScreen.new()
	s.build({"screen": "ingameui/hud", "widgets": [
		_bar("bg_center_bot", 474), _bar("bg_center_bot2", 698), _bar("bg_center_bot3", 954)]}, _textures)
	s.widget("bg_center_bot").canvas_origin = Vector2(137, 528)  # the measured spot
	s.size = size
	s.relayout()
	return s


func test_hud_bottom_bar_uses_the_narrowest_art_that_covers_the_gap() -> void:
	for case in [[Vector2(800, 600), "bg_center_bot"], [Vector2(1920, 1080), "bg_center_bot3"],
			[Vector2(2560, 1080), "bg_center_bot3"], [Vector2(1024, 600), "bg_center_bot2"],
			[Vector2(1920, 1200), "bg_center_bot2"]]:
		var s := _hud_bars(case[0])
		check_eq(ScreenFixups.bottom_bar_art(s), case[1], "art at %s" % case[0])
		for n in ["bg_center_bot", "bg_center_bot2", "bg_center_bot3"]:
			check_eq(s.widget(n).visible, n == case[1], "%s visibility at %s" % [n, case[0]])
		var bar := s.widget(case[1])
		var gap_mid := (137.0 * s._scale() + s.size.x - 189.0 * s._scale()) / 2.0
		check(absf(bar.position.x + bar.size.x * s._scale() / 2.0 - gap_mid) < 0.01, "bar centred in the gap at %s" % case[0])
		s.free()


func test_button_states_and_press() -> void:
	var s := _screen("shell/main", Vector2(800, 600))
	var go := s.widget("Go")
	var got := []
	s.widget_pressed.connect(func(n: String, i: int) -> void: got.append([n, i]))
	check_eq(go.current_layers()[0]["tex"].get_image().get_pixel(0, 0), Color.RED, "normal art")
	go.notification(Control.NOTIFICATION_MOUSE_ENTER)
	check_eq(go.current_layers()[0]["tex"].get_image().get_pixel(0, 0), Color.GREEN, "hover art")
	TouchInput.active = true
	check_eq(go.current_layers()[0]["tex"].get_image().get_pixel(0, 0), Color.RED, "no hover art under a finger")
	TouchInput.active = false
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	go._gui_input(down)
	check_eq(go.current_layers()[0]["tex"].get_image().get_pixel(0, 0), Color.BLUE, "pressed art")
	var up := down.duplicate()
	up.pressed = false
	go._gui_input(up)
	check_eq(got, [["Go", 0]], "release over the button presses it")
	go.disabled = true
	go._gui_input(down)
	go._gui_input(up)
	check_eq(got.size(), 1, "a disabled button ignores clicks")
	var speed := s.widget("Speed", 1)
	speed.selected = true
	check_eq(speed.current_layers()[0]["tex"].get_image().get_pixel(0, 0), Color.GREEN, "selected toggle")
	s.free()


func test_clicks_pass_through_transparent_pixels() -> void:
	var s := _screen("shell/main", Vector2(800, 600))
	var corner := s.widget("Corner")
	check(not corner._has_point(Vector2(0.5, 1)), "transparent pixel lets the click through")
	check(corner._has_point(Vector2(3, 1)), "opaque pixel takes the click")
	check(s.widget("Go")._has_point(Vector2(1, 1)), "hit box takes the click")
	s.free()


func test_imported_screens_load() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty() or not FileAccess.file_exists(root.path_join("ui/ingameui/hud/layout.json")):
		skip("needs ST_IMPORT with UI layouts (importer 9)")
		return
	for key in ["shell/main", "shell/playselect", "ingameui/hud", "ingameui/bankrupcywarning"]:
		var s := UiScreen.load_screen(root, key)
		check(s != null and s.widget_names().size() > 0, "%s loads with widgets" % key)
		if s != null:
			var drawn := 0
			for n in s.widget_names():
				if not s.widget(n).current_layers().is_empty():
					drawn += 1
			check(drawn > 0, "%s draws images (%d widgets)" % [key, drawn])
			s.free()


func test_imported_hud_bottom_bar_art() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty() or not FileAccess.file_exists(root.path_join("ui/ingameui/hud/layout.json")):
		skip("needs ST_IMPORT with UI layouts (importer 9)")
		return
	var s := UiScreen.load_screen(root, "ingameui/hud")
	for case in [[Vector2(800, 600), "bg_center_bot"], [Vector2(1920, 1080), "bg_center_bot3"],
			[Vector2(1920, 1200), "bg_center_bot2"], [Vector2(2560, 1440), "bg_center_bot3"],
			[Vector2(2560, 1600), "bg_center_bot2"], [Vector2(2560, 1080), "bg_center_bot3"]]:
		s.size = case[0]
		s.relayout()
		check_eq(ScreenFixups.bottom_bar_art(s), case[1], "imported art at %s" % case[0])
		check(s.widget(case[1]).visible, "the chosen bar shows at %s" % case[0])
		var bar := s.widget(case[1])
		var left := s.widget("bg_left_bot")
		var right := s.widget("bg_right_bot")
		var scale := s._scale()
		if case[0].x / case[0].y < 1.9:  # 21:9 keeps its accepted gap
			check(bar.position.x <= left.position.x + left.size.x * scale + 0.5
					and bar.position.x + bar.size.x * scale + 0.5 >= right.position.x, "no gap beside the bar at %s" % case[0])
		if case[1] != "bg_center_bot":
			check(bar.get_index() < left.get_index() and bar.get_index() < right.get_index(),
					"the bar draws under the side pieces at %s" % case[0])
		for n in ["pause", "ObjectivesButton", "HistoryButton"]:
			if s.widget(n) != null:
				check(s.widget(case[1]).get_index() < s.widget(n).get_index(), "%s draws over the bar at %s" % [n, case[0]])
	s.free()


func test_full_screen_frame_follows_the_window_edges() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty() or not FileAccess.file_exists(root.path_join("ui/ingameui/fullscreenviewport/layout.json")):
		skip("needs ST_IMPORT with UI layouts")
		return
	var s := UiScreen.load_screen(root, "ingameui/fullscreenviewport")
	for window in [Vector2(800, 600), Vector2(1920, 1080), Vector2(1920, 1200), Vector2(2560, 1080), Vector2(1000, 900)]:
		s.size = window
		s.relayout()
		var k := s._scale()
		var frame := s.widget("800x600")
		check_eq(frame.position, Vector2.ZERO, "frame starts at the window's corner at %s" % window)
		check(frame.size.is_equal_approx(window / k), "frame covers the window at %s" % window)
		var camera := s.widget("camera")
		check(is_equal_approx(camera.position.x, 6.0 * k) and is_equal_approx(camera.position.y + 57.0 * k, window.y),
				"camera button sits in the bottom-left corner at %s" % window)
		var expand := s.widget("expand")
		check(is_equal_approx(expand.position.x + 20.0 * k, window.x)
				and is_equal_approx(expand.position.y + 20.0 * k, window.y),
				"shrink button sits in the bottom-right corner at %s" % window)
	s.free()


func test_every_imported_screen_loads() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty() or not FileAccess.file_exists(root.path_join("ui/shell/main/layout.json")):
		skip("needs ST_IMPORT with UI layouts (importer 9)")
		return
	var ui := root.path_join("ui")
	for area in ["shell", "ingameui"]:
		for dir in DirAccess.get_directories_at(ui.path_join(area)):
			if not FileAccess.file_exists(ui.path_join(area).path_join(dir).path_join("layout.json")):
				continue
			var key := "%s/%s" % [area, dir]
			var screen := UiScreen.load_screen(root, key)
			check(screen != null and not screen.widget_names().is_empty(), "%s loads with widgets" % key)
			if screen != null:
				screen.free()


func test_text_fields_show_set_values() -> void:
	var s := _screen("ingameui/hud", Vector2(1920, 1080))
	var label := s.text_label("money")
	check(label != null and not label.visible, "a text field starts hidden")
	check(s.set_text("money", "$1,881,410"), "set a measured field")
	check(label.visible and label.text == "$1,881,410", "the value shows")
	check_eq(label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "alignment from the layout")
	check_eq(label.position, Vector2(960 + (331 - 400) * 1.8, 7 * 1.8), "anchored like the top-centre bar")
	check(not s.set_text("nope", "x"), "unknown field")
	s.free()


func test_hud_bar_text_sits_on_the_originals_baseline() -> void:
	# Measured on the original's shots: ink starts 1 px left of the layout's box and the baseline is 2-3 px above
	# where a 20 px box (grown to a Label's 23 px) put it. Same at every window size and UI scale.
	var layout := {"screen": "ingameui/hud", "widgets": [], "texts": [
		{"name": "day", "rect": [308, 572, 64, 20]}, {"name": "students", "rect": [386, 572, 80, 20]},
		{"name": "ticker", "rect": [153, 540, 444, 20]}]}
	for original in [false, true]:
		UiScreen.original_size = original
		var s := UiScreen.new()
		s.build(layout, _textures)
		s.size = Vector2(2560, 1440)
		s.relayout()
		for field: String in ["day", "students", "ticker"]:
			var r: Rect2 = s._text_rects[field]
			var label := s.text_label(field)
			var box: Array = [[308, 572, 64], [386, 572, 80], [153, 540, 444]][["day", "students", "ticker"].find(field)]
			var raise := 3 if field == "ticker" else 2
			check_eq(r.position, Vector2(box[0] - 1, box[1] - raise), "%s box moved (original size %s)" % [field, original])
			check_eq(label.size.y, 23.0, "%s box is already a Label's minimum height" % field)
			# The original's letters are smaller and 1 px apart: the layout's 18 / 16 drew them 2 px too tall.
			check_eq(label.get_theme_font_size("font_size"), 16 if field == "ticker" else 14, "%s text size" % field)
		check(s._text_rects["students"].size.x > 80.0, "three-digit student counts are not clipped")
		s.free()
	UiScreen.original_size = false


func test_bold_text_is_a_one_pixel_x_copy() -> void:
	var s := UiScreen.new()
	s.build({"screen": "x/y", "widgets": [], "texts": [
		{"name": "b", "rect": [0, 0, 50, 10], "bold": true}, {"name": "r", "rect": [0, 0, 50, 10]}]}, _textures)
	var b := s.text_label("b")
	check_eq(Vector2(b.get_theme_constant("shadow_offset_x"), b.get_theme_constant("shadow_offset_y")), Vector2(1, 0),
			"bold copy is 1 px in x only")
	check_eq(b.get_theme_constant("shadow_outline_size"), 0, "bold copy has no outline")
	check(not s.text_label("r").has_theme_constant_override("shadow_offset_x"), "regular text has no copy")
	s.free()


func test_spaced_text_uses_a_font_variation() -> void:
	var s := UiScreen.new()
	var fonts := func(_rel: String) -> Font: return ThemeDB.fallback_font
	s.build({"screen": "x/y", "widgets": [], "texts": [
		{"name": "sp", "rect": [0, 0, 50, 10], "spacing": 1}, {"name": "r", "rect": [0, 0, 50, 10]}]}, _textures, fonts)
	var spaced := s.text_label("sp").get_theme_font("font")
	check(spaced is FontVariation and (spaced as FontVariation).spacing_glyph == 1,
			"a spacing field gets 1 px between glyphs")
	var plain := s.text_label("r").get_theme_font("font")
	check(not plain is FontVariation, "a field without spacing keeps the font as it is")
	check(spaced.get_string_size("abcd").x == plain.get_string_size("abcd").x + 3,
			"four glyphs, three gaps, three pixels wider")
	s.free()


# Variants with frame durations (the HUD's star tray) hold their frame; only animations cycle.
func test_variants_hold_their_frame() -> void:
	var entry := {"name": "Tray", "kind": "variants", "rect": [0, 0, 4, 4], "frames": [
		_view("a", 0, 0).merged({"ms": 10.0}), _view("b", 0, 0).merged({"ms": 10.0})]}
	var tray := UiWidget.new()
	tray.setup(entry, _textures, Vector2.ZERO)
	tray.frame = 1
	tray._process(1.0)
	check_eq(tray.frame, 1, "variants keep the chosen frame")
	tray.kind = "animation"
	tray._process(0.015)
	check_eq(tray.frame, 0, "animations advance")
	tray.free()
