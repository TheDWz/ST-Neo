# gdlint: disable=max-file-lines
# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernHud
extends Control
## The modern UI's in-game HUD (docs/modern_ui.md): a top bar, a build rail down the left, the building card on
## the right and the ticker pill at the bottom. It only shows what it is told (`show_state`, `set_model`) and
## reports what the player pressed (signals); WorldView connects those to the same handlers the original HUD
## uses, so there is no game logic here. Sizes are for a 720 px high window and scale with the window's height.

signal speed_requested(speed: int)
signal pause_requested
## "school", "newspaper", "finances", "objectives", "options" or "staff" (the round buttons and the rail's Staff), or
## "history" (a click on the ticker: the message history), "report" (a click on the school's name and stars: the
## school report), "focus" (the ticker's pin) or "paint_done" (the paint bar).
signal action_requested(action: String)
## A swatch of the Paths card was pressed: "path0".."path15", "grass", "flowers" or "erase", or a paint mode tab:
## "mode_brush", "mode_line", "mode_box" or "mode_smart" (ModernPathsWindow).
signal paint_requested(id: String)
signal place_requested(def_id: String)
## A button of the open selection window was pressed: its id (see ModernPersonWindow, ModernBuildingWindow).
signal window_action(id: String)
## The player closed the open window (its close button, or by opening a rail category over a side window).
signal window_closed

const _SPEEDS: Array[int] = [1, 2, 4]  # the 1x / 2x / 3x buttons, as the clock's speeds
const _SPEED_ICONS: Array[String] = ["play", "fast", "faster"]
const _SPEED_LABELS: Array[String] = ["Speed 1x (1)", "Speed 2x (2)", "Speed 3x (3)"]
const _ACTIONS: Array[Array] = [
	["school", "school", "School (L)", "StaffStatsButton"],
	["newspaper", "newspaper", "Newspaper", "newspaper"], ["finances", "finances", "Finances", "GraphsButton"],
	["objectives", "objectives", "Objectives (O)", "ObjectivesButton"],
			["options", "options", "Options (Esc)", "SaveButton"],
]
# The original's widget (screen key, name) each rail category sounds like (UiSounds).
const _RAIL_SOUNDS := {
	"academic": ["ingameui/buildmenu", "academic_button"], "admin": ["ingameui/buildmenu", "admin_button"],
	"athletic": ["ingameui/buildmenu", "athletic_button"], "fun": ["ingameui/buildmenu", "fun_button"],
	"food": ["ingameui/buildmenu", "food_button"], "restrooms": ["ingameui/buildmenu", "toilet_button"],
	"grounds": ["ingameui/hud", "ObjectsButton"], "paths": ["ingameui/hud", "PathsButton"],
			"staff": ["ingameui/hud", "HireStaffButton"],
}
const _MARGIN := 16.0
const _BAR_HEIGHT := 64.0
const _RAIL_WIDTH := 84.0
const _CARD_WIDTH := 330.0
const _COMPACT_CARD_WIDTH := 640.0  # a short screen: the list and the details side by side

## Below this many px of safe height at scale 1, windows and dialogs open over the top bar, compact.
const SHORT_SCREEN_PX := 520.0
var theme_id := ModernTheme.ids[0]
var accent := 0
var ui_scale := 1.0
## Root of the player's import: where the interface sounds are (WorldView sets it).
var import_dir := ""

