# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernSettingsWindow
extends ModernWindow
## The modern Settings window (docs/modern_ui.md, "Windows"): the tabs Game, Display, Sound, ST-Neo and Mods (the
## mods list talks to the `Mods` loader itself: ModernModsList). Every option
## is stored and applied the way the original options screens and ST-Neo's own page do it (UserSettings, then
## apply_display / apply_window / apply_volume). What needs the game is reported, not done here: Game's buttons (the
## original's Options menu: Save Game, Exit Game), the Interface theme (the host switches the HUD and stores it) and
## Re-import (the host asks first: the school is closed).

signal save_requested
signal exit_requested
signal theme_requested(id: String)
signal reimport_requested
## Multiplayer... was pressed (WorldView opens ModernMultiplayerWindow).
signal multiplayer_requested

const _SCREEN_KEY := "shell/optionsmenu"  # the original's options screen: its radios, done
const _OPTIONS_KEY := "ingameui/optionsmenu"  # the in-game Options menu: save, exit
const _PAGES := ["Game", "Display", "Sound", "ST-Neo", "Mods"]
const _SIZE_LABELS := ["800 x 600", "1024 x 768", "1280 x 960"]
const _MODE_LABELS := ["Windowed", "Fullscreen", "Borderless"]
const _DETAIL_LABELS := ["Low", "Medium", "High"]
const _SHADOW_LABELS := ["Shadow maps", "Vertex lighting"]
const _SCALE_LABELS := ["Scale up", "Original size"]
const _VOLUMES := [["sound_effects", "Sound effects", "soundeffectsbknd"], ["music", "Music", "musicbknd"],
		["ambient", "Ambient", "ambientbknd"]]

var _pages: Array[Control] = []
var _tabs: Tabs


## `theme_id` is the interface in use (ModernTheme.ids); the Interface tabs start on it.
func _init(theme_id := ModernTheme.ORIGINAL) -> void:
	super._init("Options", "Settings", 640.0)
	name = "SettingsWindow"
	set_close_sound(_SCREEN_KEY, "done")
	_tabs = tabs(PackedStringArray(_PAGES))
	body.add_child(_tabs)
	_tabs.selected.connect(_show_page)
	for page: Control in [_game_page(), _display_page(), _sound_page(), _neo_page(theme_id), ModernModsList.new(self)]:
		body.add_child(page)
		page.visible = false
		_pages.append(page)
	_show_page(0)


## The page shown (0 Game ... 4 Mods), as the tab the player picked.
func page() -> int:
	return _tabs.index


func select_page(index: int) -> void:
	_tabs.select(index)


## The button of the Game page that is `text` ("Save Game", "Exit Game"), or null. Tests and hosts look them up by text.
func find_button(text: String) -> Button:
	for page: Control in _pages:
		var found := _find_button_in(page, text)
		if found != null:
			return found
	return null


func _show_page(index: int) -> void:
	_tabs.select(index, false)
	for i in _pages.size():
		_pages[i].visible = i == index


func _game_page() -> Control:
	var page_box := vbox(14)
	page_box.add_child(label(&"MutedLabel", "THIS GAME"))
	var save := button("Save Game", &"Button", PackedStringArray([_OPTIONS_KEY, "save"]))
	save.pressed.connect(save_requested.emit)
	page_box.add_child(save)
	var exit := button("Exit Game", &"Button", PackedStringArray([_OPTIONS_KEY, "exit"]))
	exit.pressed.connect(exit_requested.emit)
	page_box.add_child(exit)
	return page_box


func _display_page() -> Control:
	var page_box := vbox(14)
	page_box.add_child(label(&"MutedLabel", "SCREEN SIZE"))
	var sizes := tabs(PackedStringArray(_SIZE_LABELS), _radio_sounds(_SIZE_LABELS.size()), _SCREEN_KEY)
	sizes.select(UserSettings.RESOLUTIONS.find(UserSettings.window_size()), false)
	sizes.selected.connect(func(i: int) -> void:
		UserSettings.set_window_size(UserSettings.RESOLUTIONS[i])
		UserSettings.apply_window(get_window()))
	page_box.add_child(sizes)
	page_box.add_child(label(&"MutedLabel", "WINDOW"))
	var modes := tabs(PackedStringArray(_MODE_LABELS), _radio_sounds(_MODE_LABELS.size()), _SCREEN_KEY)
	modes.select(UserSettings.window_mode(), false)
	modes.selected.connect(func(i: int) -> void:
		UserSettings.set_window_mode(i as UserSettings.WindowMode)
		UserSettings.apply_window(get_window()))
	page_box.add_child(modes)
	page_box.add_child(label(&"MutedLabel", "DETAIL"))
	var detail := tabs(PackedStringArray(_DETAIL_LABELS), _radio_sounds(_DETAIL_LABELS.size()), _SCREEN_KEY)
	detail.select(UserSettings.detail(), false)
	detail.selected.connect(func(i: int) -> void:
		UserSettings.set_detail(i)
		UserSettings.apply_display())
	page_box.add_child(detail)
	var shadows := tabs(PackedStringArray(_SHADOW_LABELS), _radio_sounds(_SHADOW_LABELS.size()), _SCREEN_KEY)
	shadows.select(0 if UserSettings.shadows() else 1, false)
	shadows.selected.connect(func(i: int) -> void:
		UserSettings.set_shadows(i == 0)
		UserSettings.apply_display())
	page_box.add_child(shadows)
	return page_box


