# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernHireWindow
extends ModernWindow
## The modern hire menu (the original's Hire Staff screen): the job tabs, the rolled candidates as rows (name, the
## stats as bars for teachers and coaches, the wage) and Hire for the picked one. It shows the state it is given
## (`set_state`, built by WorldView from StaffPanel) and reports `type_requested(staff_type)`,
## `candidate_requested(index)`, `hire_requested` and `menu_requested(widget)` (Create Student and Havoc, which the
## host opens in the original hire menu); the host does the rest, as for the original.

signal type_requested(staff_type: String)
signal candidate_requested(index: int)
signal hire_requested
## Create Student or Havoc: `widget` is the original hire menu's button ("createStudent_button", "Havok_Button").
signal menu_requested(widget: String)

const _HireMenu := preload("res://scenes/world/hire_menu.gd")
const _SCREEN_KEY := "ingameui/hiremenu"
## The tabs' labels, in HireMenu.ROLE_BUTTONS' order: the original's own job names.
const _TAB_LABELS := ["Teachers", "Coaches", "Cooks", "Maintenance", "Janitors", "Landscapers"]
const _STAT_NAMES := ["Fun", "Strictness", "Skill"]

var _state: Dictionary = {}
var _tabs: Tabs
var _rows: VBoxContainer
var _refusal: Quote
var _hire: Button


func _init() -> void:
	super._init("Staff", "Hire staff", 860.0)
	name = "HireWindow"
	set_close_sound(_SCREEN_KEY, "close")
	_tabs = tabs(PackedStringArray(_TAB_LABELS), PackedStringArray(_HireMenu.ROLE_BUTTONS), _SCREEN_KEY)
	_tabs.selected.connect(func(i: int) -> void: type_requested.emit(_role_at(i)))
	body.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sized(scroll, Vector2(0, 390))  # two candidates in full
	body.add_child(scroll)
	_rows = vbox(8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_refusal = Quote.new()
	body.add_child(_refusal)
	var row := hbox(8)
	body.add_child(row)
	for pair: Array in [["Create student", "createStudent_button"], ["Havoc", "Havok_Button"]]:
		var other := button(pair[0], &"Button", PackedStringArray([_SCREEN_KEY, pair[1]]))
		other.pressed.connect(menu_requested.emit.bind(pair[1]))
		row.add_child(other)
	_hire = primary("Hire", PackedStringArray([_SCREEN_KEY, "hire"]))
	_hire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hire.pressed.connect(hire_requested.emit)
	row.add_child(_hire)


## `state`: "type" (the staff type shown), "candidates" (each {name, shows_stats, stats: [fun, strictness, skill]
## (0-10), wage}), "selected" (the picked row, -1 for none), "refusal" (why nobody can be hired, or "") and
## "can_hire". The tabs follow "type".
func set_state(state: Dictionary) -> void:
	if state == _state:
		return
	var type_changed := String(state.get("type", "")) != String(_state.get("type", ""))
	_state = state.duplicate(true)
	if type_changed:
		_tabs.select(_index_of_role(String(state.get("type", ""))), false)
	_rebuild_rows()
	var refusal := String(state.get("refusal", ""))
	_refusal.set_text(refusal)
	_refusal.visible = not refusal.is_empty()
	_hire.disabled = not bool(state.get("can_hire", false))


## The number of candidate rows shown.
func row_count() -> int:
	return _rows.get_child_count()


## Presses row `index`'s name button, as the player does.
func press_candidate(index: int) -> void:
	if index >= 0 and index < _rows.get_child_count():
		(_rows.get_child(index).get_child(0) as Button).pressed.emit()


## Presses the job tab `index` (0 Teachers ... 5 Landscapers).
func press_tab(index: int) -> void:
	_tabs.select(index)


func _rebuild_rows() -> void:
	clear(_rows)
	var candidates: Array = _state.get("candidates", [])
	var picked := int(_state.get("selected", -1))
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		var card := vbox(6)
		var pick := button(String(c["name"]), &"SelectedButton" if i == picked else &"TabButton")
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.clip_text = true
		pick.pressed.connect(candidate_requested.emit.bind(i))
		card.add_child(pick)
		var stats: Array = c["stats"]
		if bool(c["shows_stats"]):
			for k in _STAT_NAMES.size():
				var bar := StatRow.new(_STAT_NAMES[k])
				bar.set_value(clampf(float(stats[k]) / 10.0, 0.0, 1.0), str(stats[k]))
				card.add_child(bar)
		else:
			card.add_child(label(&"MutedLabel", "Fun, Strictness and Skill: -"))
		var wage := ValueRow.new("Wage")
		wage.set_value(String(c["wage"]))
		card.add_child(wage)
		_rows.add_child(card)


func _role_at(index: int) -> String:
	return _HireMenu.ROLES[_HireMenu.ROLE_BUTTONS[index]]


func _index_of_role(staff_type: String) -> int:
	for i in _HireMenu.ROLE_BUTTONS.size():
		if _role_at(i) == staff_type:
			return i
	return 0
