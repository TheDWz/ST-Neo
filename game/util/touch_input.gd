# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Plays the game with a touch screen. Godot already turns the first finger into the left mouse button
## (input_devices/pointing/emulate_mouse_from_touch), so taps click; this adds what a mouse has no finger for:
## a long press is the right click, and pan / pinch / twist are reported as signals for the cameras.
## `active` is true while the last input was touch; the game shows touch-only controls then and skips edge pan.

## A finger (or two: their midpoint) moved by `relative` px. One finger only reports once it has left the tap slop.
signal pan(relative: Vector2, fingers: int)
## Two fingers' distance changed by this factor (above 1 = spread).
signal pinch(factor: float)
## Two fingers turned past TWIST_DEGREES, once per gesture: +1 clockwise on the screen, -1 counter-clockwise.
signal twist(direction: int)
## One finger stayed put for LONG_PRESS_SECONDS (the right click has been sent).
signal long_pressed(position: Vector2)
## The last finger left the screen.
signal ended

const LONG_PRESS_SECONDS := 0.5
const TWIST_DEGREES := 30.0

var active := false

## Where synthesised events go; tests replace it to capture them.
var sink: Callable = Input.parse_input_event

var _touches := {}  # finger index -> position
var _start := {}  # finger index -> where it landed
var _last_pos := Vector2(-1, -1)
# Stay set until the next gesture's first finger lands, so the emulated mouse release (which Godot sends
# before the touch release) still finds them.
var _moved := false
var _multi := false
var _long := false
var _held := 0.0
var _twist := 0.0
var _twisted := false


## Px a finger may move and still be a tap or a long press: UiMetrics.SLOP_MM from the screen's DPI.
static func slop() -> float:
	return UiMetrics.mm_to_px(UiMetrics.SLOP_MM)


## How many fingers are down.
func fingers() -> int:
	return _touches.size()


## Whether the gesture that is ending was a plain tap: one finger, no travel, no long press.
func is_tap() -> bool:
	return not (_moved or _multi or _long)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		_seen(t.position)
		if t.pressed:
			if _touches.is_empty():
				_moved = false
				_multi = false
				_long = false
				_held = 0.0
			_touches[t.index] = t.position
			_start[t.index] = t.position
			if _touches.size() >= 2:
				_multi = true
				_twist = 0.0
				_twisted = false
		elif _touches.erase(t.index):
			_start.erase(t.index)
			if _touches.is_empty():
				ended.emit()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_seen(d.position)
		if _touches.has(d.index):
			_drag(d)
	elif event is InputEventMouse:
		var m := event as InputEventMouse
		# The emulated mouse is the finger; a mouse that is not (and is not echoing the finger, as Godot's touch
		# emulation from the mouse does) hands the game back.
		if m.device == InputEvent.DEVICE_ID_EMULATION:
			active = true
		elif m.position != _last_pos:
			active = false


func _process(delta: float) -> void:
	if _touches.size() != 1 or _moved or _multi or _long:
		return
	_held += delta
	if _held >= LONG_PRESS_SECONDS:
		_long = true
		_right_click(_touches.values()[0])
		long_pressed.emit(_touches.values()[0])


func _seen(pos: Vector2) -> void:
	active = true
	_last_pos = pos


func _drag(d: InputEventScreenDrag) -> void:
	var before: Vector2 = d.position - d.relative
	_touches[d.index] = d.position
	if _touches.size() == 1:
		if _moved:
			pan.emit(d.relative, 1)
		elif d.position.distance_to(_start[d.index]) > slop():
			_moved = true
			pan.emit(d.position - _start[d.index], 1)  # no jump: the travel so far comes with the first report
	elif _touches.size() == 2:
		_moved = true
		var other: Vector2 = _touches[_touches.keys().filter(func(i: int) -> bool: return i != d.index)[0]]
		var was := before - other
		var now := d.position - other
		if was.length() > 1.0 and now.length() > 1.0:
			pinch.emit(now.length() / was.length())
			_twist += rad_to_deg(was.angle_to(now))
			if not _twisted and absf(_twist) >= TWIST_DEGREES:
				_twisted = true
				twist.emit(1 if _twist > 0.0 else -1)
		pan.emit(d.relative * 0.5, 2)  # both fingers report, so each carries half the midpoint's travel


func _right_click(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.device = InputEvent.DEVICE_ID_EMULATION  # ours, not a mouse taking over
	motion.position = pos
	motion.global_position = pos
	sink.call(motion)  # puts the pointer under the finger, so hover (HUD tooltips) follows
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.device = InputEvent.DEVICE_ID_EMULATION
		e.button_index = MOUSE_BUTTON_RIGHT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		e.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
		sink.call(e)
