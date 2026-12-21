# SPDX-License-Identifier: GPL-3.0-or-later
extends Control
## Runs the front end using screens from the player's import.

const _WORLD_SCENE := preload("res://scenes/world/world_view.tscn")
const _ROUTES := {
	"shell/main": {"Play": "playselect", "Settings": "optionsmenu", "Credits": "creditsscreen", "Update": "neosettings"},
	"shell/playselect": {
		"Back": "main", "InstantAction": "instantaction", "Challenge": "challenge",
		"LoadGame": "loadgame", "Tutorial": "tutorial",
	},
	"shell/instantaction": {"Back": "playselect"},
	"shell/challenge": {"Back": "playselect"},
	"shell/loadgame": {"Back": "playselect"},
	"shell/tutorial": {"quit": "playselect"},
	"shell/optionsmenu": {"done": "main"},
	NeoSettingsPage.KEY: {"done": "main"},
	"shell/creditsscreen": {"Back": "main"},
}
const _CHALLENGE_ROWS := 8
const _VERTEX_LIGHTING := 8
const _SHADOW_MAPS := 9
# The options screen's radios, in layout order: Detail (3), Color Depth (2), Screen Size (3), Shadow Detail (2).
const _DETAIL_RADIOS := 0
const _COLOR_RADIOS := 3
const _SIZE_RADIOS := 5
# The volume sliders' widgets and where the slider runs on the canvas: the fill starts at x 35 and is 216 wide,
# and the tab sits so its left edge is 14 px short of the fill's end.
const _VOLUME_WIDGETS := {
	"sound_effects": ["soundeffectsnub", "soundeffectsbknd", "soundeffectfill"],
	"music": ["musicnub", "musicbknd", "musicfill"],
	"ambient": ["ambientnub", "ambientbknd", "ambientfill"],
}
const _SLIDER_START := 35.0
const _SLIDER_LENGTH := 216.0
const _SLIDER_TAB_LEAD := 14.0
# The tutorial's overlay pictures (Tutorial.ini's [Tutorial] Sprites). The layout's measured origins of the
# box, arrow and hint: a page's position moves them from these.
const _TUTORIAL_SPRITES := ["builddropdown", "buildslideout", "builddrop2", "builddialog", "placebuilding",
	"objects", "trees", "paths", "staffdrop", "hirestaffdialog", "placestaff"]
const _TUTORIAL_DIALOG_AT := Vector2(253, 358)
const _TUTORIAL_ARROW_AT := Vector2(26, 99)
const _TUTORIAL_HINT_AT := Vector2(523, 346)
# Keep the camera reference in sync with README.md.
const _CREDITS := """AlphaYellow
School Tycoon Widescreen & FOV Fix (MIT)
Camera field of view reference

Inter, Noto Sans, Fredoka, Kalam, Nunito
Modern UI fonts (SIL Open Font License)

ST-Neo contributors
TheDWz"""
# The original's credits scroll up at 19.5 px a second: creditsscreen.png and creditsscreen_scrolled_4s.png (4 s
# apart) match at 78 px by cross-correlation of their yellow text.
const _CREDITS_SPEED := 19.5

@export var import_dir := "user://import"

var _screen: UiScreen
var _levels: Array[Dictionary] = []
var _strings: StringTable
var _hints: StringTable
var _map_index := 0
var _saves: SaveList
var _tutorial: Array[Dictionary] = []
var _tutorial_page := 0
var _challenges: Array[Dictionary] = []
var _challenge_tab := 0
var _challenge_row := 0
var _credits: Label  # the text moving inside the credits window (null off that screen)
var _credits_time := 0.0
var _load_anyway := ""  # the save whose missing-mods notice was shown: Start again loads it


func _ready() -> void:
	import_dir = ProjectSettings.globalize_path(import_dir)
	_levels = Scenario.levels(import_dir)
	_strings = StringTable.load_from(import_dir, ["ui/shell_text.json"])
	_hints = StringTable.load_from(import_dir, ["ui/hints.json"])
	Music.import_dir = import_dir
	Mods.started()  # this start did not crash on a mod
	if not UserSettings.original_intro():
		_open_main_menu()
		return
	var intro := OriginalIntro.new()
	intro.import_dir = import_dir
	intro.finished.connect(_on_intro_finished.bind(intro))
	add_child(intro)


