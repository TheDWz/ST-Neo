class_name PersonView
extends Node3D
## On-screen animated character for one student or staff member. Follows XZ waypoints at
## PersonType.walk_speed, plays Walk/Idle clips, faces travel direction, and shows an unhappy
## thought bubble above students whose happiness drops below UNHAPPY_THRESHOLD.

enum State {
	IDLE,
	WALKING_TO_CLASS,
	IN_CLASS,
	WANDERING,
	LEAVING,
}

const DEFAULT_WALK_SPEED := 1.8
const BASE_WALK_CLIP_SPEED := 1.8
const UNHAPPY_THRESHOLD := 25.0

const _BUBBLE_HEIGHT := 2.25
const _BUBBLE_PIXEL_SIZE := 0.0085
const _WAYPOINT_EPS := 0.05

var person: Person = null
var state: State = State.IDLE
var target_room_id := 0
var wait_time := 0.0

var _ground_y := 0.0
var _model: Node3D = null
var _anim: AnimationPlayer = null
var _walk_clip := ""
var _idle_clip := ""
var _active_clip := ""
var _bubble: Node3D = null
var _path := PackedVector2Array()
var _path_idx := 0
var _moving := false


## Attaches `model_inst` (a duplicated character scene) and sets up animation clips and bubble.
func setup(p: Person, model_inst: Node3D, ground_y: float, sad_icon: Texture2D = null) -> void:
	person = p
	_ground_y = ground_y
	name = "%s_%d" % ["Staff" if p.is_staff else "Student", p.id]
	if model_inst != null:
		_model = model_inst
		_model.name = "Model"
		add_child(_model)
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim != null:
			_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_resolve_clips()
	if not p.is_staff:
		_build_bubble(sad_icon)
	_ensure_clip(_idle_clip)
	_update_bubble()


## Places the character at Godot XZ on the lot's ground height.
func place_at(xz: Vector2) -> void:
	position = Vector3(xz.x, _ground_y, xz.y)


## Current horizontal position on the lot.
func current_xz() -> Vector2:
	return Vector2(position.x, position.z)


## Assigns a sequence of Godot XZ waypoints to walk along.
func set_path(points: PackedVector2Array) -> void:
	_path = points
	_path_idx = 0
	var cur := current_xz()
	while _path_idx < _path.size() and cur.distance_to(_path[_path_idx]) <= _WAYPOINT_EPS:
		_path_idx += 1
	_moving = wait_time <= 0.0 and _path_idx < _path.size()
	if _moving:
		_face_towards(_path[_path_idx] - cur)
		_ensure_clip(_walk_clip)
	else:
		_ensure_clip(_idle_clip)


## Stops walking and clears any pending waypoints.
func clear_path() -> void:
	_path = PackedVector2Array()
	_path_idx = 0
	_moving = false
	_ensure_clip(_idle_clip)


## Hides or reveals the character (used when entering or leaving a building interior).
func set_inside(inside: bool) -> void:
	visible = not inside
	if inside:
		_path = PackedVector2Array()
		_path_idx = 0
		_moving = false
		wait_time = 0.0
	_update_bubble()


## Walk speed in metres per second from PersonType, with a sensible fallback.
func walk_speed() -> float:
	if person != null and person.type != null and person.type.walk_speed > 0.0:
		return person.type.walk_speed
	return DEFAULT_WALK_SPEED


## True while actively walking along waypoints.
func is_moving() -> bool:
	return _moving and visible


## Returns the character's AnimationPlayer, or null if the model has none.
func get_animation_player() -> AnimationPlayer:
	return _anim


## Returns the student's thought bubble node (Sprite3D or Label3D), or null for staff.
func get_thought_bubble() -> Node3D:
	return _bubble


