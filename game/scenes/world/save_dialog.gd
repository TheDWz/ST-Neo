# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Save Game screen: a name field and the saved-games list. Writing saves is
## milestone M7, so the list is empty and SAVE stays disabled until then.

signal closed

var _screen: UiScreen
var _name := ""
var _default_name := ""


func setup(screen: UiScreen, texts: StringTable) -> void:
	_screen = screen
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.z_index = 15
	# The background's hover and press art are the 1024 and 1280 variants of the page.
	_screen.widget("background").mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.widget("hilite").hide()
	_screen.widget("save").disabled = true
	_screen.widget("save").modulate = Color.WHITE  # disabled only ignores clicks; the art stays as the original's
	_screen.widget("scrollUp").disabled = true
	_screen.widget("scrollDown").disabled = true
	_default_name = texts.lookup("NewSave", "NewSave")
	_screen.set_text("save_info", texts.lookup("Saved Game Info:", "Saved Game Info:"))
	_screen.text_label("save_info").vertical_alignment = VERTICAL_ALIGNMENT_TOP  # as in the original's info box
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_open(open: bool) -> void:
	_screen.visible = open
	if open:
		_name = _default_name
		_update_name()


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if _screen.visible and wname == "back":
		set_open(false)
		closed.emit()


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
	var cursor := _screen.widget("cursor")
	_screen.offset_widget("cursor", Vector2(_name_width(_name), 0.0))
	cursor.visible = true


func _name_width(value: String) -> float:
	var label := _screen.text_label("save_name")
	return label.get_theme_font("font").get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, label.get_theme_font_size("font_size")).x
