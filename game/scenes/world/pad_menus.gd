# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Plays the HUD's menus with a pad (docs/plans/m12-controller.md, part 2). X and Y open their group's first menu, and
## LB / RB close it and open the previous or next one. The d-pad or the left stick moves a highlight through the open
## menu's items, A presses the highlighted one and B goes back. D-pad down + X or Y cycles a highlight through a
## chord's buttons instead, which A presses and B drops.
## Each UI plugs in its own groups and items through the vars below; the items are UiWidgets, pressed through their
## `pressed` signal so sounds and behaviour are a click's.

const REPEAT_DELAY := 0.35  # s a held direction waits before repeating ...
const REPEAT_EVERY := 0.12  # ... and then between steps
const STICK_DEAD_ZONE := 0.5
const _DIRECTIONS := {
	JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN,
}

## Group button (JOY_BUTTON_X / JOY_BUTTON_Y) -> Array of opener widgets; pressing one opens or closes its menu.
var groups := {}
## Chord button (X / Y, pressed with the d-pad held down) -> Callable() returning the widgets it cycles (those shown).
var chords := {}
## (opener) -> bool: the opener's menu is open.
var is_open: Callable
## (opener) -> Array of UiWidget: the open menu's items the highlight can rest on now, in reading order.
var items: Callable
## (opener) -> bool: closes the open menu's drop-down; false when it has none.
var back: Callable
## Closes every menu quietly (before LB / RB open the next one).
var close_all: Callable
## Whether the pad may use the menus now (no modal dialog, the HUD showing).
var enabled: Callable

## The highlighted widget, or null.
var focused: UiWidget = null
## The group button whose menu the pad opened (-1: none), and the opener's index in it.
var group := -1
var opener := 0
## The chord button whose highlight shows (-1: none).
var chord := -1

var _focus_rect := Rect2()  # canvas rect of the last highlight, to land near it when it disappears
var _dpad := Vector2i.ZERO
var _dpad_down := false
var _stick := Vector2.ZERO
var _held := Vector2i.ZERO
var _repeat := 0.0
var _claimed: InputEvent = null  # the last event acted on (PadCursor asks)
var _claimed_buttons := {}  # buttons whose press was acted on: their release is ours too


## True while a pad menu is open or a chord's highlight shows: the camera and PadCursor leave the pad to it.
func busy() -> bool:
	_sync()
	return group >= 0 or chord >= 0


## For PadCursor: whether `event` (null: the left stick) is this node's to handle, so it sends no click.
func claims(event: InputEvent) -> bool:
	if event != null and event == _claimed:
		return true
	if event is InputEventJoypadButton:
		var b := (event as InputEventJoypadButton).button_index
		if b not in [JOY_BUTTON_A, JOY_BUTTON_B]:
			return false
	elif event is InputEventJoypadMotion:
		if (event as InputEventJoypadMotion).axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return false
	return busy()


## Lets go of the menus (they stay open) and drops the highlight: the mouse is in charge again.
func release() -> void:
	group = -1
	chord = -1
	_held = Vector2i.ZERO
	_set_focus(null)


## Acts on a pad event; true when it was used.
func handle(event: InputEvent) -> bool:
	var used := false
	if event is InputEventJoypadButton:
		used = _on_button(event as InputEventJoypadButton)
	elif event is InputEventJoypadMotion:
		used = _on_motion(event as InputEventJoypadMotion)
	if used:
		_claimed = event
	return used


## The canvas rect of `w` (on the original's 800x600 canvas), which the highlight moves by.
static func canvas_rect(w: UiWidget) -> Rect2:
	return Rect2(w.canvas_origin + w.canvas_offset, w.size)


## The item of `candidates` nearest to `from` in direction `dir` (a unit step), or null.
static func nearest(from: Rect2, dir: Vector2i, candidates: Array) -> UiWidget:
	var best: UiWidget = null
	var best_score := INF
	var d := Vector2(dir)
	var side := 1 if dir.x != 0 else 0  # the axis across the move
	for w: UiWidget in candidates:
		var r := canvas_rect(w)
		var delta := r.get_center() - from.get_center()
		var along := delta.dot(d)
		if along < 1.0:
			continue
		# Items level with this one (their spans across the move overlap) come first; then off to the side counts
		# double, so the next item in a row or column beats a nearer one diagonally.
		var level := r.position[side] < from.end[side] and from.position[side] < r.end[side]
		var score := along + 2.0 * absf(delta[side]) + (0.0 if level else 100000.0)
		if score < best_score:
			best_score = score
			best = w
	return best


func _process(delta: float) -> void:
	if (group >= 0 or chord >= 0) and not PadGlyphs.active():
		release()  # the mouse took over
	if _held == Vector2i.ZERO or group < 0:
		return
	_repeat -= delta
	if _repeat <= 0.0:
		_repeat = REPEAT_EVERY
		_move(_held)