## Advances movement, wait timers, animation, and thought bubble by `game_dt` game seconds.
## Returns true when the current path or idle timer finishes and a new goal is needed.
func step(game_dt: float) -> bool:
	_update_bubble()
	if game_dt <= 0.0:
		return false
	if state == State.IN_CLASS:
		return false

	if wait_time > 0.0:
		_moving = false
		_ensure_clip(_idle_clip)
		_advance_anim(game_dt, 1.0)
		wait_time -= game_dt
		if wait_time <= 0.0:
			wait_time = 0.0
			if _path_idx < _path.size():
				_moving = true
				_face_towards(_path[_path_idx] - current_xz())
				_ensure_clip(_walk_clip)
				return false
			return true
		return false

	if _path_idx < _path.size():
		_moving = true
		_ensure_clip(_walk_clip)
		var speed := walk_speed()
		var remaining := speed * game_dt
		while remaining > 0.0 and _path_idx < _path.size():
			var cur := Vector2(position.x, position.z)
			var target := _path[_path_idx]
			var delta := target - cur
			var dist := delta.length()
			if dist > 1e-4:
				_face_towards(delta)
			if dist <= remaining:
				position = Vector3(target.x, _ground_y, target.y)
				remaining -= dist
				_path_idx += 1
			else:
				var nxt := cur + delta * (remaining / dist)
				position = Vector3(nxt.x, _ground_y, nxt.y)
				remaining = 0.0
		_advance_anim(game_dt, clampf(speed / BASE_WALK_CLIP_SPEED, 0.5, 2.0))
		if _path_idx >= _path.size():
			_moving = false
			_ensure_clip(_idle_clip)
			return true
		return false

	_moving = false
	_ensure_clip(_idle_clip)
	_advance_anim(game_dt, 1.0)
	return true


## Faces a horizontal direction vector (dx, dz). Imported character rigs face +X in model space.
func _face_towards(dir_xz: Vector2) -> void:
	if dir_xz.length_squared() < 1e-8:
		return
	rotation.y = atan2(-dir_xz.y, dir_xz.x)


func _resolve_clips() -> void:
	_walk_clip = ""
	_idle_clip = ""
	if _anim == null:
		return
	var list := _anim.get_animation_list()
	if list.is_empty():
		return
	var idle_fallback := ""
	for cname in list:
		var s := String(cname)
		var lower := s.to_lower()
		if lower == "walk" and (_walk_clip.is_empty() or s == "Walk"):
			_walk_clip = s
		if lower == "idle" and (_idle_clip.is_empty() or s == "Idle"):
			_idle_clip = s
		elif idle_fallback.is_empty() and lower.begins_with("idle"):
			idle_fallback = s
	if _idle_clip.is_empty():
		_idle_clip = idle_fallback if not idle_fallback.is_empty() else String(list[0])
	if _walk_clip.is_empty():
		_walk_clip = _idle_clip
	for clip_name in [_walk_clip, _idle_clip]:
		if not clip_name.is_empty() and _anim.has_animation(clip_name):
			var anim := _anim.get_animation(clip_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR


func _ensure_clip(clip: String) -> void:
	if _anim == null or clip.is_empty() or not _anim.has_animation(clip):
		return
	if _active_clip == clip and _anim.is_playing():
		return
	_active_clip = clip
	_anim.play(clip)
	_anim.seek(0.0, true)


func _advance_anim(dt: float, speed_scale: float) -> void:
	if _anim == null or _active_clip.is_empty():
		return
	if not _anim.is_playing():
		_anim.play(_active_clip)
	_anim.advance(dt * speed_scale)


func _build_bubble(sad_icon: Texture2D) -> void:
	if sad_icon != null:
		var spr := Sprite3D.new()
		spr.name = "ThoughtBubble"
		spr.texture = sad_icon
		spr.pixel_size = _BUBBLE_PIXEL_SIZE
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.shaded = false
		spr.position = Vector3(0.0, _BUBBLE_HEIGHT, 0.0)
		spr.visible = false
		add_child(spr)
		_bubble = spr
	else:
		var lbl := Label3D.new()
		lbl.name = "ThoughtBubble"
		lbl.text = ":("
		lbl.modulate = Color(1.0, 0.85, 0.15)
		lbl.outline_size = 8
		lbl.font_size = 64
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.shaded = false
		lbl.position = Vector3(0.0, _BUBBLE_HEIGHT, 0.0)
		lbl.visible = false
		add_child(lbl)
		_bubble = lbl


func _update_bubble() -> void:
	if _bubble == null or person == null:
		return
	_bubble.visible = visible and not person.is_staff and person.happiness < UNHAPPY_THRESHOLD
