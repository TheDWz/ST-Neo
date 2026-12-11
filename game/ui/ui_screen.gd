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
const _SHELL_ROW_HEIGHT := 36
const STATS_LIST_ROWS := 10
const _STATS_ROW_HEIGHT := 17
const _STATS_LIST_SCREENS := [
	"ingameui/allbuildingsmenu", "ingameui/allstaffmenu", "ingameui/allstudentsmenu",
]
const _BOTTOM_RIGHT_SCREENS := [
	"ingameui/buildingstats", "ingameui/decorationstats", "ingameui/staffstats",
	"ingameui/studentstats", "ingameui/commandstudentmenu",
]
const _GRAPHS_SCREENS := ["ingameui/graphsmenu", "ingameui/financesmenu", "ingameui/graphsdialog"]
const _TOP_LEFT_SCREENS := [
	"ingameui/buildmenu", "ingameui/hiremenu", "ingameui/havokmenu", "ingameui/spawnstudentmenu",
	"ingameui/objectsmenu", "ingameui/pathsmenu",
]
## Anchored screens and where their pieces split into left, centre and right (canvas x of the centre
## piece's left and right edges, for the top and the bottom half). From the HUD's measured bars.
const ANCHOR_BANDS := {
	"ingameui/hud": {"top": [323, 545], "bottom": [137, 611]},
}
const ANCHORED_SCREENS := [
	"ingameui/hud", "ingameui/buildmenu", "ingameui/hiremenu", "ingameui/objectsmenu",
	"ingameui/pathsmenu", "ingameui/optionsmenu", "ingameui/havokmenu", "ingameui/spawnstudentmenu",
	"ingameui/buildinglistmenu",
] + _STATS_LIST_SCREENS + _BOTTOM_RIGHT_SCREENS + _GRAPHS_SCREENS
const _HUD_ZOOM_IMAGES := {
	"zoom_in_z1": [9, 10], "zoom_in_z2": [7, 8],
	"zoom_out_z0": [0, 6], "zoom_out_z1": [4, 5],
}

var screen_key := ""
var anchored := false
var _widgets := {}  # name -> Array[UiWidget] (one per instance)
var _texts := {}  # name -> Label, from the layout's measured text fields
var _text_rects := {}  # name -> Rect2 on the canvas
var _text_offsets := {}  # name -> Vector2 offset on the canvas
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
	screen.build(parsed, screen._load_texture, func(rel: String) -> Font:
		var f := import_root.path_join(rel)
		return load(f) as Font if FileAccess.file_exists(f) else null)
	return screen


