class_name PersonView
extends Node3D
## On-screen animated character for one student or staff member. Follows XZ waypoints at
## PersonType.walk_speed, plays Walk/Idle/action clips, faces travel or action-point direction,
## and shows an unhappy thought bubble above students whose happiness drops below UNHAPPY_THRESHOLD.

enum State {
	IDLE,
	WALKING_TO_CLASS,
	IN_CLASS,
	WANDERING,
	LEAVING,
	WALKING_TO_ERRAND,
	QUEUING_ERRAND,
	USING_ERRAND,
	IN_ERRAND,
}

const DEFAULT_WALK_SPEED := 1.8
const BASE_WALK_CLIP_SPEED := 1.8
const UNHAPPY_THRESHOLD := 25.0
## Illness particle stems by Person.illness (the original's save codes); 0 healthy has none.
const ILLNESS_STEMS: Dictionary = {
	1: "injured",
	2: "flu",
	3: "lice",
	4: "poisoned",
}

const _BUBBLE_HEIGHT := 2.25
const _ILLNESS_HEIGHT := 2.25  # same head clearance as the thought bubble
const _BUBBLE_PIXEL_SIZE := 0.0085
const _WAYPOINT_EPS := 0.05
## How far (seconds) a guest's animation may run from the host's before it is put back in step.
const _MIRROR_DRIFT := 0.25

const NO_CELL := Vector2i(-1, -1)
var person: Person = null
var state: State = State.IDLE
var target_room_id := 0
var errand_building_id := 0
var errand_kind := ""
var queue_facing := Vector2.ZERO
## The lot cell this walker last stepped onto while walking (Crowd tells the grounds, which wear where people walk).
var last_cell := NO_CELL
var wait_time := 0.0

var _ground_y := 0.0
var _model: Node3D = null
var _anim: AnimationPlayer = null
var _walk_clip := ""
var _idle_clip := ""
var _action_clip := ""
var _active_clip := ""
var _bubble: Node3D = null
var _sounds: SoundTriggers = null
var _icons: Dictionary = {}  # emoticon name (sad, food, restroom) -> Texture2D
var _illness_emitter: PsysEmitter = null
var _illness_stem := ""
var _path := PackedVector2Array()
var _path_idx := 0
var _moving := false
var _mirror_from := Vector2.ZERO  # a multiplayer guest's glide from the last place the host sent to the next
var _mirror_to := Vector2.ZERO
var _mirror_t := 1.0


## Attaches `model_inst` (a duplicated character scene) and sets up animation clips and bubble.
func setup(p: Person, model_inst: Node3D, ground_y: float, icons: Dictionary = {}) -> void:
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
		_icons = icons
		_build_bubble(icons.get("sad"))
	_ensure_clip(_idle_clip)
	_update_bubble()


## Gives the character the sounds of its model's .sndt (empty list: none). They fire as clips play.
func attach_sounds(triggers: Array[Dictionary], import_dir: String) -> void:
	if triggers.is_empty() or _sounds != null:
		return
	_sounds = SoundTriggers.new()
	_sounds.name = "Sounds"
	_sounds.setup(triggers, import_dir)
	add_child(_sounds)


## Places the character at Godot XZ on the lot's ground height.
func place_at(xz: Vector2) -> void:
	position = Vector3(xz.x, _ground_y, xz.y)


## Current horizontal position on the lot.
func current_xz() -> Vector2:
	return Vector2(position.x, position.z)


## Assigns a sequence of Godot XZ waypoints to walk along.
func set_path(points: PackedVector2Array) -> void:
	_action_clip = ""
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
	_action_clip = ""
	_path = PackedVector2Array()
	_path_idx = 0
	_moving = false
	_ensure_clip(_idle_clip)


## Faces a horizontal XZ direction vector without starting movement.
func face_direction(dir_xz: Vector2) -> void:
	_face_towards(dir_xz)


## Resolves `clip_name` against this character's AnimationPlayer (exact match, then case-insensitive).
## Returns "" when the clip does not exist.
func find_clip(clip_name: String) -> String:
	if _anim == null or clip_name.is_empty():
		return ""
	if _anim.has_animation(clip_name):
		return clip_name
	var target := clip_name.to_lower()
	for cname in _anim.get_animation_list():
		var s := String(cname)
		if s.to_lower() == target:
			return s
	return ""


## Length in seconds of `clip_name` on this character's AnimationPlayer, or 0.0 if absent.
func clip_duration(clip_name: String) -> float:
	var resolved := find_clip(clip_name)
	if resolved.is_empty() or _anim == null:
		return 0.0
	var anim := _anim.get_animation(resolved)
	return anim.length if anim != null else 0.0


## Plays an action-point clip for `duration` game seconds, facing `facing_xz` when non-zero.
## Falls back to the idle clip if `clip_name` is missing. Returns the clip name being played.
func start_action(clip_name: String, duration: float, facing_xz: Vector2 = Vector2.ZERO) -> String:
	_path = PackedVector2Array()
	_path_idx = 0
	_moving = false
	if facing_xz.length_squared() >= 1e-8:
		_face_towards(facing_xz)
	var resolved := find_clip(clip_name)
	if resolved.is_empty():
		resolved = _idle_clip
	_action_clip = resolved
	wait_time = maxf(0.1, duration)
	_ensure_clip(_action_clip)
	return _action_clip


## Clears any active action-point clip override.
func clear_action() -> void:
	_action_clip = ""


## Name of the clip currently active on this character, or "".
func current_clip() -> String:
	return _active_clip


