class_name GameCamera
extends Camera3D
## Near-isometric narrow-FOV game camera with stepped 90-degree rotation,
## FOV zoom, and yaw-relative panning clamped to world bounds.

# Spawn view on every map (gameplay video: Farmland's and City's gates face the camera straight on,
# Beach's arch sits at a diagonal).
const _DEFAULT_YAW_DEG := 315.0
# shortcut: City's start zoom is measured from the video, not derived; replace if the game's rule is found.
const _START_FOV_BY_MAP := {"city": 0.059}
const _MIN_GODOT_FOV_DEG := 1.0
const _SLICE_MARGIN := 150.0  # metres of depth around the visible ground kept in the view and shadows
const _MAX_GODOT_FOV_DEG := 179.0
const _PAD_DEAD_ZONE := 0.2
const _TRIGGER_REPEAT := 0.18  # seconds between zoom steps while a trigger is held

@export var pitch_deg := 35.0  # gameplay video of Farmland's spawn view: the lot fences slope 0.573 = sin(35°)
@export var distance := 2500.0  # estimate: at max zoom (0.09) about the 200 m school lot fills the view
@export var fov_to_degrees_scale := 57.2958
@export var min_fov := 0.009
## Zoom on spawn, in scenario FOV units: the best image match to gameplay videos' spawn views
## (Farmland 0.032, Beach 0.030). City, with its wider zoom range, starts wider; see _START_FOV_BY_MAP.
@export var start_fov := 0.032
@export var max_fov := 0.09
@export var zoom_step := 1.18
@export var pan_speed := 0.9
@export var drag_pan_sensitivity := 1.0
@export var edge_pan_margin := 10.0
@export var rotate_duration := 0.22

## World-space pan limits for the look-at target (axes with size <= 0 are unclamped).
var bounds := AABB()
## Current look-at target on the map.
var target := Vector3.ZERO
## Current zoom FOV in scenario INI units (clamped to [min_fov, max_fov]).
var zoom_fov := 0.09
## The map's start zoom, the reference for zoom-dependent sound levels.
var start_zoom_fov := 0.032
## Current yaw angle in degrees (starts at 315 degrees).
var yaw_deg := _DEFAULT_YAW_DEG
## Enables continuous keyboard and screen-edge panning in _process().
var pan_input_active := true
## Screen-edge panning (the game turns it off while the last input was touch, where no pointer rests on an edge).
var edge_pan_active := true
## Enables handling key and gamepad events directly in _unhandled_input().
var accept_unhandled_keys := true
## Gamepad panning, rotating and zooming (unlike pan_input_active it ignores where the mouse pointer is).
var pad_input_active := true
## The left stick pans too (WorldView sets it while a pad tool is placing, when the stick no longer moves the pointer).
var pad_left_stick_pans := false

var _target_yaw_deg := _DEFAULT_YAW_DEG
var _yaw_tween: Tween = null
var _dragging := false
var _shadow_far := 0.0
var _pad_axes := {}  # joypad axis -> last value
var _pad_dpad := {}  # d-pad button -> held
var _trigger_wait := {}  # trigger axis -> seconds until the next repeat step


func _ready() -> void:
	# Scenario FOVs are horizontal at 4:3; _update_transform widens them for wider screens (Hor+).
	keep_aspect = Camera3D.KEEP_WIDTH
	if is_inside_tree():
		get_viewport().size_changed.connect(_update_transform)
	near = 1.0
	far = maxf(far, distance + 1000.0)
	zoom_fov = clampf(zoom_fov, min_fov, max_fov)
	_clamp_target()
	_update_transform()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if pan_input_active:
		var dir := _read_pan_direction()
		if dir != Vector2.ZERO:
			pan_step(dir, delta)
	if pad_input_active:
		_pad_process(delta)


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadMotion or event is InputEventJoypadButton) \
			and not accept_unhandled_keys:
		return
	handle_input(event)


