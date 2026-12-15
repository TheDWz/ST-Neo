# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported structure column, slideout, size choices, and build card.

signal build_requested(def_id: String)

const _GROUPS := ["academic", "administration", "athletic", "entertainment", "food", "restrooms"]
const _GROUP_BUTTONS := \
		["academic_button", "admin_button", "athletic_button", "fun_button", "food_button", "toilet_button"]
const _GROUP_TIPS := ["Academic", "Administrative", "Athletic", "Entertainment", "Food", "Restrooms"]
const _SIZES := ["portable", "standard", "deluxe"]
const _SIZE_BUTTONS := ["build_small", "build_med", "build_large"]
const _LOCKED_SIZE := "locked_size"
const _LOCKED_ICON := "locked_icon"
const _DROP_FRAMES := ["dropbutton_top", "dropbutton", "dropbutton_bottom"]
const _CARD_TEXT := ["card_title", "card_description", "card_cost"]
# Section IDs and dialog art names differ for these buildings. Academic buildings use the
# category plus a size suffix, as do the detention, nurse, and janitor offices.
const _CARD_ART := {
	"Admin_Landscape": "Landscaper",
	"Maintenance_Small": "Maintenance_Small", "Maintenance_Medium": "Maintainence",
	"TeachersLounge_Medium": "Teachers_Lounge_Small", "TeachersLounge_Large": "Teachers_Lounge",
	"Generic_Gym": "Gym", "Generic_field": "Field", "TennisCourtSmall": "Tennis_Small",
	"TennisCourtLarge": "Tennis_Large", "Basketball_Gym": "Basketball", "Baseball_field": "Baseball",
	"Football_field": "Football", "Arcade": "Arcade", "RollerCoaster": "RollerCoaster",
	"HalfPipe": "SkatePark_Large", "HalfPipesmall": "SkatePark_Small", "MiniGolf": "MiniGolf", "GoCarts": "GoCart",
	"BurgerJoint": "BurgerJoint", "CandyMachineA": "CandyA", "CandyMachineB": "CandyB", "Classic": "Cafe",
	"Pizzeria": "Pizza", "SodaMachineA": "SodaA", "SodaMachineB": "SodaB",
	"LargeBathroom": "Bathroom_Large", "MediumBathroom": "Bathroom_Small", "Port_o_potty": "Bathroom_Portable",
}
const _CARD_FAMILIES := {
	"Acad_Social": "SocialStudies", "Admin_Detention": "Detention", "Admin_Nurse": "Nurse", "Admin_Janitor": "Janitor",
}

var _screen: UiScreen
var _strings: StringTable
var _session: BuildSession
var _group := -1
var _icon := ""
var _def: BuildingDef
var _picture: UiWidget
var _pinned := false
var _icons: Dictionary[String, Array] = {}
var _choices: Dictionary[UiWidget, BuildingDef] = {}
var _locked_icons: Dictionary[UiWidget, String] = {}


func setup(screen: UiScreen, import_dir: String) -> void:
	_screen = screen
	_strings = StringTable.load_from(import_dir, [
		"ui/slidedownmenu_popup_text.json", "ui/building_popup_text.json",
		"ui/building_friendly_name_text.json", "ui/building_description_text.json", "ui/random_text.json",
	])
	for wname: String in _screen.widget_names():
		var w := _screen.widget(wname)
		w.visible = wname in _GROUP_BUTTONS or wname == "tabup"
		if wname.get_slice("_", 0) in ["Acad", "Admin", "Athletic", "Fun", "Food", "Rest"]:
			w.popup_text = _strings.lookup(wname)
			w.mouse_entered.connect(_choose_icon.bind(wname, false))
	for i in _GROUP_BUTTONS.size():
		_screen.widget(_GROUP_BUTTONS[i]).popup_text = _strings.lookup(_GROUP_TIPS[i])
	for wname: String in _SIZE_BUTTONS + [_LOCKED_SIZE, _LOCKED_ICON]:
		var i := 0
		var w := _screen.widget(wname, i)
		while w != null:
			w.hide()
			if wname == _LOCKED_ICON:
				w.mouse_entered.connect(_preview_locked_icon.bind(w))
			else:
				w.mouse_entered.connect(_preview_size.bind(w))
			i += 1
			w = _screen.widget(wname, i)
	for i in _GROUP_BUTTONS.size():
		_screen.widget("slidetab", i).hide()
	var desc := _screen.text_label("card_description")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	desc.max_lines_visible = 8
	_screen.text_label("card_title").text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_screen.widget_pressed.connect(_on_pressed)


func set_session(session: BuildSession) -> void:
	set_open(false)
	_session = session


func set_open(open: bool) -> void:
	_screen.visible = open
	if not open:
		_show_group(-1)


