# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernHud
extends Control
## The modern UI's in-game HUD (docs/modern_ui.md): a top bar, a build rail down the left, the building card on
## the right and the ticker pill at the bottom. It only shows what it is told (`show_state`, `set_model`) and
## reports what the player pressed (signals); WorldView connects those to the same handlers the original HUD
## uses, so there is no game logic here. Sizes are for a 720 px high window and scale with the window's height.

signal speed_requested(speed: int)
signal pause_requested
## "newspaper", "finances", "objectives", "options" or "staff" (the round buttons and the rail's Staff).
signal action_requested(action: String)
signal place_requested(def_id: String)

const _SPEEDS: Array[int] = [1, 2, 4]  # the 1x / 2x / 3x buttons, as the clock's speeds
const _SPEED_ICONS: Array[String] = ["play", "fast", "faster"]
const _SPEED_LABELS: Array[String] = ["Speed 1x (1)", "Speed 2x (2)", "Speed 3x (3)"]
const _ACTIONS: Array[Array] = [
	["newspaper", "newspaper", "Newspaper"], ["finances", "finances", "Finances"],
	["objectives", "objectives", "Objectives (O)"], ["options", "options", "Options (Esc)"],
]
const _MARGIN := 16.0
const _BAR_HEIGHT := 64.0
const _RAIL_WIDTH := 84.0
const _CARD_WIDTH := 330.0

var theme_id := ModernTheme.IDS[0]
var accent := 0
var ui_scale := 1.0

var _model: ModernBuildModel = null
var _category := ""
var _families: Array[Dictionary] = []
var _family := -1
var _def: BuildingDef = null
var _speed_now := -1
var _state: Dictionary = {}

var _top: ModernPanel
var _rail: ModernPanel
var _card: ModernPanel
var _ticker: ModernPanel
var _labels: Dictionary = {}  # key -> Label, see text_of()
var _stars: StarRow
var _speed_buttons: Dictionary = {}  # speed (0 = pause) -> Button
var _rail_buttons: Dictionary = {}  # category id -> Button
var _icons: Dictionary = {}  # Button or TextureRect -> [icon name, px at scale 1]
var _sized: Dictionary = {}  # Control -> its minimum size at scale 1
var _separations: Dictionary = {}  # BoxContainer -> its separation at scale 1
var _size_row: HBoxContainer
var _items: FlowContainer
var _items_scroll: ScrollContainer
var _preview: BuildingPreview
var _place: Button
var _cells: Dictionary = {}  # "cost" / "upkeep" / "seats" / "needs" -> Label
var _description: Label
var _locked_note: Label


## Five stars, `value` (0-5) of them filled (the last one partly), in the accent colour.
class StarRow extends Control:
	var value := 0.0:
		set(v):
			value = v
			queue_redraw()
	var star_px := 14.0

	func _get_minimum_size() -> Vector2:
		return Vector2(star_px * 5.0 * 1.15, star_px)

	func _draw() -> void:
		var accent := get_theme_color("font_color", "AccentLabel")
		var muted := get_theme_color("font_color", "MutedLabel")
		var step := size.x / 5.0
		var r := minf(step, size.y) * 0.5
		for i in 5:
			var star := _star(Vector2(step * (i + 0.5), size.y * 0.5), r)
			draw_polyline(star + PackedVector2Array([star[0]]), Color(muted, 0.7), 1.2, true)
			var part := clampf(value - i, 0.0, 1.0)
			if part > 0.0:
				var clip := PackedVector2Array([Vector2(step * i, 0), Vector2(step * (i + part), 0),
						Vector2(step * (i + part), size.y), Vector2(step * i, size.y)])
				for poly in Geometry2D.intersect_polygons(star, clip):
					draw_colored_polygon(poly, accent)

	static func _star(c: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for k in 10:
			var a := -PI * 0.5 + PI * k / 5.0
			pts.append(c + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.45))
		return pts


