# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Are You Sure confirmation dialog (Yes / No).

signal confirmed
signal cancelled

var _screen: UiScreen
var _pending := Callable()


func setup(screen: UiScreen) -> void:
	_screen = screen
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.z_index = 20
	_screen.widget_pressed.connect(_on_pressed)
	close()


func ask(on_yes: Callable) -> void:
	_pending = on_yes
	_screen.visible = true


func close() -> void:
	_pending = Callable()
	if _screen != null:
		_screen.visible = false


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	if wname == "Yes":
		var action := _pending
		close()
		if action.is_valid():
			action.call()
		confirmed.emit()
	elif wname == "No":
		close()
		cancelled.emit()
