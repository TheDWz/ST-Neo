# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported hire column and card using the existing staff candidate pool.

signal hire_requested(candidate: Person)
## The hire button was clicked while the office it needs isn't there.
signal hire_refused
signal havoc_requested(kind: String)
signal havoc_fallback_requested(anchor: UiWidget)

## The job buttons in the original's order, each with the staff type it hires (the modern hire window's tabs follow).
const ROLE_BUTTONS := ["teacher_button", "coach_button", "food_button", "maintainance_button", "janitor_button",
		"landscaper_button"]
const ROLES := {
	"teacher_button": "Teacher", "coach_button": "Coach", "food_button": "Food",
	"maintainance_button": "Maintainance", "janitor_button": "Janitor", "landscaper_button": "Landscaper",
}
const _POPUP_KEYS := {
	"teacher_button": "Teachers", "coach_button": "Coaches", "food_button": "Cooks",
	"maintainance_button": "Maintenance", "janitor_button": "Janitors", "landscaper_button": "Landscapers",
	"createStudent_button": "Create Student", "Havok_Button": "Create Havok",
}
const _CARD := ["dialog", "hire", "scroll_left", "scroll_right", "faces", "close", "bar_back", "candidate_nub"]
const _STATS := ["Fun", "Strictness", "Skill"]
const _REFUSAL_KEYS := \
		{"Maintainance": "Build_Maint_Bldgs", "Janitor": "Build_Janit_Bldgs", "Landscaper": "Build_Lands_Bldgs"}

var _screen: UiScreen
var _havoc: UiScreen
var _student: UiScreen
var _student_menu: Node
var _staff: StaffPanel
var _strings: StringTable
var _selected := ""
var _stats_line_spacing := 0


func setup(screen: UiScreen, import_dir: String, staff: StaffPanel) -> void:
	_screen = screen
	_staff = staff
	_strings = StringTable.load_from(import_dir, ["ui/slidedownmenu_popup_text.json", "ui/random_dialog_pupup_text.json"])
	for wname: String in _POPUP_KEYS:
		_screen.widget(wname).popup_text = _strings.lookup(_POPUP_KEYS[wname])
	var label := _screen.text_label("candidate_stats")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.max_lines_visible = 5
	var line_height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	_stats_line_spacing = 19 - roundi(line_height)
	_screen.widget_pressed.connect(_on_pressed)
	_screen.widget("hire").disabled_pressed.connect(_on_hire_disabled_pressed)
	_havoc = _load_submenu(import_dir, "ingameui/havokmenu")
	if _havoc != null:
		_havoc.widget_pressed.connect(_on_havoc_pressed)
		for kind: String in SchoolEvents.KINDS:
			_havoc.widget(kind).popup_text = _strings.lookup("Create " + kind.capitalize())
	_student = _load_submenu(import_dir, "ingameui/spawnstudentmenu")
	if _student != null:
		_student_menu = preload("res://scenes/world/create_student_menu.gd").new()
		_student.add_child(_student_menu)
		_student_menu.setup(_student, import_dir)
		_student_menu.student_created.connect(_select.bind(""))
	_screen.widget("createStudent_button").disabled = _student == null
	set_open(false)


## Passes WorldView._act on to the create-student menu.
func set_act(act: Callable) -> void:
	if _student_menu != null:
		_student_menu.act = act


func set_sim(sim: SchoolSim) -> void:
	set_open(false)
	if _student_menu != null:
		_student_menu.set_sim(sim)
	if _student != null:
		_screen.widget("createStudent_button").disabled = sim == null or sim.people.students().is_empty()


func set_open(open: bool) -> void:
	_screen.visible = open
	if not open:
		_select("")


## Opens the menu and presses its button `wname` (a job, "createStudent_button" or "Havok_Button"), as the player does.
func open_on(wname: String) -> void:
	set_open(true)
	_on_pressed(wname, 0)


## The button whose page is showing ("" for none).
func selected() -> String:
	return _selected


func set_havoc_available(available: bool) -> void:
	if _havoc != null:
		for kind: String in SchoolEvents.KINDS:
			_havoc.widget(kind).disabled = not available