func _on_button(b: InputEventJoypadButton) -> bool:
	var index := b.button_index
	if not b.pressed:
		if _DIRECTIONS.has(index):
			if index == JOY_BUTTON_DPAD_DOWN:
				_dpad_down = false
			if _dpad == _DIRECTIONS[index]:
				_dpad = Vector2i.ZERO
				_set_held(_stick_direction())
		return _claimed_buttons.erase(index)
	if index == JOY_BUTTON_DPAD_DOWN:
		_dpad_down = true
	if enabled.is_valid() and not enabled.call():
		return false
	_sync()
	var used := false
	match index:
		JOY_BUTTON_X, JOY_BUTTON_Y:
			if _dpad_down and chords.has(index):
				_cycle_chord(index)
				used = true
			elif groups.has(index):
				_toggle_group(index)
				used = true
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if group >= 0:
				_step(-1 if index == JOY_BUTTON_LEFT_SHOULDER else 1)
				used = true
		JOY_BUTTON_A:
			if chord >= 0 or group >= 0:
				_press(focused)
				used = true
		JOY_BUTTON_B:
			if chord >= 0:
				chord = -1
				_set_focus(null)
				used = true
			elif group >= 0:
				var o: UiWidget = groups[group][opener]
				if not (back.is_valid() and back.call(o)):
					_press(o)
				_sync()
				used = true
		_:
			if _DIRECTIONS.has(index) and group >= 0:
				_dpad = _DIRECTIONS[index]
				_set_held(_dpad)
				used = true
	if used:
		_claimed_buttons[index] = true
	return used


func _on_motion(m: InputEventJoypadMotion) -> bool:
	if m.axis == JOY_AXIS_LEFT_X:
		_stick.x = m.axis_value
	elif m.axis == JOY_AXIS_LEFT_Y:
		_stick.y = m.axis_value
	else:
		return false
	if _dpad == Vector2i.ZERO:
		_set_held(_stick_direction())
	return group >= 0


func _stick_direction() -> Vector2i:
	if _stick.length() < STICK_DEAD_ZONE:
		return Vector2i.ZERO
	if absf(_stick.x) >= absf(_stick.y):
		return Vector2i.RIGHT if _stick.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if _stick.y > 0.0 else Vector2i.UP


# A new direction moves at once, then repeats after a pause while held. Without a menu open nothing is held, so a stick
# that was moving the pointer doesn't run on once one opens.
func _set_held(dir: Vector2i) -> void:
	if group < 0:
		dir = Vector2i.ZERO
	if dir == _held:
		return
	_held = dir
	_repeat = REPEAT_DELAY
	if dir != Vector2i.ZERO and group >= 0:
		_move(dir)


func _toggle_group(button: int) -> void:
	chord = -1
	if group == button:
		_press(groups[group][opener])  # X again closes its menu, as a second click does
		_sync()
	else:
		_open(button, 0, 1)


# Opens opener `index` of `button`'s group, or the next one in `step`'s direction whose menu opens.
func _open(button: int, index: int, step: int) -> void:
	var openers: Array = groups[button]
	if close_all.is_valid():
		close_all.call()
	group = -1
	_set_focus(null)
	for n in openers.size():
		var i := wrapi(index + step * n, 0, openers.size())
		_press(openers[i])
		if is_open.call(openers[i]):
			group = button
			opener = i
			_focus_first()
			return


func _step(step: int) -> void:
	_open(group, opener + step, step)


func _cycle_chord(button: int) -> void:
	if group >= 0:
		if close_all.is_valid():
			close_all.call()
		group = -1
	var list: Array = chords[button].call()
	if list.is_empty():
		return
	var at := list.find(focused) if chord == button else -1
	chord = button
	_set_focus(list[(at + 1) % list.size()])


func _press(w: UiWidget) -> void:
	if w == null or w.disabled:
		return
	w.pressed.emit()
	_sync()


# Drops the pad's state when its menu closed some other way, and keeps the highlight on an item that is still there.
## The widgets the highlight moves among now (the chord's buttons, or the open menu's items).
func peers() -> Array:
	if chord >= 0:
		return chords[chord].call()
	return items.call(groups[group][opener]) if group >= 0 else []


func _sync() -> void:
	if group >= 0 and not is_open.call(groups[group][opener]):
		group = -1
		_held = Vector2i.ZERO
	if chord >= 0:
		if focused == null or not ScreenFixups.shown(focused):
			chord = -1
			_set_focus(null)
		return
	if group < 0:
		_set_focus(null)
		return
	var list: Array = items.call(groups[group][opener])
	if focused == null or not list.has(focused):
		var best: UiWidget = null
		for w: UiWidget in list:
			if best == null or canvas_rect(w).get_center().distance_squared_to(_focus_rect.get_center()) \
					< canvas_rect(best).get_center().distance_squared_to(_focus_rect.get_center()):
				best = w
		_set_focus(best)


func _focus_first() -> void:
	var list: Array = items.call(groups[group][opener])
	_set_focus(list[0] if not list.is_empty() else null)


func _move(dir: Vector2i) -> void:
	_sync()
	if group < 0:
		return
	if focused == null:
		_focus_first()
		return
	var list: Array = items.call(groups[group][opener])
	list.erase(focused)
	var next := nearest(canvas_rect(focused), dir, list)
	if next != null:
		_set_focus(next)


func _set_focus(w: UiWidget) -> void:
	if w == focused:
		return
	if focused != null and is_instance_valid(focused):
		focused.pad_focused = false
	focused = w
	if w != null:
		w.pad_focused = true
		_focus_rect = canvas_rect(w)
		w.hovered.emit()  # the hover sound, as under the mouse
