# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Plays every screen with a gamepad: the left stick moves the mouse pointer, A / B click, Start is Escape.
## Android's Back button (a go-back request) is Escape too.
## Idle until a joypad event arrives, and idle again as soon as the real mouse moves.

const DEAD_ZONE := 0.2
const FULL_TILT_SPEED := 900.0  # px/s at full deflection when the window is 1080 px high

## Where the pad has put the pointer (viewport coordinates); tests read this instead of a real window.
var position := Vector2.ZERO
var active := false
## True while a pad tool (placing, hiring, painting; WorldView) owns A, B and the left stick: no pointer movement
## and no clicks then.
var suspended := false
## Where synthesised events go; tests replace it to capture them.
var sink: Callable = Input.parse_input_event
## (event: InputEvent, or null for the left stick) -> bool: true while the pad menus (PadMenus) use A, B and the left
## stick, which then send no click and move no pointer.
var claims: Callable

var _stick := Vector2.ZERO
var _down := {}  # mouse buttons we sent a press for: only those get a release


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# Our own warp comes back as a motion event at our position; anything else is the real mouse.
		if (event as InputEventMouseMotion).position.distance_to(position) > 1.5:
			active = false
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis == JOY_AXIS_LEFT_X:
			_stick.x = jm.axis_value
		elif jm.axis == JOY_AXIS_LEFT_Y:
			_stick.y = jm.axis_value
		if _stick.length() >= DEAD_ZONE:
			wake()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		var mouse_button := 0
		match jb.button_index:
			JOY_BUTTON_A:
				mouse_button = MOUSE_BUTTON_LEFT
			JOY_BUTTON_B:
				mouse_button = MOUSE_BUTTON_RIGHT
			JOY_BUTTON_START:
				_send_key(KEY_ESCAPE, jb.pressed)
		wake()
		# Suspended (a pad tool owns A / B) or claimed by the menus: no press; a release still ends a press we sent.
		if mouse_button != 0 and (not jb.pressed or (not suspended and not _claimed(jb))) \
				and _down.has(mouse_button) != jb.pressed:
			if jb.pressed:
				_down[mouse_button] = true
			else:
				_down.erase(mouse_button)
			_send_button(mouse_button, jb.pressed)
		if (mouse_button != 0 or jb.button_index == JOY_BUTTON_START) and is_inside_tree():
			# A and B are also ui_accept / ui_cancel: without this a focused button would act twice.
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:  # needs application/config/quit_on_go_back=false, or Back quits
		_send_key(KEY_ESCAPE, true)
		_send_key(KEY_ESCAPE, false)


func _process(delta: float) -> void:
	if not active or suspended or _stick.length() < DEAD_ZONE or _claimed(null):
		return
	var rect := get_viewport().get_visible_rect() if is_inside_tree() else Rect2(0, 0, 1920, 1080)
	var tilt := minf((_stick.length() - DEAD_ZONE) / (1.0 - DEAD_ZONE), 1.0)
	# Squared: slow near the centre for precision.
	var step := _stick.normalized() * tilt * tilt * FULL_TILT_SPEED * rect.size.y / 1080.0 * delta
	var old := position
	position = (position + step).clamp(rect.position, rect.end)
	if is_inside_tree():
		Input.warp_mouse(position)
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = position - old
	sink.call(motion)


func _claimed(event: InputEvent) -> bool:
	return claims.is_valid() and claims.call(event)


## Marks the pad as in use (the first pad input, or one the menus used).
func wake() -> void:
	if not active:
		active = true
		position = get_viewport().get_mouse_position() if is_inside_tree() else Vector2.ZERO


func _send_button(index: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index as MouseButton
	e.pressed = pressed
	e.position = position
	e.global_position = position
	e.button_mask = (1 << (index - 1)) if pressed else 0
	sink.call(e)


func _send_key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	sink.call(e)