func _on_intro_finished(intro: OriginalIntro) -> void:
	intro.queue_free()
	_open_main_menu()


# The menu music starts when the main menu first appears (docs/audio.md 2.3), not on later visits.
func _open_main_menu() -> void:
	_show_screen("main")
	Music.volume()
	Music.music_menu()
	_check_for_update()


# Once a day, an exported build asks GitHub for a newer release and offers it over the main menu, unless the player
# skipped that one. Quiet when there is none or GitHub can't be reached; never in the editor or the tests.
func _check_for_update() -> void:
	if not OS.has_feature("template"):
		return
	UpdateCheck.cleanup()
	var today := floori(Time.get_unix_time_from_system() / 86400.0)
	if today == UserSettings.update_last_check():
		return
	UserSettings.set_update_last_check(today)
	UpdateCheck.start(self, func(found: Dictionary) -> void:
		if found["newer"] and found["tag"] != UserSettings.update_skipped() and _screen != null \
				and _screen.screen_key == "shell/main":
			_open_update(found))


func _show_screen(key: String) -> bool:
	var next := NeoSettingsPage.build(import_dir) if key == "neosettings" \
			else UiScreen.load_screen(import_dir, "shell/" + key)
	if next == null:
		return false
	_close_screen()
	_screen = next
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.widget_pressed.connect(_on_widget_pressed)

	match key:
		"main":
			ShellTitle.dress(_screen.widget("Update"), import_dir)  # where Run Updater was; opens ST-Neo settings
		"loadprogress":
			# hint16 says to use the "run updater" button, which ST-Neo hides (there is no updater).
			var keys := _hints.keys().filter(func(k: Variant) -> bool: return String(k) != "hint16")
			if not keys.is_empty():
				_set_wrapped_text("hint_text", _hints.lookup(String(keys.pick_random())))
		"instantaction":
			var rows := PackedStringArray()
			for level in _levels:
				rows.append(_strings.lookup(String(level["name"])))
			_screen.set_text("map_list_rows", "\n".join(rows))
			_screen.widget("Start").disabled = _levels.is_empty()
			_select_map(0)
		"optionsmenu":
			_screen.widget("radial", _COLOR_RADIOS).disabled = true  # every display is true colour
			_screen.widget("radial", _COLOR_RADIOS + 1).disabled = true
			_screen.widget("radial", _COLOR_RADIOS + 1).selected = true
			for channel: String in _VOLUME_WIDGETS:
				_setup_volume_slider(channel)
			_refresh_options()
			Music.reset_duck_fade()
		"neosettings":
			NeoSettingsPage.refresh(_screen)
		"creditsscreen":
			_start_credits()
		"challenge":
			# Eight challenges to a tab, so the list never scrolls.
			_disable_widgets(["scrollUp", "scrollDown", "scrollBknd", "nub"])
			for i in _CHALLENGE_ROWS:
				_screen.widget("Check", i).mouse_filter = Control.MOUSE_FILTER_IGNORE
			_challenges = ChallengeRun.list(import_dir)
			_show_challenge_tab(0, 0)
		"loadgame":
			_screen.widget("Start").disabled = true
			_saves = SaveList.new()
			_saves.setup(_screen, 8)
			_saves.selection_changed.connect(_on_save_selected)
			_set_wrapped_text("save_info", "")
			_saves.refresh()
			_add_sts_import()
		"tutorial":
			_tutorial = TutorialStages.load_from(import_dir)
			_tutorial_page = 0
			_show_tutorial_page()
			Music.music_tutorial()
	return true