func _init() -> void:
	name = "ModernHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_bar()
	_build_rail()
	_build_card()
	_build_ticker()
	for control: Control in [_top, _rail, _card, _ticker]:
		add_child(control)
	# The card and rail are as tall as their content, which changes as text wraps and buildings are picked.
	for panel: ModernPanel in [_rail, _card]:
		panel.minimum_size_changed.connect(func() -> void: panel.size.y = 0.0)
	_card.hide()


func _ready() -> void:
	apply_theme(theme_id, accent)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _top != null:
		var s := maxf(size.y / 720.0, 0.25)
		if absf(s - ui_scale) > 0.001:
			apply_theme(theme_id, accent)
		else:
			_layout()


## Switches to theme `id` (one of ModernTheme.IDS) with its accent number, at the scale of the current height.
func apply_theme(id: String, accent_index: int = 0) -> void:
	assert(id in ModernTheme.IDS, "unknown modern theme: " + id)
	theme_id = id
	accent = accent_index
	ui_scale = maxf(size.y / 720.0, 0.25) if size.y > 0.0 else 1.0
	theme = ModernTheme.make(id, accent_index, ui_scale)
	for control: Control in _sized:
		control.custom_minimum_size = (_sized[control] as Vector2) * ui_scale
	for box: BoxContainer in _separations:
		box.add_theme_constant_override("separation", roundi(float(_separations[box]) * ui_scale))
	for control: Control in _icons:
		var spec: Array = _icons[control]
		var tex := ModernIcons.texture(spec[0], roundi(float(spec[1]) * ui_scale))
		if control is Button:
			(control as Button).icon = tex
		else:
			(control as TextureRect).texture = tex
			(control as TextureRect).self_modulate = ModernTheme.tokens(id)["ticker_text"]  # the ticker's icon
	_stars.star_px = 14.0 * ui_scale
	_stars.update_minimum_size()
	_refresh_rail()
	_refresh_speeds()
	_layout()


## Shows the school's numbers: "school" (String), "stars" (float), "money", "money_change", "day", "students",
## "capacity" (int), "speed" (int, 0 = paused) and "ticker" (String).
func show_state(state: Dictionary) -> void:
	_state = state
	_set_text("school", String(state.get("school", "")))
	if not is_equal_approx(_stars.value, float(state.get("stars", 0.0))):
		_stars.value = float(state.get("stars", 0.0))
	_set_text("stars", "%.2f" % float(state.get("stars", 0.0)))
	_set_text("money", Ledger.format_money(int(state.get("money", 0))))
	var change := int(state.get("money_change", 0))
	_set_text("money_change", ("+" if change >= 0 else "-") + Ledger.format_money(absi(change)) + " today")
	var change_label := _labels["money_change"] as Label
	var variation: StringName = &"MutedLabel" if change >= 0 else &"NegativeLabel"
	if change_label.theme_type_variation != variation:
		change_label.theme_type_variation = variation
	_set_text("day", "Day %d" % int(state.get("day", 0)))
	_set_text("students", "%d / %d" % [int(state.get("students", 0)), int(state.get("capacity", 0))])
	var msg := String(state.get("ticker", ""))
	_set_text("ticker", msg)
	_ticker.visible = not msg.is_empty()
	var speed := int(state.get("speed", 1))
	if speed != _speed_now:
		_speed_now = speed
		_refresh_speeds()


## The text of one of the HUD's fields: "school", "stars", "money", "money_change", "day", "students", "ticker",
## or the card's "name", "cost", "upkeep", "seats", "needs", "description", "category".
func text_of(key: String) -> String:
	var label: Label = _labels.get(key, _cells.get(key))
	return label.text if label != null else ""


## Gives the HUD the building data for the rail and card (null clears them).
func set_model(model: ModernBuildModel) -> void:
	_model = model
	close_card()


func category() -> String:
	return _category


func current_def() -> BuildingDef:
	return _def


