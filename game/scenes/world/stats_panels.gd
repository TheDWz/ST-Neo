# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The selected building or person's imported notebook and student command popup.

signal action_requested(action: String)

const _SCREENS := ["buildingstats", "decorationstats", "staffstats", "studentstats", "commandstudentmenu"]
const _COMMAND_KEYS := ["Send to nurse", "Goof Off", "Send to detention", "Expell"]
const _STATUS_KEYS := ["Healthy", "Injured", "Sick", "Lice", "Food Poison"]

var person: Person
var building_id := 0
var _sim: SchoolSim
var _screens: Dictionary = {}
var _screen: UiScreen
var _text: StringTable
var _building_name: Callable
var _tab := 0
var _occupant_scroll := 0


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


func dispose() -> void:
	for screen: UiScreen in _screens.values():
		screen.free()
	free()


func set_sim(sim: SchoolSim) -> void:
	clear()
	_sim = sim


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
	_screen.show()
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


func _refresh_occupants() -> void:
	var staff := PackedStringArray()
	var students := PackedStringArray()
	for member: Person in _sim.staff:
		if _sim.classroom_of(member) == building_id:
			staff.append("%s (%s)" % [member.name, Ledger.format_money(member.salary)])
	for student: Person in _sim.students:
		if student.goal_building == building_id or _sim.classroom_of(student) == building_id:
			students.append(student.name)
	const STAFF_ROWS := 3
	const STUDENT_ROWS := 7
	var last_row := maxi(0, maxi(staff.size() - STAFF_ROWS, students.size() - STUDENT_ROWS))
	_occupant_scroll = clampi(_occupant_scroll, 0, last_row)
	_screen.set_text("occupants", "\n".join(staff.slice(_occupant_scroll, _occupant_scroll + STAFF_ROWS)))
	_screen.set_text("student_occupants", "\n".join(students.slice(_occupant_scroll, _occupant_scroll + STUDENT_ROWS)))
	_screen.widget("up").disabled = _occupant_scroll == 0
	_screen.widget("down").disabled = _occupant_scroll == last_row


func _refresh_staff() -> void:
	var role := person.type.type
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
	var lines := PackedStringArray()
	for entry: Dictionary in person.history.slice(-5):
		lines.insert(0, _text.lookup(SchoolComments.entry_key(entry)))
	return "\n".join(lines)


func _refresh_student() -> void:
	_screen.widget("background").frame = _tab
	_screen.widget("cursor").hide()
	_update_tabs(3)
	_screen.set_text("name", person.name if _tab == 0 else "")
	_screen.set_text("status", _text.lookup(_STATUS_KEYS[person.illness]) if _tab == 0 else "")
	_screen.widget("command").visible = _tab == 0
	_screen.widget("command").disabled = not _screens.has("commandstudentmenu")
	var stats := [person.academics, person.athletics, person.obedience, person.happiness]
	for i in stats.size():
		_set_bar(i, _tab == 0, stats[i] / 100.0)
	var traits := personality(person)
	for i in traits.size():
		_set_bar(i + stats.size(), _tab == 1, traits[i])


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
	var enabled := [_sim.health.can_treat(person), false, _sim.has_detention(), true]
	for i in enabled.size():
		commands.widget("selectable", i).visible = enabled[i]
		var disabled := commands.widget("unSelectable", i)
		disabled.visible = not enabled[i]
		disabled.disabled = true


func _on_pressed(widget_name: String, instance: int, screen: UiScreen) -> void:
	if not screen.visible:
		return
	if screen.screen_key == "ingameui/commandstudentmenu":
		if widget_name == "close":
			close_commands()
		elif widget_name == "selectable" and screen.widget(widget_name, instance).visible:
			match instance:
				0: _sim.health.treat(person)
				2: _sim.detain(person)
				3: _sim.expel(person)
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
