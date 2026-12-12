# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernObjectivesWindow
extends ModernWindow
## The modern counterpart of the original's Objectives dialog: the goal, and in a challenge the time strip (time
## limit, time left, best time). When the challenge has ended it is the pass or fail panel: your time, the best
## time, and Play and Quit (no close button: the original keeps that panel up until one of them is pressed).
## It shows the state it is given (ObjectivesDialog.panel_state) and reports "play" and "quit" as `action_requested`.

const _SCREEN := "ingameui/objectives"

var _goal: Label
var _rows: Dictionary = {}  # "time_limit" / "time_left" / "best_time" -> ValueRow
var _buttons: Dictionary = {}  # "play" / "quit" -> Button
var _close: Button


func _init() -> void:
	super._init("Objectives", "Your goal", 520.0)
	name = "ObjectivesWindow"
	set_close_sound(_SCREEN, "close")
	_close = find_child("Close", true, false)
	_goal = label(&"BodyLabel", "")
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.custom_minimum_size.x = 10.0  # lets the text wrap instead of widening the window
	body.add_child(_goal)
	var times := vbox(0)
	body.add_child(times)
	for spec: Array in [["time_limit", "Time limit"], ["time_left", "Time left"], ["best_time", "Best time"]]:
		var row := ValueRow.new(spec[1])
		_rows[spec[0]] = row
		times.add_child(row)
	var buttons := hbox(8)
	body.add_child(buttons)
	for spec: Array in [["quit", "Quit", false, "quit"], ["play", "Play", true, "continue"]]:
		var btn := primary(spec[1], PackedStringArray([_SCREEN, spec[3]])) if spec[2] \
				else button(spec[1], &"Button", PackedStringArray([_SCREEN, spec[3]]))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: action_requested.emit(spec[0]))
		_buttons[spec[0]] = btn
		buttons.add_child(btn)


func set_state(state: Dictionary) -> void:
	var kind := String(state.get("kind", "instant"))
	var result := kind == "pass" or kind == "fail"
	set_title("Objectives", {"pass": "Challenge passed", "fail": "Challenge failed"}.get(kind, "Your goal"))
	_goal.text = String(state.get("description", ""))
	_goal.visible = not _goal.text.is_empty()
	for key: String in _rows:
		var text := String(state.get(key, ""))
		(_rows[key] as ValueRow).visible = not text.is_empty()
		(_rows[key] as ValueRow).set_value(text)
	(_rows["time_left"] as ValueRow).set_caption("Your time" if result else "Time left")
	for btn: Button in _buttons.values():
		btn.get_parent().visible = result
	_close.visible = not result


## The goal text, and the text of the time row `key` ("time_limit", "time_left", "best_time"; "" when hidden).
func goal() -> String:
	return _goal.text if _goal.visible else ""


func time_text(key: String) -> String:
	var row: ValueRow = _rows[key]
	return row.text() if row.visible else ""


func caption(key: String) -> String:
	return (_rows[key] as ValueRow).caption()


func action_button(id: String) -> Button:
	return _buttons[id]


## Whether the close button shows (it doesn't on a result panel).
func closable() -> bool:
	return _close.visible
