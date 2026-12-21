# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The selected building or person's imported notebook and student command popup.

signal action_requested(action: String)

const _SCREENS := ["buildingstats", "decorationstats", "staffstats", "studentstats", "commandstudentmenu"]
const _COMMAND_KEYS := ["Send to nurse", "Goof Off", "Send to detention", "Expell"]
const _STATUS_KEYS := ["Healthy", "Injured", "Sick", "Lice", "Food Poison"]

var person: Person
var building_id := 0
## Does a player action (WorldView._act): ("treat" / "detain" / "expel", [person id]).
var act := Callable()
var _sim: SchoolSim
var _screens: Dictionary = {}
var _screen: UiScreen
var _text: StringTable
var _building_name: Callable
var _tab := 0
var _occupant_scroll := 0
## False under a modern UI theme: the selection is shown by its modern window (window_state) and the original's
## screens stay hidden; they keep the state, so their actions and keys work the same.
var _show_screens := true


func setup(load_screen: Callable, import_dir: String, building_name: Callable) -> void:
	_building_name = building_name
	_text = StringTable.load_from(import_dir, ["ui/random_dialog_pupup_text.json", "ui/staff_comments_text.json"])
	for key: String in _SCREENS:
		var screen: UiScreen = load_screen.call("ingameui/" + key)
		if screen != null:
			_screens[key] = screen
			screen.hide()
			screen.widget_pressed.connect(_on_pressed.bind(screen))
	var commands: UiScreen = _screens.get("commandstudentmenu")
	if commands != null:
		var labels := PackedStringArray()
		for key: String in _COMMAND_KEYS:
			labels.append(_text.lookup(key))
		commands.set_text("command_rows", "\n".join(labels))


## Draws the panels above their siblings, in their order: the lists and the graphs column loaded after them would
## otherwise cover the panel's left side (name, tabs) and take its clicks.
func raise_screens() -> void:
	for screen: UiScreen in _screens.values():
		screen.get_parent().move_child(screen, -1)


## Frees the screens it made; the caller frees this node (a node can't free itself inside its own call).
func dispose() -> void:
	for screen: UiScreen in _screens.values():
		screen.free()


func set_sim(sim: SchoolSim) -> void:
	clear()
	_sim = sim


## Shows or hides the original's screens for the current selection (hidden while the modern UI shows it).
func set_screens_visible(shown: bool) -> void:
	_show_screens = shown
	if _screen != null:
		_screen.visible = shown
	if not shown:
		close_commands()
		if _tab != 0:  # the modern windows act through tab 0's widgets (perform_action)
			_tab = 0
			refresh()


func has_person_panel(member: Person) -> bool:
	return _screens.has("staffstats" if member.is_staff else "studentstats")


func select_person(member: Person) -> bool:
	if not has_person_panel(member):
		return false
	clear()
	person = member
	_open("staffstats" if member.is_staff else "studentstats")
	return true


func select_building(id: int, definition: BuildingDef) -> bool:
	clear()
	var key := "decorationstats" if definition.is_decoration else "buildingstats"
	if not _screens.has(key):
		return false
	building_id = id
	_open(key)
	return true


func clear() -> void:
	close_commands()
	if _screen != null:
		_screen.hide()
	_screen = null
	person = null
	building_id = 0


func close_commands() -> bool:
	var commands: UiScreen = _screens.get("commandstudentmenu")
	if commands == null or not commands.visible:
		return false
	commands.hide()
	return true


func wants_preview() -> bool:
	return _screen != null and _tab == 0 and _screen.screen_key != "ingameui/decorationstats"


func perform_action(action: String) -> bool:
	if _screen == null or _tab != 0:
		return false
	var widget := _screen.widget(action)
	if widget == null or not widget.visible or widget.disabled:
		return false
	action_requested.emit(action)
	return true


func refresh() -> void:
	if _screen == null or _sim == null:
		return
	if person == null:
		_refresh_building()
	elif person.is_staff:
		_refresh_staff()
	else:
		_refresh_student()
	_refresh_commands()


func _open(key: String) -> void:
	_screen = _screens[key]
	_screen.visible = _show_screens
	_tab = 0
	_occupant_scroll = 0
	refresh()


func _refresh_building() -> void:
	var session := _sim.session
	var definition := session.def_of(building_id)
	if definition == null:
		return
	var overview := _tab == 0
	_screen.set_text("name", _building_name.call(definition) if overview else "")
	_screen.set_text("value", Ledger.format_money(session.sale_value(building_id)) if overview else "")
	_screen.widget("graph").visible = overview
	if overview:
		_screen.widget("graph").fill_fraction = _sim.grounds.decoration_condition(building_id) \
				if definition.is_decoration else _sim.condition(building_id)
	_screen.widget("move").visible = overview
	_screen.widget("sell").visible = overview
	if definition.is_decoration:
		return
	_screen.widget("background").selected = not overview
	_update_tabs(2)
	_screen.set_text("capacity", str(_sim.seats(definition)) if overview else "")
	_screen.widget("up").visible = not overview
	_screen.widget("down").visible = not overview
	if overview:
		_screen.set_text("occupants", "")
		_screen.set_text("student_occupants", "")
	else:
		_refresh_occupants()


