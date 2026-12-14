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
## The pointer entered a widget (same names as widget_pressed).
signal widget_hovered(widget_name: String, instance: int)

const CANVAS := Vector2(800, 600)
## Every built screen is in this group, so a change of the scale settings can reach the ones on screen.
const GROUP := &"ui_screens"

## UI scale settings (UserSettings.apply sets them): never enlarge the canvas past 1:1 ("Original size"), or,
## when scaling up, use whole numbers only and draw them with sharp filtering.
static var original_size := false
static var whole_numbers := false

var screen_key := ""
## The import the interface sounds (UiSounds) come from; empty plays none.
var sound_root := ""
var _widgets := {}  # name -> Array[UiWidget] (one per instance)
var _texts := {}  # name -> Label, from the layout's measured text fields
var _text_rects := {}  # name -> Rect2 on the canvas
var _text_offsets := {}  # name -> Vector2 offset on the canvas
var _textures := {}
var _dir := ""


## Loads <import_root>/ui/<screen_key>/layout.json; null (after push_error) when it's missing or bad.
## Give it PRESET_FULL_RECT anchors (or a size) where it's added. A `container` (e.g. "rpsplash.bin") keeps
## only that container's widgets, for screens such as shell/splash that are shown one container at a time.
static func load_screen(import_root: String, key: String, container := "") -> UiScreen:
	var dir := import_root.path_join("ui").path_join(key)
	var path := ModContent.overlay(dir.path_join("layout.json"))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("UiScreen: no layout for %s (%s)" % [key, path])
		return null
	if not container.is_empty():
		parsed["widgets"] = (parsed.get("widgets", []) as Array).filter(
				func(e: Dictionary) -> bool: return String(e.get("container", "")) == container)
	var screen := UiScreen.new()
	screen._dir = dir
	screen.sound_root = import_root
	screen.build(parsed, screen._load_texture, func(rel: String) -> Font:
		var f := ModContent.overlay(import_root.path_join(rel))
		return load(f) as Font if FileAccess.file_exists(f) else null)
	return screen


## Builds the widgets from a parsed layout; `textures` maps a screen-relative image path to a texture,
## `fonts` an import-relative font path to a Font (text fields use the default font without it).
func build(layout: Dictionary, textures: Callable, fonts := Callable()) -> void:
	add_to_group(GROUP)
	screen_key = String(layout.get("screen", ""))
	name = screen_key.replace("/", "_").validate_node_name()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in layout.get("widgets", []):
		var e: Dictionary = entry
		var wname := String(e.get("name", ""))
		if String(e.get("position_source", "")) == "unused" and not ScreenFixups.keep_unused(screen_key, wname):
			continue  # art the retail game never shows (or only at other resolutions)
		e = ScreenFixups.fix_entry(screen_key, wname, e, layout["widgets"])
		wname = String(e.get("name", wname))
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
			var container := String(e.get("container", ""))
			w.hovered.connect(func() -> void:
				widget_hovered.emit(wname, i)
				UiSounds.play(sound_root, UiSounds.hover(screen_key, wname, container)))
			# Before widget_pressed, so the sound sees the widget's state from before the click.
			w.pressed.connect(func() -> void:
				UiSounds.play(sound_root, UiSounds.click(screen_key, wname, container, i, w.selected)))
			w.pressed.connect(widget_pressed.emit.bind(wname, i))
			add_child(w)
			list.append(w)
		_widgets[wname] = list
	ScreenFixups.after_build(self)
	for t in layout.get("texts", []):
		for text: Dictionary in ScreenFixups.fix_text(screen_key, t):
			_add_text(text, fonts)
	relayout()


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
	if t.get("bold", false):
		# The bitmap font has no bold face; a 1 px copy beside each glyph thickens it.
		label.add_theme_color_override("font_shadow_color", label.get_theme_color("font_color"))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 0)
		label.add_theme_constant_override("shadow_outline_size", 0)
	var field := String(t["name"])
	if fonts.is_valid():
		var font: Font = fonts.call(String(t.get("font", "")))
		if font != null:
			var spacing := int(t.get("spacing", 0))
			if spacing != 0:
				var spaced := FontVariation.new()
				spaced.base_font = font
				spaced.spacing_glyph = spacing
				font = spaced
			label.add_theme_font_override("font", font)
	ScreenFixups.style_text(screen_key, field, label)
	label.visible = false
	add_child(label)
	_texts[field] = label
	_text_rects[field] = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