## WorldView's PadMenus: the badges follow its open group and highlight (set_pad_menus).
var pad_menus: Node = null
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
var _paths_card: ModernPathsWindow
var _card_split: BoxContainer
var _card_compact := false
var _paint_bar: ModernPaintBar
var _pin: Button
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
var _window: ModernWindow = null  # the open window, see open_window
var _modal := false
var _dim: ColorRect
var _dialog: ModernWindow = null  # the open modal window (settings, save, hire, pop-ups), see open_dialog
var _dialog_dim: ColorRect
var _pad_focus := false  # the buttons take Godot focus: a pad is in use (see sync_pad_focus)
var _actions: Dictionary = {}  # the top bar's action id -> Button
var _badges: ModernPadBadges
var _badge_slot: Control  # the room in the top bar for the Y, LB and RB badges
var _window_token: Control  # stands for "a window is open" in the pad's WINDOW pseudo-group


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
			for poly in fill_polygons(star, step, size.y, i, clampf(value - i, 0.0, 1.0)):
				draw_colored_polygon(poly, accent)

	## The pieces of star `i` (its outline `star`, cell width `step`, height `height`) filled to `part` (0-1) of the way.
	## shortcut: a sliver under 2% of a cell or under half a pixel of area is dropped, since the engine rejects the
	## degenerate polygon it clips to ("triangulation failed"); a cut that small is not visible anyway.
	static func fill_polygons(star: PackedVector2Array, step: float, height: float, i: int, part: float) -> Array:
		var out := []
		if part < 0.02:
			return out
		var clip := PackedVector2Array([Vector2(step * i, 0), Vector2(step * (i + part), 0),
				Vector2(step * (i + part), height), Vector2(step * i, height)])
		for poly in Geometry2D.intersect_polygons(star, clip):
			var area := 0.0
			for k in poly.size():
				area += poly[k].cross(poly[(k + 1) % poly.size()])
			if absf(area) * 0.5 >= 0.5:
				out.append(poly)
		return out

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
	_paths_card = ModernPathsWindow.new()
	_paths_card.closed.connect(close_card)
	_paths_card.action_requested.connect(paint_requested.emit)
	_paint_bar = ModernPaintBar.new()
	_labels["paint"] = _paint_bar.text_label
	_paint_bar.done_pressed.connect(action_requested.emit.bind("paint_done"))
	_paint_bar.resized.connect(_centre_ticker)
	_card.resized.connect(_centre_ticker)  # the bar moves aside for a card that grows under it
	_paths_card.resized.connect(_centre_ticker)
	_sized[_paint_bar.done] = Vector2(0, 44)
	_sized[_paint_bar.text_label] = Vector2(220, 0)  # steady while the stroke's numbers change
	for control: Control in [_top, _rail, _card, _paths_card, _ticker, _paint_bar]:
		add_child(control)
	_window_token = Control.new()
	_window_token.name = "PadWindowToken"
	_window_token.hide()
	add_child(_window_token)
	_badges = ModernPadBadges.new()
	_badges.hud = self
	add_child(_badges)
	# The card and rail are as tall as their content, which changes as text wraps and buildings are picked.
	for panel: ModernPanel in [_rail, _card, _paths_card]:
		panel.minimum_size_changed.connect(func() -> void: panel.size.y = 0.0)
	_card.hide()
	_paths_card.hide()


func _ready() -> void:
	apply_theme(theme_id, accent)
	get_tree().node_added.connect(_on_node_added)


# Every frame: the buttons take focus while a pad is in use and give it back to the mouse.
func _process(_delta: float) -> void:
	sync_pad_focus()


## Makes the HUD's buttons, and those of the windows open in it, focusable while a pad is in use (PadGlyphs.active) and
## not otherwise, so the mouse and touch play as before and a click leaves no focus ring. WorldView calls it
## before it hands a pad event to PadMenus.
func sync_pad_focus() -> void:
	var on := PadGlyphs.active()
	if on == _pad_focus:
		return
	_pad_focus = on
	ModernStyle.set_pad_focus(self, on)
	_badge_slot.custom_minimum_size.x = ModernPadBadges.slot_width(theme_id, ui_scale) if on else 0.0


