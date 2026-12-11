# SPDX-License-Identifier: GPL-3.0-or-later
class_name SaveList
extends RefCounted
## The saved-games list of the original's Save Game and Load Game screens: one text field of names, a
## highlight bar per visible row, and the scroll arrows with their nub. Both screens share it.

## The selected save's info ({} when none).
signal selection_changed(info: Dictionary)

## Canvas height of the scroll bar's travel (the track minus the nub), the same on both screens.
const _NUB_TRAVEL := 164.0

var infos: Array[Dictionary] = []

var _screen: UiScreen
var _rows := 0
var _top := 0
var _index := -1


## Hooks the screen's rows, arrows and highlights; `rows` is how many names fit.
func setup(screen: UiScreen, rows: int) -> void:
	_screen = screen
	_rows = rows
	_screen.widget_pressed.connect(_on_pressed)


## Reads SaveGame.list() again, scrolled to the top with nothing selected.
func refresh() -> void:
	infos = SaveGame.list()
	_top = 0
	_index = -1
	_show()
	selection_changed.emit({})


func selected() -> Dictionary:
	return infos[_index] if _index >= 0 else {}


func select(index: int) -> void:
	if index < 0 or index >= infos.size():
		return
	_index = index
	_show()
	selection_changed.emit(infos[index])


func scroll(by: int) -> void:
	_top = clampi(_top + by, 0, maxi(infos.size() - _rows, 0))
	_show()


func _on_pressed(wname: String, instance: int) -> void:
	if not _screen.visible:
		return
	match wname:
		"hilite":
			select(_top + instance)
		"scrollUp":
			scroll(-1)
		"scrollDown":
			scroll(1)


func _show() -> void:
	var names := PackedStringArray()
	for i in range(_top, mini(_top + _rows, infos.size())):
		names.append(String(infos[i]["name"]))
	_screen.set_text("save_list_rows", "\n".join(names))
	for row in _rows:
		var bar := _screen.widget("hilite", row)
		bar.visible = _top + row < infos.size()
		bar.selected = _top + row == _index
	var overflow := maxi(infos.size() - _rows, 0)
	_screen.widget("scrollUp").disabled = _top == 0
	_screen.widget("scrollDown").disabled = _top >= overflow
	_screen.offset_widget("nub", Vector2(0.0, _NUB_TRAVEL * _top / overflow if overflow > 0 else 0.0))
