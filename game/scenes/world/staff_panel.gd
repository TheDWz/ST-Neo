class_name StaffPanel
extends PanelContainer
## Staff hiring and management panel: pick a staff type, browse five rolled candidates
## (Fun, Strictness, Skill, Salary/day), start drop-to-hire, or fire currently hired staff.

signal hire_requested(candidate: Person)
signal fire_requested(member: Person)

const CANDIDATE_COUNT := 5
const _STAFF_NAMES_FILE := "ui/staff_names_text.json"
## Building named in the original's refusal message, by staff type.
const _OFFICE_BUILDING_NAMES := {
	"Maintainance": "Maintenance",
	"Janitor": "Janitor",
	"Landscaper": "Landscaping",
}

## The dice candidates are rolled with (WorldView: its multiplayer player's own while a game is shared); null for the
## school's.
var dice := Callable()
var _ui_built := false
var _type_select: OptionButton = null
var _candidate_title: Label = null
var _fun_label: Label = null
var _strictness_label: Label = null
var _skill_label: Label = null
var _salary_label: Label = null
var _office_message: Label = null
var _office_slots_label: Label = null
var _prev_button: Button = null
var _next_button: Button = null
var _hire_button: Button = null
var _hired_list: ItemList = null
var _fire_button: Button = null

var _sim: SchoolSim = null
var _import_dir := ""
var _surnames := PackedStringArray()
var _staff_types := PackedStringArray()
var _current_type := ""
var _candidates: Array[Person] = []
var _candidate_index := 0
var _hired_people: Array[Person] = []


func _ready() -> void:
	_ensure_ui()


## Populates staff types from `sim.people`, rolls initial candidates, and lists hired staff.
func setup(import_dir: String, sim: SchoolSim) -> void:
	_ensure_ui()
	if import_dir != _import_dir:
		_import_dir = import_dir
		_surnames = _load_surnames(_import_dir)
	_disconnect_sim()
	_sim = sim
	_connect_sim()
	_rebuild_staff_types()
	refresh_hired()


## Clears all candidates, types, and hired staff entries.
func clear() -> void:
	_ensure_ui()
	_disconnect_sim()
	_sim = null
	_staff_types = PackedStringArray()
	_current_type = ""
	_candidates.clear()
	_candidate_index = 0
	_hired_people.clear()
	_type_select.clear()
	_hired_list.clear()
	_update_candidate_card()
	_fire_button.disabled = true


## Selects a staff type (e.g. "Teacher") and rolls fresh candidates from `sim.candidates()`.
func select_staff_type(staff_type: String) -> bool:
	_ensure_ui()
	var key := staff_type.strip_edges().to_lower()
	for i in _staff_types.size():
		if _staff_types[i].to_lower() == key:
			_type_select.select(i)
			_roll_candidates(_staff_types[i])
			return true
	return false


## Advances to the next candidate in the current pool (wrapping around).
func next_candidate() -> void:
	_ensure_ui()
	if _candidates.is_empty():
		return
	_candidate_index = (_candidate_index + 1) % _candidates.size()
	_update_candidate_card()


## Moves to the previous candidate in the current pool (wrapping around).
func prev_candidate() -> void:
	_ensure_ui()
	if _candidates.is_empty():
		return
	_candidate_index = (_candidate_index - 1 + _candidates.size()) % _candidates.size()
	_update_candidate_card()


## Returns the currently shown hire candidate, or null if none.
func current_candidate() -> Person:
	if _candidate_index >= 0 and _candidate_index < _candidates.size():
		return _candidates[_candidate_index]
	return null


## Returns a copy of the current rolled candidate pool.
func candidates_list() -> Array[Person]:
	return _candidates.duplicate()


## Shows candidate `index` of the rolled pool (the modern hire window's rows pick one).
func select_candidate(index: int) -> void:
	_ensure_ui()
	if index >= 0 and index < _candidates.size():
		_candidate_index = index
		_update_candidate_card()


## The staff type of the rolled pool ("Teacher", ...), or "" before one is selected.
func current_type() -> String:
	return _current_type


