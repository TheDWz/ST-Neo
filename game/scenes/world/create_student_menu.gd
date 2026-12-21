# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the two imported Create Student pages.

signal student_created

# Body types follow the order of ten-frame groups in the imported portrait record.
const _BODY_TYPES := [
	"MaleNormal", "FemaleNormal", "Jock1", "MaleNerd", "FemaleNerd",
	"Cheerleader1", "Rocker1", "Snob1", "Bully1",
]
const _APPEARANCES := 5
const _MODEL_PAGE := ["faces", "BlueArrowLeft", "BlueArrowRight", "OrangeArrowLeft", "OrangeArrowRight", "Next"]
const _TRAIT_WIDGETS := ["IQ", "Athletics", "Friendly", "Looks", "Rowdy", "Clumsy"]

## Does a player action (WorldView._act); unset, the student is made here.
var act := Callable()
var _screen: UiScreen
var _sim: SchoolSim
var _default_name := ""
var _student_name := ""
var _body := 0
var _appearance := 0
var _traits := PackedInt32Array()
var _personality := false
var _editing_name := false


func setup(screen: UiScreen, import_dir: String) -> void:
	_screen = screen
	_screen.widget_pressed.connect(_on_pressed)
	var texts := StringTable.load_from(import_dir, ["ui/random_dialog_pupup_text.json"])
	_default_name = texts.lookup("New Student")


func set_sim(sim: SchoolSim) -> void:
	_sim = sim


func set_open(open: bool) -> void:
	_screen.visible = open
	_editing_name = false
	if not open:
		return
	_student_name = _default_name
	_body = 0
	for i in _BODY_TYPES.size():
		if _sim.people.get_type(_BODY_TYPES[i]) != null:
			_body = i
			break
	_appearance = 0
	_traits = PackedInt32Array([5, 5, 5, 5, 5, 5])
	_show_page(false)


func _show_page(personality: bool) -> void:
	_personality = personality
	_editing_name = false
	_screen.widget("Background").selected = personality
	for wname in _MODEL_PAGE:
		_screen.widget(wname).visible = not personality
	for i in _TRAIT_WIDGETS.size():
		var trait_name := String(_TRAIT_WIDGETS[i])
		_screen.widget(trait_name + "Plus").visible = personality
		_screen.widget(trait_name + "Minus").visible = personality
		var fill := _screen.widget(trait_name + "Fill")
		fill.visible = personality
		_update_trait(i)
	_screen.widget("Create_Button").visible = personality
	_screen.widget("Cursor").hide()
	_screen.set_text("student_name", "" if personality else _student_name)
	_update_portrait()


func _update_portrait() -> void:
	_screen.widget("faces").frame = (_body * _APPEARANCES + _appearance) * 2


func _update_trait(index: int) -> void:
	var trait_name := String(_TRAIT_WIDGETS[index])
	var value := _traits[index]
	_screen.widget(trait_name + "Fill").fill_fraction = value / 10.0
	_screen.widget(trait_name + "Plus").disabled = value >= 10
	_screen.widget(trait_name + "Minus").disabled = value <= 0


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible or _sim == null:
		return
	match wname:
		"BlueArrowLeft", "BlueArrowRight":
			var direction := 1 if wname.ends_with("Right") else -1
			for i in _BODY_TYPES.size():
				_body = posmod(_body + direction, _BODY_TYPES.size())
				if _sim.people.get_type(_BODY_TYPES[_body]) != null:
					break
			_appearance = 0
		"OrangeArrowLeft", "OrangeArrowRight":
			_appearance = posmod(_appearance + (1 if wname.ends_with("Right") else -1), _APPEARANCES)
		"Next":
			_show_page(true)
		"Create_Button":
			var body := _sim.people.get_type(_BODY_TYPES[_body])
			if body != null:
				var student_name := _student_name.strip_edges()
				var made := _default_name if student_name.is_empty() else student_name
				if act.is_valid():
					act.call("create_student", [body.id, made, Array(_traits), _appearance])
				else:
					_sim.create_student(body, made, _traits, _appearance)
				student_created.emit()
		_:
			if not _personality:
				return
			var plus := wname.ends_with("Plus")
			var trait_name := wname.trim_suffix("Plus").trim_suffix("Minus")
			var index := _TRAIT_WIDGETS.find(trait_name)
			if index >= 0:
				_traits[index] = clampi(_traits[index] + (1 if plus else -1), 0, 10)
				_update_trait(index)
	_update_portrait()


func _input(event: InputEvent) -> void:
	if not _screen.is_visible_in_tree() or _personality:
		return
	var label := _screen.text_label("student_name")
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		_editing_name = Rect2(Vector2.ZERO, label.size).has_point(label.get_local_mouse_position())
		_update_name()
		return
	var key := event as InputEventKey
	if not _editing_name or key == null or not key.pressed:
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			_editing_name = false
		KEY_BACKSPACE:
			_student_name = _student_name.left(-1)
		_:
			if key.unicode >= 32 and key.unicode != 127 and not key.ctrl_pressed and not key.alt_pressed:
				var next := _student_name + String.chr(key.unicode)
				if _name_width(label, next) < label.size.x - 4:
					_student_name = next
			else:
				return
	_update_name()
	get_viewport().set_input_as_handled()


func _update_name() -> void:
	_screen.set_text("student_name", _student_name)
	_screen.widget("Cursor").visible = _editing_name
	var label := _screen.text_label("student_name")
	var cursor := _screen.widget("Cursor")
	var label_origin := label.position / label.scale
	_screen.offset_widget("Cursor", label_origin + Vector2(_name_width(label, _student_name), 2) - cursor.canvas_origin)


static func _name_width(label: Label, value: String) -> float:
	return label.get_theme_font("font").get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, label.get_theme_font_size("font_size")).x
