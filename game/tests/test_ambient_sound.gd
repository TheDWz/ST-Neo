extends TestCase
## Checks AmbientSound on synthetic WAVs: WAV path mapping, loop setup, seeded random one-shots,
## weighted picks and missing-file handling. With ST_IMPORT, sets up the beach ambience loop and
## the farm chickens.

const _SAMPLE_RATE := 22050
const _FRAMES := _SAMPLE_RATE / 10

var _counts: PackedInt32Array = PackedInt32Array()
var _times: PackedFloat32Array = PackedFloat32Array()
var _clock := 0.0


static func _tmp_dir() -> String:
	return TestCase.tmp_dir().path_join("ambient_sound")


static func _write_file(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


## A 0.1 s mono 16-bit PCM WAV.
static func _tone_wav(freq: float) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(_FRAMES * 2)
	for i in _FRAMES:
		data.encode_s16(i * 2, int(12000.0 * sin(TAU * freq * float(i) / float(_SAMPLE_RATE))))
	var out := PackedByteArray()
	out.resize(44 + data.size())
	out.encode_u32(0, 0x46464952)  # "RIFF"
	out.encode_u32(4, 36 + data.size())
	out.encode_u32(8, 0x45564157)  # "WAVE"
	out.encode_u32(12, 0x20746d66)  # "fmt "
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)  # PCM
	out.encode_u16(22, 1)  # mono
	out.encode_u32(24, _SAMPLE_RATE)
	out.encode_u32(28, _SAMPLE_RATE * 2)  # byte rate
	out.encode_u16(32, 2)  # block align
	out.encode_u16(34, 16)  # bits per sample
	out.encode_u32(36, 0x61746164)  # "data"
	out.encode_u32(40, data.size())
	for i in data.size():
		out[44 + i] = data[i]
	return out


func _prepare_wavs() -> String:
	var dir := _tmp_dir()
	ImportJob.remove_dir_recursive(dir)
	check(_write_file(dir.path_join("sounds/general/a.wav"), _tone_wav(440.0)), "write a.wav")
	check(_write_file(dir.path_join("sounds/general/b.wav"), _tone_wav(660.0)), "write b.wav")
	return dir


func _reset_log(size: int) -> void:
	_counts = PackedInt32Array()
	_counts.resize(size)
	_times.clear()
	_clock = 0.0


func _on_played(index: int) -> void:
	if index >= 0 and index < _counts.size():
		_counts[index] += 1
	_times.append(_clock)


func test_loop_mode() -> void:
	var dir := _prepare_wavs()
	check_eq(
		AmbientSound.wav_path(dir, "DATA\\Sounds\\General\\A.WAV"),
		dir.path_join("sounds/general/a.wav"),
		"WAV path is lowercased and stripped of data/",
	)

	var ambient := AmbientSound.new()
	var ok := ambient.setup({
		"position": Vector3(1.0, 2.0, 3.0),
		"mode": "loop",
		"radius": 12.0,
		"wavs": [
			{"path": "data\\sounds\\general\\a.wav", "volume": 0.5, "weight": 1.0},
			{"path": "data\\sounds\\general\\b.wav", "volume": 1.0, "weight": 1.0},
		],
	}, dir)
	check(ok, "loop setup succeeds")
	check_eq(ambient.position, Vector3(1.0, 2.0, 3.0), "position from the descriptor")

	var player := ambient.get_player()
	check(player != null, "loop creates a player")
	if player != null:
		check_eq(player.max_distance, 12.0, "max_distance is the radius")
		check_eq(player.attenuation_model, AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
				"inverse-distance attenuation")
		check(is_equal_approx(player.volume_db, linear_to_db(0.5)), "volume_db from the WAV volume")
		var stream := player.stream as AudioStreamWAV
		check(stream != null, "the loop stream is a WAV")
		if stream != null:
			check_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "loop_mode is forward")
			check_eq(stream.loop_begin, 0, "loop begins at 0")
			check_eq(stream.loop_end, _FRAMES - 1, "loop_end is a frame short of the end (Android crash)")

	# The stream loaded again for another source must not have been looped in place.
	var source := AudioCatalog.load_stream({"path": dir.path_join("sounds/general/a.wav")}) as AudioStreamWAV
	check(source != null, "source stream reloads")
	if source != null:
		check_eq(source.loop_mode, AudioStreamWAV.LOOP_DISABLED, "the source stream stays unlooped")

	ambient.free()
	ImportJob.remove_dir_recursive(dir)