## `candidate` from the displayed pool was hired (the school hires a copy): a new one takes its slot, so it can't be
## hired twice.
func take_candidate(candidate: Person) -> void:
	var i := _candidates.find(candidate)
	if i < 0 or _sim == null:
		return
	var replacement := _sim.candidates(_current_type, 1, _dice())
	if not replacement.is_empty():
		_assign_candidate_name(replacement[0], i)
		_candidates[i] = replacement[0]
	_update_candidate_card()


## Refreshes the hired staff list from `sim.staff`.
func refresh_hired() -> void:
	_ensure_ui()
	var prev_selected := selected_hired()
	_hired_list.clear()
	_hired_people.clear()
	if _sim == null:
		_fire_button.disabled = true
		return
	_update_candidate_card()

	var reselect := -1
	for m: Person in _sim.staff:
		_hired_people.append(m)
		var role := _display_staff_type(m.type.type if m.type != null else "Staff")
		var label_name := m.name if not m.name.is_empty() else role
		var text := "%s (%s) - $%d/d" % [label_name, role, m.salary]
		var idx := _hired_list.add_item(text)
		if m == prev_selected:
			reselect = idx
	if reselect >= 0:
		_hired_list.select(reselect)
	_fire_button.disabled = selected_hired() == null


## Returns the currently selected hired staff member, or null.
func selected_hired() -> Person:
	_ensure_ui()
	var sel := _hired_list.get_selected_items()
	if sel.is_empty():
		return null
	var idx := sel[0]
	return _hired_people[idx] if idx >= 0 and idx < _hired_people.size() else null


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	visibility_changed.connect(_on_visibility_changed)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "Root"
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var hire_title := Label.new()
	hire_title.name = "HireTitle"
	hire_title.text = "Hire Staff"
	vbox.add_child(hire_title)

	_type_select = OptionButton.new()
	_type_select.name = "StaffTypeSelect"
	_type_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_select.item_selected.connect(_on_type_selected)
	vbox.add_child(_type_select)

	var card := PanelContainer.new()
	card.name = "CandidateCard"
	vbox.add_child(card)

	var card_margin := MarginContainer.new()
	card_margin.name = "CardMargin"
	card_margin.add_theme_constant_override("margin_left", 6)
	card_margin.add_theme_constant_override("margin_top", 6)
	card_margin.add_theme_constant_override("margin_right", 6)
	card_margin.add_theme_constant_override("margin_bottom", 6)
	card.add_child(card_margin)

	var card_box := VBoxContainer.new()
	card_box.name = "CardRows"
	card_box.add_theme_constant_override("separation", 3)
	card_margin.add_child(card_box)

	_candidate_title = Label.new()
	_candidate_title.name = "CandidateTitle"
	_candidate_title.text = "No candidates"
	card_box.add_child(_candidate_title)

	_fun_label = Label.new()
	_fun_label.name = "FunLabel"
	card_box.add_child(_fun_label)

	_strictness_label = Label.new()
	_strictness_label.name = "StrictnessLabel"
	card_box.add_child(_strictness_label)

	_skill_label = Label.new()
	_skill_label.name = "SkillLabel"
	card_box.add_child(_skill_label)

	_salary_label = Label.new()
	_salary_label.name = "SalaryLabel"
	card_box.add_child(_salary_label)

	_office_message = Label.new()
	_office_message.name = "OfficeMessageLabel"
	_office_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_office_message.visible = false
	card_box.add_child(_office_message)

	_office_slots_label = Label.new()
	_office_slots_label.name = "OfficeSlotsLabel"
	_office_slots_label.visible = false
	card_box.add_child(_office_slots_label)

	var nav_row := HBoxContainer.new()
	nav_row.name = "NavRow"
	nav_row.add_theme_constant_override("separation", 4)
	card_box.add_child(nav_row)

	_prev_button = Button.new()
	_prev_button.name = "PrevButton"
	_prev_button.text = "< Prev"
	_prev_button.pressed.connect(prev_candidate)
	nav_row.add_child(_prev_button)

	_next_button = Button.new()
	_next_button.name = "NextButton"
	_next_button.text = "Next >"
	_next_button.pressed.connect(next_candidate)
	nav_row.add_child(_next_button)

	_hire_button = Button.new()
	_hire_button.name = "HireButton"
	_hire_button.text = "Hire"
	_hire_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hire_button.pressed.connect(_on_hire_pressed)
	nav_row.add_child(_hire_button)

	vbox.add_child(HSeparator.new())

	var hired_title := Label.new()
	hired_title.name = "HiredTitle"
	hired_title.text = "Hired Staff"
	vbox.add_child(hired_title)

	_hired_list = ItemList.new()
	_hired_list.name = "HiredList"
	_hired_list.custom_minimum_size = Vector2(0, 120)
	_hired_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hired_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hired_list.item_selected.connect(_on_hired_selected)
	vbox.add_child(_hired_list)

	_fire_button = Button.new()
	_fire_button.name = "FireButton"
	_fire_button.text = "Fire Selected"
	_fire_button.disabled = true
	_fire_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fire_button.pressed.connect(_on_fire_pressed)
	vbox.add_child(_fire_button)


