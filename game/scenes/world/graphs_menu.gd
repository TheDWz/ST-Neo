# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Graphs column (graphsmenu), its finance summary and history panels
## (financesmenu) and rating graphs (graphsdialog), from a record of the ledger and the report card
## taken at each day end. graphsmenu also embeds older finance panels (a smaller profit box than the
## original shows); they stay hidden, as does financesmenu's own two-button column.

## How many days the graphs span: the reference shot shows Day 112 to Day 135.
# shortcut: a fixed window inferred from one reference shot; check it against the oracle in a longer game.
const WINDOW_DAYS := 24
## Summary rows: label key -> staff type, and label key -> building group (the original's order).
const _STAFF_LINES := {
	"Teachers:": "Teacher", "Coaches:": "Coach", "Cooks:": "Food", "Maintenance:": "Maintainance",
	"Janitors:": "Janitor", "Landscapers:": "Landscaper",
}
const _BUILDING_LINES := {
	"Academic:": "academic", "Administrative:": "administration", "Athletic:": "athletic",
	"Entertainment:": "entertainment", "Food:": "food", "Restrooms:": "restrooms",
}
## Column button -> [graphsdialog panel, sample key].
const _RATINGS := {
	"academic_button": ["Academic", "academics"], "athletic_button": ["Athletic", "athletics"],
	"morale_button": ["Morale", "happiness"], "obedience_button": ["Obedience", "obedience"],
	"condition_button": ["Condition", "facilities"],
}
const _FINANCE_PANELS := \
		{"Summary": ["summary_background", "summary_close"], "History": ["time_background", "time_close"]}
const _UNUSED := {
	"ingameui/graphsmenu": ["Summary_Background", "Summary_Close", "Time_Background", "Time_Close"],
	"ingameui/financesmenu": ["summary", "history", "nub"],
}
const _POPUP_KEYS := {
	"Summary": "Finance Summary", "History": "Finance History", "academic_button": "Academics",
	"athletic_button": "Athletics", "morale_button": "Student Morale", "obedience_button": "Student Discipline",
	"condition_button": "Condition",
}
## Plot box inside each 350x218 panel (panel-local): the cream area's width, and the centres of the
## axis labels (top value at y=35, 0 at y=177) for the value range. Measured on the panel art.
const PLOT := Rect2(17, 35, 297, 142)
const _MONEY_STEP := 10000
## Summary labels the original draws without their colon, though the text table has one for each (measured
## on financesmenu_summary.png: five of the twelve). The rule isn't known.
# shortcut: a fixed list from one reference shot; revisit if another shot shows different labels.
const _NO_COLON := ["Maintenance:", "Academic:", "Administrative:", "Athletic:", "Entertainment:"]

## One entry per ended day: {day, income, expense, staff: {type: $}, buildings: {group: $}} plus report_card().
var history: Array[Dictionary] = []

var _menu: UiScreen
var _finances: UiScreen
var _dialog: UiScreen
var _hud: UiScreen
var _strings: StringTable
var _sim: SchoolSim
var _mark := 0  # ledger entries already in `history`
var _open := false
var _page := ""  # the pressed column button, or "" for none
var _plots := {}  # panel widget name -> Control drawing its lines
var _axis_ends := {}  # axis text field -> Label at the axis' far end