## Draws the current tutorial page: its background, overlays, box position and text (see docs/tutorial.md).
func _show_tutorial_page() -> void:
	if _tutorial.is_empty():
		_set_wrapped_text("dialog_text", "No tutorial was found in this import.")
		_screen.widget("next").hide()
		_screen.widget("prev").hide()
		return
	var page: Dictionary = _tutorial[_tutorial_page]
	var box_move: Vector2 = Vector2(page["dialog"]) - _TUTORIAL_DIALOG_AT
	_screen.widget("background").frame = page["background"]
	for sprite in _TUTORIAL_SPRITES:
		_screen.widget(sprite).visible = sprite in page["sprites"]
	for wname in ["dialog", "next", "prev", "quit"]:
		_screen.offset_widget(wname, box_move)
	_screen.offset_text("dialog_text", box_move)
	_screen.widget("next").visible = _tutorial_page < _tutorial.size() - 1
	_screen.widget("prev").visible = _tutorial_page > 0
	_set_wrapped_text("dialog_text", TutorialStages.text_at(_tutorial, _tutorial_page))
	var arrow := _screen.widget("arrow")
	arrow.visible = page["arrow"]
	arrow.frame = page["arrow_frame"]
	_screen.offset_widget("arrow", Vector2(page["arrow_at"]) - _TUTORIAL_ARROW_AT)
	var hint_move: Vector2 = Vector2(page["hint_at"]) - _TUTORIAL_HINT_AT
	_screen.widget("hint").visible = page["hint"]
	_screen.offset_widget("hint", hint_move)
	_screen.offset_text("hint_text", hint_move)
	_screen.set_text("hint_text", page["hint_text"])


func _close_screen() -> void:
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
		_screen = null
	_credits = null


func _process(delta: float) -> void:
	scroll_credits(delta)


# The credits window clips its children, so the text is a copy inside it that moves up from the bottom edge and
# loops once it has left the top.
func _start_credits() -> void:
	var window := _screen.text_label("credits_scroll")
	window.clip_text = false
	window.clip_contents = true
	_credits = window.duplicate() as Label
	_credits.clip_contents = false
	_credits.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_credits.text = _CREDITS
	_credits.position = Vector2.ZERO
	_credits.visible = true
	window.add_child(_credits)
	window.visible = true
	_credits_time = 0.0
	scroll_credits(0.0)


func scroll_credits(delta: float) -> void:
	if _credits == null:
		return
	_credits_time += delta
	var window_height: float = _credits.get_parent_control().size.y
	var loop: float = window_height + _credits.get_line_count() * _credits.get_line_height()
	_credits.position.y = window_height - fmod(_credits_time * _CREDITS_SPEED, loop)


func _disable_widgets(names: Array[String]) -> void:
	for widget_name in names:
		_screen.widget(widget_name).disabled = true


func _set_wrapped_text(field: String, text: String) -> void:
	var label := _screen.text_label(field)
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_screen.set_text(field, text)


func _select_map(index: int) -> void:
	_map_index = index
	var row := 0
	while _screen.widget("hilite", row) != null:
		var highlight := _screen.widget("hilite", row)
		highlight.visible = row < _levels.size()
		highlight.selected = row == index
		row += 1
	if not _levels.is_empty():
		_set_wrapped_text("description", _strings.lookup(String(_levels[index]["description"])))
	else:
		_set_wrapped_text("description", "No maps were found in this import.")


## The challenges of tab `tab` (0 Beginner, 1 Intermediate, 2 Advanced), in file order.
func _challenges_in_tab(tab: int) -> Array[Dictionary]:
	return _challenges.filter(func(c: Dictionary) -> bool: return int(c["difficulty"]) == tab).slice(0, _CHALLENGE_ROWS)


# A tab shows its names with a check mark on those that have a best time; the selected row stays when the tab changes.
func _show_challenge_tab(tab: int, row: int) -> void:
	_challenge_tab = tab
	_challenge_row = row
	var rows := _challenges_in_tab(tab)
	var names := PackedStringArray()
	for c in rows:
		names.append(String(c["name"]))
	_screen.set_text("challenge_list_rows", "\n".join(names))
	for i in 3:
		_screen.widget("Difficulty%d" % (i + 1)).selected = i == tab
	for i in _CHALLENGE_ROWS:
		_screen.widget("hilite", i).visible = i < rows.size()
		_screen.widget("hilite", i).selected = i == row
		_screen.widget("Check", i).selected = i < rows.size() and float(rows[i]["best_time"]) >= 0.0
	_screen.widget("Start").disabled = row >= rows.size()
	if row >= rows.size():
		_set_wrapped_text("description", "")
		return
	var text := String(rows[row]["description"])
	if float(rows[row]["best_time"]) >= 0.0:
		text += "\n\nBest time:  %.2f" % float(rows[row]["best_time"])
	_set_wrapped_text("description", text)


