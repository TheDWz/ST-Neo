extends TestCase
## Compares MsAdpcm with ffmpeg's adpcm_ms decoder and checks 16-bit PCM pass-through.



func _has_ffmpeg() -> bool:
	# On Windows, executing a program that isn't there is an engine error (a test failure here), so ask where.exe.
	if OS.get_name() == "Windows":
		return OS.execute("where", ["ffmpeg"]) == 0
	return OS.execute("ffmpeg", ["-version"]) == 0


func _tmp_dir() -> String:
	var dir := TestCase.tmp_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _run(args: PackedStringArray) -> bool:
	return OS.execute("ffmpeg", args) == 0


func _cleanup(paths: PackedStringArray) -> void:
	for path in paths:
		DirAccess.remove_absolute(path)


func test_adpcm_matches_ffmpeg() -> void:
	if not _has_ffmpeg():
		skip("ffmpeg is not on PATH")
		return
	var dir := _tmp_dir()
	var files := PackedStringArray([
		dir.path_join("stereo.wav"), dir.path_join("stereo.raw"),
		dir.path_join("mono.wav"), dir.path_join("mono.raw"),
	])
	var ok := _run(PackedStringArray([
		"-y", "-loglevel", "error",
		"-f", "lavfi", "-i", "sine=frequency=440:duration=3:sample_rate=44100",
		"-ac", "2", "-c:a", "adpcm_ms", files[0],
	]))
	ok = ok and _run(PackedStringArray([
		"-y", "-loglevel", "error", "-i", files[0],
		"-f", "s16le", "-acodec", "pcm_s16le", files[1],
	]))
	ok = ok and _run(PackedStringArray([
		"-y", "-loglevel", "error",
		"-f", "lavfi", "-i", "sine=frequency=440:duration=3:sample_rate=44100",
		"-ac", "1", "-c:a", "adpcm_ms", files[2],
	]))
	ok = ok and _run(PackedStringArray([
		"-y", "-loglevel", "error", "-i", files[2],
		"-f", "s16le", "-acodec", "pcm_s16le", files[3],
	]))
	if not ok:
		check(false, "ffmpeg could not generate the reference files")
		_cleanup(files)
		return

	var started := Time.get_ticks_usec()
	var stereo_stream := MsAdpcm.decode(FileAccess.get_file_as_bytes(files[0]))
	var elapsed := Time.get_ticks_usec() - started
	if stereo_stream == null:
		check(false, "stereo ADPCM decode returned null")
		_cleanup(files)
		return
	check_eq(stereo_stream.data, FileAccess.get_file_as_bytes(files[1]), "stereo ADPCM matches ffmpeg")
	check_eq(stereo_stream.format, AudioStreamWAV.FORMAT_16_BITS, "stereo sample format")
	check_eq(stereo_stream.mix_rate, 44100, "stereo mix rate")
	check(stereo_stream.stereo, "stereo flag is set")
	var samples := stereo_stream.data.size() / 2
	print("MsAdpcm: %.1f M samples/s (stereo, %d samples)" % [float(samples) / float(maxi(elapsed, 1)), samples])
	var qoa := MsAdpcm.to_qoa(FileAccess.get_file_as_bytes(files[0]))
	check(qoa != null and qoa.format == AudioStreamWAV.FORMAT_QOA, "to_qoa compresses to QOA")
	if qoa != null:
		check(qoa.stereo and qoa.mix_rate == 44100 and absf(qoa.get_length() - 3.0) < 0.01,
				"the QOA copy keeps the channels, rate and length")

	var mono_stream := MsAdpcm.decode(FileAccess.get_file_as_bytes(files[2]))
	if mono_stream == null:
		check(false, "mono ADPCM decode returned null")
		_cleanup(files)
		return
	check_eq(mono_stream.data, FileAccess.get_file_as_bytes(files[3]), "mono ADPCM matches ffmpeg")
	check_eq(mono_stream.mix_rate, 44100, "mono mix rate")
	check(not mono_stream.stereo, "mono flag is cleared")
	_cleanup(files)


func test_pcm_passthrough() -> void:
	if not _has_ffmpeg():
		skip("ffmpeg is not on PATH")
		return
	var dir := _tmp_dir()
	var files := PackedStringArray([dir.path_join("pcm.wav"), dir.path_join("pcm.raw")])
	var ok := _run(PackedStringArray([
		"-y", "-loglevel", "error",
		"-f", "lavfi", "-i", "sine=frequency=440:duration=1:sample_rate=44100",
		"-ac", "2", "-c:a", "pcm_s16le", files[0],
	]))
	ok = ok and _run(PackedStringArray([
		"-y", "-loglevel", "error", "-i", files[0],
		"-f", "s16le", "-acodec", "pcm_s16le", files[1],
	]))
	if not ok:
		check(false, "ffmpeg could not generate the PCM reference files")
		_cleanup(files)
		return
	var stream := MsAdpcm.decode(FileAccess.get_file_as_bytes(files[0]))
	if stream == null:
		check(false, "PCM decode returned null")
		_cleanup(files)
		return
	check_eq(stream.data, FileAccess.get_file_as_bytes(files[1]), "PCM data round-trips")
	check_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, "PCM sample format")
	check_eq(stream.mix_rate, 44100, "PCM mix rate")
	check(stream.stereo, "PCM stereo flag is set")
	_cleanup(files)