func _on_node_added(node: Node) -> void:
	if _pad_focus and is_ancestor_of(node):
		ModernStyle.set_one_pad_focus(node, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _top != null:
		var s := _wanted_scale()
		if absf(s - ui_scale) > 0.001:
			apply_theme(theme_id, accent)
		else:
			_layout()


## Switches to theme `id` (one of ModernTheme.ids) with its accent number, at the scale of the current height.
func apply_theme(id: String, accent_index: int = 0) -> void:
	assert(id in ModernTheme.ids, "unknown modern theme: " + id)
	theme_id = id
	accent = accent_index
	ui_scale = _wanted_scale() if size.y > 0.0 else 1.0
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
	if _pad_focus:
		_badge_slot.custom_minimum_size.x = ModernPadBadges.slot_width(theme_id, ui_scale)
	_stars.star_px = 14.0 * ui_scale
	_stars.update_minimum_size()
	for key in ["money_change", "stars"]:  # the top bar's extras: a touch screen's width goes to bigger buttons
		(_labels[key] as Label).visible = not UiMetrics.is_touch()
	for win: ModernWindow in [_window, _dialog]:
		if win != null:  # back to the HUD's theme; _layout gives it its own again if it must be smaller
			win.theme = null
			win.remove_meta("fit_scale")
	_refresh_rail()
	_refresh_speeds()
	_layout()


## Shows the school's numbers: "school" (String), "stars" (float), "money", "money_change", "day", "students",
## "capacity" (int), "speed" (int, 0 = paused) and "ticker" (String); "ticker_focus" (bool: the message points at a
## building, which shows the pin), and for painting "paint" (the id of the swatch in use, "" for none), "paint_text"
## (the paint bar's line) and "paint_button" (its button, "Done"; a hire or move is "place" with a "Cancel" button), and
## the Paths card's "path_cost", "grass_cost" and "flower_cost".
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
	if _ticker.visible == msg.is_empty():
		_ticker.visible = not msg.is_empty()
		_centre_ticker()  # the cards stop above it or get their height back
	_pin.visible = bool(state.get("ticker_focus", false))
	var paint := String(state.get("paint", ""))
	_paint_bar.visible = not paint.is_empty()
	if _paint_bar.text_label.text != String(state.get("paint_text", "")):
		_paint_bar.text_label.text = String(state.get("paint_text", ""))
		_paint_bar.size = Vector2.ZERO  # shrinks to the new line
	_paint_bar.done.text = String(state.get("paint_button", "Done"))
	_paths_card.import_dir = import_dir
	_paths_card.set_state(state)
	var speed := int(state.get("speed", 1))
	if speed != _speed_now:
		_speed_now = speed
		_refresh_speeds()


## The text of one of the HUD's fields: "school", "stars", "money", "money_change", "day", "students", "ticker",
## or the card's "name", "cost", "upkeep", "seats", "needs", "description", "category", or the paint bar's "paint".
func text_of(key: String) -> String:
	var label: Label = _labels.get(key, _cells.get(key))
	return label.text if label != null else ""


## Gives the HUD the building data for the rail and card (null clears them).
func set_model(model: ModernBuildModel) -> void:
	_model = model
	close_card()
	# A mod's new rail tabs (ModernBuildModel.categories), before Paths.
	var column := _rail_buttons[ModernBuildModel.PATHS].get_parent() as Container
	for cat in _categories():
		if not _rail_buttons.has(cat["id"]):
			_add_rail_button(cat, column)
			column.move_child(_rail_buttons[cat["id"]], _rail_buttons[ModernBuildModel.PATHS].get_index())
	if theme_id in ModernTheme.ids:
		apply_theme(theme_id, accent)  # sizes and icons for the new buttons


func category() -> String:
	return _category


func current_def() -> BuildingDef:
	return _def


## Opens the rail category `id` (see ModernBuildModel.CATEGORIES) and its first building; the open one again
## closes it. Staff does not open a card: it asks WorldView for the hire menu. Paths opens on `segment` (0 Paths,
## 1 Lawns) when given: asking for the other segment of the open card switches to it.
func open_category(id: String, segment := -1) -> void:
	if _window != null and not id.is_empty():
		close_window()
	if id == ModernBuildModel.STAFF:
		_set_category("")
		action_requested.emit("staff")
		return
	if id == ModernBuildModel.PATHS and id == _category and segment >= 0 and segment != _paths_card.segment():
		_paths_card.set_segment(segment)
		return
	_set_category("" if id == _category else id)
	if _category == ModernBuildModel.PATHS and segment >= 0:
		_paths_card.set_segment(segment)


func close_card() -> void:
	_set_category("")


## Shows `win` (any ModernWindow) over the world: centred near the top with the world dimmed behind it when
## `modal`, otherwise at the right where the build card is (it takes the card's place while open). Replaces
## the window already open.
func open_window(win: ModernWindow, modal := false) -> void:
	_drop_window()
	_window = win
	_modal = modal
	win.import_dir = import_dir
	win.closed.connect(close_window)
	if modal:
		_dim = ColorRect.new()
		_dim.name = "Dim"
		_dim.color = Color(0, 0, 0, 0.28)
		_dim.mouse_filter = Control.MOUSE_FILTER_STOP
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_dim)
	add_child(win)
	win.minimum_size_changed.connect(func() -> void: win.size.y = 0.0)
	_show_cards()
	_layout()