func _start_selected_challenge() -> void:
	var rows := _challenges_in_tab(_challenge_tab)
	if _challenge_row >= rows.size():
		return
	var run := \
			ChallengeRun.load_from(import_dir, String(rows[_challenge_row]["key"]), String(rows[_challenge_row]["game"]))
	if run == null:
		_set_wrapped_text("description", "Could not open that challenge.")
		return
	_start_world("", {}, run)


func _refresh_options() -> void:
	for i in 3:
		_screen.widget("radial", _DETAIL_RADIOS + i).selected = i == UserSettings.detail()
	var size := UserSettings.window_size()
	for i in UserSettings.RESOLUTIONS.size():
		_screen.widget("radial", _SIZE_RADIOS + i).selected = UserSettings.RESOLUTIONS[i] == size
	_screen.widget("radial", _VERTEX_LIGHTING).selected = not UserSettings.shadows()
	_screen.widget("radial", _SHADOW_MAPS).selected = UserSettings.shadows()


## A volume slider: its tab and fill follow the stored value, and clicking or dragging the bar sets it.
func _setup_volume_slider(channel: String) -> void:
	var names: Array = _VOLUME_WIDGETS[channel]
	for artwork: String in [names[0], names[2]]:
		_screen.widget(artwork).mouse_filter = Control.MOUSE_FILTER_IGNORE  # the bar takes the clicks
	_show_volume(channel, UserSettings.volume(channel))
	_screen.widget(names[1]).gui_input.connect(_on_volume_input.bind(channel))


func _show_volume(channel: String, value: float) -> void:
	var names: Array = _VOLUME_WIDGETS[channel]
	var tab: UiWidget = _screen.widget(names[0])
	_screen.offset_widget(names[0],
			Vector2(_SLIDER_START + _SLIDER_LENGTH * value - _SLIDER_TAB_LEAD - tab.canvas_origin.x, 0))
	_screen.widget(names[2]).fill_fraction = value


func _on_volume_input(event: InputEvent, channel: String) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if not (button != null and button.button_index == MOUSE_BUTTON_LEFT) \
			and not (motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT != 0):
		return
	var bar: UiWidget = _screen.widget(_VOLUME_WIDGETS[channel][1])
	var at: float = (event as InputEventMouse).position.x + bar.canvas_origin.x  # bar-local, unscaled: canvas units
	var value := clampf((at - _SLIDER_START) / _SLIDER_LENGTH, 0.0, 1.0)
	_show_volume(channel, value)
	UserSettings.apply_volume(channel, value)  # live, while dragging
	if button != null and not button.pressed:  # saved on release, not on every drag step
		UserSettings.set_volume(channel, value)


# A button of ours on the shell's screens (the original has none there): the modern look, sized for the window
# and for fingers, kept in its corner as the window changes.
func _add_shell_button(button_name: String, text: String, preset: Control.LayoutPreset) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.theme_type_variation = &"AccentButton"
	_screen.add_child(button)
	var restyle := func() -> void:
		# The HUD's cap: a phone's DPI alone would make these a fifth of the screen high.
		var scale := UiMetrics.scale_for(get_viewport_rect().size.y, get_viewport_rect().size)
		button.theme = _shell_theme(scale)
		button.custom_minimum_size = Vector2(0.0, 44.0 * scale)
		button.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, roundi(16.0 * scale))
	_follow_size(button, restyle)
	return button


# The modern look of our controls over the original's screens: the player's theme, Chunky with the original interface.
func _shell_theme(scale: float) -> Theme:
	var look := ModernTheme.setting()
	return ModernTheme.make(ModernTheme.ids[2] if look == ModernTheme.ORIGINAL else look, ModernTheme.accent_setting(),
			scale)


