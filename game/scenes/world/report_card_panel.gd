class_name ReportCardPanel
extends PanelContainer
## Displays the school's five report-card stats (Academics, Athletics, Obedience, Happiness,
## Facilities) as percentages, bars, and letter grades.

const STATS: PackedStringArray = ["academics", "athletics", "obedience", "happiness", "facilities"]

const _STAT_LABELS := {
	"academics": "Academics",
	"athletics": "Athletics",
	"obedience": "Obedience",
	"happiness": "Happiness",
	"facilities": "Facilities",
}

var _ui_built := false
var _value_labels: Dictionary = {}  # stat -> Label
var _bars: Dictionary = {}  # stat -> ProgressBar


func _ready() -> void:
	_ensure_ui()


## Letter grade for a report-card percentage.
# shortcut: letter-grade thresholds (A >= 90, B >= 80, C >= 70, D >= 60, else F) are
# unverified against the original.
static func grade_for(percent: int) -> String:
	if percent >= 90:
		return "A"
	if percent >= 80:
		return "B"
	if percent >= 70:
		return "C"
	if percent >= 60:
		return "D"
	return "F"


## Updates every row from `sim.report_card()`, or resets to 0% if `sim` is null.
func update_from_sim(sim: SchoolSim) -> void:
	_ensure_ui()
	if sim == null:
		clear()
		return
	update_card(sim.report_card())


## Updates every row from a report-card dictionary
## (`{academics, athletics, obedience, happiness, facilities}`).
func update_card(card: Dictionary) -> void:
	_ensure_ui()
	for stat: String in STATS:
		var pct := clampi(int(card.get(stat, 0)), 0, 100)
		var lbl := _value_labels[stat] as Label
		lbl.text = "%d%% (%s)" % [pct, grade_for(pct)]
		var bar := _bars[stat] as ProgressBar
		bar.value = float(pct)


## Resets all rows to 0% (F).
func clear() -> void:
	_ensure_ui()
	update_card({})


## Returns the displayed value text for `stat` (e.g. "74% (C)").
func stat_text(stat: String) -> String:
	_ensure_ui()
	var lbl := _value_labels.get(stat, null) as Label
	return lbl.text if lbl != null else ""


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "Rows"
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var title := Label.new()
	title.name = "Title"
	title.text = "Report Card"
	vbox.add_child(title)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	for stat: String in STATS:
		var row := VBoxContainer.new()
		row.name = String(_STAT_LABELS[stat]) + "Row"
		row.add_theme_constant_override("separation", 2)
		vbox.add_child(row)

		var header := HBoxContainer.new()
		row.add_child(header)

		var name_lbl := Label.new()
		name_lbl.text = String(_STAT_LABELS[stat])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(name_lbl)

		var val_lbl := Label.new()
		val_lbl.name = "ValueLabel"
		val_lbl.text = "0% (F)"
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		header.add_child(val_lbl)
		_value_labels[stat] = val_lbl

		var bar := ProgressBar.new()
		bar.name = "Bar"
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 0.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		row.add_child(bar)
		_bars[stat] = bar