## The open window, or null.
func window() -> ModernWindow:
	return _window


## Closes the open window (the build card comes back if a category is open) and reports `window_closed`.
func close_window() -> void:
	if _window != null:
		_drop_window()
		window_closed.emit()


func _drop_window() -> void:
	if _window == null:
		return
	_window.hide()
	_window.queue_free()
	_window = null
	if _dim != null:
		_dim.queue_free()
		_dim = null
	_show_cards()


## Shows the selected student, staff member or building in a side window, built from `state` (what
## StatsPanels.window_state returns); a state of the same kind updates the window in place.
func show_selection(state: Dictionary) -> void:
	var building := String(state.get("kind", "")) == "building"
	if _window == null or _modal or building != (_window is ModernBuildingWindow):
		open_window(ModernBuildingWindow.new() if building else ModernPersonWindow.new())
		_window.action_requested.connect(window_action.emit)
	_window.set_state(state)


## Closes the selection window without reporting it (the selection is already gone).
func close_selection() -> void:
	if not _modal:  # a modal window is a report, not the selection
		_drop_window()


## Shows `win` as a modal window: centred near the top over a dimmed world. It has its own slot, so the
## selection window (refreshed as the world changes) leaves it alone. Replaces the dialog already open.
func open_dialog(win: ModernWindow) -> void:
	close_dialog()
	_dialog = win
	win.import_dir = import_dir
	win.closed.connect(close_dialog)
	_dialog_dim = ColorRect.new()
	_dialog_dim.name = "DialogDim"
	_dialog_dim.color = Color(0, 0, 0, 0.28)
	_dialog_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dialog_dim)
	add_child(win)
	win.minimum_size_changed.connect(func() -> void: win.size.y = 0.0)
	_layout()


## The open modal window, or null.
func dialog() -> ModernWindow:
	return _dialog


## Closes the modal window, if one is open (nothing is reported: its own signals say what happened).
func close_dialog() -> void:
	if _dialog == null:
		return
	_dialog.hide()
	_dialog.queue_free()
	_dialog = null
	_dialog_dim.queue_free()
	_dialog_dim = null


# ---- the pad (PadMenus): the groups, chords and items it moves through, and the badges ----

## Hands the HUD the pad's menus; its badges show the open group and the highlight.
func set_pad_menus(menus: Node) -> void:
	pad_menus = menus
	_badges.menus = menus


## PadMenus.groups: X the rail's categories, Y the top bar's actions, and under `window_key` the placeholder for a
## window no group opened.
func pad_groups(window_key: int) -> Dictionary:
	return {JOY_BUTTON_X: _rail_buttons.values(),
			JOY_BUTTON_Y: _ACTIONS.map(func(spec: Array) -> Button: return _actions[spec[0]]),
			window_key: [_window_token]}


## PadMenus.chords: X cycles Objectives and the message history (the ticker, while it shows), Y the pause and speed
## buttons and Newspaper.
func pad_chords() -> Dictionary:
	return {
		JOY_BUTTON_X: func() -> Array: return _shown([_actions["objectives"], _ticker]),
		JOY_BUTTON_Y: func() -> Array: return _shown([_speed_buttons[0], _speed_buttons[1], _speed_buttons[2],
				_speed_buttons[4], _actions["newspaper"]]),
	}


func _shown(list: Array) -> Array:
	return list.filter(func(c: Control) -> bool: return c.is_visible_in_tree())


## Whether the pad's menu `opener` (a rail button, a top bar action, or the window placeholder) has its card
## or window open.
func pad_is_open(opener: Control) -> bool:
	if opener == _window_token:
		return (_dialog != null and not _dialog is ModernPadControlsWindow) or _window != null
	for id: String in _rail_buttons:
		if _rail_buttons[id] == opener:
			if id == ModernBuildModel.STAFF:
				return _dialog is ModernHireWindow
			return _category == id and (_card.visible or _paths_card.visible)
	for id: String in _actions:
		if _actions[id] == opener:
			match id:
				"school":
					return _window is ModernSchoolWindow
				"newspaper":
					return _window is ModernNewspaperWindow
				"finances":
					return _window is ModernFinancesWindow
				"objectives":
					return _window is ModernObjectivesWindow
				"options":
					return _dialog is ModernSettingsWindow or _dialog is ModernSaveWindow
	return false


