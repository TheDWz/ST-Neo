# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The in-game mod loader: the Settings window's Mods tab and the list in it (ModernModsList).

var _saved_path := ""
var _win: ModernWindow


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _fresh(name: String) -> String:
	var dir := tmp_dir().path_join(name)
	if DirAccess.dir_exists_absolute(dir):
		ModLoader._remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


# A scratch settings file and a loader over a mods folder with three mods: a plain one, a code one, a broken one.
func _loader(name: String) -> ModLoader:
	_saved_path = UserSettings.path
	UserSettings.path = tmp_dir().path_join(name + ".cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var root := _fresh(name)
	_write(root.path_join("alpha/mod.json"), JSON.stringify({"id": "alpha", "name": "Alpha Pack", "version": "1.2",
			"author": "Sam", "description": "New desks.", "settings": [
				{"key": "loud", "label": "Loud bell", "type": "toggle", "default": false, "help": "Rings twice."},
				{"key": "size", "label": "Desk size", "type": "choice", "options": ["Small", "Big"], "default": "Big"},
				{"key": "count", "label": "Desks", "type": "number", "min": 1, "max": 9, "default": 4},
				{"key": "motto", "label": "Motto", "type": "text", "default": "Sit down"},
				{"key": "oops", "type": "toggle"}]}))
	_write(root.path_join("coder/mod.json"), JSON.stringify({"id": "coder", "name": "Coder", "version": "0.3"}))
	_write(root.path_join("coder/code.zip"), "zip")
	_write(root.path_join("broken/mod.json"), "{ not json")
	var loader := ModLoader.new()
	loader._root = root
	loader.rescan()
	return loader


func _list_in_tree(loader: ModLoader) -> ModernModsList:
	_win = ModernWindow.new("ST-Neo", "Mods", 560.0)
	_win.theme = ModernTheme.make("glass", 0, 2.0)
	var list := ModernModsList.new(_win, loader)
	_win.body.add_child(list)
	(Engine.get_main_loop() as SceneTree).root.add_child(_win)
	return list


func _done(_list: ModernModsList, loader: ModLoader) -> void:
	_win.free()
	loader.free()
	UserSettings.path = _saved_path


func _texts(node: Node) -> String:
	var out := PackedStringArray()
	for l: Label in node.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(l.text)
	return " | ".join(out)


func _toggle(list: ModernModsList, id: String) -> BaseButton:
	return list.row_of(id).find_child("Toggle", true, false) as BaseButton


func _warning(list: ModernModsList) -> ModernPopupWindow:
	var dim := list.find_child("CodeWarning", false, false)
	return null if dim == null or dim.is_queued_for_deletion() else dim.find_child("PopupWindow", true, false)


func _frames(n: int) -> void:
	for i in n:
		await (Engine.get_main_loop() as SceneTree).process_frame


func test_lists_every_mod_with_its_version_and_status() -> void:
	var loader := _loader("modsui_list")
	var list := _list_in_tree(loader)
	check_eq(list.row_count(), 3, "a row per mod")
	var alpha := _texts(list.row_of("alpha"))
	check("Alpha Pack  1.2" in alpha and "by Sam" in alpha and "New desks." in alpha,
			"name, version, author, description: " + alpha)
	check("Runs code" in _texts(list.row_of("coder")), "a code mod is tagged")
	check(not "Runs code" in alpha, "a plain one is not")
	check("Not loaded: mod.json is not valid JSON" in _texts(list.row_of("broken")), "a broken mod says why")
	check(not _toggle(list, "broken").disabled, "and its switch still works")
	check(list.find_child("Quote", true, false) == null, "no safe-start notice after a good start")
	_done(list, loader)


func test_switches_and_arrows_save_the_choices() -> void:
	var loader := _loader("modsui_choices")
	var list := _list_in_tree(loader)
	check(not "Changes apply" in _texts(list), "nothing to apply yet")
	_toggle(list, "alpha").button_pressed = true
	check_eq(UserSettings.mods_enabled(), PackedStringArray(["alpha"]), "turning a mod on is saved")
	check("Changes apply after a restart." in _texts(list), "and needs a restart")
	(list.row_of("alpha").find_child("Down", true, false) as Button).pressed.emit()
	check_eq(UserSettings.mods_order(), PackedStringArray(["broken", "alpha", "coder"]), "down moves it later")
	(list.row_of("coder").find_child("Up", true, false) as Button).pressed.emit()
	check_eq(UserSettings.mods_order(), PackedStringArray(["broken", "coder", "alpha"]), "up moves it earlier")
	check((list.row_of("broken").find_child("Up", true, false) as Button).disabled, "the first cannot go up")
	check((list.row_of("alpha").find_child("Down", true, false) as Button).disabled, "the last cannot go down")
	_toggle(list, "alpha").button_pressed = false
	check_eq(UserSettings.mods_enabled(), PackedStringArray(), "turning it off is saved")
	_done(list, loader)


func test_a_code_mod_asks_first_once() -> void:
	var loader := _loader("modsui_code")
	var list := _list_in_tree(loader)
	_toggle(list, "coder").button_pressed = true
	var popup := _warning(list)
	check(popup != null and ModernModsList.WARNING in _texts(popup), "turning on a code mod warns first")
	var message := popup.find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.text == ModernModsList.WARNING)
	check_eq((message[0] as Label).get_theme_font_size("font_size"), 26, "in the window's theme (at its scale 2)")
	check(not _toggle(list, "coder").button_pressed and not loader.get_mod("coder").enabled, "and it stays off")
	check_eq(UserSettings.mods_enabled(), PackedStringArray(), "nothing saved")
	popup.action_button("cancel").pressed.emit()
	await _frames(1)
	check(_warning(list) == null and not loader.get_mod("coder").enabled, "Cancel leaves it off")
	_toggle(list, "coder").button_pressed = true
	_warning(list).action_button("on").pressed.emit()
	await _frames(1)
	check(_toggle(list, "coder").button_pressed and loader.get_mod("coder").enabled, "Turn on turns it on")
	check_eq(UserSettings.mods_enabled(), PackedStringArray(["coder"]), "and saves it")
	check_eq(UserSettings.mods_trusted(),
			PackedStringArray(["coder:" + FileAccess.get_sha256(loader.get_mod("coder").dir.path_join("code.zip"))]),
			"and trusts its code as it is now")
	_toggle(list, "coder").button_pressed = false
	_toggle(list, "coder").button_pressed = true
	check(_warning(list) == null and loader.get_mod("coder").enabled, "a trusted mod turns on without asking")
	_done(list, loader)