## Builds the widgets from a parsed layout; `textures` maps a screen-relative image path to a texture,
## `fonts` an import-relative font path to a Font (text fields use the default font without it).
func build(layout: Dictionary, textures: Callable, fonts := Callable()) -> void:
	screen_key = String(layout.get("screen", ""))
	name = screen_key.replace("/", "_").validate_node_name()
	anchored = screen_key in ANCHORED_SCREENS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in layout.get("widgets", []):
		var e: Dictionary = entry
		if String(e.get("position_source", "")) == "unused":
			continue  # art the retail game never shows (or only at other resolutions)
		var wname := String(e.get("name", ""))
		if screen_key == "ingameui/hud":
			e = _hud_entry(e, wname)
		elif screen_key == "shell/instantaction" and wname == "hilite":
			e = _instant_action_highlights(e)
		elif screen_key == "ingameui/buildmenu":
			if wname == "slidebutton":
				e = _build_slideout(e, layout["widgets"])
			elif wname == "build_small":
				e = _repeat_menu_entry(e, wname, 2)  # A/B vending machines share the small icon.
			elif wname == "locked":
				match e["container"]:
					"_builddrop.bin":
						wname = "locked_size"
						e = _repeat_menu_entry(e, wname, 3)
					"_buildslideout.bin":
						wname = "locked_icon"
						e = _repeat_menu_entry(e, wname, 10)
		elif screen_key == "ingameui/objectsmenu":
			if String(e.get("container", "")) == "_plantsslideout.bin":
				if wname in ["button_caddy", "nubright"]:
					wname = "plant_" + wname  # The objects slideout uses the same names.
					e = e.duplicate()
					e["name"] = wname
				if wname == "plant_button_caddy":
					e = _repeat_menu_entry(e, wname, 9)
				elif wname == "dropbutton":
					e = _repeat_menu_entry(e, wname, 3)
				elif e.get("kind") == "button":
					e = _repeat_menu_entry(e, wname, 2)  # A family's row icon reappears in its dropdown.
			elif wname == "button_caddy":
				e = _repeat_menu_entry(e, wname, 10)
		elif screen_key == "ingameui/hiremenu" and String(e.get("container", "")) == "_hiredialog.bin":
			if wname == "faces":
				e = e.duplicate()
				e["kind"] = "variants"  # UIFaceID indexes these frames in record order.
			elif wname == "nub":
				e = e.duplicate()
				wname = "candidate_nub"
				e["name"] = wname
		elif screen_key in _STATS_LIST_SCREENS and wname == "highlight":
			e = _stats_list_highlights(e)
		elif (screen_key == "ingameui/studentstats" and wname == "background") \
				or (screen_key == "ingameui/allstudentsmenu" and wname == "dialog_background"):
			e = e.duplicate()
			e["kind"] = "variants"
		elif screen_key == "ingameui/studentstats" and wname == "graph":
			e = e.duplicate()
			# Four stat bars followed by the six bars on the personality page.
			var rows: Array = e["instances"].duplicate()
			var rect: Array = e["rect"]
			for i in 6:
				rows.append([rect[0], int(rect[1]) + 38 * i, rect[2], rect[3]])
			e["instances"] = rows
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
	if screen_key == "ingameui/decorationstats" and widget("background") != null:
		move_child(widget("background"), 0)
	if screen_key == "ingameui/pathsmenu":
		for panel in ["LawnBackground", "PathBackground"]:
			if widget(panel) != null:
				move_child(widget(panel), 0)
	if screen_key == "ingameui/hud" and widget("stars") != null and widget("startray") != null:
		move_child(widget("startray"), widget("stars").get_index())
	if screen_key.begins_with("shell/"):
		_order_shell_art()
	for t in layout.get("texts", []):
		if screen_key == "ingameui/buildingstats" and t["name"] == "occupants":
			var students: Dictionary = t.duplicate()
			students["name"] = "student_occupants"
			var rect: Array = t["rect"]
			students["rect"] = [rect[0], int(rect[1]) + 77, rect[2], 116]
			_add_text(students, fonts)
			t = t.duplicate()
			t["rect"] = [rect[0], int(rect[1]) + 11, rect[2], 54]
		_add_text(t, fonts)
	relayout()


# Importer 9 supplies alternating highlight/normal trays, each with all or no stars filled.
# Derive ten half-star fill levels from the normal gold tray over the empty tray.
static func _hud_entry(entry: Dictionary, wname: String) -> Dictionary:
	if wname == "stars" and entry.get("frames", []).size() == 10:
		var fill: Dictionary = entry["frames"][1]
		var frames: Array[Dictionary] = []
		for i in 10:
			var frame: Dictionary = fill.duplicate(true)
			for layer: Dictionary in frame["layers"]:
				for field in ["rect", "src"]:
					layer[field][2] = roundi(float(layer[field][2]) * (i + 1) / 10.0)
			frames.append(frame)
		entry = entry.duplicate()
		entry["frames"] = frames
	elif wname == "background":
		entry = entry.duplicate()
		entry["kind"] = "variants"
	elif wname == "reportcard":
		entry = entry.duplicate()
		entry["kind"] = "button"  # The card itself is the alpha-tested hit area.
		entry.erase("states")
	elif wname.begins_with("rotate_") and wname.ends_with("_over"):
		entry = entry.duplicate(true)
		entry["states"]["normal"] = {}  # All three source frames are highlights.
	elif _HUD_ZOOM_IMAGES.has(wname):
		entry = entry.duplicate(true)
		var images: Array = _HUD_ZOOM_IMAGES[wname]
		var states := ["hover", "pressed"]
		for i in states.size():
			for layer: Dictionary in entry["states"][states[i]]["layers"]:
				layer["image"] = String(layer["image"]).get_base_dir().path_join("%d.png" % images[i])
	return entry