## The card or window the pad's highlight moves in: the dialog, else the window, else the open card; null for none.
func pad_scope() -> Control:
	if _dialog != null:
		return _dialog
	if _window != null:
		return _window
	if _card.visible:
		return _card
	return _paths_card if _paths_card.visible else null


## What the highlight can rest on in the scope: its buttons, sliders and fields that show and are on, in reading order
## (the close button last, so a card or window starts on its first real choice).
func pad_items() -> Array:
	var out: Array = []
	var close: Array = []
	var scope := pad_scope()
	for c: Node in (scope.find_children("*", "Control", true, false) if scope != null else []):
		var control := c as Control
		if not control.is_visible_in_tree():
			continue
		if (c is BaseButton and not (c as BaseButton).disabled) or c is HSlider or c is LineEdit:
			(close if c.name == "Close" else out).append(c)
	return out + close


## Closes the card and every window (the pad's B and LB / RB).
func pad_close_all() -> void:
	close_dialog()
	close_window()
	close_card()


func pad_rail() -> Control:
	return _rail


func pad_top() -> Control:
	return _top


func pad_badge_slot() -> Control:
	return _badge_slot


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
	_set_text("seats", (str(card["seats"]) if int(card["seats"]) > 0 else "-")
			+ (" " + String(card["subject"]) if not String(card.get("subject", "")).is_empty() else ""))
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


# The build card or the Paths card shows for the open category, unless a window has taken their place.
func _show_cards() -> void:
	var open := not _category.is_empty() and _window == null
	_card.visible = open and _model != null and _category != ModernBuildModel.PATHS
	_paths_card.visible = open and _category == ModernBuildModel.PATHS


func _set_category(id: String) -> void:
	_category = id
	_family = -1
	_def = null
	_families.clear()
	if _model != null and not id.is_empty():
		_families = _model.families(id)
	_show_cards()
	if _card.visible:
		var label := ""
		for cat in _categories():
			if cat["id"] == id:
				label = cat["label"]
		_set_text("category", label)
		_rebuild_items()
		if not _families.is_empty():
			select_family(0)
	_refresh_rail()
	_layout()


# The chip list is as tall as its chips, up to 250 (at scale 1) or 45% of the card: a long one (Grounds has ~80)
# shows many rows and scrolls with a visible bar.
func _fit_items() -> void:
	if _items_scroll == null:
		return
	# Side by side, the list may take the card's height less its header and Place button; stacked, under half.
	var cap := _card.max_height - 130.0 * ui_scale if _card_compact else minf(250.0 * ui_scale, _card.max_height * 0.45)
	_items_scroll.custom_minimum_size.y = clampf(_items.get_combined_minimum_size().y, minf(66.0 * ui_scale, cap), cap)


# A short screen: the build card puts its list beside the details and drops the model preview (placing shows the
# building itself) so the price and the Place button show without scrolling.
func _set_card_compact(on: bool) -> void:
	if on == _card_compact or _card_split == null:
		return
	_card_compact = on
	_card_split.vertical = not on
	_items_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	_preview.visible = not on
	_description.max_lines_visible = 2 if on else 4


func _rebuild_items() -> void:
	_clear(_items)
	for i in _families.size():
		var chip := _button("Button", String(_families[i]["name"]))
		_sound(chip, "ingameui/buildmenu", "", "icons/icons.bin")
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


func _wanted_scale() -> float:
	return UiMetrics.scale_for(size.y, UiMetrics.safe_rect(size).size)


