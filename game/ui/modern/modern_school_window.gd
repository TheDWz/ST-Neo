# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernSchoolWindow
extends ModernWindow
## The modern counterpart of the original's staff, student and building lists (the HUD's three list buttons) in one
## window: tabs Staff, Students and Buildings, each with its own filter row, over a scrolling list.
## State: {school: String, tab: int, pages: Array of int (the filter chosen on each tab),
## rows: Array of {name, detail, value} (the list shown; value is a happiness or condition as 0-1, or -1 for none),
## averages: Array of 6 floats (0-1, the Students tab's Personalities page), thoughts: PackedStringArray}.
## Actions: "tab:<i>", "page:<i>" (a filter of the open tab) and "row:<i>" (a row of `rows`, to select).

const _StatsLists := preload("res://scenes/world/stats_lists.gd")
const TABS := ["Staff", "Students", "Buildings"]
## The screen each tab's lists belong to in the original (StatsLists' column).
const COLUMNS := ["allstaffmenu", "allstudentsmenu", "buildinglistmenu"]
## The filter buttons of each tab, matching _StatsLists.pages(column).
const FILTERS: Array[Array] = [
	["All", "Principals", "Teachers", "Coaches", "Janitors", "Lunch", "Maintenance", "Landscapers"],
	["All", "Personalities", "Thoughts"],
	["All", "Academic", "Athletic", "Fun", "Other"],
]
## The six personality bars, in StatsPanels.personality's order.
const TRAITS := ["Athletics", "IQ", "Friendly", "Looks", "Rowdy", "Clumsy"]

var _tab := 0
var _pages: Array = [0, 0, 0]
var _filters: Tabs
var _tabs: Tabs
var _scroll: ScrollContainer
var _list: VBoxContainer
var _bars: Array[StatRow] = []
var _shown := ""  # what the list was last built for: tab, page and row count
var _row_labels: Array = []  # per row: [name, detail, value] Labels


func _init() -> void:
	super._init("School", "School", 900.0)
	name = "SchoolWindow"
	set_close_sound("ingameui/allstaffmenu", "close")
	_tabs = tabs(PackedStringArray(TABS))
	_tabs.selected.connect(func(i: int) -> void: action_requested.emit("tab:%d" % i))
	body.add_child(_tabs)
	_filters_for(0)
	_scroll = ScrollContainer.new()
	_scroll.name = "SchoolScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sized(_scroll, Vector2(0, 210))
	_list = vbox(8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	body.add_child(_scroll)
	set_state({})


func set_state(state: Dictionary) -> void:
	set_title("School", String(state.get("school", "School")))
	_tab = clampi(int(state.get("tab", _tab)), 0, TABS.size() - 1)
	_pages = Array(state.get("pages", _pages))
	var page := clampi(int(_pages[_tab]), 0, (FILTERS[_tab] as Array).size() - 1)
	if _tabs.index != _tab:
		_tabs.select(_tab, false)
	if _filters == null or _filters.get_meta("tab") != _tab:
		_filters_for(_tab)
	if _filters.index != page:
		_filters.select(page, false)
	var rows: Array = state.get("rows", [])
	var averages := page == 1 and _tab == 1
	var thoughts: PackedStringArray = PackedStringArray(state.get("thoughts", PackedStringArray()))
	var key := "%d/%d/%d" % [_tab, page, thoughts.size() if page == 2 and _tab == 1 else rows.size()]
	if key != _shown:  # refreshed many times a second: rebuild only when the shape changed, so scrolling stays put
		_shown = key
		_build(averages, page == 2 and _tab == 1, rows, thoughts)
	if averages:
		var values: Array = state.get("averages", [])
		for i in _bars.size():
			var v := float(values[i]) if i < values.size() else 0.0
			_bars[i].set_value(v, "%d%%" % roundi(v * 100.0))
	elif page == 2 and _tab == 1:
		for i in thoughts.size():
			(_row_labels[i][0] as Label).text = thoughts[i]
	else:
		for i in rows.size():
			var row: Dictionary = rows[i]
			(_row_labels[i][0] as Label).text = String(row.get("name", ""))
			(_row_labels[i][1] as Label).text = String(row.get("detail", ""))
			var value := float(row.get("value", -1.0))
			(_row_labels[i][2] as Label).text = "" if value < 0.0 else "%d%%" % roundi(value * 100.0)


func _build(averages: bool, thoughts: bool, rows: Array, lines: PackedStringArray) -> void:
	clear(_list)
	_bars.clear()
	_row_labels.clear()
	if averages:
		for trait_name in TRAITS:
			var bar := StatRow.new(trait_name)
			_bars.append(bar)
			_list.add_child(bar)
	elif thoughts:
		for i in lines.size():
			var line := label(&"BodyLabel", "")
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x = 10.0
			_row_labels.append([line])
			_list.add_child(line)
		if lines.is_empty():
			_list.add_child(label(&"MutedLabel", "Nobody has said anything lately"))
	else:
		for i in rows.size():
			var btn := button("")
			btn.name = "Row%d" % i
			btn.clip_text = true
			btn.pressed.connect(action_requested.emit.bind("row:%d" % i))
			var line := hbox(10)
			line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(12.0 * scale_of(self)))
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var labels := [label(&"BoldLabel", ""), label(&"MutedLabel", ""), label(&"BoldLabel", "")]
			(labels[0] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			(labels[0] as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			(labels[0] as Label).custom_minimum_size.x = 10.0
			(labels[2] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			(labels[2] as Label).custom_minimum_size.x = 56.0 * scale_of(self)
			for l: Label in labels:
				l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				line.add_child(l)
			btn.add_child(line)
			_row_labels.append(labels)
			_list.add_child(btn)
		if rows.is_empty():
			_list.add_child(label(&"MutedLabel", "Nothing here yet"))


# The filter row of tab `i`, in place of the one before.
func _filters_for(i: int) -> void:
	var at := -1
	if _filters != null:
		at = _filters.get_index()
		body.remove_child(_filters)
		_filters.queue_free()
	var keys := PackedStringArray(_StatsLists.pages(COLUMNS[i]))
	_filters = tabs(PackedStringArray(FILTERS[i]), keys, "ingameui/" + COLUMNS[i], (FILTERS[i] as Array).size() > 5)  # Staff: eight labels wrap
	_filters.set_meta("tab", i)
	_filters.selected.connect(func(p: int) -> void: action_requested.emit("page:%d" % p))
	body.add_child(_filters)
	body.move_child(_filters, 1 if at < 0 else at)


## The open tab (0 Staff, 1 Students, 2 Buildings) and the filter chosen on it.
func tab() -> int:
	return _tab


func page() -> int:
	return int(_pages[_tab])


## The list's rows as `[name, detail, value]` text, top first (empty for the Students tab's graph pages).
func row_texts() -> Array:
	return _row_labels.map(func(l: Array) -> Array: return l.map(func(x: Label) -> String: return x.text))


func trait_bar(index: int) -> StatRow:
	return _bars[index]


func scroll() -> ScrollContainer:
	return _scroll