# Calls `restyle` now and whenever the window resizes, while `node` is in the tree.
func _follow_size(node: Node, restyle: Callable) -> void:
	restyle.call()
	var viewport := get_viewport()
	viewport.size_changed.connect(restyle)
	node.tree_exiting.connect(func() -> void: viewport.size_changed.disconnect(restyle))  # a node may follow twice


# The mods list (ModernModsList) in a modern window over ST-Neo's settings page; closing it shows the page again.
# Settings > Multiplayer...: join a school by its host's address; the host's school opens here once let in.
func _open_multiplayer() -> void:
	var win := ModernMultiplayerWindow.new()
	_popup(win, "MultiplayerDim")
	win.join_ready.connect(func(session: NetSession, save: Dictionary, tick: int) -> void:
		session.reparent(self)  # the window goes; the connection stays for the school
		win.closed.emit()
		_start_world("", save, null, session, tick))


func _open_mods() -> void:
	var win := ModernWindow.new("ST-Neo", "Mods", 560.0)
	win.body.add_child(ModernModsList.new(win))
	win.minimum_size_changed.connect(func() -> void: win.size.y = 0.0)
	_popup(win, "ModsWindow")
	_follow_size(win, func() -> void:
		var height := get_viewport_rect().size.y
		var scale := UiMetrics.scale_for(height, get_viewport_rect().size)
		win.set_compact(height / scale < ModernHud.SHORT_SCREEN_PX)
		win.max_height = height - 32.0 * scale)


# The ST-Neo page's "Check for updates": the answer on its status line, and the update prompt for a newer release
# (even one the player skipped).
func _check_updates_now() -> void:
	var page := _screen
	page.set_text("status", "Checking for updates...")
	UpdateCheck.start(page, func(found: Dictionary) -> void:
		if is_instance_valid(page):
			page.set_text("status", found["text"])
		if found["newer"]:
			_open_update(found))


# The update prompt (ModernUpdateWindow) over the current screen.
func _open_update(found: Dictionary) -> void:
	_popup(ModernUpdateWindow.new(found), "UpdateDim")


# Shows `win` centred over the current screen on a dim layer named `dim_name`, which goes when the window closes. The
# window gets the shell's modern theme, following the window size.
func _popup(win: ModernWindow, dim_name: String) -> void:
	var dim := ColorRect.new()
	dim.name = dim_name
	dim.color = Color(0, 0, 0, 0.4)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	dim.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.import_dir = import_dir
	win.closed.connect(dim.queue_free)
	centre.add_child(win)
	_follow_size(win, func() -> void:
		win.theme = _shell_theme(UiMetrics.scale_for(get_viewport_rect().size.y, get_viewport_rect().size)))


func _on_widget_pressed(widget_name: String, instance: int) -> void:
	var button := _screen.widget(widget_name, instance)
	if button == null or button.disabled or not button.visible:
		return
	if _screen.screen_key == "shell/tutorial" and widget_name == "quit":
		Music.music_menu()
	var next: String = _ROUTES.get(_screen.screen_key, {}).get(widget_name, "")
	if not next.is_empty():
		_show_screen(next)
		return
	match _screen.screen_key:
		"shell/main":
			if widget_name == "Quit":
				get_tree().quit()
		"shell/instantaction":
			if widget_name == "hilite":
				_select_map(instance)
			elif widget_name == "Start":
				_start_world(String(_levels[_map_index]["unique_name"]))
		"shell/challenge":
			match widget_name:
				"hilite":
					_show_challenge_tab(_challenge_tab, instance)
				"Difficulty1", "Difficulty2", "Difficulty3":
					_show_challenge_tab(int(widget_name.right(1)) - 1, _challenge_row)
				"Start":
					_start_selected_challenge()
		"shell/loadgame":
			if widget_name == "Start":
				_start_saved_world()
		"shell/optionsmenu":
			if widget_name == "radial":
				_on_options_radio(instance)
		NeoSettingsPage.KEY:
			if widget_name == "radial":
				match NeoSettingsPage.press(_screen, instance, get_window()):
					"reimport":
						ImporterScreen.reimport(get_tree())
					"mods":
						_open_mods()
					"updates":
						_check_updates_now()
					"multiplayer":
						_open_multiplayer()
		"shell/tutorial":
			if widget_name == "next" or widget_name == "prev":
				_tutorial_page += 1 if widget_name == "next" else -1
				_show_tutorial_page()


