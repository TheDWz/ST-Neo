# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPathsWindow
extends ModernWindow
## The modern Paths card (the original's Paths and Landscape menus in one): Paths | Lawns | Clear Area. Paths is a
## grid of the 16 path swatches, Lawns has grass and flowers, Clear Area starts erasing. It shows the state it is
## given (`set_state`) and reports the swatch pressed as `action_requested`: "path0".."path15", "grass",
## "flowers" or "erase"; WorldView starts the painting, as for the original's menus. The mode tabs (Brush, Line,
## Area, Smart) report "mode_brush", "mode_line", "mode_box" or "mode_smart". On a short screen (`set_compact`) the
## card is wider and its swatches smaller, eight to a row, so all sixteen show without scrolling.

const PATH_COUNT := 16  # the walkway_NN.png textures
const SEGMENTS := ["paths", "lawns", "clear"]
const _PATH_DIR := "textures/pathtextures"
const _LAWN_DIR := "textures/lawntextures"

const _WIDTH := 380.0
const _COMPACT_WIDTH := 480.0
const _SWATCH := 76.0
const _COMPACT_SWATCH := 48.0
const _MODE_IDS: PackedStringArray = ["brush", "line", "box", "smart"]
const _MODE_LABELS: PackedStringArray = ["Brush", "Line", "Area", "Smart"]
var _state: Dictionary = {}
var _tabs: Tabs
var _pages: Array[Control] = []
var _path_title: Label
var _path_grid: GridContainer
var _lawn_row: HBoxContainer
var _modes: Tabs
var _swatches: Dictionary = {}  # action id -> Button
var _captions: Dictionary = {}  # "grass" / "flowers" -> the Label under its swatch
var _built_for := "\n"  # the import dir the swatches were made for ("\n": none yet)


func _init() -> void:
	super._init("Ground", "Paths and lawns", _WIDTH)
	name = "PathsWindow"
	set_close_sound("ingameui/buildmenu", "close")
	_tabs = tabs(PackedStringArray(["Paths", "Lawns", "Clear Area"]))
	_tabs.selected.connect(func(i: int) -> void:
		_show_page(i)
		if i == 2:
			action_requested.emit("erase"))
	body.add_child(_tabs)
	# How a drag paints, as the original's mode row: WorldView.PAINT_MODES.
	_modes = tabs(PackedStringArray(_MODE_LABELS))
	_modes.selected.connect(func(i: int) -> void: action_requested.emit("mode_" + _MODE_IDS[i]))
	_modes.select(0, false)
	body.add_child(_modes)
	_path_title = label("BoldLabel", "")
	_path_grid = grid(4, 6, 6)
	var paths := vbox(8)
	paths.add_child(_path_title)
	paths.add_child(_path_grid)
	var lawns := vbox(8)
	lawns.add_child(label("BoldLabel", "Lawns"))
	_lawn_row = hbox(8)
	lawns.add_child(_lawn_row)
	var hint := label("BodyLabel", "Drag across paths and lawns to clear them. Done stops.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for page: Control in [paths, lawns, hint]:
		body.add_child(page)
		_pages.append(page)
	_show_page(0)


## The segment shown: 0 Paths, 1 Lawns, 2 Clear Area (shown only: Clear Area starts erasing when it is pressed).
func set_segment(i: int) -> void:
	_tabs.select(i, false)
	_show_page(i)


func segment() -> int:
	return _tabs.index


## The paint mode shown as picked: "brush", "line", "box" or "smart".
func mode() -> String:
	return _MODE_IDS[_modes.index]


## Picks mode `i` (0 Brush, 1 Line, 2 Area, 3 Smart), as the player does.
func press_mode(i: int) -> void:
	_modes.select(i)


## The swatch that starts `id` ("path3", "grass", "flowers"), or null.
func swatch(id: String) -> Button:
	return _swatches.get(id)


## The line under the lawn swatch `id` ("grass", "flowers"): its name and cost.
func caption(id: String) -> String:
	return (_captions[id] as Label).text


func path_title() -> String:
	return _path_title.text


## `state`: "path_cost", "grass_cost", "flower_cost" and "paint" (the id of the swatch being painted with, "erase",
## or "" when nothing is). Swatch pictures come from the player's import (`import_dir`); without one they are plain.
func set_state(state: Dictionary) -> void:
	_state = state
	if import_dir != _built_for:
		_build_swatches()
	_path_title.text = "Paths, %s each" % Ledger.format_money(int(state.get("path_cost", 0)))
	_sync_title()
	for id: String in _swatches:
		var button := _swatches[id] as Button
		var variation: StringName = &"SwatchSelectedButton" if id == String(state.get("paint", "")) else &"SwatchButton"
		if button.theme_type_variation != variation:
			button.theme_type_variation = variation
	for id: String in ["grass", "flowers"]:
		var cost := int(state.get("grass_cost" if id == "grass" else "flower_cost", 0))
		(_captions[id] as Label).text = "%s, %s" % [id.capitalize(), Ledger.format_money(cost)]


func set_compact(on: bool) -> void:
	if on == is_compact():
		return
	super.set_compact(on)
	width_px = _COMPACT_WIDTH if on else _WIDTH
	_path_grid.columns = 8 if on else 4
	_path_title.visible = not on  # the title says it instead (_sync_title)
	_sync_title()
	var side := _COMPACT_SWATCH if on else _SWATCH
	for b: Button in _path_grid.get_children():
		sized(b, Vector2(side, side))


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:  # the inset follows the UI scale
		for b: Button in _swatches.values():
			for picture in b.get_children():
				_inset(picture as Control)


func _inset(picture: Control) -> void:
	var px := roundi(7.0 * ModernWindow.scale_of(self))  # beyond the swatch's border and its small corner radius
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, px)


