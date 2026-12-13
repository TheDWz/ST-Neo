# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Save Game screen: a name field, the saved-games list and the info of the selected
## save. SAVE asks for the typed name to be saved (an existing name is overwritten, as in the original).

signal closed
signal save_requested(save_name: String)

const _VISIBLE_ROWS := 7

var _screen: UiScreen
var _name := ""
var _default_name := ""
var _heading := ""
var _list := SaveList.new()


func setup(screen: UiScreen, texts: StringTable) -> void:
	_screen = screen
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.z_index = 15
	# The background's hover and press art are the 1024 and 1280 variants of the page.
	_screen.widget("background").mouse_filter = Control.MOUSE_FILTER_IGNORE
	_default_name = texts.lookup("NewSave", "NewSave")
	_heading = texts.lookup("Saved Game Info:", "Saved Game Info:")
	_screen.text_label("save_info").vertical_alignment = VERTICAL_ALIGNMENT_TOP  # as in the original's info box
	_list.setup(_screen, _VISIBLE_ROWS)
	_list.selection_changed.connect(_on_selection_changed)
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_open(open: bool) -> void:
	_screen.visible = open
	if open:
		_name = SaveGame.free_name(_default_name) if PadGlyphs.active() else _default_name
		_list.refresh()
		_update_name()
		SteamKeyboard.open_for_pad(_name)
	else:
		SteamKeyboard.close()


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	if wname == "back":
		set_open(false)
		closed.emit()
	elif wname == "save" and not _name.strip_edges().is_empty():
		_select_same_file()
		save_requested.emit(_name.strip_edges())


# Two typed names can map to one file (validate_filename turns some characters alike). Saving then overwrites that
# save, so it is selected, as typing its exact name would select it.
func _select_same_file() -> void:
	var typed := _name.strip_edges()
	for i in _list.infos.size():
		var existing := String(_list.infos[i]["name"])
		if existing != typed and SaveGame.path_of(existing) == SaveGame.path_of(typed):
			_list.select(i)
			return


# A picked save fills the name field (so SAVE overwrites it) and shows its info.
func _on_selection_changed(info: Dictionary) -> void:
	_screen.set_text("save_info", _heading if info.is_empty() else SaveGame.info_text(_heading, info))
	if not info.is_empty():
		_name = String(info["name"])
		_update_name()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_open() or key == null or not key.pressed:
		return
	match key.keycode:
		KEY_BACKSPACE:
			_name = _name.left(-1)
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			return
		_:
			if key.unicode < 32 or key.unicode == 127 or key.ctrl_pressed or key.alt_pressed:
				return
			var next := _name + String.chr(key.unicode)
			if _name_width(next) >= _screen.text_label("save_name").size.x - 8:
				return
			_name = next
	_update_name()
	get_viewport().set_input_as_handled()


func _update_name() -> void:
	_screen.set_text("save_name", _name)
	var save := _screen.widget("save")
	save.disabled = _name.strip_edges().is_empty()
	save.modulate = Color.WHITE  # disabled only ignores clicks; the art stays as the original's
	var cursor := _screen.widget("cursor")
	_screen.offset_widget("cursor", Vector2(_name_width(_name), 0.0))
	cursor.visible = true


func _name_width(value: String) -> float:
	var label := _screen.text_label("save_name")
	return label.get_theme_font("font").get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, label.get_theme_font_size("font_size")).x