## Closes the open icon's size choices and card (a pad's B); false when none is open.
func close_dropdown() -> bool:
	if _icon.is_empty():
		return false
	_clear_choices()
	return true


func refresh() -> void:
	if _group < 0:
		return
	_update_locked_icons()
	if _icon.is_empty():
		return
	var defs := _icons[_icon]
	if defs.size() > 1:
		_clear_sizes()
		_show_sizes(_screen.widget(_icon), defs)
	if _def != null:
		var pinned := _pinned
		_show_card(_def)
		_pinned = pinned


func _on_pressed(wname: String, instance: int) -> void:
	if not _screen.visible or _session == null:
		return
	var group := _GROUP_BUTTONS.find(wname)
	if group >= 0:
		_show_group(-1 if group == _group else group)
	elif _icons.has(wname):
		_choose_icon(wname, true)
	elif wname == _LOCKED_ICON:
		var icon: String = _locked_icons.get(_screen.widget(wname, instance), "")
		_choose_icon(icon, true)
	elif wname in _SIZE_BUTTONS or wname == _LOCKED_SIZE:
		var def: BuildingDef = _choices.get(_screen.widget(wname, instance))
		if def != null:
			_show_card(def)
			_pinned = true
	elif wname == "close":
		_clear_choices()
	elif wname == "build_button" and _def != null and _screen.widget("build_button").visible:
		build_requested.emit(_def.id)


func _show_group(group: int) -> void:
	_clear_choices()
	for wname: String in _icons:
		_screen.widget(wname).hide()
	for w: UiWidget in _locked_icons:
		w.hide()
	_locked_icons.clear()
	_icons.clear()
	for i in _GROUP_BUTTONS.size():
		_screen.widget(_GROUP_BUTTONS[i]).selected = i == group
		_screen.widget("slidetab", i).visible = i == group
	var caddy_index := 0
	while _screen.widget("slidebutton", caddy_index) != null:
		_screen.widget("slidebutton", caddy_index).hide()
		caddy_index += 1
	_group = group
	if group < 0:
		return
	for def in _session.catalog.in_group(_GROUPS[group]):
		if _screen.widget(def.icon) != null:
			if not _icons.has(def.icon):
				_icons[def.icon] = []
			_icons[def.icon].append(def)
	var caddy := _screen.widget("slidebutton")
	var row_y := _screen.widget(_GROUP_BUTTONS[group]).canvas_origin.y
	for i in _icons.size():
		_screen.offset_widget("slidebutton", Vector2(0, row_y - caddy.canvas_origin.y), i)
		_screen.widget("slidebutton", i).show()
	_update_locked_icons()


func _update_locked_icons() -> void:
	var i := 0
	for w: UiWidget in _locked_icons:
		w.hide()
	_locked_icons.clear()
	for wname: String in _icons:
		var icon := _screen.widget(wname)
		var defs := _icons[wname]
		var locked := defs.size() == 1 and not _missing_prerequisites(defs[0]).is_empty()
		icon.visible = not locked
		if locked:
			var lock := _screen.widget(_LOCKED_ICON, i)
			_locked_icons[lock] = wname
			_screen.offset_widget(_LOCKED_ICON, icon.canvas_origin - lock.canvas_origin, i)
			lock.popup_text = icon.popup_text
			lock.show()
			_screen.move_child(lock, -1)
			i += 1


func _preview_locked_icon(w: UiWidget) -> void:
	if _locked_icons.has(w):
		_choose_icon(_locked_icons[w], false)


func _clear_choices() -> void:
	_hide_card()
	if not _icon.is_empty():
		_screen.widget(_icon).selected = false
	_icon = ""
	_clear_sizes()


func _clear_sizes() -> void:
	for w: UiWidget in _choices:
		w.hide()
		w.selected = false
	_choices.clear()
	for border: String in _DROP_FRAMES:
		_screen.widget(border).hide()


func _choose_icon(wname: String, clicked: bool) -> void:
	if not _icons.has(wname) or (_pinned and not clicked):
		return
	if _icon == wname:
		if clicked and _def == null:
			_show_card(_icons[wname][0])
		if clicked:
			_pinned = true
		return
	_clear_choices()
	_icon = wname
	var icon := _screen.widget(wname)
	icon.selected = true
	var defs: Array = _icons[wname]
	defs.sort_custom(func(a: BuildingDef, b: BuildingDef) -> bool:
		var left := _SIZES.find(a.classification_icon.to_lower())
		var right := _SIZES.find(b.classification_icon.to_lower())
		return left < right if left != right else a.id.nocasecmp_to(b.id) < 0)
	if defs.size() > 1:
		_show_sizes(icon, defs)
	if defs.size() == 1 or clicked:
		_show_card(defs[0])
		_pinned = clicked


