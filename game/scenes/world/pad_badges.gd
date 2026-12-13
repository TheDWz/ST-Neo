# SPDX-License-Identifier: GPL-3.0-or-later
extends Control
## The pad's button icons on the original HUD, while a pad is in use (PadGlyphs.active): X right of the top-left
## buttons and Y left of the top-right ones, level with them. While the pad has a group open, LB and RB follow its
## button outward, and A and B hang off the open menu's lowest item. The chord highlight gets an outline.

const SIZE := 28.0  # canvas units
const GAP := 2.0
const _OUTLINE := Color(1.0, 0.95, 0.45)

var _hud: UiScreen
var _menus: Node  # PadMenus
var _ends := {}  # group button -> [left end x, right end x, middle y] of its buttons (canvas)


func setup(hud: UiScreen, menus: Node, groups: Dictionary) -> void:
	_hud = hud
	_menus = menus
	for button: int in groups:
		var left := INF
		var right := -INF
		var middle := 0.0
		for n: String in groups[button]:
			var w := hud.widget(n)
			left = minf(left, w.canvas_origin.x)
			right = maxf(right, w.canvas_origin.x + w.size.x)
			middle = w.canvas_origin.y + w.size.y / 2.0
		_ends[button] = [left, right, middle]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5  # over the menus, which are the HUD's later siblings; under the tooltip


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _hud == null or not PadGlyphs.active():
		return
	var s := _hud.widget("StucturesButton").scale.x
	for button: int in _ends:
		var ends: Array = _ends[button]
		var left := button == JOY_BUTTON_X  # the top-left bar: its group runs rightward
		var step := (SIZE + GAP) * (1.0 if left else -1.0)
		var bar := Rect2(ends[0], 0.0, ends[1] - ends[0], 2.0 * ends[2])  # pins the icons to the bar's side
		var x: float = ends[1] + GAP if left else ends[0] - GAP - SIZE
		var y: float = ends[2] - SIZE / 2.0
		_draw_icon("x" if left else "y", _rect(Vector2(x, y), bar))
		if _menus.group == button:
			# Reading left to right it is LB then RB, so on the right bar they sit in the opposite order to the steps.
			_draw_icon("lb", _rect(Vector2(x + (step if left else 2.0 * step), y), bar))
			_draw_icon("rb", _rect(Vector2(x + (2.0 * step if left else step), y), bar))
	var focus: UiWidget = _menus.focused
	if _menus.chord >= 0 and focus != null:
		draw_rect(_screen_rect(focus).grow(2.0 * s), _OUTLINE, false, 2.0 * s)
	if _menus.group >= 0:
		var lowest := Rect2()
		for w: UiWidget in _menus.items.call(_menus.groups[_menus.group][_menus.opener]):
			var r := _screen_rect(w)
			if lowest.size == Vector2.ZERO or r.end.y > lowest.end.y:
				lowest = r
		if lowest.size != Vector2.ZERO:
			var icon := Vector2(SIZE, SIZE) * s
			# Tucked onto the menu's edge: up into the item's own margin, so they hang off it rather than float.
			var at := Vector2(lowest.position.x, lowest.end.y - 0.15 * lowest.size.y)
			_draw_icon("a", Rect2(at, icon))
			_draw_icon("b", Rect2(at + Vector2(icon.x + GAP * s, 0), icon))


# The window rect of an icon whose top-left is at canvas point `canvas` on the HUD, anchored as `piece` is.
func _rect(canvas: Vector2, piece: Rect2) -> Rect2:
	var at := _hud.to_screen(canvas, piece)
	return Rect2(at, Vector2(SIZE, SIZE) * _hud.widget("StucturesButton").scale.x)


func _draw_icon(button: String, rect: Rect2) -> void:
	var tex := PadGlyphs.texture(button)
	if tex != null:
		draw_texture_rect(tex, rect, false)


func _screen_rect(w: UiWidget) -> Rect2:
	return Rect2(w.position, w.size * w.scale)
