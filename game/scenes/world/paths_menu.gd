# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Paths column: the path and lawn palettes, which start ground painting, and
## Clear Area, which starts erasing.

signal paint_requested(kind: String, style: int)
## A mode button of the bottom row: "box", "brush", "line" or "smart" (WorldView.PAINT_MODES).
signal mode_requested(mode: String)

const ERASE := "erase"
const _TIPS := {"paths": "Paths", "terrain": "Terrain", "dozer": "Clear Area"}
const _MODE_TIPS := {
	"mode_box": "Area", "mode_brush": "Free Brush", "mode_line": "Line Snap", "mode_smart": "Smart Baths",
}
const _MODES := {"mode_box": "box", "mode_brush": "brush", "mode_line": "line", "mode_smart": "smart"}
const _SLOTS := 16
# Lawn palette slots the sim can paint: grass1 and flowers01. The other six lawns stay disabled.
const _LAWN_KINDS := {0: GroundTiles.GRASS, 2: GroundTiles.FLOWERS}

var _screen: UiScreen
var _strings: StringTable
var _rules: SimRules
var _tool := ""


func setup(screen: UiScreen, import_dir: String) -> void:
	_screen = screen
	_strings = StringTable.load_from(import_dir, ["ui/slidedownmenu_popup_text.json", "ui/random_dialog_pupup_text.json"])
	for tool: String in _TIPS:
		_screen.widget(tool).popup_text = _strings.lookup(_TIPS[tool])
	for mode: String in _MODE_TIPS:
		_screen.widget(mode).popup_text = _strings.lookup(_MODE_TIPS[mode])
	_screen.widget("mode_brush").selected = true
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_session(session: BuildSession) -> void:
	set_open(false)
	_rules = session.rules if session != null else null


func set_open(open: bool) -> void:
	_screen.visible = open
	_show_tool("")


## Opens the path palette, as pressing the Paths tool does.
func show_paths() -> void:
	_show_tool("paths")


## Unmarks the chosen swatch (or Clear Area) once painting ends.
func clear_selection() -> void:
	for i in _SLOTS:
		_screen.widget("Path1", i).selected = false
	if _tool == "dozer":
		_show_tool("")


func _on_pressed(wname: String, instance: int) -> void:
	if not _screen.visible or _rules == null:
		return
	if _TIPS.has(wname):
		_show_tool("" if wname == _tool else wname)
		if _tool == "dozer":
			paint_requested.emit(ERASE, 0)
	elif wname == "close":
		_show_tool("")
	elif _MODES.has(wname):
		for mode: String in _MODES:
			_screen.widget(mode).selected = mode == wname
		mode_requested.emit(_MODES[wname])
	elif wname == "Path1" and not _screen.widget(wname, instance).disabled:
		clear_selection()
		_screen.widget(wname, instance).selected = true
		if _tool == "paths":
			paint_requested.emit(GroundTiles.PATH, instance)
		else:
			paint_requested.emit(_LAWN_KINDS[instance], 0)


func _show_tool(tool: String) -> void:
	_tool = tool
	for t: String in _TIPS:
		_screen.widget(t).selected = t == tool
	var paths := tool == "paths"
	var lawns := tool == "terrain"
	var path_panel := _screen.widget("PathBackground")
	var lawn_panel := _screen.widget("LawnBackground")
	path_panel.visible = paths
	lawn_panel.visible = lawns
	# The lawn palette is the path palette's top half moved down and its bottom row moved up.
	var top := Vector2(0, lawn_panel.canvas_origin.y - path_panel.canvas_origin.y) if lawns else Vector2.ZERO
	var bottom := \
			Vector2(0, lawn_panel.canvas_origin.y + lawn_panel.size.y - path_panel.canvas_origin.y - path_panel.size.y) \
			if lawns else Vector2.ZERO
	for i in _SLOTS:
		var slot := _screen.widget("Path1", i)
		slot.visible = paths or (lawns and i < _SLOTS / 2)
		slot.disabled = lawns and not _LAWN_KINDS.has(i)
		slot.selected = false
		_screen.offset_widget("Path1", top, i)
	_screen.offset_widget("close", top)
	_screen.widget("close").visible = paths or lawns
	for mode: String in _MODE_TIPS:
		_screen.offset_widget(mode, bottom)
		_screen.widget(mode).visible = paths or lawns
	var cost := _rules.path_cost if _rules != null else 0
	_screen.set_text("paths_title", _title("Paths, $%i each", cost) if paths else "")
	cost = _rules.grass_cost if _rules != null else 0
	_screen.set_text("lawns_title", _title("Lawns, $%i each", cost) if lawns else "")


# The .eng text is "Paths, %s each" with the money string ("$5"); the key, used without an import, has "$%i".
func _title(key: String, cost: int) -> String:
	return _strings.lookup(key).replace("$%i", "%s") % Ledger.format_money(cost)