## Opens the rail category `id` (see ModernBuildModel.CATEGORIES) and its first building; the open one again
## closes it. Staff does not open a card: it asks WorldView for the hire menu.
func open_category(id: String) -> void:
	if id == ModernBuildModel.STAFF:
		_set_category("")
		action_requested.emit("staff")
		return
	_set_category("" if id == _category else id)


func close_card() -> void:
	_set_category("")


## Picks building family number `index` of the open category.
func select_family(index: int) -> void:
	if index < 0 or index >= _families.size():
		return
	_family = index
	var defs: Array[BuildingDef] = _families[index]["defs"]
	select_def(defs[0].id)
	_refresh_items()


## Shows the card of building `def_id` (one of the open family's sizes).
func select_def(def_id: String) -> void:
	if _model == null or _family < 0:
		return
	_def = _model.session.catalog.get_def(def_id)
	if _def == null:
		return
	var card := _model.card(_def, _families[_family])
	_set_text("name", card["name"])
	_set_text("cost", Ledger.format_money(int(card["cost"])))
	_set_text("upkeep", Ledger.format_money(int(card["upkeep"])))
	_set_text("seats", str(card["seats"]) if int(card["seats"]) > 0 else "-")
	_set_text("needs", card["needs"])
	var missing: PackedStringArray = card["locked"]
	_set_text("description", card["description"])
	_locked_note.text = "Build first: " + ", ".join(missing) if not missing.is_empty() else ""
	_locked_note.visible = not missing.is_empty()
	_place.disabled = not bool(card["can_place"])
	_clear(_size_row)
	_size_row.visible = not (card["sizes"] as Array).is_empty()
	for entry: Dictionary in card["sizes"]:
		var btn := _button("SelectedButton" if entry["selected"] else "Button", String(entry["label"]))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		if entry["locked"]:
			btn.modulate.a = 0.55
			btn.tooltip_text = "Locked: build its prerequisites first"
		btn.pressed.connect(select_def.bind(String(entry["def_id"])))
		_size_row.add_child(btn)
	_preview.show_model(BuildingCatalog.glb_path(_model.session.import_dir, _def.mesh_exterior)
			if not _def.mesh_exterior.is_empty() else "")
	_layout()


func _set_category(id: String) -> void:
	_category = id
	_family = -1
	_def = null
	_families.clear()
	if _model != null and not id.is_empty():
		_families = _model.families(id)
	_card.visible = not id.is_empty() and _model != null
	if _card.visible:
		var label := ""
		for cat in ModernBuildModel.CATEGORIES:
			if cat["id"] == id:
				label = cat["label"]
		_set_text("category", label)
		_rebuild_items()
		if not _families.is_empty():
			select_family(0)
	_refresh_rail()
	_layout()


func _rebuild_items() -> void:
	_clear(_items)
	for i in _families.size():
		var chip := _button("Button", String(_families[i]["name"]))
		chip.pressed.connect(select_family.bind(i))
		_items.add_child(chip)
	_refresh_items()


# Takes the children out of the layout now and frees them (one of them may be the button being pressed).
func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _refresh_items() -> void:
	for i in _items.get_child_count():
		var chip := _items.get_child(i) as Button
		if chip != null:
			chip.theme_type_variation = &"SelectedButton" if i == _family else &"Button"


func _refresh_rail() -> void:
	for id: String in _rail_buttons:
		(_rail_buttons[id] as Button).theme_type_variation = &"RailSelectedButton" if id == _category else &"RailButton"


func _refresh_speeds() -> void:
	for speed: int in _speed_buttons:
		(_speed_buttons[speed] as Button).theme_type_variation = &"SelectedButton" if speed == _speed_now else &"Button"


func _set_text(key: String, text: String) -> void:
	var label: Label = _labels.get(key, _cells.get(key))
	if label != null and label.text != text:
		label.text = text