func refresh() -> void:
	if not ROLES.has(_selected):
		return
	var candidate := _staff.current_candidate()
	var has_candidate := candidate != null
	var refusal := _staff.hire_refusal()
	var candidates := _staff.candidates_list()
	var index := candidates.find(candidate)
	var face := _screen.widget("faces")
	face.visible = has_candidate and not candidate.type.face_ids.is_empty()
	if face.visible:
		face.frame = candidate.type.face_ids[index % candidate.type.face_ids.size()]
	var enabled := candidates.size() > 1
	_screen.widget("scroll_left").disabled = not enabled
	_screen.widget("scroll_right").disabled = not enabled
	_screen.widget("hire").disabled = not has_candidate or not refusal.is_empty()
	var travel := _screen.widget("bar_back").size.x - _screen.widget("candidate_nub").size.x
	_screen.offset_widget("candidate_nub", Vector2(travel * maxi(index, 0) / maxi(candidates.size() - 1, 1), 0))
	var stats := PackedStringArray()
	_screen.text_label("candidate_stats").add_theme_constant_override(
		"line_spacing", _stats_line_spacing if refusal.is_empty() else 0)
	if not refusal.is_empty():
		var role: String = ROLES[_selected]
		stats.append(_strings.lookup(String(_REFUSAL_KEYS.get(role, "")), refusal))
	elif has_candidate:
		var show_stats := shows_stats(candidate.type.role)
		var values := [candidate.fun, candidate.strictness, candidate.skill]
		for i in _STATS.size():
			if show_stats:
				stats.append(_strings.lookup(_STATS[i] + ": %i").replace("%i", "%d") % values[i])
			else:
				stats.append(_strings.lookup(_STATS[i] + ": -"))
		stats.append("%s %s" % [_strings.lookup("Salary:"), Ledger.format_money(candidate.salary)])
	_screen.set_text("candidate_stats", "\n".join(stats))


## Whether the candidates of staff type `staff_type` show their Fun, Strictness and Skill (the others show "-").
static func shows_stats(staff_type: String) -> bool:
	return staff_type in ["Teacher", "Coach"]


func _load_submenu(import_dir: String, key: String) -> UiScreen:
	if not FileAccess.file_exists(import_dir.path_join("ui").path_join(key).path_join("layout.json")):
		return null
	var submenu := UiScreen.load_screen(import_dir, key)
	if submenu != null:
		_screen.add_child(submenu)
		submenu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		submenu.hide()
	return submenu


func _select(wname: String) -> void:
	_selected = wname
	for button: String in _POPUP_KEYS:
		_screen.widget(button).selected = button == wname
	var show_card := ROLES.has(wname)
	for element in _CARD:
		_screen.widget(element).visible = show_card
	_screen.set_text("candidate_stats", "")
	if _havoc != null:
		_havoc.visible = wname == "Havok_Button"
	if _student != null:
		_student_menu.set_open(wname == "createStudent_button")
	if show_card:
		_staff.select_staff_type(ROLES[wname])
		refresh()


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	if _POPUP_KEYS.has(wname):
		if _screen.widget(wname).disabled:
			return
		if wname == "Havok_Button" and _havoc == null:
			_select("")
			havoc_fallback_requested.emit(_screen.widget(wname))
		else:
			_select("" if wname == _selected else wname)
		return
	if not ROLES.has(_selected):
		return
	match wname:
		"close":
			_select("")
		"scroll_left":
			_staff.prev_candidate()
			refresh()
		"scroll_right":
			_staff.next_candidate()
			refresh()
		"hire":
			if not _screen.widget("hire").disabled:
				hire_requested.emit(_staff.current_candidate())


func _on_hire_disabled_pressed() -> void:
	if ROLES.has(_selected) and not _staff.hire_refusal().is_empty():
		hire_refused.emit()


func _on_havoc_pressed(kind: String, _instance: int) -> void:
	if _havoc.visible and kind in SchoolEvents.KINDS and not _havoc.widget(kind).disabled:
		havoc_requested.emit(kind)
