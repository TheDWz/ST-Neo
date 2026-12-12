# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase


func test_imported_hud_follows_world_state() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var scene := preload("res://scenes/world/world_view.tscn")
	var view: Control = scene.instantiate()
	view.call("set_import_dir", import_dir)
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var placeholder := view.get_node("MarginContainer/VBoxContainer/HudBar") as Control
	check(hud != null, "world view loads the imported HUD")
	check(not placeholder.visible, "the imported HUD replaces the placeholder")
	var loaded := bool(view.call("select_level", "Farmland"))
	check(loaded, "load Farmland")
	if hud == null or not loaded:
		view.free()
		return
	check(hud.visible, "HUD is visible when the map is loaded")
	var session: BuildSession = view.call("get_build_session")
	check_eq(session.ledger.money, 8000, "Farmland starts with $8,000")
	check_eq(hud.text_label("money").text, "$8,000", "cash text matches the ledger")
	session.ledger.earn(1234, "test")
	check_eq(hud.text_label("money").text, "$9,234", "cash text follows a ledger change")
	check_eq(hud.text_label("day").text, "Day 0", "day format")
	check_eq(hud.text_label("students").text, "0 Students", "student count format")
	check_eq(hud.text_label("reportcard_grades").text.split("\n").size(), 5, "five report card rows")

	var speed := hud.widget("radial", 2)
	speed.pressed.emit()
	check_eq(session.clock.speed, 4, "third radial selects 4x")
	check(speed.selected, "4x lamp is selected")
	var overlay := hud.widget("pause_overlay")
	check(not overlay.visible, "pause overlay starts hidden")
	hud.widget("pause").pressed.emit()
	check_eq(session.clock.speed, 0, "pause button stops the clock")
	check(overlay.visible and hud.text_label("pause_subtitle").visible, "paused HUD shows overlay and subtitle")
	var sure := view.find_child("ingameui_areyousurescreen", true, false) as UiScreen
	var dialog: Node = view.get("_are_you_sure_dialog")
	dialog.call("ask", func() -> void: pass)
	check(not overlay.visible and not hud.text_label("pause_subtitle").visible, "Are You Sure hides the pause banner")
	sure.widget("No").pressed.emit()
	check(overlay.visible and hud.text_label("pause_subtitle").visible, "closing it brings the banner back")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	check(bool(view.call("handle_key_input", space)), "Space is handled")
	check_eq(session.clock.speed, 4, "Space resumes the selected speed")
	check(not overlay.visible, "resuming hides the overlay")

	var structures := view.find_child("ingameui_buildmenu", true, false) as Control
	if structures == null:
		structures = view.get_node("MarginContainer/VBoxContainer/Content/BuildPanel") as Control
	check(not structures.visible, "structures start closed with the imported HUD")
	hud.widget("StucturesButton").pressed.emit()
	check(structures.visible, "Buildings opens structures")
	hud.widget("StucturesButton").pressed.emit()
	check(not structures.visible, "Buildings closes structures")
	var card_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/ReportCardPanel") as Control
	hud.widget("reportcard").pressed.emit()
	check(card_panel.visible, "report card opens its panel")

	var camera: GameCamera = view.call("get_camera")
	var level := hud.widget("background").frame
	var zoom := camera.zoom_fov
	hud.widget("zoom_in_z%d" % level).pressed.emit()
	check(camera.zoom_fov < zoom, "nav box zooms the game camera")
	view.call("step", 0.0)
	level = hud.widget("background").frame
	for i in 3:
		check_eq(hud.widget("zoom_in_z%d" % i).visible, i == level, "only active zoom art is used")
		check_eq(hud.widget("rotate_left_z%d_over" % i).visible, i == level, "only active rotate target is used")

	var stars := hud.widget("stars")
	check(not stars.visible, "an unrated school shows the empty tray")
	var sim: SchoolSim = view.call("get_school_sim")
	var student := Person.new()
	student.academics = 100.0
	sim.students.append(student)
	sim.rules.points_for_one_star = 0.0001
	check(sim.star_rating() >= 5.0, "test rating reaches five stars")
	view.call("step", 0.0)
	check(stars.visible, "HUD shows a positive rating")
	check_eq(stars.frame, 9, "five stars fill the tray")
	check_eq(hud.text_label("students").text, "1 Students", "student count follows the sim")
	view.free()


func _key(view: Control, code: Key) -> bool:
	var ke := InputEventKey.new()
	ke.keycode = code
	ke.pressed = true
	return bool(view.call("handle_key_input", ke))


func test_original_hotkeys_and_escape() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = preload("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	check(bool(view.call("select_level", "Farmland")), "load Farmland")
	var session: BuildSession = view.call("get_build_session")
	for pair in [[KEY_1, 1], [KEY_2, 2], [KEY_3, 4]]:
		check(_key(view, pair[0]) and session.clock.speed == pair[1], "key %d sets speed %d" % [pair[0] - KEY_0, pair[1]])
	var menus := {KEY_B: "ingameui_buildmenu", KEY_D: "ingameui_objectsmenu", KEY_P: "ingameui_pathsmenu", KEY_S: "ingameui_hiremenu"}
	for code: Key in menus:
		var screen := view.find_child(menus[code], true, false) as Control
		if screen == null:
			continue
		check(_key(view, code) and screen.visible, "%s opens %s" % [OS.get_keycode_string(code), menus[code]])
		check(_key(view, KEY_ESCAPE) and not screen.visible, "Esc closes it")
	var options: Object = view.get("_options_menu")
	check(not options.call("is_open"), "Options starts closed")
	check(_key(view, KEY_ESCAPE) and options.call("is_open"), "Esc with nothing open opens Options")
	check(_key(view, KEY_ESCAPE) and not options.call("is_open"), "and Esc closes it again")
	view.free()