## False when the import lacks one of the layouts; the caller then frees this node.
func setup(load_screen: Callable, hud: UiScreen, import_dir: String) -> bool:
	_hud = hud
	_menu = load_screen.call("ingameui/graphsmenu")
	_finances = load_screen.call("ingameui/financesmenu")
	_dialog = load_screen.call("ingameui/graphsdialog")
	if _menu == null or _finances == null or _dialog == null:
		for screen: UiScreen in [_menu, _finances, _dialog]:
			if screen != null:
				screen.free()
		_menu = null
		return false
	for screen: UiScreen in [_menu, _finances]:
		for wname: String in _UNUSED[screen.screen_key]:
			screen.widget(wname).hide()
	_strings = StringTable.load_from(import_dir, ["ui/random_dialog_pupup_text.json"])
	var tips := StringTable.load_from(import_dir, ["ui/slidedownmenu_popup_text.json"])
	for button: String in _POPUP_KEYS:
		_menu.widget(button).popup_text = tips.lookup(_POPUP_KEYS[button])
	for screen: UiScreen in [_menu, _finances, _dialog]:
		screen.widget_pressed.connect(_on_pressed)
	# The measured profit field starts at x=534, over the label's colon; the original's figure starts
	# inside the white box, at x=552 on financesmenu_summary.png.
	_finances.offset_text("profit_total", Vector2(18.0, 0.0))
	_add_plot(_finances, "time_background")
	_add_plot(_finances, "summary_background")
	for rating: Array in _RATINGS.values():
		_add_plot(_dialog, rating[0])
	_finances.set_text("staff_expenses_header", _strings.lookup("Staff Expenses"))
	_finances.set_text("building_expenses_header", _strings.lookup("Building Expenses"))
	_finances.set_text("staff_expenses_labels", "\n".join(_STAFF_LINES.keys().map(_row_text)))
	_finances.set_text("building_expenses_labels", "\n".join(_BUILDING_LINES.keys().map(_row_text)))
	_finances.set_text("history_legend_income", _strings.lookup("Daily Income"))
	_finances.set_text("history_legend_expense", _strings.lookup("Daily Expense"))
	# One field per axis holds both ends: the far end is a copy aligned to the other side.
	for field: String in ["history_y_axis", "history_x_axis"]:
		var label := _finances.text_label(field)
		var end := label.duplicate() as Label
		end.position = Vector2.ZERO
		end.scale = Vector2.ONE
		end.visible = true
		if field == "history_y_axis":
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			end.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		else:
			end.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.add_child(end)
		_axis_ends[field] = end
	refresh()
	return true


## Frees the screens it made; the caller frees this node (a node can't free itself inside its own call).
func dispose() -> void:
	set_sim(null)
	for screen: UiScreen in [_menu, _finances, _dialog]:
		if screen != null:
			screen.free()


## The column, finance and rating screens.
func screens() -> Array:
	return [_menu, _finances, _dialog]


func set_sim(sim: SchoolSim) -> void:
	if _sim != null and _sim.session.clock.day_ended.is_connected(_record):
		_sim.session.clock.day_ended.disconnect(_record)
	_sim = sim
	history.clear()
	if sim != null:
		_mark = sim.session.ledger.entries.size()
		sim.session.clock.day_ended.connect(_record)
	set_open(false)


func set_open(open: bool) -> void:
	_open = open
	_page = ""
	refresh()


func is_open() -> bool:
	return _open


## Plot points (panel-local) of `key` over the shown days, scaled so `top` reaches the plot's top.
func points(key: String, top: float) -> PackedVector2Array:
	var days := history.slice(-WINDOW_DAYS)
	var out := PackedVector2Array()
	for i in days.size():
		var x := PLOT.size.x * i / maxf(1.0, days.size() - 1)
		var y := PLOT.size.y * (1.0 - clampf(float(days[i][key]) / top, 0.0, 1.0))
		out.append(PLOT.position + Vector2(x, y))
	return out


## The finance graph's top value: the shown days' largest figure rounded up to $10,000.
func money_top() -> int:
	var most := 1
	for day: Dictionary in history.slice(-WINDOW_DAYS):
		most = maxi(most, maxi(day["income"], day["expense"]))
	return ceili(float(most) / _MONEY_STEP) * _MONEY_STEP