func test_random_mode_delays() -> void:
	var dir := _prepare_wavs()
	var ambient := AmbientSound.new()
	ambient.set_seed(12345)
	var ok := ambient.setup({
		"position": Vector3.ZERO,
		"mode": "random",
		"radius": 20.0,
		"min_delay": 2.0,
		"max_delay": 5.0,
		"wavs": [
			{"path": "data\\sounds\\general\\a.wav", "volume": 1.0, "weight": 1.0},
			{"path": "data\\sounds\\general\\b.wav", "volume": 0.5, "weight": 2.0},
		],
	}, dir)
	check(ok, "random setup succeeds")

	_reset_log(2)
	ambient.one_shot_played.connect(_on_played)
	var step := 1.0 / 60.0
	for _i in 3600:
		_clock += step
		ambient.tick(step)

	check(_counts[0] > 0 and _counts[1] > 0,
			"both WAVs were chosen (%d, %d)" % [_counts[0], _counts[1]])
	check(_times.size() >= 10, "about one one-shot every 3.5 s (%d in 60 s)" % _times.size())
	var previous := 0.0
	for t in _times:
		var gap := t - previous
		check(gap >= 2.0 - 1e-4, "delay %.3f s is at least min_delay" % gap)
		check(gap <= 5.0 + step + 1e-4, "delay %.3f s is at most max_delay" % gap)
		previous = t

	ambient.free()
	ImportJob.remove_dir_recursive(dir)


func test_zero_weight_never_chosen() -> void:
	var dir := _prepare_wavs()
	var ambient := AmbientSound.new()
	ambient.set_seed(99)
	var ok := ambient.setup({
		"position": Vector3.ZERO,
		"mode": "random",
		"radius": 20.0,
		"min_delay": 0.5,
		"max_delay": 1.0,
		"wavs": [
			{"path": "data\\sounds\\general\\a.wav", "volume": 1.0, "weight": 1.0},
			{"path": "data\\sounds\\general\\b.wav", "volume": 1.0, "weight": 0.0},
		],
	}, dir)
	check(ok, "weighted setup succeeds")

	_reset_log(2)
	ambient.one_shot_played.connect(_on_played)
	for _i in 3600:
		_clock += 1.0 / 60.0
		ambient.tick(1.0 / 60.0)
	check(_counts[0] > 0, "the positive-weight WAV played (%d)" % _counts[0])
	check_eq(_counts[1], 0, "the zero-weight WAV was never chosen")

	ambient.free()
	ImportJob.remove_dir_recursive(dir)


func test_missing_wav_is_skipped() -> void:
	expected_errors = 1  # the skip warning is a logged warning
	var dir := _prepare_wavs()
	var ambient := AmbientSound.new()
	var ok := ambient.setup({
		"position": Vector3.ZERO,
		"mode": "loop",
		"radius": 5.0,
		"wavs": [
			{"path": "data\\sounds\\general\\missing.wav", "volume": 1.0, "weight": 1.0},
			{"path": "data\\sounds\\general\\a.wav", "volume": 1.0, "weight": 1.0},
		],
	}, dir)
	check(ok, "setup succeeds with one missing WAV")
	var player := ambient.get_player()
	check(player != null and player.stream != null, "the remaining WAV is used")

	ambient.free()
	ImportJob.remove_dir_recursive(dir)


func test_setup_fails_without_any_wav() -> void:
	expected_errors = 1  # setup reports that nothing could be loaded
	var dir := _tmp_dir()
	ImportJob.remove_dir_recursive(dir)
	var ambient := AmbientSound.new()
	var ok := ambient.setup({
		"position": Vector3.ZERO,
		"mode": "loop",
		"radius": 5.0,
		"wavs": [
			{"path": "data\\sounds\\general\\missing.wav", "volume": 1.0, "weight": 1.0},
		],
	}, dir)
	check(not ok, "setup returns false when no WAV loads")
	check(ambient.get_player() == null, "no player is built")
	ambient.free()


func test_imported_ambient() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var loop := AmbientSound.new()
	var loop_ok := loop.setup({
		"position": Vector3(10.0, 0.0, 0.0),
		"mode": "loop",
		"radius": 60.0,
		"wavs": [
			{"path": "data\\sounds\\general\\beach_ambience.wav", "volume": 1.0, "weight": 1.0},
		],
	}, import_dir)
	check(loop_ok, "beach ambience sets up")
	var loop_player := loop.get_player()
	check(loop_player != null and loop_player.stream != null, "beach ambience has a stream")
	if loop_player != null:
		var wav := loop_player.stream as AudioStreamWAV
		check(wav != null, "beach ambience is a WAV")
		if wav != null:
			check_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, "beach ambience loops")
			check(wav.loop_end > 0, "beach ambience loop_end is set")
	loop.free()

	var random := AmbientSound.new()
	random.set_seed(7)
	var random_ok := random.setup({
		"position": Vector3.ZERO,
		"mode": "random",
		"radius": 40.0,
		"min_delay": 0.5,
		"max_delay": 1.5,
		"wavs": [
			{"path": "data\\sounds\\general\\chickens_0.wav", "volume": 1.0, "weight": 1.0},
			{"path": "data\\sounds\\general\\chickens_1.wav", "volume": 1.0, "weight": 1.0},
		],
	}, import_dir)
	check(random_ok, "chickens set up")
	_reset_log(2)
	random.one_shot_played.connect(_on_played)
	for _i in 600:
		_clock += 1.0 / 60.0
		random.tick(1.0 / 60.0)
	check(_counts[0] + _counts[1] > 0,
			"chickens play (%d + %d one-shots in 10 s)" % [_counts[0], _counts[1]])
	random.free()
