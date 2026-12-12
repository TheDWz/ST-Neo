# SPDX-License-Identifier: GPL-3.0-or-later
class_name SoundTriggers
extends Node3D
## The sounds one model makes while its animation plays (docs/audio.md 4.2, 4.6). Built from the
## model's imported .sndt JSON. The owner calls update() with the clip and its position after every
## animation step; each trigger of that clip fires when the position passes its trigger time, on every
## loop. Sounds play on the SFX bus from the trigger's attach offset, as 3D players with Godot's own
## attenuation off: the level is worked out here from the active camera's radius pair and the zoom.

## Emitted when a trigger plays (also when no player is added outside the tree). [param gain] is linear.
signal fired(index: int, path: String, gain: float)

## Gain of a positional sound at the start zoom of the map camera, and per zoom step in (4.6).
const ZOOM_GAIN_AT_START := 0.19
const ZOOM_GAIN_PER_STEP := 1.7
const ZOOM_GAIN_MIN := 0.08

## Random picks for `*` wildcards. Seed it in tests.
var rng := RandomNumberGenerator.new()
## Camera to listen with; null uses the viewport's current camera, and none means distance 0.
var camera: Camera3D = null

# Shared between all instances: pattern -> Array[String] of files, path -> AudioStream (or null).
static var _file_cache := {}
static var _stream_cache := {}
static var _trigger_cache := {}

var _triggers: Array[Dictionary] = []
var _import_dir := ""
var _by_clip := {}  # lower-case clip -> Array[int] of trigger indices
var _clip := ""
var _last := -1.0
var _active := {}  # trigger index -> AudioStreamPlayer3D still playing