## Every widget name of this screen.
func widget_names() -> Array:
	return _widgets.keys()


## Window position of the canvas point `canvas`, anchored by the piece it belongs to (`piece`, a canvas
## rect): its centre picks the left, centre or right band and the top or bottom half.
func to_screen(canvas: Vector2, piece: Rect2) -> Vector2:
	var s := _scale()
	var mode := ScreenFixups.anchor(screen_key)
	match mode:
		ScreenFixups.Anchor.LETTERBOX:
			return (size - CANVAS * s) * 0.5 + canvas * s
		ScreenFixups.Anchor.TOP_LEFT:
			return canvas * s
		ScreenFixups.Anchor.TOP_RIGHT:
			return Vector2(size.x - (CANVAS.x - canvas.x) * s, canvas.y * s)
		ScreenFixups.Anchor.BOTTOM_RIGHT:
			return size - (CANVAS - canvas) * s
	var mid := piece.get_center()
	var bottom := mid.y >= CANVAS.y * 0.5
	var bands := ScreenFixups.bands(screen_key, bottom)
	if bands.is_empty():
		bands = [CANVAS.x / 3.0, CANVAS.x * 2.0 / 3.0]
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


## Width of the window in canvas units (800 at 4:3, more on a wide window).
func visible_canvas_width() -> float:
	return size.x / _scale()


## The scale the canvas is drawn at (window pixels per canvas unit); what a piece added to the screen sizes itself by.
func canvas_scale() -> float:
	return _scale()


func _scale() -> float:
	if size.x <= 0.0 or size.y <= 0.0:
		return 1.0
	var fit := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	if original_size:
		return minf(fit, 1.0)
	return floorf(fit) if whole_numbers and fit >= 1.0 else fit


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		relayout()


## Relays out every screen in the tree: a screen built before the scale settings changed would otherwise keep its
## old scale, while a widget moved later (a build menu's slide-out row) gets the new one.
static func relayout_all() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		for screen: UiScreen in tree.get_nodes_in_group(GROUP):
			screen.relayout()


## Places every widget for the current size (call after resizing outside the scene tree).
func relayout() -> void:
	ScreenFixups.before_place(self)
	var s := _scale()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if whole_numbers and not original_size and s >= 1.0 \
			else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	for list in _widgets.values():
		for w: UiWidget in list:
			_place_widget(w, s)
	for field: String in _texts:
		_place_text(field, s)


func _place_widget(w: UiWidget, s: float) -> void:
	var origin := w.canvas_origin + w.canvas_offset
	w.scale = Vector2(s, s)
	if ScreenFixups.fills_window(screen_key, w.name):
		w.position = Vector2.ZERO
		return
	w.position = (size - CANVAS * s) * 0.5 + origin * s if ScreenFixups.letterboxed(w.name) \
			else to_screen(origin, Rect2(origin, w.size))


func _place_text(field: String, s: float) -> void:
	var label: Label = _texts[field]
	var r: Rect2 = _text_rects[field]
	r.position += _text_offsets.get(field, Vector2.ZERO) as Vector2
	label.scale = Vector2(s, s)
	label.position = (size - CANVAS * s) * 0.5 + r.position * s if ScreenFixups.letterboxed(field) \
			else to_screen(r.position, r)


func _load_texture(rel: String) -> Texture2D:
	if _textures.has(rel):
		return _textures[rel]
	var img := Image.load_from_file(ModContent.overlay(_dir.path_join(rel)))
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_textures[rel] = tex
	return tex