## Applies min_fov, max_fov, and far_clip from a parsed Scenario settings dictionary.
func configure_scenario(settings: Dictionary) -> void:
	if settings.has("min_fov"):
		min_fov = float(settings["min_fov"])
	if settings.has("max_fov"):
		max_fov = float(settings["max_fov"])
	if max_fov < min_fov:
		max_fov = min_fov
	var start := float(_START_FOV_BY_MAP.get(String(settings.get("unique_name", "")).to_lower(), start_fov))
	zoom_fov = clampf(start, min_fov, max_fov)
	start_zoom_fov = zoom_fov
	finish_rotation()
	yaw_deg = _DEFAULT_YAW_DEG
	_target_yaw_deg = _DEFAULT_YAW_DEG
	if settings.has("far_clip"):
		var far_clip := float(settings["far_clip"])
		if far_clip > 0.0:
			far = maxf(far_clip, distance + far_clip)
	_update_transform()


## Moves the camera's look-at target (clamped to bounds).
func focus(new_target: Vector3) -> void:
	target = new_target
	_clamp_target()
	_update_transform()


## Zooms in by one multiplicative step, clamped to min_fov.
func zoom_in() -> void:
	zoom_fov = clampf(zoom_fov / maxf(zoom_step, 1.001), min_fov, max_fov)
	_update_transform()


## Zooms out by one multiplicative step, clamped to max_fov.
func zoom_out() -> void:
	zoom_fov = clampf(zoom_fov * maxf(zoom_step, 1.001), min_fov, max_fov)
	_update_transform()


## Rotates the camera left by 90 degrees with a short tween.
func rotate_left() -> void:
	_rotate_by(90.0)


## Rotates the camera right by 90 degrees with a short tween.
func rotate_right() -> void:
	_rotate_by(-90.0)


## Immediately completes any active rotation tween and normalizes yaw to [0, 360).
func finish_rotation() -> void:
	if _yaw_tween != null and _yaw_tween.is_valid():
		_yaw_tween.kill()
	_yaw_tween = null
	_target_yaw_deg = fposmod(_target_yaw_deg, 360.0)
	yaw_deg = _target_yaw_deg
	_update_transform()


## Pans the look-at target relative to the current yaw.
## dir.x is right (+1) / left (-1), dir.y is forward/up (+1) / backward/down (-1).
## Speed scales with the visible height from the current FOV so screen speed stays constant.
func pan_step(dir: Vector2, delta: float) -> void:
	if dir == Vector2.ZERO or delta <= 0.0:
		return
	var move := dir.normalized() if dir.length() > 1.0 else dir
	var speed := pan_speed * visible_width() * delta
	target += _horizontal_right() * (move.x * speed)
	target += _horizontal_forward() * (move.y * speed)
	_clamp_target()
	_update_transform()


## Drags the ground by `relative` viewport px, as the middle mouse button and fingers do.
func drag_pan(relative: Vector2) -> void:
	var vp_width := 800.0
	var vp := get_viewport()
	if vp != null:
		var rect := vp.get_visible_rect()
		if rect.size.x > 0.0:
			vp_width = rect.size.x
	var units_per_px := (visible_width() / vp_width) * drag_pan_sensitivity
	var pitch_sin := maxf(sin(deg_to_rad(clampf(pitch_deg, 5.0, 89.0))), 0.2)
	target -= _horizontal_right() * (relative.x * units_per_px)
	target += _horizontal_forward() * (relative.y * units_per_px / pitch_sin)
	_clamp_target()
	_update_transform()


## Pinch: `factor` above 1 (fingers spreading) zooms in, continuously, within min_fov..max_fov.
func touch_pinch(factor: float) -> void:
	if factor > 0.0:
		zoom_fov = clampf(zoom_fov / factor, min_fov, max_fov)
		_update_transform()


## Twist: a clockwise turn (+1) rotates the view left by 90 degrees, so the ground turns with the fingers.
func touch_twist(direction: int) -> void:
	if direction > 0:
		rotate_left()
	elif direction < 0:
		rotate_right()