func _on_options_radio(instance: int) -> void:
	if instance < _COLOR_RADIOS:
		UserSettings.set_detail(instance - _DETAIL_RADIOS)
		UserSettings.apply_display()
	elif instance >= _SIZE_RADIOS and instance < _VERTEX_LIGHTING:
		UserSettings.set_window_size(UserSettings.RESOLUTIONS[instance - _SIZE_RADIOS])
		UserSettings.apply_window(get_window())
	elif instance >= _VERTEX_LIGHTING:
		UserSettings.set_shadows(instance == _SHADOW_MAPS)
	_refresh_options()


func _on_save_selected(info: Dictionary) -> void:
	_screen.widget("Start").disabled = info.is_empty()
	var export := _screen.find_child("ExportSaves", false, false) as Button
	if export != null:
		export.text = "Export saves" if info.is_empty() else "Export this save"
	var heading := _strings.lookup("Load Game Info:", "Load Game Info:")
	if info.is_empty():
		_set_wrapped_text("save_info", heading)
		return
	var level := String(info["level"])
	for lvl in _levels:
		if String(lvl["unique_name"]) == level:
			level = _strings.lookup(String(lvl["name"]), String(lvl["unique_name"]))
	_set_wrapped_text("save_info", SaveGame.info_text(heading, info) + "\n" + level)


# Any save, the original's (.sts) or ours (.stsave, or a zip from Export saves): a small button under the list opens
# a file dialog; the chosen save is copied or converted into user://saves and listed. The original's screen has no
# such button, so this one is ours.
func _add_sts_import() -> void:
	var button := _add_shell_button("ImportSave", "Import save...", Control.PRESET_CENTER_BOTTOM)
	var dialog := FileDialog.new()
	dialog.name = "ImportDialog"
	dialog.title = "Import a save"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	# Android's picker filters by file type, and .sts/.stsave have none: every file there; the bytes decide.
	if not OS.has_feature("android"):
		dialog.filters = PackedStringArray(["*.sts, *.stsave, *.zip ; Saves"])
	dialog.use_native_dialog = true
	dialog.size = Vector2i(700, 480)
	_screen.add_child(dialog)
	button.pressed.connect(dialog.popup_centered)
	dialog.file_selected.connect(import_save)
	# Saves live in the app's own storage, out of reach on a phone: this puts a copy in Downloads (bug reports).
	# The selected save, or every save with none selected.
	_add_shell_button("ExportSaves", "Export saves", Control.PRESET_TOP_LEFT).pressed.connect(func() -> void:
		_set_wrapped_text("save_info", GameLog.export_for_player("saves", String(_saves.selected().get("name", "")))[1]))


## Imports the save(s) in the file at `path` and lists them, each named after its file and never over an existing
## save: the original's save (converted), one of ours, or a zip of ours from Export saves. Told apart by their first
## bytes, not the name. False, with the reason in the info box, if nothing in it could be imported.
func import_save(path: String) -> bool:
	var head := FileAccess.get_file_as_bytes(path).slice(0, 4)
	var imported := 0
	if head == "PK\u0003\u0004".to_ascii_buffer():  # a zip
		var zip := ZIPReader.new()
		if zip.open(path) == OK:
			for entry in zip.get_files():
				if entry.get_extension().to_lower() == SaveGame.EXTENSION.trim_prefix("."):
					imported += int(_import_ours(entry.get_file().get_basename(), zip.read_file(entry)))
			zip.close()
	elif head.size() == 4 and head.decode_u32(0) == SaveGame.MAGIC:
		imported = int(_import_ours(path.get_file().get_basename(), FileAccess.get_file_as_bytes(path)))
	else:
		var sts := StsReader.read_file(path)
		imported = int(not sts.is_empty()
				and StsReader.save_as(sts, _import_name(path.get_file().get_basename()), import_dir) == OK)
	if _saves != null:
		_saves.refresh()
	if imported == 0:
		_set_wrapped_text("save_info", "Could not import %s." % path.get_file())
	return imported > 0