# Places the four panels for the current size and scale.
func _layout() -> void:
	if _top == null or size.x <= 0.0:
		return
	var s := ui_scale
	var m := _MARGIN * s
	_top.position = Vector2(m, m)
	_top.size = Vector2(size.x - 2.0 * m, _BAR_HEIGHT * s)
	var below := m + _BAR_HEIGHT * s + 12.0 * s
	_rail.position = Vector2(m, below)
	_rail.custom_minimum_size.x = _RAIL_WIDTH * s
	_rail.size = Vector2(_RAIL_WIDTH * s, 0.0)
	_card.custom_minimum_size.x = _CARD_WIDTH * s
	_card.size = Vector2(_CARD_WIDTH * s, 0.0)
	_card.position = Vector2(size.x - m - _card.size.x, below)
	_ticker.size = Vector2.ZERO
	_ticker.position = Vector2((size.x - _ticker.size.x) * 0.5, size.y - m - _ticker.size.y)
	# The ticker's own size follows its text on the next frame; keep it centred then.
	if not _ticker.resized.is_connected(_centre_ticker):
		_ticker.resized.connect(_centre_ticker)


func _centre_ticker() -> void:
	_ticker.position = Vector2((size.x - _ticker.size.x) * 0.5, size.y - _MARGIN * ui_scale - _ticker.size.y)


# ---- building blocks ----

func _build_top_bar() -> void:
	_top = ModernPanel.new()
	_top.name = "TopBar"
	_top.set_padding(14, 6)
	var row := _hbox(14)
	_top.add_child(row)

	var school := _vbox(2)
	school.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	school.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_label := _label("HeadingLabel", "school")
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = 10.0  # lets the name shrink instead of widening the bar
	school.add_child(name_label)
	var stars_row := _hbox(6)
	_stars = StarRow.new()
	_stars.name = "StarRow"
	stars_row.add_child(_stars)
	stars_row.add_child(_label("MutedLabel", "stars"))
	school.add_child(stars_row)
	row.add_child(school)

	row.add_child(_stat("Money", "money", "money_change"))
	row.add_child(_stat("", "day"))
	row.add_child(_stat("Students", "students"))

	var speeds := PanelContainer.new()
	speeds.theme_type_variation = &"StatCell"
	var speed_row := _hbox(4)
	speeds.add_child(speed_row)
	var pause := _button("Button", "")
	_set_icon(pause, "pause", 18)
	pause.tooltip_text = "Pause (Space)"
	pause.pressed.connect(pause_requested.emit)
	_speed_buttons[0] = pause
	speed_row.add_child(pause)
	for i in _SPEEDS.size():
		var btn := _button("Button", "")
		_set_icon(btn, _SPEED_ICONS[i], 18)
		btn.tooltip_text = _SPEED_LABELS[i]
		btn.pressed.connect(speed_requested.emit.bind(_SPEEDS[i]))
		_speed_buttons[_SPEEDS[i]] = btn
		speed_row.add_child(btn)
	for btn: Button in _speed_buttons.values():
		_sized[btn] = Vector2(34, 34)
	row.add_child(speeds)

	var actions := _hbox(8)
	for spec in _ACTIONS:
		var btn := _button("RoundButton", "")
		_set_icon(btn, spec[1], 20)
		btn.tooltip_text = spec[2]
		btn.pressed.connect(action_requested.emit.bind(spec[0]))
		_sized[btn] = Vector2(40, 40)
		actions.add_child(btn)
	row.add_child(actions)


func _build_rail() -> void:
	_rail = ModernPanel.new()
	_rail.name = "BuildRail"
	_rail.set_padding(8, 10)
	var column := _vbox(6)
	_rail.add_child(column)
	for cat in ModernBuildModel.CATEGORIES:
		var btn := _button("RailButton", cat["label"])
		btn.name = String(cat["id"]).capitalize()
		_set_icon(btn, cat["icon"], 24)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = false
		btn.tooltip_text = cat["label"]
		_sized[btn] = Vector2(0, 58)
		btn.pressed.connect(open_category.bind(cat["id"]))
		_rail_buttons[cat["id"]] = btn
		column.add_child(btn)