func _show_page(i: int) -> void:
	for k in _pages.size():
		_pages[k].visible = k == i
	_sync_title()


# A compact card on its Paths page puts the cost line in its title, for the height.
func _sync_title() -> void:
	if _path_title != null:
		set_title("Ground", _path_title.text if is_compact() and _tabs.index == 0 and not _path_title.text.is_empty() \
				else "Paths and lawns")


func _build_swatches() -> void:
	_built_for = import_dir
	_swatches.clear()
	_captions.clear()
	clear(_path_grid)
	clear(_lawn_row)
	for style in PATH_COUNT:
		var id := "path%d" % style
		var b := _swatch(id, _PATH_DIR.path_join("walkway_%02d.png" % style), str(style + 1))
		var side := _COMPACT_SWATCH if is_compact() else _SWATCH
		sized(b, Vector2(side, side))
		b.tooltip_text = "Path style %d" % (style + 1)
		_path_grid.add_child(b)
	for pair in [["grass", "grass1.png"], ["flowers", "flowers01.png"]]:
		var b := _swatch(pair[0], _LAWN_DIR.path_join(pair[1]), String(pair[0]).capitalize())
		sized(b, Vector2(0, 84))
		var column := vbox(4)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(b)
		var line := label("BodyLabel", "")
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_captions[pair[0]] = line
		column.add_child(line)
		_lawn_row.add_child(column)


# A swatch button for `id` showing the import's picture `rel`, or a plain tile labelled `fallback` without one.
func _swatch(id: String, rel: String, fallback: String) -> Button:
	var b := button("", &"SwatchButton")
	b.clip_text = true
	var path := import_dir.path_join(rel)
	var img := Image.load_from_file(path) if not import_dir.is_empty() and FileAccess.file_exists(path) else null
	if img != null:
		# a TextureRect, not the button's icon: that one is tinted by the theme's text colour and keeps its size
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(img)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(picture)
		_inset(picture)
	else:
		b.text = fallback
	b.pressed.connect(action_requested.emit.bind(id))
	_swatches[id] = b
	return b