## Processes mouse wheel zoom, middle-mouse drag pan, and Q/E rotation events.
func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_in()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_out()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		drag_pan((event as InputEventMouseMotion).relative)
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var was_held := _trigger_held(jm.axis)
		_pad_axes[jm.axis] = jm.axis_value
		if pad_input_active and not was_held and _trigger_held(jm.axis):
			_trigger_step(jm.axis)
			_trigger_wait[jm.axis] = _TRIGGER_REPEAT
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		_pad_dpad[jb.button_index] = jb.pressed
		if pad_input_active and jb.pressed:
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				rotate_left()
			elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				rotate_right()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_Q or ke.physical_keycode == KEY_Q:
				rotate_left()
			elif ke.keycode == KEY_E or ke.physical_keycode == KEY_E:
				rotate_right()


## Returns the horizontal world span visible at the look-at target for the current zoom FOV.
func visible_width() -> float:
	var fov_deg := clampf(_screen_fov_deg(), 0.01, _MAX_GODOT_FOV_DEG)
	return 2.0 * distance * tan(deg_to_rad(fov_deg) * 0.5)


## Hor+ widening: the original's FOVs are horizontal at 4:3 (confirmed by AlphaYellow's Widescreen & FOV
## Fix), so a wider screen keeps the 4:3 height and shows more to the sides.
static func hor_plus_fov_deg(fov_deg: float, aspect: float) -> float:
	var scale := aspect / (4.0 / 3.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_deg) * 0.5) * scale))


# The horizontal FOV on this screen, in degrees, before Godot's [1, 179] clamp.
func _screen_fov_deg() -> float:
	var vp_size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(800, 600)
	return hor_plus_fov_deg(zoom_fov * fov_to_degrees_scale, vp_size.x / maxf(vp_size.y, 1.0))


func _rotate_by(delta_deg: float) -> void:
	_target_yaw_deg += delta_deg
	if _yaw_tween != null and _yaw_tween.is_valid():
		_yaw_tween.kill()
		_yaw_tween = null
	if rotate_duration <= 0.0 or not is_inside_tree():
		finish_rotation()
		return
	_yaw_tween = create_tween()
	_yaw_tween.set_trans(Tween.TRANS_SINE)
	_yaw_tween.set_ease(Tween.EASE_OUT)
	_yaw_tween.tween_method(_set_yaw_deg, yaw_deg, _target_yaw_deg, rotate_duration)
	_yaw_tween.tween_callback(_on_rotation_finished)


func _set_yaw_deg(value: float) -> void:
	yaw_deg = value
	_update_transform()


func _on_rotation_finished() -> void:
	_yaw_tween = null
	_target_yaw_deg = fposmod(_target_yaw_deg, 360.0)
	yaw_deg = _target_yaw_deg
	_update_transform()


# Right stick (analog, dead zone, rescaled so speed grows from zero at the rim) plus the d-pad.
func _pad_process(delta: float) -> void:
	var stick := Vector2(float(_pad_axes.get(JOY_AXIS_RIGHT_X, 0.0)), -float(_pad_axes.get(JOY_AXIS_RIGHT_Y, 0.0)))
	if pad_left_stick_pans:
		stick += Vector2(float(_pad_axes.get(JOY_AXIS_LEFT_X, 0.0)), -float(_pad_axes.get(JOY_AXIS_LEFT_Y, 0.0)))
	var mag := stick.length()
	var dir := \
			Vector2.ZERO if mag < _PAD_DEAD_ZONE else stick / mag * minf((mag - _PAD_DEAD_ZONE) / (1.0 - _PAD_DEAD_ZONE), 1.0)
	dir.x += float(_pad_dpad.get(JOY_BUTTON_DPAD_RIGHT, false)) - float(_pad_dpad.get(JOY_BUTTON_DPAD_LEFT, false))
	dir.y += float(_pad_dpad.get(JOY_BUTTON_DPAD_UP, false)) - float(_pad_dpad.get(JOY_BUTTON_DPAD_DOWN, false))
	pan_step(dir, delta)
	for axis: int in _trigger_wait.keys():
		if not _trigger_held(axis):
			_trigger_wait.erase(axis)
			continue
		_trigger_wait[axis] -= delta
		if _trigger_wait[axis] <= 0.0:
			_trigger_wait[axis] += _TRIGGER_REPEAT
			_trigger_step(axis)


