# SPDX-License-Identifier: GPL-3.0-or-later
class_name UiScreen
extends Control
## An original UI screen built from the importer's <import>/ui/<screen>/layout.json: one UiWidget per
## widget (and per instance of a repeated widget), laid out on the original's 800x600 canvas.
## Letterboxed screens scale the whole canvas into the window. Anchored screens (the HUD and the menus
## hanging from it) keep each piece at the 800x600 scale but pin it to the left, centre or right edge
## and to the top or bottom, so a wide window shows more world between them.

## A widget was clicked: its layout name, and which instance (0 unless the widget repeats).
signal widget_pressed(widget_name: String, instance: int)

const CANVAS := Vector2(800, 600)
## Anchored screens and where their pieces split into left, centre and right (canvas x of the centre
## piece's left and right edges, for the top and the bottom half). From the HUD's measured bars.
const ANCHOR_BANDS := {
	"ingameui/hud": {"top": [323, 545], "bottom": [137, 611]},
}
const ANCHORED_SCREENS := [
	"ingameui/hud", "ingameui/buildmenu", "ingameui/hiremenu", "ingameui/objectsmenu",
	"ingameui/pathsmenu", "ingameui/havokmenu", "ingameui/buildingstats", "ingameui/staffstats",
	"ingameui/studentstats", "ingameui/decorationstats",
]

var screen_key := ""
var anchored := false
var _widgets := {}  # name -> Array[UiWidget] (one per instance)
var _textures := {}
var _dir := ""


## Loads <import_root>/ui/<screen_key>/layout.json; null (after push_error) when it's missing or bad.
## Give it PRESET_FULL_RECT anchors (or a size) where it's added.
static func load_screen(import_root: String, key: String) -> UiScreen:
	var dir := import_root.path_join("ui").path_join(key)
	var path := dir.path_join("layout.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("UiScreen: no layout for %s (%s)" % [key, path])
		return null
	var screen := UiScreen.new()
	screen._dir = dir
	screen.build(parsed, screen._load_texture)
	return screen


## Builds the widgets from a parsed layout; `textures` maps a screen-relative image path to a texture.
func build(layout: Dictionary, textures: Callable) -> void:
	screen_key = String(layout.get("screen", ""))
	name = screen_key.replace("/", "_").validate_node_name()
	anchored = screen_key in ANCHORED_SCREENS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in layout.get("widgets", []):
		var e: Dictionary = entry
		var wname := String(e.get("name", ""))
		var r: Array = e.get("rect", [0, 0, 0, 0])
		var offsets: Array[Vector2] = [Vector2.ZERO]
		if e.has("instances"):
			offsets.clear()
			for inst in e["instances"]:
				offsets.append(Vector2(float(inst[0]) - float(r[0]), float(inst[1]) - float(r[1])))
		var list: Array = []
		for i in offsets.size():
			var w := UiWidget.new()
			w.setup(e, textures, offsets[i])
			if offsets.size() > 1:
				w.name = "%s_%d" % [w.name, i]
			w.pressed.connect(widget_pressed.emit.bind(wname, i))
			add_child(w)
			list.append(w)
		_widgets[wname] = list
	relayout()


## The widget named in the layout (instance `i` of a repeated one), or null.
func widget(wname: String, i := 0) -> UiWidget:
	var list: Array = _widgets.get(wname, [])
	return list[i] if i < list.size() else null


## Every widget name of this screen.
func widget_names() -> Array:
	return _widgets.keys()


## Window position of a canvas point for a widget anchored like the one given (tests and labels).
func to_screen(canvas: Vector2, like: UiWidget = null) -> Vector2:
	var s := _scale()
	if not anchored:
		return (size - CANVAS * s) * 0.5 + canvas * s
	var at := like.canvas_origin if like != null else canvas
	var bottom := at.y + (like.size.y if like != null else 0.0) * 0.5 >= CANVAS.y * 0.5
	var bands: Array = ANCHOR_BANDS.get(screen_key, {}).get("bottom" if bottom else "top", [CANVAS.x / 3.0, CANVAS.x * 2.0 / 3.0])
	var x := canvas.x * s
	if at.x >= float(bands[1]):
		x = size.x - (CANVAS.x - canvas.x) * s
	elif at.x >= float(bands[0]):
		x = size.x * 0.5 + (canvas.x - CANVAS.x * 0.5) * s
	var y := size.y - (CANVAS.y - canvas.y) * s if bottom else canvas.y * s
	return Vector2(x, y)


func _scale() -> float:
	if size.x <= 0.0 or size.y <= 0.0:
		return 1.0
	return minf(size.x / CANVAS.x, size.y / CANVAS.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		relayout()


## Places every widget for the current size (call after resizing outside the scene tree).
func relayout() -> void:
	var s := _scale()
	for list in _widgets.values():
		for w in list:
			(w as UiWidget).scale = Vector2(s, s)
			(w as UiWidget).position = to_screen(w.canvas_origin, w)


func _load_texture(rel: String) -> Texture2D:
	if _textures.has(rel):
		return _textures[rel]
	var img := Image.load_from_file(_dir.path_join(rel))
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_textures[rel] = tex
	return tex