# Places the four panels for the current size and scale.
func _layout() -> void:
	if _top == null or size.x <= 0.0:
		return
	var s := ui_scale
	var m := _MARGIN * s
	var safe := UiMetrics.safe_rect(size)  # inside camera cutouts and rounded corners
	var left := safe.position.x
	var right := safe.end.x
	_top.position = Vector2(left + m, safe.position.y + m)
	_top.size = Vector2(safe.size.x - 2.0 * m, _BAR_HEIGHT * s)
	var below := safe.position.y + m + _BAR_HEIGHT * s + 12.0 * s
	_rail.position = Vector2(left + m, below)
	_rail.custom_minimum_size.x = _RAIL_WIDTH * s
	_rail.size = Vector2(_RAIL_WIDTH * s, 0.0)
	_set_card_compact(safe.size.y / s < SHORT_SCREEN_PX)
	var card_width := _COMPACT_CARD_WIDTH if _card_compact else _CARD_WIDTH
	_card.custom_minimum_size.x = card_width * s
	_card.size = Vector2(card_width * s, 0.0)
	_card.position = Vector2(right - m - _card.size.x, below)
	var centre := (left + right) * 0.5
	var bottom := safe.end.y - m
	_rail.max_height = bottom - below
	_card.max_height = bottom - below
	_paths_card.max_height = bottom - below
	_paths_card.set_compact(safe.size.y / s < SHORT_SCREEN_PX)  # before its width: compact is wider
	_paths_card.custom_minimum_size.x = _paths_card.width_px * s
	_paths_card.size = Vector2(_paths_card.width_px * s, 0.0)
	_paths_card.position = Vector2(right - m - _paths_card.size.x, below)
	_fit_items()
	# A short screen (a phone in landscape) gives windows and dialogs the top bar's height too: they open over it.
	var short := safe.size.y / s < SHORT_SCREEN_PX
	var win_top := safe.position.y + m if short else below
	if _window != null:
		var ws := _fit_window(_window, safe)
		_window.set_compact(short)
		_window.max_height = bottom - win_top
		_window.custom_minimum_size.x = _window.width_px * ws
		_window.size = Vector2(_window.width_px * ws, 0.0)
		_window.position = Vector2(centre - _window.size.x * 0.5, win_top) if _modal \
				else Vector2(right - m - _window.size.x, win_top)
	if _dialog != null:
		var ds := _fit_window(_dialog, safe)
		_dialog.set_compact(short)
		_dialog.max_height = bottom - win_top
		_dialog.custom_minimum_size.x = _dialog.width_px * ds
		_dialog.size = Vector2(_dialog.width_px * ds, 0.0)
		_dialog.position = Vector2(centre - _dialog.size.x * 0.5, win_top)
	_ticker.size = Vector2.ZERO
	_centre_ticker()
	# The ticker's own size follows its text on the next frame; keep it centred then.
	if not _ticker.resized.is_connected(_centre_ticker):
		_ticker.resized.connect(_centre_ticker)


# A window wider than the safe area at the HUD's scale gets a smaller scale of its own (its own theme) so it fits;
# returns the scale it has.
func _fit_window(win: ModernWindow, safe: Rect2) -> float:
	var ws := minf(ui_scale, (safe.size.x - 2.0 * _MARGIN * ui_scale) / win.width_px)
	if ws >= ui_scale - 0.001:
		if win.has_meta("fit_scale"):  # the screen grew back: drop the smaller theme
			win.theme = null
			win.remove_meta("fit_scale")
		return ui_scale
	if not win.has_meta("fit_scale") or absf(float(win.get_meta("fit_scale")) - ws) > 0.001:
		win.set_meta("fit_scale", ws)
		win.theme = ModernTheme.make(theme_id, accent, ws)
	return ws


func _centre_ticker() -> void:
	var safe := UiMetrics.safe_rect(size)
	_ticker.position = Vector2((safe.position.x + safe.end.x - _ticker.size.x) * 0.5,
			safe.end.y - _MARGIN * ui_scale - _ticker.size.y)
	# the paint bar sits above the ticker (or at its place while there is no message)
	var bar_bottom := _ticker.position.y - 8.0 * ui_scale if _ticker.visible else safe.end.y - _MARGIN * ui_scale
	_paint_bar.position = Vector2((safe.position.x + safe.end.x - _paint_bar.size.x) * 0.5, bar_bottom - _paint_bar.size.y)
	for side: Control in [_card, _paths_card, _window]:  # on a wide screen the bar must not sit on an open card
		if side != null and side.visible and side.get_rect().intersects(_paint_bar.get_rect()):
			var free_left := safe.position.x + (_MARGIN * 2.0 + _RAIL_WIDTH) * ui_scale
			var free_right := side.position.x - _MARGIN * ui_scale
			_paint_bar.position.x = maxf(free_left, (free_left + free_right - _paint_bar.size.x) * 0.5)
	# A panel beside the world that the ticker pill would cover (a phone's wide screen) stops above it and scrolls
	# inside that space. A window or dialog keeps its height and draws over the pill, so it does not move under a finger.
	var bottom := safe.end.y - _MARGIN * ui_scale
	for panel: ModernPanel in [_rail, _card, _paths_card]:
		if panel == null:
			continue
		var covered := _ticker.visible and panel.position.x < _ticker.position.x + _ticker.size.x \
				and panel.position.x + panel.size.x > _ticker.position.x
		panel.max_height = (_ticker.position.y - 8.0 * ui_scale if covered else bottom) - panel.position.y