func _rebuild_staff_types() -> void:
	_type_select.clear()
	_staff_types = PackedStringArray()
	_current_type = ""
	_candidates.clear()
	_candidate_index = 0
	if _sim == null or _sim.people == null:
		_update_candidate_card()
		return
	var seen := {}
	for pt: PersonType in _sim.people.staff():
		if pt.type.is_empty():
			continue
		var key := pt.type.to_lower()
		if seen.has(key):
			continue
		seen[key] = true
		var idx := _staff_types.size()
		_staff_types.append(pt.type)
		_type_select.add_item(_display_staff_type(pt.type), idx)
	if not _staff_types.is_empty():
		var default_idx := 0
		for i in _staff_types.size():
			if _staff_types[i].to_lower() == "teacher":
				default_idx = i
				break
		_type_select.select(default_idx)
		_roll_candidates(_staff_types[default_idx])
	else:
		_update_candidate_card()


func _dice() -> RandomNumberGenerator:
	return dice.call() if dice.is_valid() else null


func _roll_candidates(staff_type: String) -> void:
	_current_type = staff_type
	_candidates.clear()
	_candidate_index = 0
	if _sim != null and not staff_type.is_empty():
		_candidates = _sim.candidates(staff_type, CANDIDATE_COUNT, _dice())
		for i in _candidates.size():
			_assign_candidate_name(_candidates[i], i)
	_update_candidate_card()


func _assign_candidate_name(p: Person, slot_index: int) -> void:
	if p == null or not p.name.is_empty():
		return
	var role := _display_staff_type(p.type.type if p.type != null else _current_type)
	if not _surnames.is_empty() and _sim != null:
		var r: RandomNumberGenerator = _dice() if _dice() != null else _sim.rng
		var surname := _surnames[r.randi_range(0, _surnames.size() - 1)]
		var title := "Ms." if (p.type != null and p.type.gender.to_lower() == "female") else "Mr."
		p.name = "%s %s" % [title, surname]
	else:
		p.name = "%s #%d" % [role, slot_index + 1]


func _update_candidate_card() -> void:
	var c := current_candidate()
	var has_cand := c != null
	_prev_button.disabled = _candidates.size() <= 1
	_next_button.disabled = _candidates.size() <= 1
	var slots := _office_slots()
	var no_office := _needs_office() and slots <= 0
	_hire_button.disabled = not has_cand or no_office
	_office_message.visible = no_office
	_office_slots_label.visible = _needs_office() and slots > 0
	if no_office:
		_office_message.text = _office_refusal()
	else:
		_office_message.text = ""
	_office_slots_label.text = "Office slots free: %d" % slots if _office_slots_label.visible else ""
	if not has_cand:
		_candidate_title.text = "No candidates"
		_fun_label.text = "Fun: -"
		_strictness_label.text = "Strictness: -"
		_skill_label.text = "Skill: -"
		_salary_label.text = "Salary: -"
		_fun_label.visible = true
		_strictness_label.visible = true
		_skill_label.visible = true
		_salary_label.visible = true
		_office_message.visible = false
		_office_slots_label.visible = false
		return
	var label_name := c.name if not c.name.is_empty() else _display_staff_type(_current_type)
	_candidate_title.text = "%s (%d/%d)" % [label_name, _candidate_index + 1, _candidates.size()]
	if _shows_stats():
		_fun_label.text = "Fun: %d / 10" % c.fun
		_strictness_label.text = "Strictness: %d / 10" % c.strictness
		_skill_label.text = "Skill: %d / 10" % c.skill
	else:
		_fun_label.text = "Fun: -"
		_strictness_label.text = "Strictness: -"
		_skill_label.text = "Skill: -"
	_salary_label.text = "Salary: $%d / day" % c.salary
	_fun_label.visible = not no_office
	_strictness_label.visible = not no_office
	_skill_label.visible = not no_office
	_salary_label.visible = not no_office


