# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Objects and Landscape columns, which share one screen: group rows of decoration
## icons, landscape families with their variant dropdowns, and placement of the chosen decoration.

signal build_requested(def_id: String)

const OBJECTS := "objects"
const LANDSCAPE := "landscape"
const _GROUPS := {
	"fences": "decorative/fences", "fountains": "decorative/fountains", "statues": "decorative/statues",
	"objects": "decorative/other", "editSigns": "decorative/signs",
	"trees": "decorative/trees", "bushes": "decorative/bushes",
}
const _COLUMNS := {
	OBJECTS: ["fences", "fountains", "statues", "objects", "editSigns"],
	LANDSCAPE: ["trees", "bushes"],
}
const _GROUP_TIPS := {
	"fences": "Fences", "fountains": "Fountains", "statues": "Statues", "objects": "Other",
	"editSigns": "Editable Signs", "trees": "Trees", "bushes": "Bushes",
}
const _DROP_FRAMES := ["dropbutton_top", "dropbutton", "dropbutton_bottom"]
const _DROP_PITCH := 36.0

var _screen: UiScreen
var _strings: StringTable
var _import_dir := ""
var _catalog: BuildingCatalog
var _mode := ""
var _group := ""
var _shown: Array[UiWidget] = []
var _defs: Dictionary[UiWidget, BuildingDef] = {}
var _families: Dictionary[UiWidget, Array] = {}
var _family_icons: Dictionary[UiWidget, String] = {}
var _family: UiWidget
var _dropdown: Array[UiWidget] = []


func setup(screen: UiScreen, import_dir: String) -> void:
	_screen = screen
	_import_dir = import_dir
	_strings = StringTable.load_from(import_dir, [
		"ui/slidedownmenu_popup_text.json", "ui/decoration_popup_text.json", "ui/decoration_friendly_name_text.json",
	])
	for wname: String in _screen.widget_names():
		var i := 0
		var w := _screen.widget(wname)
		while w != null:
			w.hide()
			w.mouse_entered.connect(_open_family.bind(w))
			i += 1
			w = _screen.widget(wname, i)
	for group: String in _GROUP_TIPS:
		_screen.widget(group).popup_text = _strings.lookup(_GROUP_TIPS[group])
	_screen.widget_pressed.connect(_on_pressed)
	set_open("")


func set_session(session: BuildSession) -> void:
	set_open("")
	_catalog = session.catalog if session != null else null


## Opens the Objects or Landscape column ("" closes the screen).
func set_open(mode: String) -> void:
	_mode = mode
	_screen.visible = not mode.is_empty()
	_show_group("")
	for group: String in _GROUPS:
		_screen.widget(group).visible = group in _COLUMNS.get(mode, [])
	_screen.widget("nub", 0).visible = mode == OBJECTS
	_screen.widget("nub", 1).visible = mode == LANDSCAPE


## The open column (OBJECTS or LANDSCAPE), or "".
func open_mode() -> String:
	return _mode if _screen.visible else ""


## Closes the open family's drop-down (a pad's B); false when none is open.
func close_dropdown() -> bool:
	if _family == null:
		return false
	_close_family()
	return true


func _on_pressed(wname: String, instance: int) -> void:
	if not _screen.visible or _catalog == null:
		return
	if _GROUPS.has(wname):
		if wname in _COLUMNS.get(_mode, []):
			_show_group("" if wname == _group else wname)
		return
	var w := _screen.widget(wname, instance)
	if _families.has(w):
		_open_family(w)
	elif _defs.has(w) and not w.disabled:
		build_requested.emit(_defs[w].id)