# ---- building blocks ----

func _build_top_bar() -> void:
	_top = ModernPanel.new()
	_top.name = "TopBar"
	_top.set_padding(14, 6)
	var row := _hbox(14)
	_top.add_child(row)

	# The name and stars are a flat button: a click opens the school report. Its text is laid out by the button's
	# own children (a Button does not size itself to them), so the block fills the button.
	var school_button := _button("Button", "")
	school_button.name = "SchoolButton"
	school_button.flat = true
	school_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	school_button.tooltip_text = "School report (R)"
	school_button.pressed.connect(action_requested.emit.bind("report"))
	row.add_child(school_button)
	var school := _vbox(2)
	school.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	school.alignment = BoxContainer.ALIGNMENT_CENTER
	school.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := _label("HeadingLabel", "school")
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = 10.0  # lets the name shrink instead of widening the bar
	school.add_child(name_label)
	var stars_row := _hbox(6)
	stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars = StarRow.new()
	_stars.name = "StarRow"
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_row.add_child(_stars)
	stars_row.add_child(_label("MutedLabel", "stars"))
	school.add_child(stars_row)
	school_button.add_child(school)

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
	_sound(pause, "ingameui/hud", "pause", "", 0, func() -> bool: return _speed_now == 0)
	pause.pressed.connect(pause_requested.emit)
	_speed_buttons[0] = pause
	speed_row.add_child(pause)
	for i in _SPEEDS.size():
		var btn := _button("Button", "")
		_set_icon(btn, _SPEED_ICONS[i], 18)
		btn.tooltip_text = _SPEED_LABELS[i]
		_sound(btn, "ingameui/hud", "radial", "", i, func() -> bool: return _speed_now == _SPEEDS[i])
		btn.pressed.connect(speed_requested.emit.bind(_SPEEDS[i]))
		_speed_buttons[_SPEEDS[i]] = btn
		speed_row.add_child(btn)
	for btn: Button in _speed_buttons.values():
		_sized[btn] = Vector2(34, 34)
	row.add_child(speeds)

	_badge_slot = Control.new()  # empty until a pad is in use: ModernPadBadges draws in it
	_badge_slot.name = "PadBadgeSlot"
	_badge_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_badge_slot)
	var actions := _hbox(8)
	for spec in _ACTIONS:
		var btn := _button("RoundButton", "")
		_actions[spec[0]] = btn
		_set_icon(btn, spec[1], 20)
		btn.tooltip_text = spec[2]
		_sound(btn, "ingameui/hud", spec[3])
		btn.pressed.connect(action_requested.emit.bind(spec[0]))
		_sized[btn] = Vector2(40, 40)
		actions.add_child(btn)
	row.add_child(actions)


func _build_rail() -> void:
	_rail = ModernPanel.new()
	_rail.name = "BuildRail"
	_rail.set_padding(8, 10)
	var column := _vbox(4)
	_rail.add_child(_rail.scroll_content(column))  # scrolls when the buttons are taller than the screen
	for cat in ModernBuildModel.CATEGORIES:
		_add_rail_button(cat, column)


