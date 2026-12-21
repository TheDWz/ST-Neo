# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase

const _SHELL := preload("res://scenes/shell/shell.tscn")
const _WORLD := preload("res://scenes/world/world_view.tscn")
const _SETTINGS := "user://settings.cfg"


func test_shell_navigation_and_credits() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	var main := _screen(shell, "main")
	if main != null:
		var update := main.widget("Update")
		var title := update.get_node_or_null("Title") as ShellTitle
		if title != null:
			check(update.self_modulate.a == 0.0, "the updater art is hidden under the title")
			check(title.texture != null and title.texture.get_width() > title.texture.get_height() * 2, "the title is drawn")
			_press(shell, "main", "Update")
			check(_screen(shell, "neosettings") != null, "the title opens the ST-Neo settings")
			_press(shell, "neosettings", "done")
		else:
			check(not update.visible, "updater is hidden when the import has no title font")
	check(shell.find_children("*", "OriginalIntro", false, false).is_empty(), "the original intro is off by default")
	_press(shell, "main", "Play")
	_press(shell, "playselect", "InstantAction")
	_press(shell, "instantaction", "Back")
	_press(shell, "playselect", "Back")
	_press(shell, "main", "Credits")
	var credits := _screen(shell, "creditsscreen")
	if credits != null:
		# The window stays empty; its clipped child is the text that scrolls.
		var window := credits.text_label("credits_scroll")
		check(window.clip_contents, "credits are clipped to their window")
		var moving := window.get_child(0) as Label
		var content := moving.text if moving != null else ""
		check(content.begins_with("AlphaYellow"), "credits lead with the README attribution")
		check(content.contains("Widescreen & FOV Fix (MIT)"), "credits include the reference and license")
		check(content.contains("TheDWz"), "credits include ST-Neo's contributor")
		if moving != null:
			# 19.5 px a second up from the bottom edge, looping once the text has left the top.
			var height: float = window.size.y
			shell.call("scroll_credits", 0.0)
			check(absf(moving.position.y - height) < 0.01, "credits start at the window's bottom edge")
			shell.call("scroll_credits", 1.0)
			check(absf(moving.position.y - (height - 19.5)) < 0.01, "credits move up 19.5 px in a second")
			var loop: float = height + moving.get_line_count() * moving.get_line_height()
			shell.call("scroll_credits", loop / 19.5 + 0.5 - 1.0)
			check(absf(moving.position.y - (height - 9.75)) < 0.01, "credits loop after one full pass")
	_press(shell, "creditsscreen", "Back")
	_screen(shell, "main")
	shell.free()


func test_instant_action_opens_beach() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("shell_settings.cfg")  # the radios below store their settings
	_press(shell, "main", "Settings")
	var settings := _screen(shell, "optionsmenu")
	if settings != null:
		check(settings.widget("radial", 3).disabled, "the colour depth radios are disabled")
		settings.widget("radial", 8).pressed.emit()
		check(settings.widget("radial", 8).selected, "vertex lighting is selected")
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
	UserSettings.path = _SETTINGS
	shell.free()


func test_load_game_opens_with_start_disabled() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return

	_press(shell, "main", "Play")
	for entry: Array in [["LoadGame", "loadgame", "Start", "Back"]]:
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
	var maker: Control = _WORLD.instantiate()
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


func test_tutorial_steps_through_its_pages() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var shell: Control = await _open_shell()
	if shell == null:
		return
	var texts := StringTable.load_from(import_dir, ["ui/tutorial.json"])
	var pages := TutorialStages.load_from(import_dir)
	check_eq(pages.size(), 28, "the tutorial has 28 pages")
	_press(shell, "main", "Play")
	_press(shell, "playselect", "Tutorial")
	var screen := _screen(shell, "tutorial")
	if screen == null or pages.size() != 28:
		shell.free()
		return
	check(not screen.widget("prev").visible, "the first page has no BACK")
	check(screen.widget("next").visible, "the first page has NEXT")
	# Overlays keep the layout's order; the arrow and hint sit above them, the box above the arrow.
	var above := func(front: String, back: String) -> void:
		check(screen.widget(front).get_index() > screen.widget(back).get_index(),
			"%s is drawn above %s" % [front, back])
	above.call("builddrop2", "buildslideout")
	above.call("builddialog", "buildslideout")
	above.call("arrow", "hirestaffdialog")
	above.call("arrow", "buildslideout")
	above.call("dialog", "arrow")
	# Page 3 ("2. Expand...") adds a line under the earlier pages' text, as the original does.
	var expected := ""
	for i in pages.size():
		var line := texts.lookup("screen" + String(pages[i]["key"])).replace("<BR>", "\n")
		var previous := expected
		expected = line if i == 0 or not pages[i]["append"] else expected + "\n" + line
		check_eq(screen.text_label("dialog_text").text, expected, "page %d text" % i)
		var box := screen.widget("dialog")
		check_eq(box.canvas_origin + box.canvas_offset, Vector2(pages[i]["dialog"]), "page %d box position" % i)
		check_eq(screen.widget("builddropdown").visible, "builddropdown" in pages[i]["sprites"],
			"page %d shows only its own overlays" % i)
		check_eq(screen.widget("background").frame, pages[i]["background"], "page %d background" % i)
		if i == 3:
			check(screen.widget("arrow").visible and screen.widget("arrow").frame == 6, "page 3 arrow frame 6")
		if i == 5:
			check(screen.widget("hint").visible and screen.text_label("hint_text").visible,
				"page 5 shows the hint box and its text")
		if i == 3:
			# BACK from page 3 removes its line; NEXT adds it back.
			_press(shell, "tutorial", "prev")
			check_eq(screen.text_label("dialog_text").text, previous, "BACK from page 3 removes its line")
			_press(shell, "tutorial", "next")
		if i < 27:
			_press(shell, "tutorial", "next")
	check(not screen.widget("next").visible, "the last page has no NEXT")
	check(screen.widget("prev").visible, "the last page has BACK")
	check_eq(screen.widget("background").frame, 2, "the last page uses the menu backdrop")
	_press(shell, "tutorial", "prev")
	check_eq(screen.text_label("dialog_text").text, texts.lookup("screen153").replace("<BR>", "\n"),
		"BACK from the last page shows page 153")
	_press(shell, "tutorial", "next")
	check(not screen.widget("next").visible, "NEXT returns to the last page")
	_press(shell, "tutorial", "quit")
	_screen(shell, "playselect")
	shell.free()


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


