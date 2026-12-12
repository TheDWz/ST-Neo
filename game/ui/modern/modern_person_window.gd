# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPersonWindow
extends ModernWindow
## The selected student's or staff member's window (the modern counterpart of the original's studentstats and
## staffstats). It shows the state it is given (`set_state`, built by StatsPanels.window_state) and reports the
## button pressed as `action_requested(id)`: "cmd0".."cmd3" are the student commands in the command menu's
## order, "pickUp" and "fire" the staff actions (the original's widget names).

const _STUDENT_BARS := ["Academics", "Athletics", "Obedience", "Happiness"]
const _STAFF_BARS := ["Strictness", "Fun", "Skill"]
## The two ends of each personality bar, in StatsPanels.personality's order.
const TRAIT_ENDS: Array[Array] = [
	["Unathletic", "Athletic"], ["Slow", "Smart"], ["Shy", "Outgoing"], ["Plain", "Cute"], ["Calm", "Rowdy"],
	["Graceful", "Clumsy"],
]

var _kind := ""
var _bars: Array[StatRow] = []
var _traits: Array[TraitRow] = []
var _rows: Dictionary = {}  # "health" / "where" / "role" / "salary" / "building" -> ValueRow
var _thought: Quote
var _remarks: Quote
var _buttons: Dictionary = {}  # action id -> Button


func _init() -> void:
	super._init("", "", 440.0)
	name = "PersonWindow"


## Which kind the window is built for: "student", "staff" or "" before the first state.
func kind() -> String:
	return _kind


func set_state(state: Dictionary) -> void:
	var wanted := String(state.get("kind", ""))
	if wanted != _kind:
		_build(wanted)
	set_title("Student" if _kind == "student" else "Staff", String(state.get("name", "")))
	if _kind == "student":
		_set_student(state)
	else:
		_set_staff(state)
	for entry: Dictionary in state.get("actions", []):
		var btn: Button = _buttons.get(entry["id"])
		if btn != null:
			btn.disabled = not bool(entry["enabled"])
			btn.text = String(entry["label"])


## The text of row `key` ("health", "where", "role", "salary", "building").
func row_text(key: String) -> String:
	return (_rows[key] as ValueRow).text() if _rows.has(key) else ""


func bar(index: int) -> StatRow:
	return _bars[index]


func trait_row(index: int) -> TraitRow:
	return _traits[index]


func thought() -> String:
	return _thought.text() if _thought != null and _thought.visible else ""


func remarks() -> String:
	return _remarks.text() if _remarks != null and _remarks.visible else ""


## The button of action `id`, or null.
func action_button(id: String) -> Button:
	return _buttons.get(id)


func _build(kind_name: String) -> void:
	_kind = kind_name
	clear(body)
	_bars.clear()
	_traits.clear()
	_rows.clear()
	_buttons.clear()
	_thought = null
	_remarks = null
	if kind_name == "student":
		set_close_sound("ingameui/studentstats")
		var facts := vbox(0)
		body.add_child(facts)
		_add_row("health", "Health", facts)
		_add_row("where", "Where", facts)
		var stats := vbox(8)
		body.add_child(stats)
		for caption: String in _STUDENT_BARS:
			_add_bar(caption, stats)
		body.add_child(label(&"MutedLabel", "PERSONALITY"))
		var grid_traits := grid(2, 22, 8)
		body.add_child(grid_traits)
		for ends: Array in TRAIT_ENDS:
			var t := TraitRow.new(ends[0], ends[1])
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_traits.append(t)
			grid_traits.add_child(t)
		_thought = Quote.new()
		body.add_child(_thought)
		var commands := grid(2, 8, 8)
		body.add_child(commands)
		for i in 4:
			_add_button(commands, "cmd%d" % i, PackedStringArray())
	elif kind_name == "staff":
		set_close_sound("ingameui/staffstats")
		var facts := vbox(0)
		body.add_child(facts)
		_add_row("role", "Job", facts)
		_add_row("salary", "Salary", facts)
		_add_row("building", "Works in", facts)
		var stats := vbox(8)
		body.add_child(stats)
		for caption: String in _STAFF_BARS:
			_add_bar(caption, stats)
		_remarks = Quote.new()
		body.add_child(_remarks)
		var row := hbox(8)
		body.add_child(row)
		_add_button(row, "pickUp", PackedStringArray(["ingameui/staffstats", "pickUp"]))
		_add_button(row, "fire", PackedStringArray(["ingameui/staffstats", "fire"]))


func _add_row(key: String, caption: String, parent: Container) -> void:
	var r := ValueRow.new(caption)
	_rows[key] = r
	parent.add_child(r)


func _add_bar(caption: String, parent: Container) -> void:
	var r := StatRow.new(caption)
	_bars.append(r)
	parent.add_child(r)


func _add_button(parent: Container, id: String, sound: PackedStringArray) -> void:
	var btn := button(id, &"Button", sound)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.pressed.connect(func() -> void: action_requested.emit(id))
	_buttons[id] = btn
	parent.add_child(btn)


func _set_student(state: Dictionary) -> void:
	(_rows["health"] as ValueRow).set_value(String(state.get("status", "")))
	(_rows["where"] as ValueRow).set_value(String(state.get("where", "")))
	var stats: Array = state.get("stats", [])
	for i in _bars.size():
		var v := float(stats[i]) if i < stats.size() else 0.0
		_bars[i].set_value(v, str(roundi(v * 100.0)))
	var traits: Array = state.get("traits", [])
	for i in _traits.size():
		_traits[i].value = float(traits[i]) if i < traits.size() else 0.5
	var thought_text := String(state.get("thought", ""))
	_thought.set_text(thought_text)
	_thought.visible = not thought_text.is_empty()


func _set_staff(state: Dictionary) -> void:
	(_rows["role"] as ValueRow).set_value(String(state.get("role", "")))
	(_rows["salary"] as ValueRow).set_value(String(state.get("salary", "")))
	(_rows["building"] as ValueRow).set_value(String(state.get("building", "")))
	var stats: Array = state.get("stats", [])  # empty for staff the original shows no bars for
	for i in _bars.size():
		_bars[i].visible = not stats.is_empty()
		if not stats.is_empty():
			_bars[i].set_value(float(stats[i]), str(roundi(float(stats[i]) * 10.0)))
	var lines := PackedStringArray(state.get("remarks", PackedStringArray()))
	_remarks.set_text("\n".join(lines))
	_remarks.visible = not lines.is_empty()