## The staff ("Name ($salary)") and students (names) in the selected building: {"staff", "students"}.
func occupants() -> Dictionary:
	var staff := PackedStringArray()
	var students := PackedStringArray()
	for member: Person in _sim.staff:
		if _sim.classroom_of(member) == building_id:
			staff.append("%s (%s)" % [member.name, Ledger.format_money(member.salary)])
	for student: Person in _sim.students:
		if student.goal_building == building_id or _sim.classroom_of(student) == building_id:
			students.append(student.name)
	return {"staff": staff, "students": students}


func _refresh_occupants() -> void:
	var lists := occupants()
	var staff: PackedStringArray = lists["staff"]
	var students: PackedStringArray = lists["students"]
	const STAFF_ROWS := 3
	const STUDENT_ROWS := 7
	var last_row := maxi(0, maxi(staff.size() - STAFF_ROWS, students.size() - STUDENT_ROWS))
	_occupant_scroll = clampi(_occupant_scroll, 0, last_row)
	_screen.set_text("occupants", "\n".join(staff.slice(_occupant_scroll, _occupant_scroll + STAFF_ROWS)))
	_screen.set_text("student_occupants", "\n".join(students.slice(_occupant_scroll, _occupant_scroll + STUDENT_ROWS)))
	_screen.widget("up").disabled = _occupant_scroll == 0
	_screen.widget("down").disabled = _occupant_scroll == last_row


func _refresh_staff() -> void:
	var role := person.type.role
	var background := "backgroundSpecial"
	if role == "Principal":
		background = "backgroundPrincipal"
	elif role in ["Teacher", "Coach"]:
		background = "background"
	for key: String in ["background", "backgroundSpecial", "backgroundPrincipal"]:
		var widget := _screen.widget(key)
		widget.visible = key == background
		widget.selected = _tab == 1
	_screen.widget("cursor").hide()
	_update_tabs(2)
	var overview := _tab == 0
	_screen.set_text("name", person.name if overview else "")
	_screen.set_text("salary", Ledger.format_money(person.salary) if overview else "")
	_screen.set_text("comments", "" if overview else _comment_history())
	_screen.widget("fire").visible = overview
	_screen.widget("pickUp").visible = overview
	var attributes := [person.strictness, person.fun, person.skill]
	for i in attributes.size():
		_set_bar(i, overview and background == "background", attributes[i] / 10.0)


# The five newest remarks, newest first, one per line; blank when there are none (docs/staff_comments.md).
func _comment_history() -> String:
	return "\n".join(_comment_lines())


func _comment_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry: Dictionary in person.history.slice(-5):
		lines.insert(0, _text.lookup(SchoolComments.entry_key(entry)))
	return lines


func _refresh_student() -> void:
	_screen.widget("background").frame = _tab
	_screen.widget("cursor").hide()
	_update_tabs(3)
	_screen.set_text("name", person.name if _tab == 0 else "")
	_screen.set_text("status", status_text() if _tab == 0 else "")
	_screen.widget("command").visible = _tab == 0
	_screen.widget("command").disabled = not _screens.has("commandstudentmenu")
	var stats := [person.academics, person.athletics, person.obedience, person.happiness]
	for i in stats.size():
		_set_bar(i, _tab == 0, stats[i] / 100.0)
	var traits := personality(person)
	for i in traits.size():
		_set_bar(i + stats.size(), _tab == 1, traits[i])


## The selected student's health status as the original words it (Healthy, Sick, Lice...).
func status_text() -> String:
	return _text.lookup(_STATUS_KEYS[person.illness])


## The student commands, in the command menu's order: {"label", "enabled"}. "Goof Off" is never enabled
## (the original lists it too).
func student_commands() -> Array[Dictionary]:
	var enabled := [_sim.health.can_treat(person), false, _sim.has_detention() and person.visit_left <= 0.0, true]
	var list: Array[Dictionary] = []
	for i in _COMMAND_KEYS.size():
		list.append({"label": _text.lookup(_COMMAND_KEYS[i]), "enabled": enabled[i]})
	return list


## Runs student command `index` (see student_commands) on the selected student when it is enabled.
func run_command(index: int) -> void:
	if person == null or _sim == null or index < 0 or not bool(student_commands()[index]["enabled"]):
		return
	match index:
		0: act.call("treat", [person.id])
		2: act.call("detain", [person.id])
		3: act.call("expel", [person.id])