func _trigger_held(axis: int) -> bool:
	return (axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT) and float(_pad_axes.get(axis, 0.0)) > 0.5


func _trigger_step(axis: int) -> void:
	if axis == JOY_AXIS_TRIGGER_LEFT:
		zoom_out()
	else:
		zoom_in()


func _read_pan_direction() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		dir.y -= 1.0

	if not _dragging and edge_pan_active and edge_pan_margin > 0.0 and is_inside_tree():
		var win := get_window()
		var vp := get_viewport()
		if win != null and win.has_focus() and vp != null:
			var rect := vp.get_visible_rect()
			if rect.size.x > edge_pan_margin * 2.0 and rect.size.y > edge_pan_margin * 2.0:
				var mpos := vp.get_mouse_position()
				if rect.has_point(mpos):
					if mpos.x < edge_pan_margin:
						dir.x -= 1.0
					elif mpos.x > rect.size.x - edge_pan_margin:
						dir.x += 1.0
					if mpos.y < edge_pan_margin:
						dir.y += 1.0
					elif mpos.y > rect.size.y - edge_pan_margin:
						dir.y -= 1.0
	return dir


func _horizontal_forward() -> Vector3:
	var yaw_rad := deg_to_rad(yaw_deg)
	return Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))


func _horizontal_right() -> Vector3:
	var yaw_rad := deg_to_rad(yaw_deg)
	return Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))


func _clamp_target() -> void:
	if bounds.size.x > 0.0:
		target.x = clampf(target.x, bounds.position.x, bounds.end.x)
	if bounds.size.y > 0.0:
		target.y = clampf(target.y, bounds.position.y, bounds.end.y)
	if bounds.size.z > 0.0:
		target.z = clampf(target.z, bounds.position.z, bounds.end.z)


func _update_transform() -> void:
	var desired_fov_deg := _screen_fov_deg()
	var clamped_fov_deg := clampf(desired_fov_deg, _MIN_GODOT_FOV_DEG, _MAX_GODOT_FOV_DEG)
	var eff_distance := distance
	# Godot clamps Camera3D.fov to [1, 179]; preserve exact zoom scale below 1 degree by
	# moving the eye proportionally closer along the view ray.
	if desired_fov_deg > 1e-5 and desired_fov_deg < _MIN_GODOT_FOV_DEG:
		eff_distance = distance * tan(deg_to_rad(desired_fov_deg) * 0.5) / tan(deg_to_rad(_MIN_GODOT_FOV_DEG) * 0.5)

	fov = clamped_fov_deg
	var pitch_rad := deg_to_rad(clampf(pitch_deg, 5.0, 89.0))
	var yaw_rad := deg_to_rad(yaw_deg)
	var cos_p := cos(pitch_rad)
	var offset := Vector3(sin(yaw_rad) * cos_p, sin(pitch_rad), cos(yaw_rad) * cos_p) * eff_distance
	transform = Transform3D(Basis.looking_at(-offset, Vector3.UP), target + offset)

	# Keep the depth range to the visible ground (plus a margin for hills and tall things): shadow
	# maps cover near..shadow_max_distance(), so a thin slice keeps them sharp at every zoom.
	var vp_size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(800, 600)
	var half_h := tan(deg_to_rad(clamped_fov_deg) * 0.5) * vp_size.y / maxf(vp_size.x, 1.0)
	var a := minf(atan(half_h), pitch_rad - 0.01)  # half the vertical view angle
	var ground := eff_distance * sin(pitch_rad) * cos(a)
	near = maxf(1.0, ground / sin(pitch_rad + a) - _SLICE_MARGIN)
	_shadow_far = ground / sin(pitch_rad - a) + _SLICE_MARGIN


## How far from the camera the sun's shadows must reach to cover the visible ground.
func shadow_max_distance() -> float:
	return _shadow_far