# Suggested by u/FoodAltruistic215 on Reddit: a code mod asks again once its code changes.
func test_a_code_mod_asks_again_after_its_code_changes() -> void:
	var loader := _loader("modsui_recode")
	var coder := loader.get_mod("coder")
	ModLoader.trust(coder)
	UserSettings.set_mods_trusted(PackedStringArray(["coder"]) + UserSettings.mods_trusted())  # an old id-only entry
	UserSettings.set_mods_enabled(PackedStringArray(["coder"]))
	check(ModLoader.is_trusted(coder), "agreed to as it is")  # test_mods starts agreed code
	_write(String(coder.dir).path_join("code.zip"), "different zip")
	loader.start(loader._root)
	check(not loader.get_mod("coder").enabled, "changed code does not load")
	check_eq(loader.code_changed, PackedStringArray(["coder"]), "and is reported")
	check_eq(UserSettings.mods_enabled(), PackedStringArray(), "and is saved off")
	var list := _list_in_tree(loader)
	check("code in these mods is new or changed" in _texts(list), "the list says why")
	_toggle(list, "coder").button_pressed = true
	var popup := _warning(list)
	check(popup != null, "turning it on warns again")
	popup.action_button("on").pressed.emit()
	await _frames(1)
	check_eq(UserSettings.mods_trusted().size(), 1, "one entry per mod, the old ones replaced")
	check(ModLoader.is_trusted(loader.get_mod("coder")), "the new code is agreed to")
	loader.started()
	_done(list, loader)
	ModContent.dirs = PackedStringArray()


func test_safe_start_notice() -> void:
	var loader := _loader("modsui_safe")
	loader.safe_start = PackedStringArray(["alpha", "coder"])
	var list := _list_in_tree(loader)
	check("The game didn't start last time, so these mods were turned off: alpha, coder." in _texts(list),
			"the notice names the mods")
	_done(list, loader)


func test_install_from_a_file_adds_a_row() -> void:
	var loader := _loader("modsui_install")
	var list := _list_in_tree(loader)
	var zip_path := tmp_dir().path_join("modsui_new.zip")
	var zip := ZIPPacker.new()
	zip.open(zip_path)
	zip.start_file("fresh/mod.json")
	zip.write_file(JSON.stringify({"id": "fresh", "name": "Fresh Mod", "version": "2.0"}).to_utf8_buffer())
	zip.close_file()
	zip.close()
	_toggle(list, "alpha").button_pressed = true
	(list.find_child("ModZipDialog", true, false) as FileDialog).file_selected.emit(zip_path)
	check(list.row_of("fresh") != null and "Fresh Mod  2.0" in _texts(list.row_of("fresh")), "the new mod is listed")
	check(FileAccess.file_exists(loader.folder().path_join("fresh/mod.json")), "in the mods folder")
	check(loader.get_mod("alpha").enabled and _toggle(list, "alpha").button_pressed, "the choices made stay")
	check(not ModContent.dirs.has(loader.folder().path_join("fresh")), "nothing loads until a restart")
	(list.find_child("ModZipDialog", true, false) as FileDialog).file_selected.emit(tmp_dir().path_join("nope.zip"))
	check("Could not install nope.zip: not a zip file." in _texts(list), "a bad file says why")
	_done(list, loader)


