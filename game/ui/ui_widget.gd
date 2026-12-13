# SPDX-License-Identifier: GPL-3.0-or-later
class_name UiWidget
extends Control
## One widget of an original UI screen (see UiScreen): draws the layers of its current frame, on the
## 800x600 canvas scaled by its parent. Buttons show their normal, hover and pressed art; radio buttons
## stay pressed while `selected`; animations cycle by their frames' durations; others show `frame`.

signal pressed
## A disabled button was clicked (the hire button, whose refusal the ticker explains).
signal disabled_pressed
## The pointer entered the widget (once per entry, not while it rests there).
signal hovered

## Canvas position of this widget's top-left corner (its rect before scaling).
var canvas_origin := Vector2.ZERO
var canvas_offset := Vector2.ZERO
## Optional localized text displayed by the world HUD’s tooltip.
var popup_text := ""
## A live texture that can replace the widget's artwork, for the HUD's picture-in-picture.
var content_texture: Texture2D:
	set(value):
		if content_texture != value:
			content_texture = value
			queue_redraw()
## Fraction of the imported fill strip to draw from the left.
var fill_fraction := 1.0:
	set(value):
		fill_fraction = clampf(value, 0.0, 1.0)
		queue_redraw()
## Margins (left, top, right, bottom) of the art that keep their size while the rest stretches to `size` (zero: draw
## the art as it is). The full-screen interior's frame follows the window's edges this way.
var nine_margins := Vector4.ZERO
## "button", "toggle", "variants", "animation", "image", "region" (from layout.json).
var kind := "image"
## Shown frame for non-button widgets (variants such as report-card grades or star counts).
var frame := 0:
	set(v):
		frame = clampi(v, 0, maxi(_frames.size() - 1, 0))
		queue_redraw()
## A pressed-looking button that stays down (speed radio buttons, tabs).
var selected := false:
	set(v):
		selected = v
		queue_redraw()
## The pad's highlight (PadMenus) is on this widget: it shows its hover art, as under the mouse.
var pad_focused := false:
	set(v):
		pad_focused = v
		queue_redraw()
## A disabled button ignores clicks and draws dimmed.
var disabled := false:
	set(v):
		disabled = v
		modulate = Color(1, 1, 1, 0.5) if v else Color.WHITE
		queue_redraw()

var _frames: Array = []  # Array of Array of layers: {tex: Texture2D, rect: Rect2 (local), src: Rect2}
var _frame_ms: PackedFloat32Array = []
var _states := {}  # "normal"/"hover"/"pressed" -> Array of layers
var _hit := Rect2()  # local hit box from the frame rect, empty when the widget has none
var _hovered := false
var _held := false
var _elapsed := 0.0


## Builds the widget from one layout.json entry. `textures` loads a screen-relative PNG path.
func setup(entry: Dictionary, textures: Callable, offset := Vector2.ZERO) -> void:
	name = String(entry.get("name", "widget")).validate_node_name()
	kind = String(entry.get("kind", "image"))
	var r: Array = entry.get("rect", [0, 0, 0, 0])
	canvas_origin = Vector2(float(r[0]), float(r[1])) + offset
	size = Vector2(float(r[2]), float(r[3]))
	var hit: Array = entry.get("hit_rect", [])
	if hit.size() == 4:
		_hit = Rect2(Vector2(float(hit[0]), float(hit[1])) + offset - canvas_origin, Vector2(float(hit[2]), float(hit[3])))
		size = size.max(_hit.end)
	for fr in entry.get("frames", []):
		_frames.append(_layers(fr, textures, offset))
		_frame_ms.append(float((fr as Dictionary).get("ms", 0.0)))
	var states: Dictionary = entry.get("states", {})
	for key in states:
		_states[key] = _layers(states[key], textures, offset)
	mouse_filter = Control.MOUSE_FILTER_STOP if kind != "region" or _hit.has_area() else Control.MOUSE_FILTER_IGNORE
	set_process(kind == "animation" and _frames.size() > 1)