## Hides or reveals the character (used when entering or leaving a building interior).
func set_inside(inside: bool) -> void:
	visible = not inside
	if inside:
		_action_clip = ""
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


## Particle stem of an illness code (0 healthy -> ""), or "" for a code without a system.
static func illness_stem(illness: int) -> String:
	return String(ILLNESS_STEMS.get(illness, ""))


## Reconciles the illness particle emitter above the head with person.illness, then advances it by
## `game_dt`. Days and breaks change illnesses without a per-student signal, so call it every step:
## it is a single int comparison while the illness does not change.
func sync_illness(import_dir: String, rng: RandomNumberGenerator, game_dt: float) -> void:
	var stem := illness_stem(person.illness) if person != null and not person.is_staff else ""
	if stem != _illness_stem:
		clear_illness_emitter()
		_illness_stem = stem
		if not stem.is_empty() and not import_dir.is_empty():
			var em := Psys.create_emitter(import_dir, stem, {}, false, rng)
			if em != null:
				em.position = Vector3(0.0, _ILLNESS_HEIGHT, 0.0)
				add_child(em)
				_illness_emitter = em
	if _illness_emitter != null and game_dt > 0.0:
		_illness_emitter.step(game_dt)


## Removes the illness emitter, if any, and forgets its stem so the next illness makes a new one.
func clear_illness_emitter() -> void:
	_illness_stem = ""
	if is_instance_valid(_illness_emitter):
		_illness_emitter.free()
	_illness_emitter = null


## Advances movement, wait timers, animation, and thought bubble by `game_dt` game seconds.
## Returns true when the current path, action, or idle timer finishes and a new goal is needed.
func step(game_dt: float) -> bool:
	_update_bubble()
	if game_dt <= 0.0:
		return false
	if state == State.IN_CLASS:
		return false
	if state == State.IN_ERRAND:
		wait_time -= game_dt
		if wait_time <= 0.0:
			wait_time = 0.0
			return true
		return false
	if state == State.USING_ERRAND:
		_moving = false
		var clip := _action_clip if not _action_clip.is_empty() else _idle_clip
		_ensure_clip(clip)
		_advance_anim(game_dt, 1.0)
		wait_time -= game_dt
		if wait_time <= 0.0:
			wait_time = 0.0
			_action_clip = ""
			return true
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
			return state != State.QUEUING_ERRAND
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
			if state == State.QUEUING_ERRAND:
				if queue_facing.length_squared() >= 1e-8:
					_face_towards(queue_facing)
				_ensure_clip(_idle_clip)
				return false
			_ensure_clip(_idle_clip)
			return true
		return false

	_moving = false
	if state == State.QUEUING_ERRAND:
		if queue_facing.length_squared() >= 1e-8:
			_face_towards(queue_facing)
		_ensure_clip(_idle_clip)
		_advance_anim(game_dt, 1.0)
		return false
	_ensure_clip(_idle_clip)
	_advance_anim(game_dt, 1.0)
	return true


## Multiplayer guest (CrowdMirror): the host's figure. Glides from where it stands to `xz` (jumps when it comes out of
## or goes into a building), faces `yaw`, plays `clip` from about `at` seconds, and is hidden inside unless `shown`.
func mirror(xz: Vector2, yaw: float, clip: String, at: float, shown: bool) -> void:
	_path = PackedVector2Array()
	_path_idx = 0
	_mirror_from = current_xz() if visible == shown else xz
	_mirror_to = xz
	_mirror_t = 0.0
	_moving = _mirror_from.distance_squared_to(xz) > 1e-6
	rotation.y = yaw
	if visible != shown:
		visible = shown
		_update_bubble()
	if _anim != null and _anim.has_animation(clip) \
			and (_active_clip != clip or absf(_anim.current_animation_position - at) > _MIRROR_DRIFT):
		_active_clip = clip
		_anim.play(clip)
		_anim.seek(at, true)


## Multiplayer guest: moves `game_dt` along the glide (which takes `glide` game seconds) and the animation.
func mirror_step(game_dt: float, glide: float) -> void:
	if _mirror_t < 1.0 and glide > 0.0:
		_mirror_t = minf(1.0, _mirror_t + game_dt / glide)
		place_at(_mirror_from.lerp(_mirror_to, _mirror_t))
	_advance_anim(game_dt, clampf(walk_speed() / BASE_WALK_CLIP_SPEED, 0.5, 2.0) if _moving else 1.0)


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
	# A teacher's "idle" is the desk clip (seated). The original never plays it outdoors: a teacher outside
	# with no path keeps the walk clip (docs/plans/m5-people.md, "Teachers outdoors").
	if person != null and person.is_staff and person.type != null and person.type.role.to_lower() == "teacher":
		_idle_clip = _walk_clip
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
	if _sounds != null and visible:
		_sounds.update(_active_clip, _anim.current_animation_position)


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


## The emoticon a student shows: sad when unhappy, else food or restroom while an errand for it is pending.
func current_emoticon() -> String:
	if person == null or person.is_staff:
		return ""
	if person.happiness < UNHAPPY_THRESHOLD:
		return "sad"
	return {"eat": "food", "wee": "restroom"}.get(person.goal_kind, "")


func _update_bubble() -> void:
	if _bubble == null or person == null:
		return
	var icon := current_emoticon()
	var drawable := icon == "sad" or (_bubble is Sprite3D and _icons.has(icon))  # the Label3D fallback only says sad
	if _bubble is Sprite3D and _icons.has(icon):
		(_bubble as Sprite3D).texture = _icons[icon]
	_bubble.visible = visible and drawable and not icon.is_empty()
