# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern settings, save, hire and pop-up windows (docs/modern_ui.md, "Windows"): each shows the state it is
## given, its buttons call the same things as the original's, its counterparts' sounds play through UiSounds, it
## keeps working when the theme changes while it is open, and the HUD's dialog slot is separate from the selection
## window. No game data: the windows are built by hand; the world-view tests need ST_IMPORT and skip without it.

const _WORLD := preload("res://scenes/world/world_view.tscn")

var _heard: Array[String] = []


## Points the settings at a fresh scratch file (the player's own settings are never touched); returns the old path.
func _scratch_settings() -> String:
	var old := UserSettings.path
	UserSettings.path = "user://test_modern_popups.cfg"
	if FileAccess.file_exists(UserSettings.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	return old


func _restore_settings(old: String) -> void:
	UserSettings.path = old


func _hud(id: String, scale_height := 720) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = Vector2(scale_height * 16 / 9, scale_height)
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	hud.apply_theme(id)
	return hud


func _listen() -> void:
	_heard.clear()
	UiSounds.sink = func(sound: String) -> void: _heard.append(sound)


## The first button under `node` whose text is `text`, or null.
func _button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node
	for child in node.get_children():
		var found := _button(child, text)
		if found != null:
			return found
	return null


## The first toggle switch (a BaseButton that is not a Button) under `node`, or null.
func _toggle(node: Node) -> BaseButton:
	if node is BaseButton and not node is Button:
		return node
	for child in node.get_children():
		var found := _toggle(child)
		if found != null:
			return found
	return null


func _has_label(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text == text:
		return true
	for child in node.get_children():
		if _has_label(child, text):
			return true
	return false


func _candidate(name_text: String, shows_stats: bool, stats: Array, wage: String) -> Dictionary:
	return {"name": name_text, "shows_stats": shows_stats, "stats": stats, "wage": wage}


func _hire_state(candidates: Array, selected: int, refusal := "") -> Dictionary:
	return {"type": "Teacher", "candidates": candidates, "selected": selected, "refusal": refusal,
			"can_hire": refusal.is_empty() and selected >= 0}


func test_hud_dialog_slot_is_separate_from_the_selection_window() -> void:
	var hud := _hud("glass")
	var win := ModernPopupWindow.new("", "Are you sure?")
	hud.open_dialog(win)
	check(hud.dialog() == win, "the dialog is open")
	hud.show_selection({"kind": "student", "name": "Ann", "status": "Healthy", "where": "Math",
			"stats": [0.5, 0.5, 0.5, 0.5],
			"traits": [0.5, 0.5, 0.5, 0.5, 0.5, 0.5], "thought": "", "actions": []})
	hud.close_selection()
	check(hud.dialog() == win, "a selection refresh leaves the modal window alone")
	hud.close_dialog()
	check(hud.dialog() == null, "closing the dialog empties the slot")
	hud.free()


func test_settings_window_options_are_saved_the_way_the_shell_saves_them() -> void:
	var old := _scratch_settings()
	var hud := _hud("glass")
	var win := ModernSettingsWindow.new("glass")
	hud.open_dialog(win)
	win.select_page(1)  # Display
	_button(win, "Low").pressed.emit()
	check_eq(UserSettings.detail(), 0, "Detail Low is stored")
	win.select_page(2)  # Sound
	var sliders := win.find_children("*", "HSlider", true, false)
	check_eq(sliders.size(), 3, "one slider per volume")
	(sliders[1] as HSlider).value = 0.25
	(sliders[1] as HSlider).drag_ended.emit(true)
	check_eq(UserSettings.volume("music"), 0.25, "the music volume is stored when the drag ends")
	check_eq(UserSettings.volume("sound_effects"), 1.0, "the other volumes keep their values")
	win.select_page(3)  # ST-Neo
	check(_toggle(win) != null, "the ST-Neo page has its switches")
	_toggle(win).button_pressed = true  # the first switch is Sharp whole-number scaling
	check(UserSettings.ui_sharp_scaling(), "the sharp-scaling switch is stored")
	hud.free()
	_restore_settings(old)


func test_settings_window_actions_call_the_game() -> void:
	var old := _scratch_settings()
	var hud := _hud("chunky")
	var win := ModernSettingsWindow.new("chunky")
	hud.open_dialog(win)
	var asked := {"save": 0, "exit": 0, "reimport": 0, "theme": ""}
	win.save_requested.connect(func() -> void: asked["save"] += 1)
	win.exit_requested.connect(func() -> void: asked["exit"] += 1)
	win.reimport_requested.connect(func() -> void: asked["reimport"] += 1)
	win.theme_requested.connect(func(id: String) -> void: asked["theme"] = id)
	win.find_button("Save Game").pressed.emit()
	win.find_button("Exit Game").pressed.emit()
	win.select_page(3)
	_button(win, "Re-import the game files").pressed.emit()
	_button(win, "Notebook").pressed.emit()
	check_eq(asked, {"save": 1, "exit": 1, "reimport": 1, "theme": "notebook"}, "each button reports its action")
	check_eq(UserSettings.ui_theme(), ModernTheme.ORIGINAL, "the host stores the theme, not the window")
	hud.free()
	_restore_settings(old)


func test_settings_window_plays_the_original_radio_and_done_sounds() -> void:
	var old := _scratch_settings()
	var hud := _hud("aero")
	var win := ModernSettingsWindow.new("aero")
	hud.open_dialog(win)
	_listen()
	var low := _button(win, "Low")
	low.mouse_entered.emit()
	low.pressed.emit()
	check_eq(_heard, ["ingame_rollover", "downclick"] as Array[String], "a radio of the original options screen")
	_heard.clear()
	_heard.clear()
	win.find_button("Save Game").pressed.emit()
	check_eq(_heard, ["ingame_downclick_b"] as Array[String], "Save Game is the in-game Options menu's entry")
	UiSounds.sink = Callable()
	hud.free()
	_restore_settings(old)


func test_settings_window_survives_a_theme_change_while_open() -> void:
	var old := _scratch_settings()
	var hud := _hud("glass")
	var win := ModernSettingsWindow.new("glass")
	hud.open_dialog(win)
	hud.apply_theme("notebook")
	check(hud.dialog() == win and win.is_inside_tree(), "the window is still open after the theme changes")
	var saved := {"n": 0}
	win.save_requested.connect(func() -> void: saved["n"] += 1)
	win.find_button("Save Game").pressed.emit()
	check_eq(saved["n"], 1, "its buttons still work")
	hud.free()
	_restore_settings(old)


func test_save_window_lists_saves_and_saves_the_picked_name() -> void:
	var hud := _hud("notebook")
	var win := ModernSaveWindow.new("NewSave")
	hud.open_dialog(win)
	win.set_state({"heading": "Saved Game Info:", "saves": [
		{"name": "Alpha", "saved_at": 1700000000, "day": 3, "money": 1000, "students": 12},
		{"name": "Beta", "saved_at": 1700003600, "day": 9, "money": 250, "students": 40},
	]})
	check_eq(win.name_text(), "NewSave", "the name field starts on the default")
	check(_has_label(win, SaveGame.format_time(1700000000)), "each save shows its date")
	win.pick(1)
	check_eq(win.name_text(), "Beta", "picking a save fills the name, as the original does")
	var saved := {"name": ""}
	win.save_requested.connect(func(n: String) -> void: saved["name"] = n)
	_button(win, "Save").pressed.emit()
	check_eq(saved["name"], "Beta", "Save reports the picked name")
	win.set_name_text("   ")
	check(_button(win, "Save").disabled, "an empty name cannot be saved")
	hud.free()


func test_save_window_sounds_and_back() -> void:
	var hud := _hud("chunky")
	var win := ModernSaveWindow.new("NewSave")
	hud.open_dialog(win)
	var closed := {"n": 0}
	win.closed.connect(func() -> void: closed["n"] += 1)
	_listen()
	_button(win, "Save").mouse_entered.emit()
	check_eq(_heard, ["rollover"] as Array[String], "the Save button's hover is the original's")
	_heard.clear()
	_button(win, "Back").pressed.emit()
	check_eq(closed["n"], 1, "Back closes the window")
	check(_heard.is_empty(), "Back's click is silent: the original's save screen plays no click for it")
	UiSounds.sink = Callable()
	hud.free()


func test_hire_window_shows_candidates_and_hires_the_picked_one() -> void:
	var hud := _hud("glass")
	var win := ModernHireWindow.new()
	hud.open_dialog(win)
	win.set_state(_hire_state([
		_candidate("Ann", true, [7, 3, 9], "$400 / day"),
		_candidate("Bo", false, [0, 0, 0], "$250 / day"),
	], 0))
	check_eq(win.row_count(), 2, "one row per candidate")
	check_eq(win.find_children("*", "ProgressBar", true, false).size(), 3, "only a teacher shows its stat bars")
	check(_has_label(win, "$250 / day"), "each row shows its wage")
	var asked := {"index": -1, "hire": false, "type": ""}
	win.candidate_requested.connect(func(i: int) -> void: asked["index"] = i)
	win.hire_requested.connect(func() -> void: asked["hire"] = true)
	win.type_requested.connect(func(t: String) -> void: asked["type"] = t)
	win.press_candidate(1)
	check_eq(asked["index"], 1, "a row picks its candidate")
	win.press_tab(2)
	check_eq(asked["type"], "Food", "the Cooks tab asks for the food staff")
	_button(win, "Hire").pressed.emit()
	check(asked["hire"], "Hire asks to hire")
	hud.free()


# Clicking a tab rebuilds the rows. The freed ones were kept, and the next theme refresh hung a release build.
func test_hire_window_forgets_its_freed_rows() -> void:
	var hud := _hud("glass")
	var win := ModernHireWindow.new()
	hud.open_dialog(win)
	for i in 5:
		win.set_state(_hire_state([_candidate("Cook %d" % i, false, [0, 0, 0], "$250 / day")], 0))
	await (Engine.get_main_loop() as SceneTree).process_frame
	hud.apply_theme("glass", 0)  # an error here fails the test
	var sized: Dictionary = win.get("_sized")
	check(sized.keys().all(func(c: Variant) -> bool: return is_instance_valid(c)), "no freed control is kept")
	hud.free()


func test_hire_window_refuses_with_the_reason_and_sounds_like_the_original() -> void:
	var hud := _hud("aero")
	var win := ModernHireWindow.new()
	hud.open_dialog(win)
	win.set_state(_hire_state([_candidate("Ann", true, [5, 5, 5], "$400 / day")], 0,
			"You must build more Classroom buildings in order to hire more staff."))
	check(_button(win, "Hire").disabled, "no hiring without the office")
	_listen()
	var tab := _button(win, "Teachers")
	tab.mouse_entered.emit()
	tab.pressed.emit()
	check_eq(_heard, ["alt_rollover_b", "ingame_downclick_b"] as Array[String], "a job button")
	_heard.clear()
	_button(win, "Hire").mouse_entered.emit()
	check_eq(_heard, ["alt_rollover"] as Array[String], "the Hire button's hover")
	UiSounds.sink = Callable()
	hud.free()


func test_hire_window_create_student_and_havoc_ask_for_the_original_pages() -> void:
	var hud := _hud("notebook")
	var win := ModernHireWindow.new()
	hud.open_dialog(win)
	var asked: Array[String] = []
	win.menu_requested.connect(func(w: String) -> void: asked.append(w))
	_listen()
	_button(win, "Create student").mouse_entered.emit()
	check(not _heard.is_empty(), "Create student sounds as the original's button")
	_button(win, "Create student").pressed.emit()
	_button(win, "Havoc").pressed.emit()
	check_eq(asked, ["createStudent_button", "Havok_Button"] as Array[String], "each asks for its original page")
	UiSounds.sink = Callable()
	hud.free()


func test_popup_reports_its_button_and_sounds_as_the_original_dialog_does() -> void:
	var hud := _hud("chunky")
	var win := ModernPopupWindow.new("", "Are You Sure?")
	win.set_content("", [
		{"id": "no", "label": "No", "sound": ["ingameui/areyousurescreen", "No"]},
		{"id": "yes", "label": "Yes", "primary": true, "sound": ["ingameui/areyousurescreen", "Yes"]},
	])
	hud.open_dialog(win)
	var picked: Array[String] = []
	win.action_requested.connect(func(id: String) -> void: picked.append(id))
	_listen()
	win.action_button("yes").mouse_entered.emit()
	check_eq(_heard, ["ingame_rollover"] as Array[String], "Yes's hover is the original's")
	_heard.clear()
	win.action_button("yes").pressed.emit()
	check(_heard.is_empty(), "Yes's click is silent, as the original's")
	win.action_button("no").pressed.emit()
	check_eq(_heard, ["back"] as Array[String], "No's click is the original's close")
	check_eq(picked, ["yes", "no"] as Array[String], "each button reports its id")
	UiSounds.sink = Callable()
	hud.free()


func test_world_view_options_and_staff_open_the_modern_windows() -> void:
	var view: Control = _WORLD.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.call("set_ui_theme", "glass")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	check(hud != null, "the modern HUD is up")
	view.call("_on_modern_action", "options")
	check(hud.dialog() is ModernSettingsWindow, "the Options button opens the modern Settings window")
	view.call("_on_modern_action", "newspaper") # not a window: still the original's action, which needs a world
	check(hud.dialog() is ModernSettingsWindow, "other buttons leave the window alone")
	view.free()


func test_world_view_theme_change_with_window_open_keeps_it() -> void:
	var view: Control = _WORLD.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.call("set_ui_theme", "glass")
	view.call("_on_modern_action", "options")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	view.call("set_ui_theme", "chunky")
	check(hud.dialog() is ModernSettingsWindow, "the Settings window survives a theme change")
	view.call("set_ui_theme", ModernTheme.ORIGINAL)
	check(hud.dialog() == null, "back to the original's HUD closes the window (the modern HUD is hidden)")
	view.free()


func test_world_view_bankruptcy_is_a_modal_pop_up_with_a_modern_theme() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", "glass")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	view.call("_on_bankruptcy_changed", 2)
	check(hud.dialog() is ModernPopupWindow, "the notice is the modern pop-up")
	check(bool(view.call("_modern_bankrupt_open")), "it blocks the world")
	(hud.dialog() as ModernPopupWindow).action_button("continue").pressed.emit()
	check(hud.dialog() == null, "Continue closes it")
	check(not bool(view.call("_modern_bankrupt_open")), "and frees the world")
	view.free()


func test_world_view_hire_window_lists_the_staff_pool_and_hires() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", "chunky")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	view.call("_on_modern_action", "staff")
	var win := hud.dialog() as ModernHireWindow
	check(win != null, "the Staff button opens the hire window")
	check(win.row_count() > 0, "the window lists the rolled candidates")
	view.call("step", 0.0)
	view.free()


func test_world_view_create_student_and_havoc_open_the_original_hire_menu_on_their_page() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	view.call("set_ui_theme", "glass")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	for wname: String in ["createStudent_button", "Havok_Button"]:
		view.call("_on_modern_action", "staff")
		var win := hud.dialog() as ModernHireWindow
		win.menu_requested.emit(wname)
		check(hud.dialog() == null, "%s closes the hire window" % wname)
		var screen := view.get("_hire_screen") as UiScreen
		check(screen.visible, "%s opens the original hire menu" % wname)
		check_eq(view.get("_hire_menu").call("selected"), wname, "on its page")
	view.free()
