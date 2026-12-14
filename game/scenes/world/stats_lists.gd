# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## HUD category columns and their scrollable notebooks, using the imported list widgets.

signal item_selected(item: Variant)

const _StatsPanels := preload("res://scenes/world/stats_panels.gd")
const _SCREENS := ["allstaffmenu", "allstudentsmenu", "buildinglistmenu", "allbuildingsmenu"]
const _HUD_SCREENS := {
	"StaffStatsButton": "allstaffmenu", "StudentStatsButton": "allstudentsmenu",
	"StructureStatsButton": "buildinglistmenu",
}
const _STAFF_FILTERS := {
	"list": "", "principals": "Principal", "teachers": "Teacher", "coaches": "Coach",
	"janitors": "Janitor", "cafeteria": "Food", "maintainence": "Maintainance", "landscapers": "Landscaper",
}
const _STUDENT_PAGES := ["list", "averages", "thoughts"]
const _BUILDING_FILTERS := {
	"full_list": "", "academic_list": "academic", "athletic_list": "athletic",
	"entertainment_list": "entertainment", "other_list": "other",
}
const _POPUP_KEYS := {
	"list": "All Staff", "principals": "Principals", "teachers": "Teachers", "coaches": "Coaches",
	"janitors": "Janitors", "cafeteria": "Lunch Workers", "maintainence": "Maintenance",
	"landscapers": "Landscapers", "averages": "Student Personalities", "thoughts": "Recent Thoughts",
	"full_list": "Full Building List", "academic_list": "Academic Building List",
	"athletic_list": "Athletic Building List", "entertainment_list": "Entertainment Building List",
	"other_list": "Other Building List",
}

var _sim: SchoolSim
var _hud: UiScreen
var _screens: Dictionary = {}
var _building_name: Callable
var _column := ""
var _page := ""
var _scroll := 0
var _items: Array = []
var _selected: Variant


func setup(load_screen: Callable, hud: UiScreen, import_dir: String, building_name: Callable) -> void:
	_hud = hud
	_building_name = building_name
	var strings := StringTable.load_from(import_dir, ["ui/slidedownmenu_popup_text.json"])
	for key: String in _SCREENS:
		var screen: UiScreen = load_screen.call("ingameui/" + key)
		if screen == null:
			continue
		_screens[key] = screen
		screen.hide()
		screen.widget_pressed.connect(_on_pressed.bind(screen))
		for widget_name: String in _POPUP_KEYS:
			var widget := screen.widget(widget_name)
			if widget != null:
				var popup := "All Students" if key == "allstudentsmenu" and widget_name == "list" \
						else String(_POPUP_KEYS[widget_name])
				widget.popup_text = strings.lookup(popup)
	_update_visibility()


## Frees the screens it made; the caller frees this node (a node can't free itself inside its own call).
func dispose() -> void:
	for screen: UiScreen in _screens.values():
		screen.free()


## The column and notebook screens.
func screens() -> Array:
	return _screens.values()


func set_sim(sim: SchoolSim) -> void:
	close()
	_sim = sim


func toggle(hud_button: String) -> bool:
	var key: String = _HUD_SCREENS[hud_button]
	if not _screens.has(key) or (key == "buildinglistmenu" and not _screens.has("allbuildingsmenu")):
		return false
	var next := "" if _column == key else key
	close()
	_column = next
	_update_visibility()
	return true


func close() -> bool:
	var was_open := not _column.is_empty()
	_column = ""
	_page = ""
	_items.clear()
	_scroll = 0
	_update_visibility()
	return was_open


func set_selected(item: Variant) -> void:
	_selected = item
	_draw_rows()


func refresh() -> void:
	if _page.is_empty() or _sim == null:
		return
	_items.assign(rows(_sim, _column, _page))
	if _page == "averages":
		_draw_averages()
	elif _page == "thoughts":
		_draw_thoughts()
	_draw_rows()


