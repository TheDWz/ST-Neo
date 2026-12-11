# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Full Screen Viewport frame drawn over the interior view: a camera button
## that cycles the room's fixed angles and a shrink button that leaves full screen.

signal shrink_requested

var _screen: UiScreen
var _interior: InteriorView


func setup(screen: UiScreen, interior: InteriorView) -> void:
	_screen = screen
	_interior = interior
	_screen.widget("800x600").mouse_filter = Control.MOUSE_FILTER_IGNORE  # the room shows through the frame
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_open(open: bool) -> void:
	_screen.visible = open


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if wname == "camera":
		_interior.next_camera()
	elif wname == "expand":
		shrink_requested.emit()
