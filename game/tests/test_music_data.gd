extends TestCase
## Verifies SgtExtract and MsAdpcm against the music files of an extracted game install.

const _SGT_COUNT := 23
const _WAVE_COUNT := 53
const _TMP := "/test_tmp"


func _cleanup(paths: PackedStringArray) -> void:
	for path in paths:
		DirAccess.remove_absolute(path)


func test_music() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return
	var music := root.path_join("Data/Sounds/Music")
	var sgt_files := PackedStringArray()
	for file in DirAccess.get_files_at(music):
		if file.ends_with(".sgt"):
			sgt_files.append(file)
	sgt_files.sort()
	check_eq(sgt_files.size(), _SGT_COUNT, ".sgt file count")

	var total_waves := 0
	for file in sgt_files:
		var waves := SgtExtract.extract(FileAccess.get_file_as_bytes(music.path_join(file)))
		for wave in waves:
			check(not String(wave["name"]).is_empty(), "wave name in %s" % file)
			check(not (wave["wav"] as PackedByteArray).is_empty(), "wave bytes in %s" % file)
		total_waves += waves.size()
	check_eq(total_waves, _WAVE_COUNT, "embedded wave count")

	var beach := SgtExtract.extract(FileAccess.get_file_as_bytes(music.path_join("FF_beach.sgt")))
	check_eq(beach.size(), 3, "FF_beach wave count")
	var has_ffmpeg := OS.execute("ffmpeg", ["-version"]) == 0
	var dir := OS.get_user_data_dir() + _TMP
	DirAccess.make_dir_recursive_absolute(dir)
	var made := PackedStringArray()
	for i in beach.size():
		var wav: PackedByteArray = beach[i]["wav"]
		var stream := MsAdpcm.decode(wav)
		if stream == null:
			check(false, "decode of %s failed" % beach[i]["name"])
			continue
		if has_ffmpeg:
			var wav_path := dir.path_join("beach_%d.wav" % i)
			var raw_path := dir.path_join("beach_%d.raw" % i)
			made.append(wav_path)
			made.append(raw_path)
			var file := FileAccess.open(wav_path, FileAccess.WRITE)
			if file == null:
				check(false, "cannot write %s" % wav_path)
				continue
			file.store_buffer(wav)
			file.close()
			if OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", wav_path,
					"-f", "s16le", "-acodec", "pcm_s16le", raw_path]) == 0:
				check_eq(stream.data, FileAccess.get_file_as_bytes(raw_path),
						"%s matches ffmpeg" % beach[i]["name"])
			else:
				check(false, "ffmpeg failed to decode %s" % beach[i]["name"])
	_cleanup(made)

	if OS.get_environment("ST_SLOW") == "1":
		var started := Time.get_ticks_usec()
		var samples := 0
		var decoded := 0
		for file in sgt_files:
			var waves := SgtExtract.extract(FileAccess.get_file_as_bytes(music.path_join(file)))
			for wave in waves:
				var wav: PackedByteArray = wave["wav"]
				var stream := MsAdpcm.decode(wav)
				if stream != null:
					decoded += 1
					samples += stream.data.size() / 2
		var elapsed := Time.get_ticks_usec() - started
		print("Decoded %d waves, %d samples in %.3f s" % [decoded, samples, elapsed / 1_000_000.0])
