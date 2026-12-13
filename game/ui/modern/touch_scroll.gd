# SPDX-License-Identifier: GPL-3.0-or-later
class_name TouchScroll
extends ScrollContainer
## A ScrollContainer a finger can drag from anywhere inside it, buttons included. Godot only scrolls from a drag
## that starts on a control which lets touch pass, and a Button keeps it, so on a phone the rail's buttons could
## not be reached. A drag past the tap slop scrolls and cancels the press of the button it started on; a tap and
## the mouse (wheel, bar, clicks) work as before. Use this for every ScrollContainer of the modern UI.

var _finger := -1  # the index of the finger being tracked, -1 for none
var _from := Vector2.ZERO
var _dragging := false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not t.pressed:
			if t.index == _finger:
				_finger = -1
		elif _finger >= 0:
			_finger = -1  # a second finger: a pinch is not ours
		elif _owns(t.position):
			_finger = t.index
			_from = t.position
			_dragging = false
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _finger:
		var d := event as InputEventScreenDrag
		if not _dragging:
			if d.position.distance_to(_from) <= TouchInput.slop():
				return
			_dragging = true
			_cancel_presses()
			scroll_horizontal -= int(d.position.x - _from.x)  # the travel so far, so nothing jumps
			scroll_vertical -= int(d.position.y - _from.y)
		else:
			scroll_horizontal -= int(d.relative.x)
			scroll_vertical -= int(d.relative.y)


## Whether a finger landing on `pos` is this container's to scroll: inside it, and not inside a scroller within it.
func _owns(pos: Vector2) -> bool:
	if not (is_visible_in_tree() and (get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size)).has_point(pos)):
		return false
	for inner: TouchScroll in find_children("*", "TouchScroll", true, false):
		if inner._owns(pos):
			return false
	return true


func _init() -> void:
	gui_input.connect(_swallow)


## Our own scrolling replaces the engine's, which would double it wherever a finger lands on a control that passes
## touch: the engine drags from the touch and from the emulated mouse press and motion a touch screen sends. The
## signal runs before the engine's own handling, and an accepted event is not passed on to it.
func _swallow(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag \
			or (event is InputEventMouseMotion and event.device == InputEvent.DEVICE_ID_EMULATION) \
			or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT):
		accept_event()


## A button that is held down loses the press, so lifting the finger does not click it.
func _cancel_presses() -> void:
	for b: BaseButton in find_children("*", "BaseButton", true, false):
		if b.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			b.disabled = true
			b.disabled = false
