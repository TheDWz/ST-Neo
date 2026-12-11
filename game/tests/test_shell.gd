# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase

const _SHELL := preload("res://scenes/shell/shell.tscn")
const _SETTINGS := "user://settings.cfg"


func test_shell_navigation_and_credits() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	var main := _screen(shell, "main")
	if main != null:
		check(not main.widget("Update").visible, "updater is hidden")
	check(shell.find_children("*", "OriginalIntro", false, false).is_empty(), "the original intro is off by default")
	_press(shell, "main", "Play")
	_press(shell, "playselect", "InstantAction")
	_press(shell, "instantaction", "Back")
	_press(shell, "playselect", "Back")
	_press(shell, "main", "Credits")
	var credits := _screen(shell, "creditsscreen")
	if credits != null:
		var content := credits.text_label("credits_scroll").text
		check(content.begins_with("AlphaYellow"), "credits lead with the README attribution")
		check(content.contains("Widescreen & FOV Fix (MIT)"), "credits include the reference and license")
		check(content.contains("TheDWz"), "credits include ST-Neo's contributor")
	_press(shell, "creditsscreen", "Back")
	_screen(shell, "main")
	shell.free()


func test_instant_action_opens_beach() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	_press(shell, "main", "Settings")
	var settings := _screen(shell, "optionsmenu")
	if settings != null:
		check(settings.widget("radial", 0).disabled, "graphics detail radios are disabled")
		settings.widget("radial", 8).pressed.emit()
		check(settings.widget("radial", 8).selected, "vertex lighting stays selected")
	_press(shell, "optionsmenu", "done")
	_press(shell, "main", "Play")
	_press(shell, "playselect", "InstantAction")
	var maps := _screen(shell, "instantaction")
	if maps != null:
		check(maps.widget("hilite", 0).selected, "Farmland starts selected")
		maps.widget("hilite", 1).pressed.emit()
		check(not maps.widget("hilite", 0).selected and maps.widget("hilite", 1).selected,
			"selecting Beach moves the highlight")
		var levels := Scenario.levels(OS.get_environment("ST_IMPORT"))
		check_eq(maps.text_label("description").text, levels[1]["description"], "Beach updates the description")
	_press(shell, "instantaction", "Start")
	var progress := _screen(shell, "loadprogress")
	if progress != null:
		var hints := StringTable.load_from(OS.get_environment("ST_IMPORT"), ["ui/hints.json"])
		var hint := progress.text_label("hint_text").text
		check(hints.keys().any(func(key: Variant) -> bool: return hints.lookup(String(key)) == hint),
			"the loading screen shows a hint line from hints.json")
		check(hint != hints.lookup("hint16"), "never the hint about the updater ST-Neo doesn't have")
		var bar := progress.widget("hint")
		check(bar != null and bar.visible and not bar.current_layers().is_empty(),
			"the green HINT! bar is drawn behind the hint line")
	for frame in 3:
		await shell.get_tree().process_frame
	var view := shell.get_node_or_null("WorldView")
	check(view != null, "Start opens the world view")
	if view != null:
		var world: World = view.call("get_world")
		check_eq(String(world.get_settings().get("unique_name", "")).to_lower(), "beach", "Beach is loaded")
		check(not world.shadows, "the chosen shadow setting applies to the new world")
	shell.free()


func test_future_modes_open_with_actions_disabled() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	_press(shell, "main", "Play")
	for entry: Array in [["Challenge", "challenge", "Start", "Back"],
			["LoadGame", "loadgame", "Start", "Back"], ["Tutorial", "tutorial", "next", "quit"]]:
		_press(shell, "playselect", entry[0])
		var screen := _screen(shell, entry[1])
		if screen != null:
			var disabled := screen.widget(entry[2])
			check(disabled.disabled, "%s is disabled on %s" % [entry[2], entry[1]])
			disabled.pressed.emit()
			_screen(shell, entry[1])
		_press(shell, entry[1], entry[3])
		_screen(shell, "playselect")
	shell.free()


func test_load_game_lists_saves_and_starts_the_saved_school() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return
	var saves := tmp_dir().path_join("saves_shell")
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = saves
	# Two saves of the same Farmland school, the second with more money.
	var maker: Control = load("res://scenes/world/world_view.tscn").instantiate()
	maker.call("set_import_dir", OS.get_environment("ST_IMPORT"))
	check(bool(maker.call("select_level", "Farmland")), "Farmland loads to be saved")
	var session: BuildSession = maker.call("get_build_session")
	check_eq(maker.call("save_game", "Older"), OK, "first save")
	session.ledger.earn(4321, "test")
	check_eq(maker.call("save_game", "Newer"), OK, "second save")
	var money: int = session.ledger.money
	maker.free()

	_press(shell, "main", "Play")
	_press(shell, "playselect", "LoadGame")
	var load_screen := _screen(shell, "loadgame")
	if load_screen != null:
		check_eq(load_screen.text_label("save_list_rows").text, "Newer\nOlder", "the saves are listed by name")
		check(load_screen.widget("Start").disabled, "Start waits for a pick")
		check_eq(load_screen.text_label("save_info").text, "Load Game Info:", "the info box holds its heading")
		load_screen.widget("hilite", 0).pressed.emit()
		check(load_screen.widget("hilite", 0).selected and not load_screen.widget("Start").disabled,
				"picking a row highlights it and enables Start")
		var info := load_screen.text_label("save_info").text
		check(info.begins_with("Load Game Info:\n") and info.contains("$12,321") and info.contains("Farmland"),
				"the info box shows the save's date, day, money and level")
		load_screen.widget("Start").pressed.emit()
	for frame in 3:
		await shell.get_tree().process_frame
	var view := shell.get_node_or_null("WorldView")
	check(view != null, "Start opens the world view")
	if view != null:
		check_eq(int(view.call("get_build_session").ledger.money), money, "with the saved school's money")
	shell.free()
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = "user://saves"


func test_original_intro_plays_first_when_enabled() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var tree := Engine.get_main_loop() as SceneTree
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("intro_on.cfg")
	UserSettings.set_original_intro(true)
	var shell := _SHELL.instantiate()
	shell.import_dir = import_dir
	tree.root.add_child(shell)
	UserSettings.path = _SETTINGS
	var intros := shell.find_children("*", "OriginalIntro", false, false)
	check_eq(intros.size(), 1, "the intro plays before the menu")
	check(shell.get_node_or_null("shell_main") == null, "the menu waits for the intro")
	if intros.size() == 1:
		var click := InputEventMouseButton.new()
		click.pressed = true
		click.button_index = MOUSE_BUTTON_LEFT
		intros[0]._input(click)
		_screen(shell, "main")
	shell.free()


func _open_shell() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	UserSettings.path = tmp_dir().path_join("shell_settings.cfg")  # missing: the default, no intro
	var shell := _SHELL.instantiate()
	shell.import_dir = import_dir
	tree.root.add_child(shell)
	UserSettings.path = _SETTINGS
	return shell


func _screen(shell: Node, key: String) -> UiScreen:
	var screen := shell.get_node_or_null("shell_" + key) as UiScreen
	check(screen != null and screen.visible, "%s is shown" % key)
	return screen


func _press(shell: Node, key: String, widget_name: String) -> void:
	var screen := _screen(shell, key)
	if screen != null:
		screen.widget(widget_name).pressed.emit()
