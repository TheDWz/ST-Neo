# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernFinancesWindow
extends ModernWindow
## The modern counterpart of the original's Graphs column with its finance and rating panels: tabs for the
## finance summary, the finance history and the five rating graphs. It shows the state it is given (`set_state`:
## GraphsMenu.window_state() plus "balance", the money in hand as text) and keeps its own tab. It has no actions.
## The Summary's totals sit in the pinned footer.

## The tabs, and the original widget (screen "ingameui/graphsmenu") each stands for.
const PAGES: Array[String] = ["Summary", "History", "Academics", "Athletics", "Morale", "Discipline", "Condition"]
const _WIDGETS: Array[String] = ["Summary", "History", "academic_button", "athletic_button", "morale_button",
		"obedience_button", "condition_button"]
## The sample key (GraphsMenu.window_state()["ratings"]) of each rating tab, tabs 2..6.
const _RATING_KEYS: Array[String] = ["academics", "athletics", "happiness", "obedience", "facilities"]

var _state: Dictionary = {}
var _tabs: Tabs
var _summary: VBoxContainer
var _graph: VBoxContainer
var _heads: Array[Label] = []  # the staff and the building column's headers
var _lines: Array = [[], []]  # per column the ValueRows of its lines
var _totals_box: VBoxContainer  # the Summary's totals, pinned under the scrolling body so Profit is never cut off
var _totals: Dictionary = {}  # "income" / "expenses" / "profit" -> ValueRow
var _chart: Chart
var _legend: HBoxContainer
var _legend_labels: Array[Label] = []
var _balance: ValueRow
var _latest: ValueRow


func _init() -> void:
	super._init("School report", "Finances", 820.0)
	name = "FinancesWindow"
	set_close_sound("ingameui/financesmenu", "summary_close")
	_tabs = tabs(PackedStringArray(PAGES), PackedStringArray(_WIDGETS), "ingameui/graphsmenu")
	_tabs.selected.connect(_show_page)
	body.add_child(_tabs)

	_summary = vbox(14)
	body.add_child(_summary)
	var columns := hbox(28)
	_summary.add_child(columns)
	for column in 2:
		var box := vbox(0)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var head := label(&"MutedLabel", "")
		_heads.append(head)
		box.add_child(head)
		for i in 6:
			var line := ValueRow.new("")
			_lines[column].append(line)
			box.add_child(line)
		columns.add_child(box)
	_totals_box = vbox(0)
	pin(_totals_box)
	var totals := _totals_box
	for spec: Array in [["income", false], ["expenses", false], ["profit", true]]:
		var total := ValueRow.new("", spec[1])
		_totals[spec[0]] = total
		totals.add_child(total)

	_graph = vbox(14)
	body.add_child(_graph)
	_legend = hbox(18)
	for i in 2:
		var l := label(&"BodyLabel", "")
		_legend_labels.append(l)
		_legend.add_child(l)
	_graph.add_child(_legend)
	_chart = Chart.new()
	sized(_chart, Vector2(0, 230))
	_graph.add_child(_chart)
	var rows := vbox(0)
	_graph.add_child(rows)
	_balance = ValueRow.new("Balance")
	_latest = ValueRow.new("Now")
	rows.add_child(_latest)
	rows.add_child(_balance)
	_show_page(0)


func set_state(state: Dictionary) -> void:
	_state = state
	_show_page(_tabs.index)


## The shown tab (an index of PAGES).
func page() -> int:
	return _tabs.index


func select_page(index: int) -> void:
	_tabs.select(index)


## The summary's rows: "staff" or "buildings" -> [[label, amount] ...] as shown.
func summary_lines(column: String) -> Array:
	var rows: Array = _lines[0 if column == "staff" else 1]
	return rows.map(func(r: ValueRow) -> Array: return [r.caption(), r.text()])


## The summary's total rows: "income", "expenses" or "profit" -> [caption, amount].
func total(key: String) -> Array:
	var row: ValueRow = _totals[key]
	return [row.caption(), row.text()]


func chart() -> Chart:
	return _chart


## The text of the chart pages' "balance" or "latest" (the shown rating's last value) row.
func cell_text(key: String) -> String:
	return (_balance if key == "balance" else _latest).text()


## The legend's two captions on the History page.
func legend() -> PackedStringArray:
	return PackedStringArray([_legend_labels[0].text, _legend_labels[1].text])


func _show_page(index: int) -> void:
	_summary.visible = index == 0
	footer.visible = index == 0  # only the Summary has totals
	_graph.visible = index != 0
	if _state.is_empty():
		return
	if index == 0:
		_show_summary()
	else:
		_show_graph(index)


func _show_summary() -> void:
	_heads[0].text = String(_state["staff_header"]).to_upper()
	_heads[1].text = String(_state["building_header"]).to_upper()
	for column in 2:
		var rows: Array = _state["staff" if column == 0 else "buildings"]
		for i in rows.size():
			var line: ValueRow = _lines[column][i]
			line.set_caption(rows[i][0])
			line.set_value(rows[i][1])
	for key: String in ["income", "expenses"]:
		var amount: Array = _state["total_" + key]
		(_totals[key] as ValueRow).set_caption(String(amount[0]))
		(_totals[key] as ValueRow).set_value(String(amount[1]), key == "income")
	(_totals["profit"] as ValueRow).set_caption("Profit")
	(_totals["profit"] as ValueRow).set_value(String(_state["profit"]), not String(_state["profit"]).begins_with("-"))


func _show_graph(index: int) -> void:
	var money := index == 1
	_legend.visible = money
	_latest.visible = not money
	_balance.set_value(String(_state.get("balance", "")))
	var days := PackedStringArray([_state["first_day"], _state["mid_day"], _state["last_day"]])
	if money:
		_legend_labels[0].text = "● " + String(_state["legend_income"])
		_legend_labels[1].text = "● " + String(_state["legend_expense"])
		_legend_labels[0].theme_type_variation = &"AccentLabel"
		_legend_labels[1].add_theme_color_override("font_color",
				ModernTheme.tokens(String(ModernTheme.info_of(self).get("id", "glass")))["negative"])
		var top := int(_state["top"])
		_chart.set_data([_state["income"], _state["expense"]], float(top), Ledger.format_money(top), Ledger.format_money(0),
				days)
	else:
		var values: Array = _state["ratings"][_RATING_KEYS[index - 2]]
		_latest.set_caption(PAGES[index])
		_latest.set_value(str(roundi(float(values[-1]))) if not values.is_empty() else "-")
		_chart.set_data([values], 100.0, "100", "0", days)
