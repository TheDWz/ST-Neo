# SPDX-License-Identifier: GPL-3.0-or-later
class_name PadControlsPanel
extends Control
## The pad's controls, listed while the game is paused with a controller connected (ST-Neo's own text; the original
## has no such panel). The original UI's look: a dark green rounded box like the HUD's ticker, comixheavy_1 in the
## ticker's colour, drawn at the HUD's scale on the right of the screen so the PAUSE banner stays clear.
## The modern UI shows the same ROWS in a window (ModernPadControlsWindow).

const TITLE := "Controller"
## Each row: icon names (PadGlyphs.BUTTONS, or "+" between the buttons of a chord) and what they do.
const ROWS: Array = [
	[["x"], "Left-hand menus"],
	[["y"], "Right-hand menus"],
	[["lb", "rb"], "Switch menu in a group"],
	[["dpad", "left_stick"], "Move in a menu"],
	[["a"], "Press, place, hire"],
	[["b"], "Back, cancel"],
	[["dpad_down", "+", "x"], "Lower right buttons"],
	[["dpad_down", "+", "y"], "Speed, pause, news"],
	[["right_stick", "dpad"], "Move the view"],
	[["lb", "rb"], "Turn the view"],
	[["lt", "rt"], "Zoom out, in"],
	[["x"], "Placing: keep placing"],
	[["y"], "Placing: turn building"],
	[["view"], "Pause, resume"],
	[["menu"], "Game menu (Esc)"],
]

const _CANVAS_W := 250.0  # all in the HUD's 800x600 canvas units
const _TOP := 54.0
const _MARGIN := 4.0
const _PAD := 10.0
const _ROW := 23.0
const _ICON := 22.0  # the art has a margin, so a glyph reads about as tall as the text line
const _TEXT_X := 10.0 + 2.0 * _ICON + 14.0 + 5.0  # past the widest icon group (a d-pad chord)
const _TEXT_SIZE := 14
const _BOX := Color("#002810")
const _EDGE := Color("#583008")
const _INK := Color("#f1f6a9")

var _font: Font = ThemeDB.fallback_font


func _init() -> void:
	name = "PadControlsPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## `font`: the imported comixheavy_1 (null keeps the engine's).
func setup(font: Font) -> void:
	if font != null:
		_font = font


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## The box in canvas units: on the right, under the HUD's top bar.
func box_height() -> float:
	return _PAD * 2.0 + _ROW * (ROWS.size() + 1)


func _draw() -> void:
	var hud := get_parent() as UiScreen
	var s := hud.canvas_scale() if hud != null else minf(size.x / UiScreen.CANVAS.x, size.y / UiScreen.CANVAS.y)
	draw_set_transform(Vector2(size.x - (_CANVAS_W + _MARGIN) * s, _TOP * s), 0.0, Vector2(s, s))
	var style := StyleBoxFlat.new()
	style.bg_color = _BOX
	style.border_color = _EDGE
	style.set_border_width_all(2)
	style.set_corner_radius_all(9)
	draw_style_box(style, Rect2(0, 0, _CANVAS_W, box_height()))
	_text(Vector2(_PAD, _PAD + 14.0), TITLE.to_upper())
	for i in ROWS.size():
		var y := _PAD + _ROW * (i + 1)
		var x := _PAD
		for button: String in ROWS[i][0]:
			if button == "+":
				_text(Vector2(x + 1.0, y + 16.0), "+")
				x += 12.0
				continue
			var icon := PadGlyphs.texture(button)
			if icon != null:
				draw_texture_rect(icon, Rect2(x, y, _ICON, _ICON), false)
			x += _ICON + 1.0
		_text(Vector2(_TEXT_X, y + 16.0), String(ROWS[i][1]))


func _text(at: Vector2, text: String) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _TEXT_SIZE, _INK)
	# the bold the HUD's text fakes
	draw_string(_font, at + Vector2(1, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, _TEXT_SIZE, _INK)