func _build_card() -> void:
	_card = ModernPanel.new()
	_card.name = "BuildingCard"
	_card.set_padding(16, 14)
	var column := _vbox(10)
	_card.add_child(column)

	var head := _hbox(8)
	var category_label := _label("MutedLabel", "category")
	category_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(category_label)
	var close := _button("RoundButton", "")
	_set_icon(close, "close", 16)
	close.tooltip_text = "Close"
	_sized[close] = Vector2(30, 30)
	close.pressed.connect(close_card)
	head.add_child(close)
	column.add_child(head)

	_items_scroll = ScrollContainer.new()
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sized[_items_scroll] = Vector2(0, 66)
	_items = FlowContainer.new()
	_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.add_theme_constant_override("h_separation", 5)
	_items.add_theme_constant_override("v_separation", 5)
	_items_scroll.add_child(_items)
	column.add_child(_items_scroll)

	var name_label := _label("HeadingLabel", "name")
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(name_label)
	_size_row = _hbox(6)
	column.add_child(_size_row)

	_preview = BuildingPreview.new()
	_sized[_preview] = Vector2(0, 120)
	column.add_child(_preview)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for spec in [["Cost", "cost"], ["Upkeep", "upkeep"], ["Seats", "seats"], ["Needs", "needs"]]:
		var cell := PanelContainer.new()
		cell.theme_type_variation = &"StatCell"
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := _vbox(0)
		var caption := Label.new()
		caption.theme_type_variation = &"MutedLabel"
		caption.text = spec[0]
		v.add_child(caption)
		var value := Label.new()
		value.theme_type_variation = &"BoldLabel"
		value.name = String(spec[1]).capitalize()
		_cells[spec[1]] = value
		v.add_child(value)
		cell.add_child(v)
		grid.add_child(cell)
	column.add_child(grid)

	_description = _label("BodyLabel", "description")
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 4
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_description)
	_locked_note = Label.new()
	_locked_note.theme_type_variation = &"BoldLabel"
	_locked_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_locked_note)

	_place = _button("AccentButton", "Place building")
	_place.name = "PlaceButton"
	_sized[_place] = Vector2(0, 44)
	_place.pressed.connect(func() -> void:
		if _def != null:
			place_requested.emit(_def.id))
	column.add_child(_place)


func _build_ticker() -> void:
	_ticker = ModernPanel.new(true)
	_ticker.name = "Ticker"
	_ticker.set_padding(16, 9)
	var row := _hbox(8)
	var icon := TextureRect.new()
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.self_modulate = Color.WHITE
	_icons[icon] = ["info", 18]
	_sized[icon] = Vector2(18, 18)
	row.add_child(icon)
	var message := _label("TickerLabel", "ticker")
	message.custom_minimum_size.x = 0.0
	row.add_child(message)
	_ticker.add_child(row)
	_ticker.hide()


# A heading over a value: the Money, Day and Students blocks of the top bar. `extra` is a small line beside it.
func _stat(caption: String, key: String, extra: String = "") -> Control:
	var cell := PanelContainer.new()
	cell.theme_type_variation = &"StatCell"
	var v := _vbox(0)
	if not caption.is_empty():
		var cap := Label.new()
		cap.theme_type_variation = &"MutedLabel"
		cap.text = caption
		v.add_child(cap)
	var line := _hbox(6)
	line.add_child(_label("ValueLabel", key))
	if not extra.is_empty():
		var small := _label("MutedLabel", extra)
		small.size_flags_vertical = Control.SIZE_SHRINK_END
		line.add_child(small)
	v.add_child(line)
	cell.add_child(v)
	return cell


func _label(variation: StringName, key: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.name = key.capitalize().replace(" ", "")
	_labels[key] = label
	return label


func _button(variation: StringName, text: String) -> Button:
	var btn := Button.new()
	btn.theme_type_variation = variation
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	return btn


func _set_icon(btn: Button, icon_name: String, px: int) -> void:
	_icons[btn] = [icon_name, px]


func _hbox(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	_separations[box] = separation
	return box


func _vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	_separations[box] = separation
	return box