func _show_group(group: String) -> void:
	_close_family()
	for w in _shown:
		w.hide()
		w.selected = false
	_shown.clear()
	_defs.clear()
	_families.clear()
	_family_icons.clear()
	for g: String in _GROUPS:
		_screen.widget(g).selected = g == group
	_group = group
	if group.is_empty() or _catalog == null:
		return
	var landscape := group in _COLUMNS[LANDSCAPE]
	var row := _screen.widget(group)
	var row_index := (_COLUMNS[LANDSCAPE] as Array).find(group) if landscape else (_COLUMNS[OBJECTS] as Array).find(group)
	var icons: Array[UiWidget] = []
	if landscape:
		# Each family's icons share a column in the measured layout; the topmost one sits in the row.
		var columns := {}
		for def in _catalog.in_group(_GROUPS[group]):
			var icon := _screen.widget(def.icon)
			if icon != null:
				if not columns.has(icon.canvas_origin.x):
					columns[icon.canvas_origin.x] = []
				columns[icon.canvas_origin.x].append(def)
		for x: float in columns:
			var top: UiWidget = null
			for def: BuildingDef in columns[x]:
				var icon := _screen.widget(def.icon)
				if top == null or icon.canvas_origin.y < top.canvas_origin.y:
					top = icon
					_family_icons[top] = def.icon
			top.popup_text = _strings.lookup(_family_icons[top])
			_families[top] = columns[x]
			icons.append(top)
	else:
		for def in _catalog.in_group(_GROUPS[group]):
			var icon := _screen.widget(def.icon)
			if icon != null:
				icon.popup_text = Ledger.format_money(def.cost) + ".00"  # The original shows cents.
				icon.disabled = not _placeable(def)
				_defs[icon] = def
				icons.append(icon)
	icons.sort_custom(func(a: UiWidget, b: UiWidget) -> bool: return a.canvas_origin.x < b.canvas_origin.x)
	var prefix := "plant_" if landscape else ""
	var caddy := _screen.widget(prefix + "button_caddy")
	for i in icons.size():
		_screen.offset_widget(prefix + "button_caddy",
				Vector2(icons[i].canvas_origin.x - 1, row.canvas_origin.y) - caddy.canvas_origin, i)
		_show(_screen.widget(prefix + "button_caddy", i))
	_show(_screen.widget(prefix + "nubright", row_index))
	for icon in icons:
		_show(icon)


func _show(w: UiWidget) -> void:
	w.show()
	_screen.move_child(w, -1)
	_shown.append(w)


func _open_family(row_icon: UiWidget) -> void:
	if not _families.has(row_icon) or row_icon == _family:
		return
	_close_family()
	_family = row_icon
	row_icon.selected = true
	var defs: Array = _families[row_icon]
	var used := {_family_icons[row_icon]: 1}
	var first := row_icon.canvas_origin + Vector2(0, row_icon.size.y + 5)
	for k in defs.size():
		var def: BuildingDef = defs[k]
		var at := first + Vector2(0, _DROP_PITCH * k)
		var border := String(_DROP_FRAMES[0 if k == 0 else (2 if k == defs.size() - 1 else 1)])
		var border_index := 0 if border != "dropbutton" else k - 1
		var frame := _screen.widget(border, border_index)
		var instance: int = used.get(def.icon, 0)
		var entry := _screen.widget(def.icon, instance)
		if frame == null or entry == null:
			continue
		used[def.icon] = instance + 1
		_screen.offset_widget(border, at - Vector2.ONE - frame.canvas_origin, border_index)
		_screen.offset_widget(def.icon, at - entry.canvas_origin, instance)
		entry.popup_text = _strings.lookup(def.friendly_name, def.id)
		entry.disabled = not _placeable(def)
		_defs[entry] = def
		for w: UiWidget in [frame, entry]:
			w.show()
			_screen.move_child(w, -1)
			_dropdown.append(w)


func _close_family() -> void:
	if _family != null:
		_family.selected = false
		_family = null
	for w in _dropdown:
		w.hide()
		_defs.erase(w)
	_dropdown.clear()


# begin_placement needs the decoration's imported mesh.
func _placeable(def: BuildingDef) -> bool:
	var glb := BuildingCatalog.glb_path(_import_dir, def.mesh_exterior)
	return not glb.is_empty() and FileAccess.file_exists(glb)