func test_load_game_imports_an_original_save() -> void:
	if TestCase.st_data().is_empty():
		skip("ST_DATA is not set")
		return
	var shell: Control = await _open_shell()
	if shell == null:
		return
	var saves := tmp_dir().path_join("saves_sts")
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = saves
	_press(shell, "main", "Play")
	_press(shell, "playselect", "LoadGame")
	var load_screen := _screen(shell, "loadgame")
	if load_screen != null:
		var import_button := load_screen.get_node_or_null("ImportSave") as Button
		check(import_button != null, "the screen has the import button")
		check(import_button != null and import_button.theme != null and import_button.custom_minimum_size.y > 0.0,
				"styled and sized, not the engine's default")
		var sts := TestCase.st_data().path_join("Data/CHALLENGES/GAMES/e0010.sts")
		check(shell.call("import_save", sts), "an original save imports")
		check(shell.call("import_save", sts), "and again, beside the first")
		check_eq(load_screen.text_label("save_list_rows").text, "e0010\ne0010 (2)", "both are listed, neither replaced")
		load_screen.widget("hilite", 0).pressed.emit()
		check(load_screen.text_label("save_info").text.contains("Students: 30"), "its info shows its students")
		# One of ours, and a zip of ours (Export saves), import too; the bytes decide, not the name.
		var mine := tmp_dir().path_join("mine.sav")
		var out := FileAccess.open(mine, FileAccess.WRITE)
		out.store_buffer(FileAccess.get_file_as_bytes(SaveGame.path_of("e0010")))
		out.close()
		check(shell.call("import_save", mine), "a save of ours imports")
		var zipped := tmp_dir().path_join("saves.zip")
		var packer := ZIPPacker.new()
		packer.open(zipped)
		packer.start_file("mine.stsave")
		packer.write_file(FileAccess.get_file_as_bytes(mine))
		packer.close_file()
		packer.close()
		check(shell.call("import_save", zipped), "a zip of saves imports")
		check_eq(load_screen.text_label("save_list_rows").text, "e0010\ne0010 (2)\nmine\nmine (2)",
				"each beside the others")
		check_eq(String(SaveGame.load_save("mine (2)").get("info", {}).get("name", "")), "mine (2)",
				"under its new name, which Load opens")
		expected_errors = 1  # the reader's own error for the junk file
		var junk := saves.path_join("junk.sts")
		var f := FileAccess.open(junk, FileAccess.WRITE)
		f.store_string("not a save")
		f.close()
		check(not shell.call("import_save", junk), "a file that isn't a save is refused")
		check(load_screen.text_label("save_info").text.contains("Could not import junk.sts"), "and says so")
	shell.free()
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = "user://saves"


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


func test_load_game_info_falls_back_to_the_level_unique_name() -> void:
	var shell: Control = await _open_shell()
	if shell == null:
		return
	var saves := tmp_dir().path_join("saves_shell_names")
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = saves
	var maker: Control = _WORLD.instantiate()
	maker.call("set_import_dir", OS.get_environment("ST_IMPORT"))
	check(bool(maker.call("select_level", "Farmland")), "Farmland loads to be saved")
	check_eq(maker.call("save_game", "Older"), OK, "saved")
	maker.free()
	# The level's display name is missing from the string table: the info names it by its unique name.
	for lvl: Dictionary in shell.get("_levels"):
		if String(lvl["unique_name"]) == "Farmland":
			lvl["name"] = ""
	_press(shell, "main", "Play")
	_press(shell, "playselect", "LoadGame")
	var load_screen := _screen(shell, "loadgame")
	if load_screen != null:
		load_screen.widget("hilite", 0).pressed.emit()
		var info := load_screen.text_label("save_info").text
		check(info.ends_with("\nFarmland"), "the info's last line is the level's unique name, not blank")
	shell.free()
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = "user://saves"


# The shell loads a school before it is in the tree, where Godot turns _process back on at _ready: nothing but
# WorldView.step() may move the clock (days once ran twice as fast in every game started from the menu).
func test_only_the_world_view_moves_the_clock() -> void:
	var shell := await _open_shell()
	if shell == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await shell.call("_start_world", "Farmland")
	var view: Control = null
	for c in shell.get_children():
		if c.has_method("get_build_session"):
			view = c
	check(view != null, "the school opens")
	if view != null:
		await tree.process_frame
		view.set_process(false)
		var clock: SchoolClock = (view.call("get_build_session") as BuildSession).clock
		clock.start()
		for i in 10:
			await tree.process_frame
		check_eq(clock.total_seconds, 0.0, "the clock waits for the world view")
		view.call("step", 0.5)
		check_eq(clock.total_seconds, 0.5, "and moves by its step")
	shell.queue_free()
	await tree.process_frame