## What the finance pages show, as text, for a window that draws them itself: the last ended day's summary ("staff" and
## "buildings": [label, amount] rows in the original's order and wording; "total_expenses", "total_income" as [label,
## amount], "profit"), and the history chart ("income" / "expense": the shown days' figures; "top": the chart's top
## value; "first_day", "mid_day" and "last_day": the day labels under it), plus the rating graphs ("ratings": sample key
## -> the shown days' values, 0-100). Needs the text tables, so it is empty before `setup`.
func window_state() -> Dictionary:
	if _strings == null:
		return {}
	var last := _last_sample()
	var days := history.slice(-WINDOW_DAYS)
	var state := {
		"staff": _rows(_STAFF_LINES, last["staff"]), "buildings": _rows(_BUILDING_LINES, last["buildings"]),
		"total_expenses": [_strings.lookup("Total Expenses: $"), Ledger.format_money(last["expense"])],
		"total_income": [_strings.lookup("Total Income: $"), Ledger.format_money(last["income"])],
		"profit": Ledger.format_money(last["income"] - last["expense"]),
		"income": _series("income"), "expense": _series("expense"), "top": money_top(),
		"first_day": _day_text(days[0]["day"]) if not days.is_empty() else "",
		"mid_day": _day_text(days[days.size() / 2]["day"]) if not days.is_empty() else "",
		"last_day": _day_text(days[-1]["day"]) if not days.is_empty() else "",
		"legend_income": _strings.lookup("Daily Income"), "legend_expense": _strings.lookup("Daily Expense"),
		"staff_header": _strings.lookup("Staff Expenses"), "building_header": _strings.lookup("Building Expenses"),
		"ratings": {},
	}
	for rating: Array in _RATINGS.values():
		state["ratings"][rating[1]] = _series(rating[1])
	return state


func refresh() -> void:
	if _menu == null:
		return
	var last := _last_sample()
	_finances.set_text("staff_expenses_values", _amounts(last["staff"], _STAFF_LINES.values()))
	_finances.set_text("building_expenses_values", _amounts(last["buildings"], _BUILDING_LINES.values()))
	_finances.set_text("total_expenses", _total_text("Total Expenses: $", last["expense"]))
	_finances.set_text("total_income", _total_text("Total Income: $", last["income"]))
	_finances.set_text("profit_total", Ledger.format_money(last["income"] - last["expense"]))
	var days := history.slice(-WINDOW_DAYS)
	_finances.set_text("history_y_axis", Ledger.format_money(money_top()))
	_axis_ends["history_y_axis"].text = Ledger.format_money(0)
	_finances.set_text("history_x_axis", _day_text(days[0]["day"]) if not days.is_empty() else "")
	_axis_ends["history_x_axis"].text = _day_text(days[-1]["day"]) if not days.is_empty() else ""
	for plot: Control in _plots.values():
		plot.queue_redraw()
	_update_visibility()


func _update_visibility() -> void:
	_menu.visible = _open
	_finances.visible = _open and _FINANCE_PANELS.has(_page)
	for page: String in _FINANCE_PANELS:
		for wname: String in _FINANCE_PANELS[page]:
			_finances.widget(wname).visible = _page == page
	for button: String in _POPUP_KEYS:
		_menu.widget(button).selected = button == _page
	for field: String in ["staff_expenses_header", "staff_expenses_labels", "staff_expenses_values",
			"building_expenses_header", "building_expenses_labels", "building_expenses_values",
			"total_expenses", "total_income", "profit_total"]:
		_finances.text_label(field).visible = _page == "Summary"
	for field: String in ["history_y_axis", "history_x_axis", "history_legend_income", "history_legend_expense"]:
		_finances.text_label(field).visible = _page == "History"
	_dialog.visible = _open and _RATINGS.has(_page)
	for button: String in _RATINGS:
		_dialog.widget(_RATINGS[button][0]).visible = button == _page
	var hud_button := _hud.widget("GraphsButton") if _hud != null else null
	if hud_button != null:
		hud_button.selected = _open


func _amounts(by_kind: Dictionary, kinds: Array) -> String:
	return "\n".join(kinds.map(func(kind: String) -> String: return Ledger.format_money(by_kind.get(kind, 0))))


# The last ended day's sample; zeros before the first day ends.
func _last_sample() -> Dictionary:
	return history.back() if not history.is_empty() else {"income": 0, "expense": 0, "staff": {}, "buildings": {}}


# [label, amount] per line of the summary: `lines` is _STAFF_LINES or _BUILDING_LINES.
func _rows(lines: Dictionary, by_kind: Dictionary) -> Array:
	return lines.keys().map(
			func(key: String) -> Array: return [_row_text(key), Ledger.format_money(by_kind.get(lines[key], 0))])