## The items a list page shows, in the order shown: People for staff and students (by name), building ids for
## buildings. `column` is a screen key ("allstaffmenu", "allstudentsmenu", "buildinglistmenu"), `page` one of its
## filters (the keys of `_STAFF_FILTERS`, `_STUDENT_PAGES`, `_BUILDING_FILTERS`). The graph pages have no rows.
static func rows(sim: SchoolSim, column: String, page: String) -> Array:
	var items := []
	match column:
		"allstaffmenu":
			var role: String = _STAFF_FILTERS[page]
			for member: Person in sim.staff:
				if role.is_empty() or member.type.role == role:
					items.append(member)
		"allstudentsmenu":
			if page == "list":
				items.assign(sim.students)
		"buildinglistmenu":
			var group: String = _BUILDING_FILTERS[page]
			for id: int in sim.session.placed_ids():
				var def := sim.session.def_of(id)
				if not def.is_decoration and (group.is_empty() or group == def.group \
						or (group == "other" and def.group not in ["academic", "athletic", "entertainment"])):
					items.append(id)
			return items
	items.sort_custom(func(a: Person, b: Person) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return items


## The filter pages of `column`, in the order the original's menu has them.
static func pages(column: String) -> Array:
	match column:
		"allstaffmenu":
			return _STAFF_FILTERS.keys()
		"allstudentsmenu":
			return _STUDENT_PAGES
		"buildinglistmenu":
			return _BUILDING_FILTERS.keys()
	return []


## The six personality averages over all students (0-1, in `StatsPanels.personality`'s order).
static func averages(sim: SchoolSim) -> PackedFloat32Array:
	var sums := PackedFloat32Array([0, 0, 0, 0, 0, 0])
	for student: Person in sim.students:
		var traits := _StatsPanels.personality(student)
		for i in traits.size():
			sums[i] += traits[i]
	for i in sums.size():
		sums[i] /= maxi(1, sim.students.size())
	return sums


## One line per remark category somebody made lately: "text (count)", in category order.
static func thoughts(sim: SchoolSim) -> PackedStringArray:
	var lines := PackedStringArray()
	var comments := sim.banners.comments
	for category in SchoolComments.KEYS.size():
		var n := comments.count(category)
		if n > 0:
			var key: String = SchoolComments.KEYS[category]
			var texts := sim.banners.texts
			lines.append("%s (%d)" % [texts.lookup(key) if texts != null else key, n])
	return lines


func _notebook() -> UiScreen:
	var key := "allbuildingsmenu" if _column == "buildinglistmenu" else _column
	return _screens.get(key) if not _page.is_empty() else null


func _update_visibility() -> void:
	var notebook := _notebook()
	for key: String in _screens:
		var screen: UiScreen = _screens[key]
		screen.visible = key == _column or screen == notebook
	for button: String in _HUD_SCREENS:
		var hud_widget := _hud.widget(button) if _hud != null else null
		if hud_widget != null:
			hud_widget.selected = _HUD_SCREENS[button] == _column
	var staff: UiScreen = _screens.get("allstaffmenu")
	if staff != null:
		staff.widget("list_box").visible = staff == notebook
	var students: UiScreen = _screens.get("allstudentsmenu")
	if students != null:
		students.widget("dialog_background").visible = students == notebook
		var averages := students == notebook and _page == "averages"
		for i in 6:
			students.widget("graph", i).visible = averages
	for key: String in ["allstaffmenu", "allstudentsmenu", "allbuildingsmenu"]:
		var screen: UiScreen = _screens.get(key)
		if screen == null:
			continue
		screen.widget("close").visible = screen == notebook
		for arrow in ["up", "down"]:
			screen.widget(arrow).visible = screen == notebook and _page != "averages"
		for i in ScreenFixups.STATS_LIST_ROWS:
			screen.widget("highlight", i).hide()
		screen.set_text("list_rows", "")
		screen.set_text("thoughts_rows", "")


func _draw_rows() -> void:
	var screen := _notebook()
	if screen == null:
		return
	var count := ScreenFixups.STATS_LIST_ROWS
	var last_row := maxi(0, _items.size() - count)
	_scroll = clampi(_scroll, 0, last_row)
	var names := PackedStringArray()
	for i in count:
		var row := screen.widget("highlight", i)
		row.visible = _scroll + i < _items.size()
		if row.visible:
			var item: Variant = _items[_scroll + i]
			row.selected = is_same(item, _selected)
			if item is Person:
				names.append(item.name)
			else:
				names.append(_building_name.call(_sim.session.def_of(item)))
	screen.set_text("list_rows", "\n".join(names))
	screen.widget("up").disabled = _scroll == 0
	screen.widget("down").disabled = _scroll == last_row


func _draw_thoughts() -> void:
	_notebook().set_text("thoughts_rows", "\n".join(thoughts(_sim)))


func _draw_averages() -> void:
	var screen := _notebook()
	var values := averages(_sim)
	for i in values.size():
		screen.widget("graph", i).fill_fraction = values[i]


func _on_pressed(widget_name: String, instance: int, screen: UiScreen) -> void:
	if not screen.visible:
		return
	match widget_name:
		"close":
			_page = ""
			_items.clear()
			_update_visibility()
		"up", "down":
			_scroll += -1 if widget_name == "up" else 1
			_draw_rows()
		"highlight":
			if _scroll + instance < _items.size():
				item_selected.emit(_items[_scroll + instance])
		_:
			_open_page(widget_name)


func _open_page(page: String) -> void:
	match _column:
		"allstaffmenu":
			if not _STAFF_FILTERS.has(page):
				return
			(_screens[_column] as UiScreen).widget("list_box").frame = _STAFF_FILTERS.keys().find(page)
		"allstudentsmenu":
			if page not in _STUDENT_PAGES:
				return
			(_screens[_column] as UiScreen).widget("dialog_background").frame = _STUDENT_PAGES.find(page)
		"buildinglistmenu":
			if not _BUILDING_FILTERS.has(page):
				return
			(_screens["allbuildingsmenu"] as UiScreen).widget("label").frame = _BUILDING_FILTERS.keys().find(page)
		_:
			return
	_page = page
	_scroll = 0
	_update_visibility()
	refresh()