## The office requirement for the current candidate, or empty when hiring is allowed.
func hire_refusal() -> String:
	return _office_refusal() if _needs_office() and _office_slots() <= 0 else ""


## Free office slots for the selected type; 0 when the type needs no office.
func _office_slots() -> int:
	if not _needs_office():
		return 0
	return _sim.office_slots(_current_role()) if _sim != null else 0


## The job the selected type does (a mod's new type does one of the original's: StaffRoles).
func _current_role() -> String:
	if _sim != null and _sim.people != null:
		var types := _sim.people.staff_of_type(_current_type)
		if not types.is_empty():
			return types[0].role
	return _current_type


## True when the selected type hires into an office building.
func _needs_office() -> bool:
	return SchoolSim.OFFICE_OF.has(_current_role())


## True for the staff types whose Fun, Strictness and Skill the original rolls.
func _shows_stats() -> bool:
	var key := _current_role().to_lower()
	return key == "teacher" or key == "coach"


func _office_refusal() -> String:
	var building := String(_OFFICE_BUILDING_NAMES.get(_current_role(),
			_display_staff_type(_current_type)))
	return "You must build more %s buildings in order to hire more staff." % building


func _connect_sim() -> void:
	if _sim == null:
		return
	if not _sim.hired.is_connected(_on_staff_changed):
		_sim.hired.connect(_on_staff_changed)
	if not _sim.fired.is_connected(_on_staff_changed):
		_sim.fired.connect(_on_staff_changed)
	var session := _sim.session
	if session != null:
		if not session.placed.is_connected(_on_buildings_changed):
			session.placed.connect(_on_buildings_changed)
		if not session.removed.is_connected(_on_buildings_removed):
			session.removed.connect(_on_buildings_removed)


func _disconnect_sim() -> void:
	if _sim == null or not is_instance_valid(_sim):
		return
	if _sim.hired.is_connected(_on_staff_changed):
		_sim.hired.disconnect(_on_staff_changed)
	if _sim.fired.is_connected(_on_staff_changed):
		_sim.fired.disconnect(_on_staff_changed)
	var session := _sim.session
	if is_instance_valid(session):
		if session.placed.is_connected(_on_buildings_changed):
			session.placed.disconnect(_on_buildings_changed)
		if session.removed.is_connected(_on_buildings_removed):
			session.removed.disconnect(_on_buildings_removed)


func _on_visibility_changed() -> void:
	if visible:
		_update_candidate_card()


func _on_staff_changed(_member: Person) -> void:
	if visible:
		_update_candidate_card()


func _on_buildings_changed(_id: int) -> void:
	if visible:
		_update_candidate_card()


func _on_buildings_removed(_id: int, _refund: int) -> void:
	if visible:
		_update_candidate_card()


func _on_type_selected(index: int) -> void:
	if index < 0 or index >= _staff_types.size():
		return
	_roll_candidates(_staff_types[index])


func _on_hire_pressed() -> void:
	var c := current_candidate()
	if c != null:
		hire_requested.emit(c)


func _on_hired_selected(_index: int) -> void:
	_fire_button.disabled = selected_hired() == null


func _on_fire_pressed() -> void:
	var member := selected_hired()
	if member != null:
		fire_requested.emit(member)


static func _display_staff_type(raw_type: String) -> String:
	if raw_type.to_lower() == "maintainance":
		return "Maintenance"
	return raw_type.capitalize()


static func _load_surnames(root: String) -> PackedStringArray:
	var out := PackedStringArray()
	if root.is_empty():
		return out
	var full := root.path_join(_STAFF_NAMES_FILE)
	if not FileAccess.file_exists(full):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
	if not parsed is Dictionary:
		return out
	var table: Variant = (parsed as Dictionary).get("strings")
	if not table is Dictionary:
		return out
	for key: Variant in table as Dictionary:
		var val := String((table as Dictionary)[key]).strip_edges()
		if val.is_empty() or val.ends_with(".") or val.contains(" "):
			continue
		out.append(val)
	return out