func _layers(view: Dictionary, textures: Callable, offset: Vector2) -> Array:
	var out: Array = []
	for lay in view.get("layers", []):
		var path := String(lay.get("image", ""))
		if path.is_empty():
			continue
		var tex: Texture2D = textures.call(path)
		if tex == null:
			continue
		var r: Array = lay["rect"]
		var s: Array = lay["src"]
		out.append({
			"tex": tex,
			"rect": Rect2(Vector2(float(r[0]), float(r[1])) + offset - canvas_origin, Vector2(float(r[2]), float(r[3]))),
			"src": Rect2(float(s[0]), float(s[1]), float(s[2]), float(s[3])),
		})
	return out


## The layers drawn right now.
func current_layers() -> Array:
	if kind == "button" and not _states.is_empty():
		if not disabled and (selected or (_held and _hovered)):
			return _states.get("pressed", [])
		# A finger never leaves, so its hover art would stick; the pad's highlight shows it.
		if not disabled and (pad_focused or (_hovered and not TouchInput.active)):
			return _states.get("hover", [])
		return _states.get("normal", [])
	if kind == "toggle" and _frames.size() == 2:
		return _frames[1 if selected else 0]
	return _frames[frame] if frame < _frames.size() else []


func _draw() -> void:
	if content_texture != null:
		draw_texture_rect(content_texture, Rect2(Vector2.ZERO, size), false)
		return
	for lay in current_layers():
		if nine_margins != Vector4.ZERO:
			var box := StyleBoxTexture.new()
			box.texture = lay["tex"]
			box.region_rect = lay["src"]
			box.texture_margin_left = nine_margins.x
			box.texture_margin_top = nine_margins.y
			box.texture_margin_right = nine_margins.z
			box.texture_margin_bottom = nine_margins.w
			draw_style_box(box, Rect2(Vector2.ZERO, size))
			continue
		var dest: Rect2 = lay["rect"]
		var src: Rect2 = lay["src"]
		dest.size.x *= fill_fraction
		src.size.x *= fill_fraction
		if dest.has_area():
			draw_texture_rect_region(lay["tex"], dest, src)


func _process(delta: float) -> void:
	# Godot re-enables processing on ready for any script with _process, so check kind here.
	if kind != "animation":
		return
	var ms := _frame_ms[frame] if frame < _frame_ms.size() else 0.0
	if ms <= 0.0:
		return
	_elapsed += delta * 1000.0
	while _elapsed >= ms:
		_elapsed -= ms
		frame = (frame + 1) % _frames.size()


## Clicks land on the hit box, or on a drawn pixel that isn't transparent.
func _has_point(point: Vector2) -> bool:
	if _hit.has_area():
		return _hit.has_point(point)
	for lay in current_layers():
		var rect: Rect2 = lay["rect"]
		if not rect.has_point(point):
			continue
		if not lay.has("img"):
			lay["img"] = (lay["tex"] as Texture2D).get_image()  # get_image copies: once per layer
		var img: Image = lay["img"]
		if img == null:
			return true
		var src: Rect2 = lay["src"]
		var px := Vector2i(src.position + point - rect.position)
		if px.x < img.get_width() and px.y < img.get_height() and img.get_pixelv(px).a > 0.05:
			return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hovered = true
		queue_redraw()
		hovered.emit()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hovered = false
		_held = false
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if kind not in ["button", "toggle"]:
		return
	if disabled:
		if not mb.pressed and _hovered:
			disabled_pressed.emit()
		return
	if mb.pressed:
		_held = true
	elif _held:
		_held = false
		# A finger that long-pressed (for the tooltip) or dragged lifts without pressing.
		if _hovered and (not TouchInput.active or TouchInput.is_tap()):
			pressed.emit()
	queue_redraw()
