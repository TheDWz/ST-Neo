# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The settings: what persists, what applies, and the options screens that edit them.

const _SHELL := preload("res://scenes/shell/shell.tscn")
const _SETTINGS := "user://settings.cfg"


func _scratch(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join(name + ".cfg")


func _restore() -> void:
	UserSettings.path = _SETTINGS
	UiScreen.original_size = false
	UiScreen.whole_numbers = false


func test_defaults_without_a_file() -> void:
	_scratch("none")
	check_eq(UserSettings.window_mode(), UserSettings.WindowMode.WINDOWED, "windowed by default")
	check_eq(UserSettings.window_size(), Vector2i.ZERO, "no stored size by default")
	check_eq(UserSettings.detail(), 2, "high detail by default")
	check(UserSettings.shadows(), "shadows on by default")
	check_eq([UserSettings.volume("sound_effects"), UserSettings.volume("music"), UserSettings.volume("ambient")],
			[1.0, 0.5, 0.7], "the original's default volumes")
	check(not UserSettings.ui_original_size() and not UserSettings.ui_sharp_scaling(), "scale up by default")
	check(UserSettings.ui_theme() == "original" and not UserSettings.original_intro(),
			"original UI and intro off by default")
	_restore()


func test_each_setting_persists() -> void:
	_scratch("persist")
	UserSettings.set_window_mode(UserSettings.WindowMode.BORDERLESS)
	UserSettings.set_window_size(Vector2i(2560, 1080))
	UserSettings.set_detail(0)
	UserSettings.set_shadows(false)
	UserSettings.set_volume("sound_effects", 0.25)
	UserSettings.set_volume("music", 0.5)
	UserSettings.set_ui_original_size(true)
	UserSettings.set_ui_sharp_scaling(true)
	UserSettings.set_ui_theme("Aero")
	UserSettings.set_original_intro(true)
	check_eq(UserSettings.window_mode(), UserSettings.WindowMode.BORDERLESS, "window mode is read back")
	check_eq(UserSettings.window_size(), Vector2i(2560, 1080), "a widescreen size is read back")
	check_eq(UserSettings.detail(), 0, "detail is read back")
	check(not UserSettings.shadows(), "shadows are read back")
	check_eq(UserSettings.volume("sound_effects"), 0.25, "sound effects volume is read back")
	check_eq(UserSettings.volume("music"), 0.5, "music volume is read back")
	check_eq(UserSettings.volume("ambient"), 0.7, "an untouched channel keeps its default")
	check(UserSettings.ui_original_size() and UserSettings.ui_sharp_scaling(), "UI scale is read back")
	check_eq(UserSettings.ui_theme(), "aero", "the UI theme is read back")
	check(UserSettings.original_intro(), "the intro setting is read back, beside the others")
	_restore()


func test_bad_values_fall_back() -> void:
	_scratch("bad")
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", 9)
	cfg.set_value("display", "width", 10)
	cfg.set_value("display", "height", 10)
	cfg.set_value("display", "detail", "ultra")
	cfg.set_value("display", "shadows", "yes")
	cfg.set_value("volume", "music", 7.0)
	cfg.save(UserSettings.path)
	check_eq(UserSettings.window_mode(), UserSettings.WindowMode.WINDOWED, "an unknown mode is windowed")
	check_eq(UserSettings.window_size(), Vector2i.ZERO, "a tiny size is ignored")
	check_eq(UserSettings.detail(), 2, "a bad detail is high")
	check(UserSettings.shadows(), "a bad flag keeps its default")
	check_eq(UserSettings.volume("music"), 1.0, "a volume is clamped to 1")
	check_eq(UserSettings.set_volume("music", -3.0), OK, "a bad volume still saves")
	check_eq(UserSettings.volume("music"), 0.0, "and is clamped to 0")
	check_eq(UserSettings.set_detail(9), OK, "a bad detail still saves")
	check_eq(UserSettings.detail(), 2, "and is clamped to high")
	_restore()


func test_apply_sets_the_window() -> void:
	_scratch("window")
	var window := Window.new()
	UserSettings.set_window_size(Vector2i(1280, 960))
	UserSettings.apply(window)
	check_eq(window.mode, Window.MODE_WINDOWED, "windowed mode")
	check_eq(window.size, Vector2i(1280, 960), "the stored size")
	UserSettings.set_window_mode(UserSettings.WindowMode.FULLSCREEN)
	UserSettings.apply(window)
	check_eq(window.mode, Window.MODE_EXCLUSIVE_FULLSCREEN, "fullscreen")
	UserSettings.set_window_mode(UserSettings.WindowMode.BORDERLESS)
	UserSettings.apply(window)
	check_eq(window.mode, Window.MODE_FULLSCREEN, "borderless fills the desktop")
	window.free()
	_restore()


func test_apply_sets_the_ui_scale_and_shadow_detail() -> void:
	_scratch("display")
	UserSettings.set_ui_original_size(true)
	UserSettings.set_ui_sharp_scaling(true)
	UserSettings.set_detail(1)
	UserSettings.apply_display()
	check(UiScreen.original_size and UiScreen.whole_numbers, "UiScreen takes the scale settings")
	check_eq(UserSettings.SHADOW_MAP_SIZES[UserSettings.detail()], 2048, "medium detail is a 2048 shadow map")
	_restore()


func test_ui_scale_modes() -> void:
	_restore()  # another test file may have left a scale mode on
	var s := UiScreen.new()
	s.size = Vector2(1920, 1080)
	check_eq(s._scale(), 1.8, "scale up fits the window")
	UiScreen.whole_numbers = true
	check_eq(s._scale(), 1.0, "sharp scaling rounds down to a whole number")
	s.size = Vector2(2560, 1440)
	check_eq(s._scale(), 2.0, "and up to 2 when it fits")
	s.size = Vector2(640, 480)
	check_eq(s._scale(), 0.8, "a small window still shrinks")
	UiScreen.whole_numbers = false
	UiScreen.original_size = true
	s.size = Vector2(2560, 1440)
	check_eq(s._scale(), 1.0, "original size is never enlarged")
	s.size = Vector2(640, 480)
	check_eq(s._scale(), 0.8, "but still shrinks to fit a small window")
	s.free()
	_restore()


func test_options_screens_edit_the_settings() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	_scratch("screens")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame  # run on its own, the tree isn't running yet and the shell wouldn't get _ready
	var shell := _SHELL.instantiate()
	shell.import_dir = import_dir
	tree.root.add_child(shell)
	var page: UiScreen = shell.get_node_or_null("shell_optionsmenu")
	if page == null:
		_press(shell, "shell_main", "Settings")
		page = shell.get_node_or_null("shell_optionsmenu")
	if page == null:
		failures.append("the options screen did not open")
		shell.free()
		_restore()
		return
	check(page.widget("radial", 2).selected, "high detail starts selected")
	check(page.widget("radial", 9).selected, "shadow maps start selected")
	check(page.widget("radial", 3).disabled and page.widget("radial", 4).disabled, "colour depth is fixed")
	page.widget("radial", 0).pressed.emit()
	check_eq(UserSettings.detail(), 0, "the Low radio stores the detail")
	check(page.widget("radial", 0).selected and not page.widget("radial", 2).selected, "and shows it")
	page.widget("radial", 8).pressed.emit()
	check(not UserSettings.shadows(), "Vertex Lighting turns shadows off")
	page.widget("radial", 6).pressed.emit()
	check_eq(UserSettings.window_size(), Vector2i(1024, 768), "a screen-size radio stores the size")
	check(page.widget("radial", 6).selected and not page.widget("radial", 5).selected, "and shows it")
	# A click on the music bar three quarters of the way stores 0.75 when released.
	var bar: UiWidget = page.widget("musicbknd")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = Vector2(35.0 + 162.0 - bar.canvas_origin.x, 10)
		bar.gui_input.emit(click)
	check_eq(UserSettings.volume("music"), 0.75, "the music slider stores its value")
	check_eq(page.widget("musicfill").fill_fraction, 0.75, "and fills to it")
	page.free()
	shell.free()
	_restore()


func test_neo_settings_page_edits_the_settings() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	_scratch("neopage")
	var page := NeoSettingsPage.build(import_dir)
	check(page != null, "the page builds from the options screen's art")
	if page == null:
		_restore()
		return
	page.size = Vector2(2560, 1440)
	var window := Window.new()
	NeoSettingsPage.refresh(page)
	check(page.widget("radial", 0).selected and not page.widget("radial", 1).selected, "scale up starts selected")
	NeoSettingsPage.press(page, 1, window)
	check(UserSettings.ui_original_size() and UiScreen.original_size, "Original size is stored and applied")
	check(page.widget("radial", 1).selected and page.widget("radial", 2).disabled, "and sharp scaling is off then")
	NeoSettingsPage.press(page, 0, window)
	NeoSettingsPage.press(page, 2, window)
	check(UserSettings.ui_sharp_scaling() and UiScreen.whole_numbers, "sharp scaling is stored and applied")
	check_eq(page.widget("radial", 0).scale, Vector2(2, 2), "the page rescales to a whole number")
	NeoSettingsPage.press(page, 3, window)
	check(UserSettings.ui_theme() == "glass" and page.widget("radial", 3).selected, "the next theme is stored")
	check_eq(page.text_label("row3").text, "Interface: Glass", "and named")
	for i in 4:
		NeoSettingsPage.press(page, 3, window)
	check(UserSettings.ui_theme() == "original" and not page.widget("radial", 3).selected, "it cycles back to Original")
	NeoSettingsPage.press(page, 4, window)
	check(UserSettings.original_intro() and page.widget("radial", 4).selected, "the intro is stored")
	NeoSettingsPage.press(page, 6, window)
	check_eq(UserSettings.window_mode(), UserSettings.WindowMode.FULLSCREEN, "Fullscreen is stored")
	check_eq(window.mode, Window.MODE_EXCLUSIVE_FULLSCREEN, "and applied")
	check(page.widget("radial", 6).selected and not page.widget("radial", 5).selected, "and shown")
	NeoSettingsPage.press(page, 8, window)
	check_eq(page.text_label("status").text, "Re-import is not available here.", "re-import is a stub")
	var calls := [0]
	NeoSettingsPage.reimport = func() -> void: calls[0] += 1
	NeoSettingsPage.press(page, 8, window)
	NeoSettingsPage.reimport = Callable()
	check_eq(calls[0], 1, "re-import calls the importer's function once it is set")
	check_eq(page.text_label("row9").text, "Controller icons: Auto", "controller icons start on Auto")
	NeoSettingsPage.press(page, 9, window)
	check_eq(UserSettings.pad_prompts(), PadGlyphs.XBOX, "the next choice is stored")
	check_eq(page.text_label("row9").text, "Controller icons: Xbox", "and named")
	NeoSettingsPage.press(page, 9, window)
	NeoSettingsPage.press(page, 9, window)
	check_eq(UserSettings.pad_prompts(), PadGlyphs.AUTO, "it cycles back to Auto")
	window.free()
	page.free()
	_restore()


func _press(shell: Node, key: String, widget_name: String) -> void:
	var screen := shell.get_node_or_null(key) as UiScreen
	if screen == null:
		failures.append("no screen %s" % key)
		return
	screen.widget(widget_name).pressed.emit()


func test_neo_settings_rows_press_on_their_label_and_a_phone_has_no_window_block() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	_scratch("neorows")
	var page := NeoSettingsPage.build(import_dir)
	check(page.widget("radial", 0)._has_point(Vector2(200, 15)), "a point on the row's label hits its radio")
	check(not page.widget("radial", 0)._has_point(Vector2(400, 15)), "past the label it does not")
	check(page.widget("radial", 12) != null, "a desktop has all thirteen rows")
	NeoSettingsPage.android = true
	var phone := NeoSettingsPage.build(import_dir)
	check(phone.widget("radial", 9) == null and phone.widget("radial", 8) != null, "a phone has nine rows")
	var window := Window.new()
	NeoSettingsPage.refresh(phone)
	NeoSettingsPage.press(phone, 5, window)  # Re-import, moved up
	check_eq(phone.text_label("status").text, "Re-import is not available here.", "and its keys follow the rows")
	check(phone.text_label("heading3") == null, "the Window heading is gone")
	NeoSettingsPage.android = OS.has_feature("android")
	window.free()
	page.free()
	phone.free()
	_restore()
