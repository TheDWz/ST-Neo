# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernReportWindow
extends ModernWindow
## The modern counterpart of the report card (ReportCardPanel): SCHOOL REPORT over the school's name, the five stats
## as bars with their percentage and letter grade, and a bold total row with the total grade. It shows the report
## card it is given (sim.report_card()) and has no buttons. State: {school: String, card: Dictionary}, the card as
## ReportCardPanel.update_card takes it.

var _rows: Dictionary = {}  # stat -> ModernWindow.StatRow
var _texts: Dictionary = {}  # stat -> the value text shown, e.g. "74% (C)"
var _total: ModernWindow.ValueRow


func _init() -> void:
	super._init("School report", "", 440.0)
	name = "ReportWindow"
	var rows := vbox(10)
	for stat: String in ReportCardPanel.STATS:
		var row := ModernWindow.StatRow.new(stat.capitalize())
		_rows[stat] = row
		rows.add_child(row)
	body.add_child(rows)
	_total = ModernWindow.ValueRow.new("Total", true)
	pin(_total)  # outside the scrolling body, so a short phone screen still shows the total
	set_state({})


func set_state(state: Dictionary) -> void:
	set_title("School report", String(state.get("school", "")))
	var card: Dictionary = state.get("card", {})
	var total := 0
	for stat: String in ReportCardPanel.STATS:
		var percent := clampi(int(card.get(stat, 0)), 0, 100)
		total += percent
		var text := "%d%% (%s)" % [percent, ReportCardPanel.grade_for(percent)]
		_texts[stat] = text
		(_rows[stat] as ModernWindow.StatRow).set_value(percent / 100.0, text)
	_total.set_value(ReportCardPanel.grade_for(roundi(float(total) / ReportCardPanel.STATS.size())))


## The value shown for `stat` ("74% (C)"), as ReportCardPanel's row shows it.
func value_text(stat: String) -> String:
	return String(_texts.get(stat, ""))


## The total row's grade.
func total_grade() -> String:
	return _total.text()
