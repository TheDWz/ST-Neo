# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Options dropdown under the HUD's Options button: Save Game and Exit Game.

signal save_requested
signal exit_requested

var _screen: UiScreen


func setup(screen: UiScreen, texts: StringTable) -> void:
	_screen = screen
	_screen.widget("save").popup_text = texts.lookup("Save Game")
	_screen.widget("exit").popup_text = texts.lookup("Exit Game")
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_open(open: bool) -> void:
	_screen.visible = open


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	if wname == "save":
		set_open(false)
		save_requested.emit()
	elif wname == "exit":
		set_open(false)
		exit_requested.emit()