## The Mods tab on a phone (2400x1080 at 420 dpi, compact): the first rows and the buttons show without scrolling.
func test_mods_tab_fits_a_phone() -> void:
	var loader := _loader("modsui_phone")
	var saved_mods := Mods.mods
	Mods.mods = loader.mods
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	for id in ["chunky", "glass"]:
		var hud := ModernHud.new()
		hud.size = Vector2(2400, 1080)
		hud.apply_theme(id)
		(Engine.get_main_loop() as SceneTree).root.add_child(hud)
		var win := ModernSettingsWindow.new(id)
		hud.open_dialog(win)
		win.select_page(4)
		await _frames(5)
		var box := win.get_global_rect().grow(0.5)
		var list := win.find_child("ModsList", true, false) as ModernModsList
		check(win.is_compact() and list.is_visible_in_tree(), id + ": the Mods tab shows, compact")
		for mod_id in ["broken", "alpha"]:
			check(box.encloses(list.row_of(mod_id).get_global_rect()), "%s: the row %s shows" % [id, mod_id])
		for text in ["Install from file…"] + (["Open mods folder"] if OS.has_feature("pc") else []):
			var b := win.find_button(text)
			check(b != null and box.encloses(b.get_global_rect()), "%s: %s shows" % [id, text])
			check(b != null and b.size.y >= 44.0, "%s: %s is a finger's height" % [id, text])
		hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0
	Mods.mods = saved_mods
	loader.free()
	UserSettings.path = _saved_path


## Over the original's screens: ST-Neo's settings page has a Mods button that opens the same list in a modern window.
func test_original_settings_page_opens_the_list() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	_saved_path = UserSettings.path
	UserSettings.path = tmp_dir().path_join("modsui_shell.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame  # run on its own, the tree isn't running yet and the shell wouldn't get _ready
	var shell: Control = load("res://scenes/shell/shell.tscn").instantiate()
	shell.import_dir = import_dir
	tree.root.add_child(shell)
	check(shell.call("_show_screen", "neosettings"), "the ST-Neo page opens")
	var page := shell.get_node_or_null("shell_neosettings") as UiScreen
	var row := NeoSettingsPage._row("mods")
	check(page != null and row >= 0 and page.widget("radial", row) != null, "it has a Mods... row")
	if page != null and row >= 0:
		page.widget("radial", row).pressed.emit()
		var win := shell.find_child("ModsWindow", true, false) as Control
		check(win != null and win.find_child("ModsList", true, false) is ModernModsList, "which opens the list")
		(win.find_child("Close", true, false) as Button).pressed.emit()
		await tree.process_frame
		check(shell.find_child("ModsWindow", true, false) == null, "Close goes back to the page")
		check(shell.get_node_or_null("shell_neosettings") != null, "which is still there")
	shell.free()
	NeoSettingsPage.reimport = Callable()  # the page's shell set these; later tests expect none
	NeoSettingsPage.open_mods = Callable()
	NeoSettingsPage.open_update = Callable()
	UserSettings.path = _saved_path


func test_the_config_wheel_opens_a_mods_settings_and_saves_them() -> void:
	var loader := _loader("modsui_wheel")
	var list := _list_in_tree(loader)
	check(list.row_of("alpha").find_child("Settings", true, false) is Button, "a mod with settings has a wheel")
	check(list.row_of("coder").find_child("Settings", true, false) == null, "one without has none")
	check("Skipped: settings 5: \"oops\" needs a \"label\"" in _texts(list.row_of("alpha")), "a bad setting is named")
	(list.row_of("alpha").find_child("Settings", true, false) as Button).pressed.emit()
	var page := list.settings_page()
	check(page != null and page.is_visible_in_tree(), "the wheel opens the settings page")
	check(list.row_of("alpha") == null or not list.row_of("alpha").is_visible_in_tree(), "in place of the list")
	if page != null:
		check("Loud bell" in _texts(page) and "Rings twice." in _texts(page), "with each label and its help")
		check_eq(page.get_child_count(), 5, "a heading and a row per good setting")
		(page.find_child("loud", true, false).find_child("Control", true, false) as BaseButton).button_pressed = true
		check_eq(UserSettings.mod_settings("alpha"), {"loud": true}, "a toggle is saved at once")
		(page.find_child("size", true, false).find_child("Control", true, false) as ModernWindow.Tabs).select(0)
		check_eq(UserSettings.mod_settings("alpha").get("size"), "Small", "a choice is saved")
		(page.find_child("count", true, false).find_child("Control", true, false) as ModernWindow.SliderRow).slider.value = 7
		check_eq(UserSettings.mod_settings("alpha").get("count"), 7.0, "a number is saved")
		(page.find_child("motto", true, false).find_child("Control", true, false) as LineEdit).text_changed.emit("Hush")
		check_eq(UserSettings.mod_settings("alpha").get("motto"), "Hush", "text is saved")
		(page.find_child("Back", true, false) as Button).pressed.emit()
		check(list.settings_page() == null and list.row_of("alpha").is_visible_in_tree(), "Back returns to the list")
	_done(list, loader)