func _add_rail_button(cat: Dictionary, column: Container, on_pressed := Callable()) -> void:
	var btn := _button("RailButton", cat["label"])
	btn.name = String(cat["id"]).capitalize()
	_set_icon(btn, cat["icon"], 24)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	btn.expand_icon = false
	btn.tooltip_text = cat["label"]
	var sound: Array = _RAIL_SOUNDS.get(cat["id"], _RAIL_SOUNDS["academic"])
	_sound(btn, sound[0], sound[1])
	_sized[btn] = Vector2(0, 52)
	btn.pressed.connect(on_pressed if on_pressed.is_valid() else open_category.bind(cat["id"]))
	_rail_buttons[cat["id"]] = btn
	column.add_child(btn)


## A code mod's own rail button (ModGame.add_rail_button): before Paths, calls `on_pressed`.
func add_custom_rail_button(id: String, label: String, icon: String, on_pressed: Callable) -> void:
	if _rail_buttons.has(id):
		return
	var column := _rail_buttons[ModernBuildModel.PATHS].get_parent() as Container
	_add_rail_button({"id": id, "label": label, "icon": icon}, column, on_pressed)
	column.move_child(_rail_buttons[id], _rail_buttons[ModernBuildModel.PATHS].get_index())


func _categories() -> Array[Dictionary]:
	return _model.categories() if _model != null else ModernBuildModel.CATEGORIES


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
	close.name = "Close"
	_set_icon(close, "close", 16)
	close.tooltip_text = "Close"
	_sound(close, "ingameui/buildmenu", "close")
	_sized[close] = Vector2(30, 30)
	close.pressed.connect(close_card)
	head.add_child(close)
	column.add_child(head)
	var content := _vbox(10)  # everything but the header scrolls when the card is taller than the screen
	column.add_child(_card.scroll_content(content))
	# The list over the details; on a short screen side by side (_set_card_compact).
	_card_split = BoxContainer.new()
	_card_split.vertical = true
	_separations[_card_split] = 10
	content.add_child(_card_split)
	var details := _vbox(10)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_items_scroll = TouchScroll.new()
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items = FlowContainer.new()
	_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items.add_theme_constant_override("h_separation", 5)
	_items.add_theme_constant_override("v_separation", 5)
	_items_scroll.add_child(_items)
	_items.minimum_size_changed.connect(_fit_items)
	_card_split.add_child(_items_scroll)
	_card_split.add_child(details)

	var name_label := _label("HeadingLabel", "name")
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(name_label)
	_size_row = _hbox(6)
	details.add_child(_size_row)

	_preview = BuildingPreview.new()
	_sized[_preview] = Vector2(0, 120)
	details.add_child(_preview)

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
	details.add_child(grid)

	_description = _label("BodyLabel", "description")
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 4
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_description)
	_locked_note = Label.new()
	_locked_note.theme_type_variation = &"BoldLabel"
	_locked_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_locked_note)

	_place = _button("AccentButton", "Place building")
	_place.name = "PlaceButton"
	_sound(_place, "ingameui/buildmenu", "build_button")
	_sized[_place] = Vector2(0, 44)
	_place.pressed.connect(func() -> void:
		if _def != null:
			place_requested.emit(_def.id))
	column.add_child(_place)  # outside the scrolling part: always visible


func _build_ticker() -> void:
	_ticker = ModernPanel.new(true)
	_ticker.name = "Ticker"
	_ticker.set_padding(16, 9)
	_ticker.tooltip_text = "Message history (H)"
	_ticker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_sound(_ticker, "ingameui/hud", "HistoryButton")
	var open_history := func() -> void:
		UiSounds.play(import_dir, UiSounds.click("ingameui/hud", "HistoryButton"))
		action_requested.emit("history")
	_ticker.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			open_history.call())
	_ticker.set_meta("pad_press", open_history)  # A on the pad's chord highlight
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
	_pin = _button("RoundButton", "")  # centres the camera on the building the message is about
	_set_icon(_pin, "pin", 18)
	_pin.tooltip_text = "Show where (F)"
	_sized[_pin] = Vector2(36, 36)
	_pin.pressed.connect(action_requested.emit.bind("focus"))
	_pin.hide()
	row.add_child(_pin)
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


# Makes `control` play the hover and click sounds of the original's widget `wname` on screen `key`.
func _sound(control: Control, key: String, wname: String, container := "", instance := 0,
		selected := Callable()) -> void:
	ModernWindow.hook_sound(control, func() -> String: return import_dir, key, wname, container, instance, selected)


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