# Saves one of our saves again under a free name (the name inside the file is the one Load opens), if it reads.
func _import_ours(base: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(SaveGame.dir)
	var temp := SaveGame.dir.path_join("import.tmp")  # not a .stsave, so never listed
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	var save := SaveGame.load_file(temp)
	DirAccess.remove_absolute(temp)
	if save.is_empty():
		return false
	var info: Dictionary = save["info"]
	return SaveGame.save(_import_name(base), String(info["level"]), int(info.get("day", 0)), int(info.get("money", 0)),
			int(info.get("students", 0)), save["state"], "", info.get("mods", [])) == OK


# `base`, or "base (2)", "base (3)", ... the first name no save has.
static func _import_name(base: String) -> String:
	var save_name := base
	var n := 2
	while FileAccess.file_exists(SaveGame.path_of(save_name)):
		save_name = "%s (%d)" % [base, n]
		n += 1
	return save_name


func _start_saved_world() -> void:
	var info := _saves.selected()
	var save := SaveGame.load_save(String(info["name"])) if not info.is_empty() else {}
	if save.is_empty():
		_set_wrapped_text("save_info", "Could not read that save.")
		return
	# Made with mods that are off or gone: say so once; Start again loads it without what they added.
	var missing := Mods.missing_from(save["info"].get("mods", []))
	if not missing.is_empty() and _load_anyway != String(info["name"]):
		_load_anyway = String(info["name"])
		_set_wrapped_text("save_info", ("This school used mods that are not on: %s. Press Start again to load it "
				+ "anyway, without their buildings and people.") % ", ".join(missing))
		return
	print("Loading save \"%s\": %s, day %s" % [info["name"], info.get("level", "?"), info.get("day", "?")])
	_load_anyway = ""
	_start_world(String(info["level"]), save)


# With `save` (a SaveGame.load_save() result) the saved school is put back into the level; with `challenge` that
# challenge's school is started.
## `guest`: a multiplayer connection whose host's school `save` is (taken after the host's tick `tick`).
func _start_world(level_name: String, save := {}, challenge: ChallengeRun = null, guest: NetSession = null,
		tick := 0) -> void:
	Music.music_load()
	var showing_progress := _show_screen("loadprogress")
	if showing_progress:
		# Synchronous world setup can block the next draw. Give the loading screen one frame first.
		await get_tree().process_frame
		await get_tree().process_frame

	var view := _WORLD_SCENE.instantiate()
	view.set_import_dir(import_dir)
	view.get_world().shadows = UserSettings.shadows()
	view.autosave = guest == null  # only the host saves a shared school
	var opened: bool
	if challenge != null:
		opened = view.start_challenge(challenge)
	else:
		opened = view.load_game(save) if not save.is_empty() else view.select_level(level_name)
	if not opened:
		view.free()
		if challenge != null:
			if _show_screen("challenge"):
				_set_wrapped_text("description", "Could not open %s." % challenge.name)
		elif save.is_empty() and _show_screen("instantaction"):
			_set_wrapped_text("description", "Could not open %s." % level_name)
		elif guest != null:
			guest.queue_free()
			_show_screen("main")
		elif not save.is_empty() and _show_screen("loadgame"):
			_set_wrapped_text("save_info", "Could not open that save.")
		return
	_close_screen()
	view.quit_requested.connect(_on_world_quit.bind(view))
	add_child(view)
	if guest != null:
		guest.reparent(view)
		view.join_multiplayer(guest, tick)
	Music.map_music(String(view.get_world().get_settings().get("music", "")))


func _on_world_quit(view: Node) -> void:
	var was_challenge := false
	if is_instance_valid(view):
		was_challenge = view.get_challenge() != null
		if view.get_parent() == self:
			remove_child(view)
		view.queue_free()
	_show_screen("challenge" if was_challenge else "main")
	Music.music_menu()