## Parses the JSON an imported .sndt holds ([[key, value], ...]) into one dictionary per trigger.
static func parse(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in entries:
		if not (entry is Array) or (entry as Array).size() != 2 or not ((entry as Array)[1] is String):
			continue
		var key := String((entry as Array)[0])
		var value: String = (entry as Array)[1]
		if key == "m_WavFilename":
			out.append({"wav": value, "clip": "", "pos": Vector3.ZERO, "time": 0.0, "looping": false,
				"stack": false, "volume": 1.0, "ortho": Vector2(100, 20), "persp": Vector2(100, 20)})
		elif out.is_empty():
			continue
		else:
			_apply(out.back(), key, value)
	return out


static func _apply(t: Dictionary, key: String, value: String) -> void:
	match key:
		"m_AnimationName": t["clip"] = value.to_lower()
		"m_AttachPosition":
			var p := value.split_floats(",")
			if p.size() == 3:
				t["pos"] = Vector3(p[0], p[1], p[2])
		"m_LocalAnimationTriggerTime": t["time"] = value.to_float()
		"m_bLooping": t["looping"] = value.to_int() != 0
		"m_bStackablePlayedSound": t["stack"] = value.to_int() != 0
		"m_VolumeScalar": t["volume"] = value.to_float()
		"m_OrthoRadius": t["ortho"] = Vector2(value.to_float(), (t["ortho"] as Vector2).y)
		"m_MinOrthoRadius": t["ortho"] = Vector2((t["ortho"] as Vector2).x, value.to_float())
		"m_PerspectiveRadius": t["persp"] = Vector2(value.to_float(), (t["persp"] as Vector2).y)
		"m_MinPerspectiveRadius": t["persp"] = Vector2((t["persp"] as Vector2).x, value.to_float())


## The trigger list of a model's .sndt JSON file, or empty when there is none.
static func load_file(json_path: String) -> Array[Dictionary]:
	if json_path.is_empty() or not FileAccess.file_exists(json_path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	return parse(data as Array) if data is Array else ([] as Array[Dictionary])


## The triggers of a model given its game mesh path (the .sndt sits beside the .glb, same name), cached.
static func for_mesh(import_dir: String, mesh: String) -> Array[Dictionary]:
	var json := Scenario.map_game_path(import_dir, mesh, ".json")
	if not _trigger_cache.has(json):
		_trigger_cache[json] = load_file(json)
	return _trigger_cache[json]


## Files a trigger's `m_WavFilename` names in the import: the path after the last-leading "Data/"
## (authoring prefixes dropped), lower-cased, with `*` matching any run of characters in the file name.
static func resolve(import_dir: String, wav: String) -> Array[String]:
	var rel := wav.replace("\\", "/").to_lower()
	var cut := rel.find("data/")
	if cut >= 0:
		rel = rel.substr(cut + 5)
	var full := import_dir.path_join(rel)
	if _file_cache.has(full):
		return _file_cache[full]
	var files: Array[String] = []
	if "*" in full.get_file():
		for f in DirAccess.get_files_at(full.get_base_dir()):
			if f.to_lower().match(full.get_file()):
				files.append(full.get_base_dir().path_join(f))
		files.sort()
	elif FileAccess.file_exists(full):
		files.append(full)
	_file_cache[full] = files
	return files


## Forgets the shared file and stream caches (a new import directory, or a test).
static func clear_cache() -> void:
	_file_cache.clear()
	_stream_cache.clear()
	_trigger_cache.clear()


## Linear gain of a trigger heard at [param dist] metres: full inside the Min radius, silent beyond
## the Radius, inverse distance fading to zero in between (shape is a guess, 4.2), times the
## volume scalar and, in the map camera, [param zoom_gain].
static func gain(t: Dictionary, ortho: bool, dist: float, zoom_gain: float) -> float:
	var r: Vector2 = t["ortho"] if ortho else t["persp"]
	var falloff := 1.0
	if dist >= r.x:
		falloff = 0.0
	elif dist > r.y:
		falloff = (r.y / dist) * (r.x - dist) / (r.x - r.y)
	return float(t["volume"]) * falloff * (zoom_gain if ortho else 1.0)


## Map-camera gain from the zoom: 0.19 at the start zoom, 1.7x per zoom step in, never below 0.08.
static func zoom_gain(start_fov: float, fov: float, zoom_step: float) -> float:
	var steps := log(start_fov / maxf(fov, 0.0001)) / log(maxf(zoom_step, 1.001))
	return clampf(ZOOM_GAIN_AT_START * pow(ZOOM_GAIN_PER_STEP, steps), ZOOM_GAIN_MIN, 1.0)


## Loads the model's triggers from [param triggers] (see parse()), resolving files under [param import_dir].
func setup(triggers: Array[Dictionary], import_dir: String) -> void:
	_triggers = triggers
	_import_dir = import_dir
	_by_clip.clear()
	for i in _triggers.size():
		var clip: String = _triggers[i]["clip"]
		if not _by_clip.has(clip):
			_by_clip[clip] = []
		(_by_clip[clip] as Array).append(i)


func _ready() -> void:
	set_process(false)  # only while a looping sound plays


func is_empty() -> bool:
	return _triggers.is_empty()


## Tells the emitter the model is on [param clip] at [param pos] seconds. Fires the triggers passed
## since the last call; a position lower than the last one is a loop (shortcut: at most one loop per
## call, so a step longer than the clip drops the extra bounces). A new clip stops the old clip's loops.
func update(clip: String, pos: float) -> void:
	var key := clip.to_lower()
	if key != _clip:
		_stop_loops()
		_clip = key
		_last = -1.0
	var ids: Array = _by_clip.get(key, [])
	for i: int in ids:
		var at: float = _triggers[i]["time"]
		if (pos >= _last and at > _last and at <= pos) or (pos < _last and (at > _last or at <= pos)):
			_fire(i)
	_last = pos


func _fire(i: int) -> void:
	var t := _triggers[i]
	var busy: Variant = _active.get(i)
	if not bool(t["stack"]) and is_instance_valid(busy) and (busy as AudioStreamPlayer3D).playing:
		return
	var files := resolve(_import_dir, t["wav"])
	if files.is_empty():
		return
	var path := files[rng.randi_range(0, files.size() - 1)]
	var stream := _stream(path)
	if stream == null:
		return
	var g := _listen_gain(t)
	if g <= 0.001:
		return
	fired.emit(i, path, g)
	var player := AudioStreamPlayer3D.new()
	player.bus = &"SFX"
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.position = t["pos"]
	player.volume_db = linear_to_db(g)
	if bool(t["looping"]) and stream is AudioStreamWAV:
		var looped := stream.duplicate() as AudioStreamWAV  # a copy: the cached stream stays unlooped
		looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
		looped.loop_end = roundi(looped.get_length() * float(looped.mix_rate))
		stream = looped
		set_process(true)
	player.stream = stream
	_active[i] = player
	add_child(player)
	if player.is_inside_tree():
		player.play()
		if not bool(t["looping"]):
			player.finished.connect(player.queue_free)


func _stream(path: String) -> AudioStream:
	if not _stream_cache.has(path):
		_stream_cache[path] = AudioCatalog.load_stream({"path": path})
	return _stream_cache[path]


# Distance and camera kind of the listener: the map camera hears from its look-at point.
func _listen_gain(t: Dictionary) -> float:
	var cam := camera
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	var here: Vector3 = to_global(t["pos"]) if is_inside_tree() else t["pos"]
	if cam is GameCamera:
		var gc := cam as GameCamera
		var d := Vector2(here.x - gc.target.x, here.z - gc.target.z).length()
		return gain(t, true, d, zoom_gain(gc.start_zoom_fov, gc.zoom_fov, gc.zoom_step))
	if cam != null:
		return gain(t, cam.projection == Camera3D.PROJECTION_ORTHOGONAL, cam.global_position.distance_to(here), ZOOM_GAIN_AT_START)
	return gain(t, true, 0.0, 1.0)


func _stop_loops() -> void:
	for i: int in _active.keys():
		var p: Variant = _active[i]
		if bool(_triggers[i]["looping"]):
			if is_instance_valid(p):
				(p as AudioStreamPlayer3D).queue_free()
			_active.erase(i)
	set_process(false)


# Keeps looping sounds in step with the zoom and the camera.
func _process(_delta: float) -> void:
	for i: int in _active.keys():
		var p: Variant = _active[i]
		if is_instance_valid(p) and bool(_triggers[i]["looping"]):
			(p as AudioStreamPlayer3D).volume_db = linear_to_db(maxf(_listen_gain(_triggers[i]), 0.0001))