func _total_text(key: String, amount: int) -> String:
	return "%s %s" % [_strings.lookup(key), Ledger.format_money(amount)]


func _day_text(day: int) -> String:
	return _strings.lookup("Day %i").replace("%i", "%d") % day


## The shown days' values of sample `key`.
func _series(key: String) -> Array:
	return history.slice(-WINDOW_DAYS).map(func(day: Dictionary) -> float: return float(day[key]))


func _add_plot(screen: UiScreen, panel: String) -> void:
	var plot := Control.new()
	plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plot.size = screen.widget(panel).size
	plot.draw.connect(_draw_plot.bind(plot, panel))
	screen.widget(panel).add_child(plot)
	_plots[panel] = plot


func _draw_plot(plot: Control, panel: String) -> void:
	if panel == "summary_background":
		for rule: Dictionary in summary_rules():
			plot.draw_rect(rule["rect"], rule["color"])
		return
	if panel == "time_background":
		var top := float(money_top())
		_line(plot, points("expense", top), _finances.text_label("history_legend_expense").get_theme_color("font_color"))
		_line(plot, points("income", top), _finances.text_label("history_legend_income").get_theme_color("font_color"))
		return
	for rating: Array in _RATINGS.values():
		if rating[0] == panel:
			_line(plot, points(rating[1], 100.0), Color.BLACK)


static func _line(plot: Control, pts: PackedVector2Array, color: Color) -> void:
	if pts.size() >= 2:
		plot.draw_polyline(pts, color, 1.0, true)


## The summary's rules, panel-local (the panel's origin is (352, 49)), measured on financesmenu_summary.png: a
## dashed divider between the two expense columns (8 px on, 4 px off, two 1 px columns of different greys) and
## a solid black line above the totals.
static func summary_rules() -> Array[Dictionary]:
	var rules: Array[Dictionary] = []
	for y in range(29, 133, 12):
		rules.append({"rect": Rect2(161, y, 1, 8), "color": Color8(111, 111, 100)})
		rules.append({"rect": Rect2(162, y, 1, 8), "color": Color8(85, 85, 77)})
	rules.append({"rect": Rect2(17, 153, 297, 1), "color": Color.BLACK})
	return rules


## The label as the original draws it: the table's text, without the colon on the _NO_COLON rows.
func _row_text(key: String) -> String:
	var text := _strings.lookup(key)
	return text.trim_suffix(":") if key in _NO_COLON else text


# Day end, after the sim's charges: the day's ledger flows, what each staff type and building
# group cost (salaries and running costs, plus buildings bought that day), and the report card.
func _record(day: int) -> void:
	var ledger := _sim.session.ledger
	var sample := {"day": day, "income": 0, "expense": 0, "staff": {}, "buildings": {}}
	for entry: Dictionary in ledger.entries.slice(_mark):
		var amount: int = entry["amount"]
		sample["income" if amount > 0 else "expense"] += absi(amount)
		if entry["kind"] == "build":
			var def := _sim.session.catalog.get_def(entry["note"])
			if def != null:
				_add(sample["buildings"], def.group, -amount)
	_mark = ledger.entries.size()
	for member: Person in _sim.staff:
		if member.type != null:
			_add(sample["staff"], member.type.role, member.salary)
	for id: int in _sim.session.placed_ids():
		var def := _sim.session.def_of(id)
		_add(sample["buildings"], def.group, def.operating_cost)
	sample.merge(_sim.report_card())
	history.append(sample)
	refresh()


static func _add(totals: Dictionary, kind: String, amount: int) -> void:
	totals[kind] = int(totals.get(kind, 0)) + amount


func _on_pressed(wname: String, _instance: int) -> void:
	if not _open:
		return
	if wname in ["summary_close", "time_close", "Close"]:
		_page = ""
	elif _POPUP_KEYS.has(wname):
		_page = "" if _page == wname else wname
	else:
		return
	refresh()