# The import has one highlight frame. The Instant Action notebook repeats it on three
# selectable rows, which have a 36 px pitch on the 800x600 canvas.
static func _instant_action_highlights(entry: Dictionary) -> Dictionary:
	var button := entry.duplicate()
	var rect: Array = entry["rect"]
	button["kind"] = "toggle"
	button["hit_rect"] = rect
	button["frames"] = [{}, entry["frames"][0]]
	var rows: Array = []
	for i in 3:
		rows.append([rect[0], int(rect[1]) + i * _SHELL_ROW_HEIGHT, rect[2], rect[3]])
	button["instances"] = rows
	return button


static func _stats_list_highlights(entry: Dictionary) -> Dictionary:
	var button := entry.duplicate()
	var rect: Array = entry["rect"]
	button["kind"] = "button"
	button["hit_rect"] = rect
	var art: Dictionary = entry["frames"][0]
	button["states"] = {"normal": {}, "hover": art, "pressed": art}
	var rows: Array = []
	for i in STATS_LIST_ROWS:
		rows.append([rect[0], int(rect[1]) + i * _STATS_ROW_HEIGHT, rect[2], rect[3]])
	button["instances"] = rows
	return button


# One caddy per icon. The academic row is the longest and supplies the column positions.
static func _build_slideout(entry: Dictionary, widgets: Array) -> Dictionary:
	var row := entry.duplicate()
	var rect: Array = entry["rect"]
	var columns: Array[int] = []
	for icon: Dictionary in widgets:
		if String(icon["name"]).begins_with("Acad_"):
			columns.append(int(icon["rect"][0]))
	columns.sort()
	var instances: Array = []
	for x in columns:
		instances.append([int(rect[0]) + x - columns[0], rect[1], rect[2], rect[3]])
	if not instances.is_empty():
		row["instances"] = instances
	return row


static func _repeat_menu_entry(entry: Dictionary, wname: String, count: int) -> Dictionary:
	var repeated := entry.duplicate()
	repeated["name"] = wname
	var instances := []
	instances.resize(count)
	instances.fill(entry["rect"])
	repeated["instances"] = instances
	return repeated


func _order_shell_art() -> void:
	var background := widget("Background")
	if background == null:
		background = widget("background")
	if background != null:
		move_child(background, 0)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if screen_key == "shell/tutorial":
		var dialog := widget("dialog")
		if dialog != null:
			move_child(dialog, 1)
			dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE


## The widget named in the layout (instance `i` of a repeated one), or null.
func widget(wname: String, i := 0) -> UiWidget:
	var list: Array = _widgets.get(wname, [])
	return list[i] if i < list.size() else null


## Shows `value` in the measured text field `field` (empty hides it). False if the screen has no such field.
func set_text(field: String, value: String) -> bool:
	var label: Label = _texts.get(field)
	if label == null:
		return false
	label.text = value
	label.visible = not value.is_empty()
	return true


## The label of a text field, or null (tooltips and hints move it with the mouse).
func text_label(field: String) -> Label:
	return _texts.get(field)


func _add_text(t: Dictionary, fonts: Callable) -> void:
	var r: Array = t.get("rect", [0, 0, 0, 0])
	var label := Label.new()
	label.name = ("text_" + String(t.get("name", ""))).validate_node_name()
	label.size = Vector2(float(r[2]), float(r[3]))
	label.horizontal_alignment = {"center": HORIZONTAL_ALIGNMENT_CENTER, "right": HORIZONTAL_ALIGNMENT_RIGHT}.get(
			String(t.get("align", "left")), HORIZONTAL_ALIGNMENT_LEFT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color.from_string(String(t.get("color", "#ffffff")), Color.WHITE))
	label.add_theme_font_size_override("font_size", int(t.get("size", 16)))
	var field := String(t["name"])
	if fonts.is_valid():
		var font: Font = fonts.call(String(t.get("font", "")))
		if font != null:
			label.add_theme_font_override("font", font)
	if screen_key == "shell/instantaction" and field == "map_list_rows":
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var font_height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
		label.add_theme_constant_override("line_spacing", _SHELL_ROW_HEIGHT - roundi(font_height))
	if screen_key == "shell/creditsscreen" and field == "credits_scroll":
		label.add_theme_color_override("font_outline_color", Color("#87432a"))
		label.add_theme_constant_override("outline_size", 3)
	if screen_key == "ingameui/hud" and field in ["reportcard_percents", "reportcard_grades"]:
		label.add_theme_constant_override("line_spacing", 16 - roundi(label.get_theme_font("font").get_height(16)))
	if screen_key == "ingameui/hud" and field == "tooltip":
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 2)
	if screen_key in _STATS_LIST_SCREENS and field in ["list_rows", "thoughts_rows"]:
		_text_row_pitch(label, _STATS_ROW_HEIGHT)
	if screen_key == "ingameui/commandstudentmenu" and field == "command_rows":
		_text_row_pitch(label, 21)
	if screen_key == "ingameui/financesmenu" and (field.ends_with("_labels") or field.ends_with("_values")):
		_text_row_pitch(label, 13)
	if field in ["occupants", "student_occupants"]:
		_text_row_pitch(label, 16)
	label.visible = false
	add_child(label)
	_texts[field] = label
	_text_rects[field] = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


