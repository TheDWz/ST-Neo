class_name OrbitCamera
extends Camera3D
## Turntable orbit camera for inspecting 3D models.
## Left-drag orbits, right-drag pans, mouse wheel zooms.

const _DEFAULT_YAW_DEG := 45.0
const _DEFAULT_PITCH_DEG := 35.0
const _MIN_PITCH_DEG := -89.0
const _MAX_PITCH_DEG := 89.0
const _FRAME_MARGIN := 1.05

var target := Vector3.ZERO
var distance := 10.0
var yaw := deg_to_rad(_DEFAULT_YAW_DEG)
var pitch := deg_to_rad(_DEFAULT_PITCH_DEG)
var min_distance := 0.1
var max_distance := 5000.0
var orbit_sensitivity := 0.008
var pan_sensitivity := 0.002
var zoom_factor := 1.12

var _orbiting := false
var _panning := false
var _touch_on_view := false  # a finger went down where this camera gets input


func _ready() -> void:
	_update_transform()
	TouchInput.pinch.connect(_on_touch_pinch)
	TouchInput.pan.connect(_on_touch_pan)
	TouchInput.ended.connect(_on_touch_ended)


func _unhandled_input(event: InputEvent) -> void:
	handle_input(event)


## Processes mouse drag and wheel events to orbit, pan, and zoom the camera.
func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = mb.pressed
			if mb.pressed and TouchInput.active:
				_touch_on_view = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			distance = clampf(distance / zoom_factor, min_distance, max_distance)
			_update_transform()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			distance = clampf(distance * zoom_factor, min_distance, max_distance)
			_update_transform()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting and TouchInput.fingers() < 2:  # one finger orbits (its emulated mouse), two pan and pinch
			yaw -= mm.relative.x * orbit_sensitivity
			pitch = clampf(
				pitch + mm.relative.y * orbit_sensitivity,
				deg_to_rad(_MIN_PITCH_DEG),
				deg_to_rad(_MAX_PITCH_DEG)
			)
			_update_transform()
		elif _panning:
			var scale := distance * pan_sensitivity
			target -= transform.basis.x * (mm.relative.x * scale)
			target += transform.basis.y * (mm.relative.y * scale)
			_update_transform()


func _on_touch_pinch(factor: float) -> void:
	if _touch_on_view and factor > 0.0:
		distance = clampf(distance / factor, min_distance, max_distance)
		_update_transform()


func _on_touch_pan(relative: Vector2, fingers: int) -> void:
	if _touch_on_view and fingers == 2:
		var scale := distance * pan_sensitivity
		target -= transform.basis.x * (relative.x * scale)
		target += transform.basis.y * (relative.y * scale)
		_update_transform()


func _on_touch_ended() -> void:
	_touch_on_view = false


## Fits aabb in view at a 3/4 isometric angle (yaw 45 deg, pitch 35 deg down).
func frame(aabb: AABB) -> void:
	yaw = deg_to_rad(_DEFAULT_YAW_DEG)
	pitch = deg_to_rad(_DEFAULT_PITCH_DEG)

	if aabb.size.length_squared() < 1e-6:
		target = aabb.position
		distance = 5.0
		min_distance = 0.1
		max_distance = 5000.0
		near = 0.05
		far = 2000.0
		_update_transform()
		return

	target = aabb.get_center()
	var half := aabb.size * 0.5
	var radius := half.length()

	var dir := _orbit_direction()
	var cam_basis := Basis.looking_at(-dir, Vector3.UP)
	var right := cam_basis.x
	var up := cam_basis.y
	var back := cam_basis.z

	var proj_x := absf(right.x) * half.x + absf(right.y) * half.y + absf(right.z) * half.z
	var proj_y := absf(up.x) * half.x + absf(up.y) * half.y + absf(up.z) * half.z
	var proj_z := absf(back.x) * half.x + absf(back.y) * half.y + absf(back.z) * half.z

	var aspect := 1.333333
	var vp := get_viewport()
	if vp != null:
		var vp_size := vp.get_visible_rect().size
		if vp_size.x > 0.0 and vp_size.y > 0.0:
			aspect = vp_size.x / vp_size.y

	var tan_half_v := tan(deg_to_rad(fov) * 0.5)
	var tan_half_h := tan_half_v * aspect
	var dist_v := (proj_y * _FRAME_MARGIN) / maxf(tan_half_v, 1e-4) + proj_z
	var dist_h := (proj_x * _FRAME_MARGIN) / maxf(tan_half_h, 1e-4) + proj_z

	min_distance = maxf(0.05, radius * 0.05)
	max_distance = maxf(5000.0, radius * 50.0)
	distance = clampf(maxf(dist_v, dist_h), min_distance, max_distance)
	near = clampf(distance * 0.002, 0.02, 5.0)
	far = maxf(2000.0, distance * 10.0)
	_update_transform()


func _orbit_direction() -> Vector3:
	var cos_p := cos(pitch)
	return Vector3(sin(yaw) * cos_p, sin(pitch), cos(yaw) * cos_p)


func _update_transform() -> void:
	pitch = clampf(pitch, deg_to_rad(_MIN_PITCH_DEG), deg_to_rad(_MAX_PITCH_DEG))
	distance = clampf(distance, min_distance, max_distance)
	var offset := _orbit_direction() * distance
	transform = Transform3D(Basis.looking_at(-offset, Vector3.UP), target + offset)