func _sound_page() -> Control:
	var page_box := vbox(14)
	for entry: Array in _VOLUMES:
		var channel: String = entry[0]
		var wname: String = entry[2]
		page_box.add_child(label(&"MutedLabel", entry[1]))
		var row := SliderRow.new(0.0, 1.0, 0.01, UserSettings.volume(channel),
				func(v: float) -> String: return "%d%%" % roundi(v * 100.0))
		hook_sound(row.slider, func() -> String: return import_dir, _SCREEN_KEY, wname)
		# Live while dragging; stored when the drag ends (as the original's sliders do).
		row.slider.value_changed.connect(func(v: float) -> void: UserSettings.apply_volume(channel, v))
		row.slider.drag_ended.connect(func(changed: bool) -> void:
			if changed:
				UserSettings.set_volume(channel, row.slider.value))
		page_box.add_child(row)
	return page_box


func _neo_page(theme_id: String) -> Control:
	var page_box := vbox(14)
	page_box.add_child(label(&"MutedLabel", "INTERFACE"))
	var ids := PackedStringArray([ModernTheme.ORIGINAL])
	ids.append_array(ModernTheme.ids)
	var labels := PackedStringArray()
	for id: String in ids:
		labels.append(ModernTheme.names.get(id, id.capitalize()))
	var themes := tabs(labels)
	themes.select(ids.find(theme_id), false)
	themes.selected.connect(func(i: int) -> void: theme_requested.emit(ids[i]))
	page_box.add_child(themes)
	if OS.has_feature("android"):
		var note := label(&"MutedLabel", " ".join(NeoSettingsPage.ANDROID_NOTE))
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page_box.add_child(note)
	page_box.add_child(label(&"MutedLabel", "UI SCALE"))
	var scale := tabs(PackedStringArray(_SCALE_LABELS), _radio_sounds(_SCALE_LABELS.size()), _SCREEN_KEY)
	scale.select(1 if UserSettings.ui_original_size() else 0, false)
	scale.selected.connect(func(i: int) -> void:
		UserSettings.set_ui_original_size(i == 1)
		UserSettings.apply_display())
	page_box.add_child(scale)
	var sharp := toggle(PackedStringArray([_SCREEN_KEY, "radial"]))
	sharp.button_pressed = UserSettings.ui_sharp_scaling()
	sharp.toggled.connect(func(on: bool) -> void:
		UserSettings.set_ui_sharp_scaling(on)
		UserSettings.apply_display())
	page_box.add_child(_switch_row("Sharp whole-number scaling", sharp))
	page_box.add_child(label(&"MutedLabel", "CONTROLLER BUTTON ICONS"))
	var prompt_labels := PackedStringArray()
	for choice: String in PadGlyphs.CHOICES:
		prompt_labels.append(PadGlyphs.NAMES[choice])
	var prompts := tabs(prompt_labels, _radio_sounds(prompt_labels.size()), _SCREEN_KEY)
	prompts.select(PadGlyphs.CHOICES.find(UserSettings.pad_prompts()), false)
	prompts.selected.connect(func(i: int) -> void: UserSettings.set_pad_prompts(PadGlyphs.CHOICES[i]))
	page_box.add_child(prompts)
	page_box.add_child(label(&"MutedLabel", "OTHER"))
	var intro := toggle(PackedStringArray([_SCREEN_KEY, "radial"]))
	intro.button_pressed = UserSettings.original_intro()
	intro.toggled.connect(func(on: bool) -> void: UserSettings.set_original_intro(on))
	page_box.add_child(_switch_row("Play the original intro", intro))
	var multiplayer_btn := button("Multiplayer...")
	multiplayer_btn.pressed.connect(multiplayer_requested.emit)
	page_box.add_child(multiplayer_btn)
	var reimport_btn := button("Re-import the game files")
	reimport_btn.pressed.connect(reimport_requested.emit)
	page_box.add_child(reimport_btn)
	var logs_btn := button("Export logs")
	var logs_note := label(&"MutedLabel", "")
	logs_note.name = "LogsNote"
	logs_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	logs_note.visible = false
	logs_btn.pressed.connect(func() -> void:
		logs_note.text = GameLog.export_for_player()[1]
		logs_note.visible = true)
	page_box.add_child(logs_btn)
	page_box.add_child(logs_note)
	return page_box


## A caption on the left and a control on the right (a toggle).
func _switch_row(caption: String, control: Control) -> Control:
	var line := hbox(10)
	var text := label(&"BodyLabel", caption)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	line.add_child(control)
	return line


## One click sound per segment: the original's radio buttons on its options screen.
static func _radio_sounds(count: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in count:
		out.append("radial")
	return out


func _find_button_in(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node
	for child in node.get_children():
		var found := _find_button_in(child, text)
		if found != null:
			return found
	return null
