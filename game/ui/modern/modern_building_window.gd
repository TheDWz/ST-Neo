# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernBuildingWindow
extends ModernWindow
## The selected building's or decoration's window (the modern counterpart of buildingstats and decorationstats):
## condition, what it would sell for and its seats; for a building a second tab lists the staff and students
## in it. It shows the state it is given (`set_state`, built by StatsPanels.window_state) and reports the button
## pressed as `action_requested(id)` ("move" or "sell", the original's widget names).

var _decoration := false
var _tabs: Tabs
var _overview: VBoxContainer
var _occupants: VBoxContainer
var _condition: StatRow
var _rows: Dictionary = {}  # "value" / "seats" -> ValueRow
var _staff_lines := PackedStringArray()
var _student_lines := PackedStringArray()
var _staff_list: VBoxContainer
var _student_list: VBoxContainer
var _buttons: Dictionary = {}  # action id -> Button
var _built := false


func _init() -> void:
	super._init("", "", 440.0)
	name = "BuildingWindow"


func set_state(state: Dictionary) -> void:
	var decoration := bool(state.get("decoration", false))
	if not _built or decoration != _decoration:
		_build(decoration)
	set_title("Decoration" if decoration else "Building", String(state.get("name", "")))
	_condition.set_value(float(state.get("condition", 0.0)), "%d%%" % roundi(float(state.get("condition", 0.0)) * 100.0))
	(_rows["value"] as ValueRow).set_value(String(state.get("value", "")))
	if not decoration:
		(_rows["seats"] as ValueRow).set_value(String(state.get("seats", "")))
		(_rows["subject"] as ValueRow).set_value(String(state.get("subject", "")))
		(_rows["subject"] as ValueRow).visible = not String(state.get("subject", "")).is_empty()  # a mod's class
		_set_list(_staff_list, "_staff_lines", PackedStringArray(state.get("staff", PackedStringArray())), "No staff")
		_set_list(_student_list, "_student_lines", PackedStringArray(state.get("students", PackedStringArray())),
				"No students")
	for entry: Dictionary in state.get("actions", []):
		var btn: Button = _buttons.get(entry["id"])
		if btn != null:
			btn.disabled = not bool(entry["enabled"])
			btn.text = String(entry["label"])


## The shown tab: 0 Overview, 1 Occupants.
func tab() -> int:
	return _tabs.index if _tabs != null else 0


func select_tab(index: int) -> void:
	if _tabs != null:
		_tabs.select(index)


func row_text(key: String) -> String:
	return (_rows[key] as ValueRow).text() if _rows.has(key) else ""


func condition_bar() -> StatRow:
	return _condition


## The lines of the staff or student list ("staff" / "students").
func lines(which: String) -> PackedStringArray:
	return _staff_lines if which == "staff" else _student_lines


func action_button(id: String) -> Button:
	return _buttons.get(id)


func _build(decoration: bool) -> void:
	_built = true
	_decoration = decoration
	clear_body()
	_rows.clear()
	_buttons.clear()
	_tabs = null
	var key := "ingameui/decorationstats" if decoration else "ingameui/buildingstats"
	set_close_sound(key)
	if not decoration:
		_tabs = tabs(PackedStringArray(["Overview", "Occupants"]), PackedStringArray(["tab1", "tab2"]), key)
		_tabs.selected.connect(_show_tab)
		pin_top(_tabs)  # the tab's content is the window's one scroller
	_overview = vbox(14)
	body.add_child(_overview)
	_condition = StatRow.new("Condition")
	_overview.add_child(_condition)
	for spec: Array in [["value", "Sells for"]] if decoration else [["value", "Sells for"], ["seats", "Seats"],
			["subject", "Subject"]]:
		var r := ValueRow.new(spec[1])
		_rows[spec[0]] = r
		_overview.add_child(r)
	if not decoration:
		_occupants = vbox(14)
		_occupants.visible = false
		_staff_list = vbox(4)
		_student_list = vbox(4)
		_occupants.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_occupants.add_child(label(&"MutedLabel", "STAFF"))
		_occupants.add_child(_staff_list)
		_occupants.add_child(label(&"MutedLabel", "STUDENTS"))
		_occupants.add_child(_student_list)
		body.add_child(_occupants)
	var row := hbox(8)
	pin(row)
	var sounds := {"move": ["ingameui/decorationstats", "move"], "sell": ["ingameui/decorationstats", "sell"]} \
			if decoration else {}
	for spec: Array in [["move", "Move"], ["sell", "Sell"]]:
		var btn := button(spec[1], &"Button", PackedStringArray(sounds.get(spec[0], [])))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: action_requested.emit(spec[0]))
		_buttons[spec[0]] = btn
		row.add_child(btn)


func _show_tab(index: int) -> void:
	_overview.visible = index == 0
	_occupants.visible = index == 1


# Rebuilds `list` only when its lines changed (the window is refreshed many times a second).
func _set_list(list: VBoxContainer, field: String, lines: PackedStringArray, empty: String) -> void:
	if lines == get(field) and list.get_child_count() > 0:
		return
	set(field, lines)
	clear(list)
	for text in lines if not lines.is_empty() else PackedStringArray([empty]):
		list.add_child(label(&"BodyLabel", text))