static func _text_row_pitch(label: Label, pitch: int) -> void:
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	label.add_theme_constant_override("line_spacing", pitch - roundi(height))


## Every widget name of this screen.
func widget_names() -> Array:
	return _widgets.keys()


## Window position of the canvas point `canvas`, anchored by the piece it belongs to (`piece`, a canvas
## rect): its centre picks the left, centre or right band and the top or bottom half.
func to_screen(canvas: Vector2, piece: Rect2) -> Vector2:
	var s := _scale()
	if not anchored:
		return (size - CANVAS * s) * 0.5 + canvas * s
	if screen_key in _TOP_LEFT_SCREENS:
		return canvas * s
	if screen_key in _STATS_LIST_SCREENS or screen_key in _GRAPHS_SCREENS or screen_key == "ingameui/buildinglistmenu":
		return Vector2(size.x - (CANVAS.x - canvas.x) * s, canvas.y * s)
	if screen_key in _BOTTOM_RIGHT_SCREENS:
		return size - (CANVAS - canvas) * s
	var mid := piece.get_center()
	var bottom := mid.y >= CANVAS.y * 0.5
	var bands: Array = ANCHOR_BANDS.get(screen_key, {}).get("bottom" if bottom else "top", [CANVAS.x / 3.0, CANVAS.x * 2.0 / 3.0])
	var x := canvas.x * s
	if mid.x >= float(bands[1]):
		x = size.x - (CANVAS.x - canvas.x) * s
	elif mid.x >= float(bands[0]):
		x = size.x * 0.5 + (canvas.x - CANVAS.x * 0.5) * s
	var y := size.y - (CANVAS.y - canvas.y) * s if bottom else canvas.y * s
	return Vector2(x, y)


## Shifts imported art and hit targets together, relative to their measured position.
func offset_widget(wname: String, offset: Vector2, instance := 0) -> void:
	var w := widget(wname, instance)
	w.canvas_offset = offset
	_place_widget(w, _scale())


## Moves a measured text field with its panel.
func offset_text(field: String, offset: Vector2) -> void:
	_text_offsets[field] = offset
	_place_text(field, _scale())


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
		for w: UiWidget in list:
			_place_widget(w, s)
	for field: String in _texts:
		_place_text(field, s)


func _place_widget(w: UiWidget, s: float) -> void:
	var origin := w.canvas_origin + w.canvas_offset
	w.scale = Vector2(s, s)
	w.position = (size - CANVAS * s) * 0.5 + origin * s if w.name == &"pause_overlay" \
			else to_screen(origin, Rect2(origin, w.size))


func _place_text(field: String, s: float) -> void:
	var label: Label = _texts[field]
	var r: Rect2 = _text_rects[field]
	r.position += _text_offsets.get(field, Vector2.ZERO) as Vector2
	label.scale = Vector2(s, s)
	label.position = (size - CANVAS * s) * 0.5 + r.position * s if field == "pause_subtitle" \
			else to_screen(r.position, r)


func _load_texture(rel: String) -> Texture2D:
	if _textures.has(rel):
		return _textures[rel]
	var img := Image.load_from_file(_dir.path_join(rel))
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_textures[rel] = tex
	return tex