func _show_sizes(icon: UiWidget, defs: Array) -> void:
	var origin := _screen.widget("build_small").canvas_origin
	var pitch := _screen.widget("build_med").canvas_origin.y - origin.y
	var row := _screen.widget(_GROUP_BUTTONS[_group])
	var first := Vector2(icon.canvas_origin.x, row.canvas_origin.y + row.size.y + 1)
	for i in defs.size():
		var def: BuildingDef = defs[i]
		var size := maxi(_SIZES.find(def.classification_icon.to_lower()), 0)
		var locked := not _missing_prerequisites(def).is_empty()
		var button := _LOCKED_SIZE if locked else String(_SIZE_BUTTONS[size])
		var instance := i if locked else (1 if button == "build_small" and _choices.has(_screen.widget(button)) else 0)
		var w := _screen.widget(button, instance)
		_screen.offset_widget(button, first + Vector2(0, pitch * i) - w.canvas_origin, instance)
		w.popup_text = _display_name(def)
		_choices[w] = def
		var border := String(_DROP_FRAMES[0 if i == 0 else (2 if i == defs.size() - 1 else 1)])
		_screen.offset_widget(border, first + Vector2(-1, pitch * i - 1) - _screen.widget(border).canvas_origin)
		_screen.widget(border).show()
		_screen.move_child(_screen.widget(border), -1)
		w.show()
		_screen.move_child(w, -1)


func _preview_size(w: UiWidget) -> void:
	if not _pinned and _choices.has(w):
		_show_card(_choices[w])


func _hide_card() -> void:
	if _picture != null:
		_picture.hide()
		_picture = null
	for wname in ["dialog_background", "build_button", "close"]:
		_screen.widget(wname).hide()
	for field in _CARD_TEXT:
		_screen.set_text(field, "")
	_def = null
	_pinned = false


func _show_card(def: BuildingDef) -> void:
	_hide_card()
	_def = def
	var icon := _screen.widget(_icon)
	var row_y := _screen.widget(_GROUP_BUTTONS[_group]).canvas_origin.y
	var pos := Vector2(icon.canvas_origin.x, row_y + _screen.widget(_GROUP_BUTTONS[_group]).size.y)
	if not _choices.is_empty():
		pos.x += _screen.widget("slidebutton").size.x
	var shift := pos - _screen.widget("dialog_background").canvas_origin
	_show_card_widget("dialog_background", shift)
	var missing := _missing_prerequisites(def)
	var art := _card_art(def) if missing.is_empty() else "locked"
	_picture = _screen.widget(art)
	if _picture != null:
		_show_card_widget(art, pos - _picture.canvas_origin)
	_show_card_widget("close", shift)
	if missing.is_empty():
		_show_card_widget("build_button", shift)
	for w: UiWidget in _choices:
		w.selected = _choices[w] == def
	for field in _CARD_TEXT:
		_screen.offset_text(field, shift)
		_screen.move_child(_screen.text_label(field), -1)
	_screen.set_text("card_title", _display_name(def))
	_screen.set_text("card_cost", Ledger.format_money(def.cost))
	if missing.is_empty():
		_refresh_description()
	else:
		var list := "a " + missing[0] if missing.size() == 1 else \
				"a " + ", a ".join(missing.slice(0, -1)) + " and a " + missing[-1]
		_screen.set_text("card_description", "To unlock this building, you must first build " + list)


func _show_card_widget(wname: String, offset: Vector2) -> void:
	var w := _screen.widget(wname)
	_screen.offset_widget(wname, offset)
	w.show()
	_screen.move_child(w, -1)


func _refresh_description() -> void:
	var key := _def.description
	if key.is_empty():
		key = _def.friendly_name.trim_suffix("_Name") + "_Desc"
	var text := _strings.lookup(key, "\n").strip_edges()
	var built := 0
	for id in _session.placed_ids():
		if _session.def_of(id).id == _def.id:
			built += 1
	var count := _strings.lookup("Currently Built: %d") % built
	_screen.set_text("card_description", count if text.is_empty() else text + "\n" + count)


# Display names of the prerequisites the current lot still lacks (docs/unlocks.md).
func _missing_prerequisites(def: BuildingDef) -> PackedStringArray:
	var missing := PackedStringArray()
	for required in _session.missing_prerequisites(def):
		missing.append(_display_name(required))
	return missing


func _display_name(def: BuildingDef) -> String:
	return _strings.lookup(def.friendly_name, def.id)


static func _card_art(def: BuildingDef) -> String:
	if _CARD_ART.has(def.id):
		return _CARD_ART[def.id]
	if _CARD_ART.has(def.icon):
		return _CARD_ART[def.icon]
	var family := String(_CARD_FAMILIES.get(def.icon, def.icon.trim_prefix("Acad_")))
	var size := maxi(_SIZES.find(def.classification_icon.to_lower()), 0)
	return family + ["_Portable", "_Small", "_Large"][size]
