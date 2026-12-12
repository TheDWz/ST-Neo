class_name AmbientSound
extends Node3D
## Plays one map ambient sound source: a looping bed (waves, traffic) or random weighted
## one-shots (chickens). The descriptor is built from a type-62 "sound" scene node later.

## Emitted after a random one-shot starts. [param index] is into the loaded WAV list, in the order
## the descriptor's entries were loaded.
signal one_shot_played(index: int)

## Source of the delays and weighted picks. Seed it with set_seed() for reproducible runs.
var rng := RandomNumberGenerator.new()

var _mode := "loop"
var _min_delay := 0.0
var _max_delay := 0.0
var _streams: Array[AudioStream] = []
var _volumes: PackedFloat32Array = PackedFloat32Array()
var _weights: PackedFloat32Array = PackedFloat32Array()
var _player: AudioStreamPlayer3D = null
var _timer := 0.0
var _initialized := false
var _start_pending := false


## Sets the seed used for delays and weighted picks.
func set_seed(seed_value: int) -> void:
	rng.seed = seed_value


## Maps a game WAV path to the imported file: lowercase, "/" separators and no leading "data/".
static func wav_path(import_dir: String, game_path: String) -> String:
	var rel := game_path.replace("\\", "/").to_lower()
	if rel.begins_with("data/"):
		rel = rel.substr(5)
	return import_dir.path_join(rel)


## Builds the player from a descriptor and the import directory. Returns false and pushes an
## error when no WAV could be loaded; missing individual WAVs are skipped with a warning.
func setup(desc: Dictionary, import_dir: String) -> bool:
	_mode = String(desc.get("mode", "loop")).to_lower()
	position = desc.get("position", Vector3.ZERO) as Vector3
	var radius := maxf(0.0, float(desc.get("radius", 0.0)))
	_min_delay = maxf(0.0, float(desc.get("min_delay", 1.0)))
	_max_delay = maxf(_min_delay, float(desc.get("max_delay", _min_delay)))
	_initialized = false
	_streams.clear()
	_volumes.clear()
	_weights.clear()

	var missing := PackedStringArray()
	var wavs: Array = desc.get("wavs", [])
	for item in wavs:
		var wav: Dictionary = item
		var abs_path := wav_path(import_dir, String(wav.get("path", "")))
		if not FileAccess.file_exists(abs_path):
			missing.append(abs_path)
			continue
		var stream := AudioCatalog.load_stream({"path": abs_path})
		if stream == null:
			continue
		_streams.append(stream)
		_volumes.append(maxf(0.0, float(wav.get("volume", 1.0))))
		_weights.append(maxf(0.0, float(wav.get("weight", 1.0))))

	if _streams.is_empty():
		var detail := "" if missing.is_empty() else ": " + ", ".join(missing)
		push_error("AmbientSound: no WAV could be loaded%s" % detail)
		return false
	for path in missing:
		push_warning("AmbientSound: missing WAV %s" % path)

	if _player == null:
		_player = AudioStreamPlayer3D.new()
		_player.name = "Player"
		_player.bus = &"Ambient"  # the Ambient slider (UserSettings.VOLUME_BUSES)
		add_child(_player)
	_player.max_distance = radius
	if radius <= 0.0:
		_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	else:
		_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE

	if _mode == "random":
		_player.volume_db = linear_to_db(_volumes[0])
		_timer = _next_delay()
	else:
		_setup_loop()

	_initialized = true
	return true


## Advances the random one-shot timer by [param delta] seconds. Loop mode ignores it.
func tick(delta: float) -> void:
	if not _initialized or _mode != "random" or delta <= 0.0:
		return
	_timer -= delta
	if _timer <= 0.0:
		_play_one_shot()
		_timer = _next_delay()


## The 3D player used for the loop or the one-shots, or null before a successful setup().
func get_player() -> AudioStreamPlayer3D:
	return _player


func _process(delta: float) -> void:
	tick(delta)


func _ready() -> void:
	if _start_pending:
		_start_pending = false
		_player.play()


func _setup_loop() -> void:
	var wav := _streams[0] as AudioStreamWAV
	# Loop a copy so the stream cached for other sources stays unlooped.
	var looped := wav.duplicate() as AudioStreamWAV
	looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looped.loop_begin = 0
	looped.loop_end = roundi(looped.get_length() * float(looped.mix_rate))
	_player.stream = looped
	_player.volume_db = linear_to_db(_volumes[0])
	_start_pending = not is_inside_tree()
	if not _start_pending:
		_player.play()


func _play_one_shot() -> void:
	var index := _choose_weighted()
	_player.stream = _streams[index]
	_player.volume_db = linear_to_db(_volumes[index])
	# tick() may be driven by a test outside the scene tree, where playback is not allowed.
	if _player.is_inside_tree():
		_player.play()
	one_shot_played.emit(index)


func _choose_weighted() -> int:
	var total := 0.0
	for weight in _weights:
		total += weight
	if total <= 0.0:
		return rng.randi_range(0, _weights.size() - 1)
	var pick := rng.randf() * total
	for i in _weights.size():
		pick -= _weights[i]
		if pick < 0.0:
			return i
	return _weights.size() - 1


func _next_delay() -> float:
	# A tiny floor keeps tick() from spinning when a fixture gives a zero delay.
	return maxf(rng.randf_range(_min_delay, _max_delay), 0.0001)
