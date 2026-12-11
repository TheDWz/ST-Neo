# SPDX-License-Identifier: GPL-3.0-or-later
extends Control
## Runs the front end using screens from the player's import.

const _WORLD_SCENE := preload("res://scenes/world/world_view.tscn")
const _ROUTES := {
	"shell/main": {"Play": "playselect", "Settings": "optionsmenu", "Credits": "creditsscreen"},
	"shell/playselect": {
		"Back": "main", "InstantAction": "instantaction", "Challenge": "challenge",
		"LoadGame": "loadgame", "Tutorial": "tutorial",
	},
	"shell/instantaction": {"Back": "playselect"},
	"shell/challenge": {"Back": "playselect"},
	"shell/loadgame": {"Back": "playselect"},
	"shell/tutorial": {"quit": "playselect"},
	"shell/optionsmenu": {"done": "main"},
	"shell/creditsscreen": {"Back": "main"},
}
const _VERTEX_LIGHTING := 8
const _SHADOW_MAPS := 9
# Keep the camera reference in sync with README.md.
const _CREDITS := """AlphaYellow
School Tycoon Widescreen & FOV Fix (MIT)
Camera field of view reference

ST-Neo contributors
TheDWz"""

@export var import_dir := "user://import"

var _screen: UiScreen
var _levels: Array[Dictionary] = []
var _strings: StringTable
var _hints: StringTable
var _map_index := 0
var _shadows := true
var _saves: SaveList


func _ready() -> void:
	import_dir = ProjectSettings.globalize_path(import_dir)
	_levels = Scenario.levels(import_dir)
	_strings = StringTable.load_from(import_dir, ["ui/shell_text.json"])
	_hints = StringTable.load_from(import_dir, ["ui/hints.json"])
	if not UserSettings.original_intro():
		_show_screen("main")
		return
	var intro := OriginalIntro.new()
	intro.import_dir = import_dir
	intro.finished.connect(_on_intro_finished.bind(intro))
	add_child(intro)


func _on_intro_finished(intro: OriginalIntro) -> void:
	intro.queue_free()
	_show_screen("main")


func _show_screen(key: String) -> bool:
	var next := UiScreen.load_screen(import_dir, "shell/" + key)
	if next == null:
		return false
	_close_screen()
	_screen = next
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.widget_pressed.connect(_on_widget_pressed)

	match key:
		"main":
			_screen.widget("Update").hide()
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
			for i in _VERTEX_LIGHTING:
				_screen.widget("radial", i).disabled = true
			for channel: String in ["ambient", "music", "soundeffects"]:
				_screen.widget(channel + "bknd").disabled = true
				_screen.widget(channel + "nub").disabled = true
			for artwork: String in ["ambientfill", "musicfill", "soundeffectfill"]:
				_screen.widget(artwork).hide()
			_refresh_shadows()
		"creditsscreen":
			_screen.set_text("credits_scroll", _CREDITS)
		"challenge":
			_disable_widgets(["Start", "Difficulty1", "Difficulty2", "Difficulty3", "scrollUp", "scrollDown",
				"scrollBknd", "nub"])
			_screen.widget("hilite").hide()
			_set_wrapped_text("description", "Challenge play is planned for M7.")
		"loadgame":
			_screen.widget("Start").disabled = true
			_saves = SaveList.new()
			_saves.setup(_screen, 8)
			_saves.selection_changed.connect(_on_save_selected)
			_set_wrapped_text("save_info", "")
			_saves.refresh()
		"tutorial":
			for widget_name: String in _screen.widget_names():
				_screen.widget(widget_name).visible = widget_name in ["background", "dialog", "next", "quit"]
			_screen.widget("background").frame = 2  # The menu backdrop before the first tutorial step.
			_screen.widget("next").disabled = true
			_set_wrapped_text("dialog_text", "The playable tutorial is planned for M7.")
	return true


func _close_screen() -> void:
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
		_screen = null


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


func _refresh_shadows() -> void:
	_screen.widget("radial", _VERTEX_LIGHTING).selected = not _shadows
	_screen.widget("radial", _SHADOW_MAPS).selected = _shadows


func _on_widget_pressed(widget_name: String, instance: int) -> void:
	var button := _screen.widget(widget_name, instance)
	if button == null or button.disabled or not button.visible:
		return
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
		"shell/loadgame":
			if widget_name == "Start":
				_start_saved_world()
		"shell/optionsmenu":
			if widget_name == "radial":
				_shadows = instance == _SHADOW_MAPS
				_refresh_shadows()


func _on_save_selected(info: Dictionary) -> void:
	_screen.widget("Start").disabled = info.is_empty()
	var heading := _strings.lookup("Load Game Info:", "Load Game Info:")
	if info.is_empty():
		_set_wrapped_text("save_info", heading)
		return
	var level := String(info["level"])
	for lvl in _levels:
		if String(lvl["unique_name"]) == level:
			level = _strings.lookup(String(lvl["name"]))
	_set_wrapped_text("save_info", SaveGame.info_text(heading, info) + "\n" + level)


func _start_saved_world() -> void:
	var info := _saves.selected()
	var save := SaveGame.load_save(String(info["name"])) if not info.is_empty() else {}
	if save.is_empty():
		_set_wrapped_text("save_info", "Could not read that save.")
		return
	_start_world(String(info["level"]), save)


# With `save` (a SaveGame.load_save() result) the saved school is put back into the level.
func _start_world(level_name: String, save := {}) -> void:
	var showing_progress := _show_screen("loadprogress")
	if showing_progress:
		# Synchronous world setup can block the next draw. Give the loading screen one frame first.
		await get_tree().process_frame
		await get_tree().process_frame

	var view := _WORLD_SCENE.instantiate()
	view.set_import_dir(import_dir)
	view.get_world().shadows = _shadows
	if not (view.load_game(save) if not save.is_empty() else view.select_level(level_name)):
		view.free()
		if save.is_empty() and _show_screen("instantaction"):
			_set_wrapped_text("description", "Could not open %s." % level_name)
		elif not save.is_empty() and _show_screen("loadgame"):
			_set_wrapped_text("save_info", "Could not open that save.")
		return
	_close_screen()
	view.quit_requested.connect(_on_world_quit.bind(view))
	add_child(view)


func _on_world_quit(view: Node) -> void:
	if is_instance_valid(view):
		if view.get_parent() == self:
			remove_child(view)
		view.queue_free()
	_show_screen("main")
