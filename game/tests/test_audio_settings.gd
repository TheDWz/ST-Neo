# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The audio buses, the volume curve on them, the Detail pick for `_hi` sounds, and AmbientSound on its bus.
## Synthetic files and a fake slider only: no playback.

## docs/audio.md 2.5: the slider's measured points (value, dB). The curve is within 3 dB of each.
const _MEASURED := \
		[[0.10, -38.2], [0.25, -26.9], [0.40, -17.6], [0.50, -12.5], [0.60, -8.5], [0.80, -2.5], [0.95, -0.35]]


func _scratch(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join(name + ".cfg")


func _restore() -> void:
	UserSettings.path = "user://settings.cfg"
	for channel in UserSettings.VOLUME_CHANNELS:
		UserSettings.apply_volume(channel, UserSettings.volume(channel))


func _bus_db(channel: String) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(UserSettings.VOLUME_BUSES[channel]))


func test_the_three_buses_exist() -> void:
	for bus in ["Music", "SFX", "Ambient"]:
		check(AudioServer.get_bus_index(bus) >= 0, "bus %s is in the layout" % bus)


func test_curve_matches_the_measured_points() -> void:
	for point in _MEASURED:
		var db := UserSettings.volume_db(point[0])
		check(absf(db - point[1]) <= 3.0, "%s: %.2f dB is within 3 dB of %.2f" % [point[0], db, point[1]])
		check(absf(db - 40.0 * log(point[0]) / log(10.0)) < 0.001, "%s follows 40 log10(v)" % point[0])
	check(absf(UserSettings.volume_db(0.5) - -12.04) < 0.01, "the default music slider is -12.04 dB")
	check_eq(UserSettings.volume_db(0.0), -80.0, "zero is silent")
	check_eq(UserSettings.volume_db(1.0), 0.0, "full is 0 dB")


func test_stored_volume_sets_the_bus() -> void:
	_scratch("bus")
	check_eq(UserSettings.set_volume("music", 0.25), OK, "the volume saves")
	UserSettings.apply_volume("music", UserSettings.volume("music"))
	check(absf(_bus_db("music") - UserSettings.volume_db(0.25)) < 0.001, "the Music bus gets the stored volume")
	UserSettings.apply_volume("sound_effects", 0.0)
	check_eq(_bus_db("sound_effects"), -80.0, "SFX at 0 is silent")
	_restore()


func test_audio_detail_is_the_detail_radio() -> void:
	_scratch("detail")
	check_eq(UserSettings.audio_detail(), 2, "high by default")
	UserSettings.set_detail(0)
	check_eq(UserSettings.audio_detail(), 0, "the Low radio sets the sound detail")
	_restore()


func test_detail_picks_the_hi_file_when_it_exists() -> void:
	var dir := tmp_dir().path_join("audio_detail")
	DirAccess.make_dir_recursive_absolute(dir)
	for file in ["turn.wav", "turn_hi.wav", "debt.wav"]:
		var f := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
		f.store_8(0)
		f.close()
	var turn := dir.path_join("turn.wav")
	check_eq(AudioCatalog.path_for_detail(turn, 0), turn, "Low plays the plain file")
	check_eq(AudioCatalog.path_for_detail(turn, 1), dir.path_join("turn_hi.wav"), "Medium plays the _hi file")
	check_eq(AudioCatalog.path_for_detail(turn, 2), dir.path_join("turn_hi.wav"), "High plays the _hi file")
	check_eq(AudioCatalog.path_for_detail(dir.path_join("debt.wav"), 2), dir.path_join("debt.wav"),
			"no _hi file: the plain one")


func test_ambient_sound_plays_on_the_ambient_bus() -> void:
	var dir := tmp_dir().path_join("ambient_bus")
	DirAccess.make_dir_recursive_absolute(dir.path_join("sounds/general"))
	# A 0.1 s mono 16-bit silent WAV.
	var data := PackedByteArray()
	data.resize(2205 * 2)
	var wav := PackedByteArray()
	wav.resize(44)
	wav.encode_u32(0, 0x46464952)
	wav.encode_u32(4, 36 + data.size())
	wav.encode_u32(8, 0x45564157)
	wav.encode_u32(12, 0x20746d66)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 1)
	wav.encode_u32(24, 22050)
	wav.encode_u32(28, 44100)
	wav.encode_u16(32, 2)
	wav.encode_u16(34, 16)
	wav.encode_u32(36, 0x61746164)
	wav.encode_u32(40, data.size())
	var f := FileAccess.open(dir.path_join("sounds/general/a.wav"), FileAccess.WRITE)
	f.store_buffer(wav + data)
	f.close()
	var ambient := AmbientSound.new()
	var ok := ambient.setup({"mode": "loop", "radius": 10.0,
			"wavs": [{"path": "data\\sounds\\general\\a.wav", "volume": 1.0}]}, dir)
	check(ok, "the synthetic loop sets up")
	if ok:
		check_eq(ambient.get_player().bus, &"Ambient", "the source plays on the Ambient bus")
	ambient.free()
