# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPopupWindow
extends ModernWindow
## A small modal pop-up (are you sure, bankruptcy): a title, a text and buttons. Pressing a button reports its id as
## `action_requested(id)`; the host decides what that does and closes the window. A button may name its counterpart
## in the original (`sound`, see ModernWindow.button).

var _buttons: Dictionary = {}  # id -> Button


func _init(kicker_text := "", title_text := "") -> void:
	super._init(kicker_text, title_text, 360.0)
	name = "PopupWindow"


## Sets the text and the buttons. Each entry is {"id", "label", "primary" (optional), "sound" (optional)}, shown in
## order; the window's one primary action goes last.
func set_content(text: String, buttons: Array) -> void:
	clear(body)
	_buttons.clear()
	if not text.is_empty():
		var message := label(&"BodyLabel", text)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(message)
	var row := hbox(8)
	body.add_child(row)
	for entry: Dictionary in buttons:
		var id := String(entry["id"])
		var sound := PackedStringArray(entry.get("sound", PackedStringArray()))
		var btn := primary(String(entry["label"]), sound) if entry.get("primary", false) \
				else button(String(entry["label"]), &"Button", sound)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(action_requested.emit.bind(id))
		_buttons[id] = btn
		row.add_child(btn)


func action_button(id: String) -> Button:
	return _buttons.get(id)
