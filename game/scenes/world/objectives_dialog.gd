# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Objectives dialog. Instant Action has one goal, so only its panel is used;
## the challenge panels (goal text, time limit strip, Quit/Continue) come with challenge mode in M7.

signal closed

const _INSTANT_ACTION_KEY := "This is Instant Action mode.  Your only goal is to have fun.  You rule the school!"
# The Instant Action panel sits 25 px below the challenge panel the layout's Close button belongs to.
const _CLOSE_OFFSET := Vector2(0.0, 25.0)

var _screen: UiScreen


func setup(screen: UiScreen, texts: StringTable) -> void:
	_screen = screen
	for wname in ["backgroundInGame", "backgroundWin", "backgroundLose", "quit", "continue", "ObjectivesButton"]:
		_screen.widget(wname).hide()
	for field in ["description", "time_limit", "time_left", "best_time"]:
		_screen.text_label(field).hide()
	_screen.offset_widget("close", _CLOSE_OFFSET)
	var label := _screen.text_label("description_instant_action")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_screen.widget_pressed.connect(_on_pressed)
	_screen.set_text("description_instant_action", texts.lookup(_INSTANT_ACTION_KEY, _INSTANT_ACTION_KEY))
	set_open(false)


func set_open(open: bool) -> void:
	_screen.visible = open


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if _screen.visible and wname == "close":
		set_open(false)
		closed.emit()