## Everything a modern window shows about the selection, or {} with none:
## "kind" "student": name, status, stats (academics, athletics, obedience, happiness as 0-1), traits (personality
## as 0-1), thought (the student's latest remark), actions (the commands as "cmd0".."cmd3");
## "kind" "staff": name, role, salary, building, stats (strictness, fun, skill as 0-1; empty for staff the
## original shows no bars for), remarks (the five newest, newest first), actions ("pickUp", "fire");
## "kind" "building": name, decoration, condition (0-1), value, seats, staff, students, actions ("move", "sell").
func window_state() -> Dictionary:
	if _sim == null:
		return {}
	if person == null:
		return _building_state() if building_id > 0 else {}
	if person.is_staff:
		var shows_bars := person.type.role in ["Teacher", "Coach"]
		var home := _sim.classroom_of(person)
		var home_def := _sim.session.def_of(home) if home > 0 else null
		return {"kind": "staff", "name": person.name, "role": person.type.type,
				"salary": Ledger.format_money(person.salary),
				"building": _building_name.call(home_def) if home_def != null else "",
				"stats": [person.strictness / 10.0, person.fun / 10.0, person.skill / 10.0] if shows_bars else [],
				"remarks": _comment_lines(),
				"actions": [{"id": "pickUp", "label": "Move", "enabled": true}, {"id": "fire", "label": "Fire", "enabled": true}]}
	var actions: Array[Dictionary] = []
	var commands := student_commands()
	for i in commands.size():
		var command := commands[i]
		actions.append({"id": "cmd%d" % i, "label": command["label"], "enabled": command["enabled"]})
	return {"kind": "student", "name": person.name, "status": status_text(),
			"stats": [person.academics / 100.0, person.athletics / 100.0, person.obedience / 100.0, person.happiness / 100.0],
			"traits": Array(personality(person)), "thought": _thought(), "actions": actions}


func _building_state() -> Dictionary:
	var session := _sim.session
	var definition := session.def_of(building_id)
	if definition == null:
		return {}
	var state := {"kind": "building", "decoration": definition.is_decoration,
			"name": _building_name.call(definition), "value": Ledger.format_money(session.sale_value(building_id)),
			"condition": _sim.grounds.decoration_condition(building_id) if definition.is_decoration \
					else _sim.condition(building_id),
			"actions": [{"id": "move", "label": "Move", "enabled": true}, {"id": "sell", "label": "Sell", "enabled": true}]}
	if not definition.is_decoration:
		var lists := occupants()
		state["seats"] = str(_sim.seats(definition))
		state["subject"] = definition.subject
		state["staff"] = lists["staff"]
		state["students"] = lists["students"]
	return state


# The selected student's latest remark within the last day, as the school's comments word it; "" when none.
func _thought() -> String:
	var category := _sim.banners.comments.latest_remark(person)
	if category < 0 or _sim.banners.texts == null:
		return ""
	return _sim.banners.texts.lookup(SchoolComments.KEYS[category])


static func personality(student: Person) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for slot in [1, 0, 2, 3, 4, 5]:
		values.append(student.traits[slot] / 10.0)
	return values


func _set_bar(index: int, shown: bool, fraction: float) -> void:
	var bar := _screen.widget("graph", index)
	bar.visible = shown
	if shown:
		bar.fill_fraction = fraction


func _update_tabs(count: int) -> void:
	for i in count:
		_screen.widget("tab%d" % (i + 1)).selected = i == _tab


func _refresh_commands() -> void:
	var commands: UiScreen = _screens.get("commandstudentmenu")
	if commands == null or not commands.visible:
		return
	var enabled := student_commands()
	for i in enabled.size():
		commands.widget("selectable", i).visible = enabled[i]["enabled"]
		var disabled := commands.widget("unSelectable", i)
		disabled.visible = not enabled[i]["enabled"]
		disabled.disabled = true


func _on_pressed(widget_name: String, instance: int, screen: UiScreen) -> void:
	if not screen.visible:
		return
	if screen.screen_key == "ingameui/commandstudentmenu":
		if widget_name == "close":
			close_commands()
		elif widget_name == "selectable" and screen.widget(widget_name, instance).visible:
			run_command(instance)
			close_commands()
		return
	match widget_name:
		"tab1", "tab2", "tab3":
			_tab = int(widget_name.right(1)) - 1
			close_commands()
			refresh()
			action_requested.emit("tab")
		"up", "down":
			_occupant_scroll += -1 if widget_name == "up" else 1
			refresh()
		"command":
			var commands: UiScreen = _screens.get("commandstudentmenu")
			if commands != null:
				commands.visible = not commands.visible
				_refresh_commands()
		"close":
			action_requested.emit("close")
		"move", "sell", "fire", "pickUp":
			perform_action(widget_name)
