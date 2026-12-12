extends TestCase
## Checks the audio catalog and browser against a synthetic WAV, and (with ST_IMPORT) every
## imported sound and music file.

const _ENTRY_COUNT := 1077
const _WAV_COUNT := 1076
const _OGG_COUNT := 1
const _MUSIC_COUNT := 53


static func _tmp_dir() -> String:
	return TestCase.tmp_dir().path_join("audio_browser")


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir != null:
		for file in dir.get_files():
			dir.remove(file)
		for sub in dir.get_directories():
			_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func _write_file(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


## A 0.1 s 440 Hz mono 16-bit PCM WAV.
static func _tone_wav() -> PackedByteArray:
	var sample_rate := 22050
	var frames := sample_rate / 10
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(12000.0 * sin(TAU * 440.0 * float(i) / float(sample_rate))))
	var out := PackedByteArray()
	out.resize(44 + data.size())
	out.encode_u32(0, 0x46464952)  # "RIFF"
	out.encode_u32(4, 36 + data.size())
	out.encode_u32(8, 0x45564157)  # "WAVE"
	out.encode_u32(12, 0x20746d66)  # "fmt "
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)  # PCM
	out.encode_u16(22, 1)  # mono
	out.encode_u32(24, sample_rate)
	out.encode_u32(28, sample_rate * 2)  # byte rate
	out.encode_u16(32, 2)  # block align
	out.encode_u16(34, 16)  # bits per sample
	out.encode_u32(36, 0x61746164)  # "data"
	out.encode_u32(40, data.size())
	for i in data.size():
		out[44 + i] = data[i]
	return out


func test_synthetic_audio() -> void:
	var dir := _tmp_dir()
	_remove_tree(dir)
	var wav_path := dir.path_join("sounds/ui/tone.wav")
	check(_write_file(wav_path, _tone_wav()), "write synthetic WAV")

	var entries := AudioCatalog.scan(dir)
	check_eq(entries.size(), 1, "scan finds the synthetic WAV")
	if entries.size() != 1:
		_remove_tree(dir)
		return
	var entry := entries[0]
	check_eq(String(entry["path"]), wav_path, "entry path")
	check_eq(String(entry["group"]), "ui", "entry group")
	check_eq(String(entry["name"]), "tone", "entry name")
	check_eq(String(entry["kind"]), "sound", "entry kind")

	var stream := AudioCatalog.load_stream(entry)
	check(stream != null, "load_stream returns a stream")
	if stream != null:
		check(stream.get_length() > 0.0, "stream has a positive length")

	var scene: PackedScene = load("res://scenes/viewer/audio_browser.tscn")
	check(scene != null, "audio_browser.tscn loads")
	if scene != null:
		var browser: Control = scene.instantiate()
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child(browser)
		browser.set_import_dir(dir)
		var list := browser.find_child("Tree", true, false) as Tree
		check(list != null, "browser has a Tree")
		if list != null:
			var root_item := list.get_root()
			check(root_item != null, "tree has a root")
			if root_item != null:
				check_eq(root_item.get_child_count(), 1, "tree lists one group")
				if root_item.get_child_count() == 1:
					var group_item := root_item.get_child(0)
					check_eq(group_item.get_text(0), "ui", "group name")
					check_eq(group_item.get_child_count(), 1, "group lists one sound")
					if group_item.get_child_count() == 1:
						var item := group_item.get_child(0)
						check_eq(item.get_text(0), "tone", "sound name")
						var meta: Variant = item.get_metadata(0)
						check(meta is Dictionary and String(meta["path"]) == wav_path,
								"tree item metadata")
		tree.root.remove_child(browser)
		browser.free()
	_remove_tree(dir)


func test_imported_audio() -> void:
	var root := OS.get_environment("ST_IMPORT")
	if root.is_empty():
		skip("ST_IMPORT is not set")
		return
	var started := Time.get_ticks_usec()
	var entries := AudioCatalog.scan(root)
	var wavs := 0
	var oggs := 0
	var music := 0
	for entry in entries:
		var lower := String(entry["path"]).to_lower()
		if lower.ends_with(".wav"):
			wavs += 1
		elif lower.ends_with(".ogg"):
			oggs += 1
		if String(entry["kind"]) == "music":
			music += 1
	check_eq(entries.size(), _ENTRY_COUNT, "scanned entry count")
	check_eq(wavs, _WAV_COUNT, "scanned WAV count")
	check_eq(oggs, _OGG_COUNT, "scanned OGG count")
	check_eq(music, _MUSIC_COUNT, "scanned music count")
	for i in range(1, entries.size()):
		check(String(entries[i - 1]["path"]) < String(entries[i]["path"]), "entries sorted by path")
		if String(entries[i - 1]["path"]) >= String(entries[i]["path"]):
			break

	var loaded := 0
	# intro_movie.ogg carries an invalid Vorbis comment ("Sonic Foundry Ogg Vorbis 1.0
	# Final", which has no "="), so Godot logs exactly one warning while parsing it.
	expected_errors = 1
	for entry in entries:
		var stream := AudioCatalog.load_stream(entry)
		if stream == null:
			check(false, "load failed: %s" % entry["path"])
			continue
		if stream.get_length() <= 0.0:
			check(false, "zero length: %s" % entry["path"])
			continue
		loaded += 1
	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	print("AudioCatalog: loaded %d/%d streams in %.2f s" % [loaded, entries.size(), seconds])
	check_eq(loaded, entries.size(), "every entry loads")
	# 120 s: about 57 s alone, past 60 s when the parallel runner shares the CPU with other suites.
	check(seconds < 120.0, "loading took %.2f s, expected under 120 s" % seconds)
