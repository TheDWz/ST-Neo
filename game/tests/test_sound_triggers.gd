extends TestCase
## SoundTriggers: .sndt parsing, firing at the trigger time on each loop, `*` random picks, missing
## files, radius and zoom gain, stacking. Synthetic WAVs; with ST_IMPORT also Bully's real triggers.


static func _entries(wav: String, clip: String, time: float, extra: Array = []) -> Array:
	var e: Array = [["SOUND_TRIGGER_VERSION", "1.400000"], ["NumTriggers", "1"],
		["m_WavFilename", wav], ["m_AnimationName", clip], ["m_AttachPosition", "1.0, 2.0, 3.0"],
		["m_LocalAnimationTriggerTime", "%f" % time], ["m_VolumeScalar", "0.5"],
		["m_OrthoRadius", "100"], ["m_MinOrthoRadius", "20"], ["m_PerspectiveRadius", "10"],
		["m_MinPerspectiveRadius", "2"]]
	return e + extra


## A tiny mono PCM WAV (0.1 s), enough for AudioCatalog to load.
static func _wav() -> PackedByteArray:
	var n := 2205
	var out := PackedByteArray()
	out.resize(44 + n * 2)
	out.encode_u32(0, 0x46464952)
	out.encode_u32(4, 36 + n * 2)
	out.encode_u32(8, 0x45564157)
	out.encode_u32(12, 0x20746d66)
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)
	out.encode_u16(22, 1)
	out.encode_u32(24, 22050)
	out.encode_u32(28, 44100)
	out.encode_u16(32, 2)
	out.encode_u16(34, 16)
	out.encode_u32(36, 0x61746164)
	out.encode_u32(40, n * 2)
	return out


func _import_dir(names: Array) -> String:
	var dir := TestCase.tmp_dir().path_join("sound_triggers")
	ImportJob.remove_dir_recursive(dir)
	SoundTriggers.clear_cache()
	for n: String in names:
		var path := dir.path_join("sounds/people/common/x").path_join(n)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(_wav())
		f.close()
	return dir


func _emitter(entries: Array, import_dir: String) -> SoundTriggers:
	var s := SoundTriggers.new()
	s.rng.seed = 7
	s.setup(SoundTriggers.parse(entries), import_dir)
	return s


func test_parse_reads_the_fields() -> void:
	var t := SoundTriggers.parse(_entries("C:/Work/Data/Sounds/x.wav", "Computer", 0.25, [["m_bLooping", "1"]]))
	check_eq(t.size(), 1, "one trigger")
	check_eq(t[0]["clip"], "computer", "clip lower-cased")
	check_eq(t[0]["pos"], Vector3(1, 2, 3), "attach offset")
	check_eq(t[0]["time"], 0.25, "time")
	check_eq(t[0]["looping"], true, "looping")
	check_eq(t[0]["ortho"], Vector2(100, 20), "ortho radius, min")
	check_eq(t[0]["persp"], Vector2(10, 2), "perspective radius, min")


func test_fires_at_its_time_on_its_clip_each_loop() -> void:
	var dir := _import_dir(["a.wav"])
	var wav := "W:/SCHOOL_TYCOON/Data/Sounds/People/Common/X/a.wav"
	var e := _entries(wav, "Computer", 0.3) + [["m_WavFilename", wav], ["m_AnimationName", "Other"],
		["m_LocalAnimationTriggerTime", "0.1"]]
	var s := _emitter(e, dir)
	var hits: Array[int] = []
	s.fired.connect(func(i: int, _p: String, _g: float) -> void: hits.append(i))
	s.update("computer", 0.0)
	s.update("Computer", 0.2)
	check(hits.is_empty(), "nothing before the trigger time")
	s.update("Computer", 0.4)
	check_eq(hits, [0] as Array[int], "fires once its time is passed, clip name case ignored")
	s.update("Computer", 0.5)
	check_eq(hits.size(), 1, "not again within the loop")
	s.update("Computer", 0.1)  # looped
	s.update("Computer", 0.35)
	check_eq(hits, [0, 0] as Array[int], "fires again on the next loop; the other clip's trigger never")
	s.free()


func test_trigger_at_time_zero_fires_on_a_new_clip() -> void:
	var dir := _import_dir(["a.wav"])
	var s := _emitter(_entries("Data/Sounds/People/Common/X/a.wav", "Idle", 0.0), dir)
	var n := [0]
	s.fired.connect(func(_i: int, _p: String, _g: float) -> void: n[0] += 1)
	s.update("Idle", 0.02)
	check_eq(n[0], 1, "time 0 fires on the first step of a clip")
	s.free()


func test_wildcard_picks_at_random_from_the_matching_files() -> void:
	var dir := _import_dir(["a_0.wav", "a_1.wav", "a_2.wav", "b_0.wav"])
	var s := _emitter(_entries("Data/Sounds/People/Common/X/a_*.wav", "Idle", 0.0), dir)
	var seen := {}
	s.fired.connect(func(_i: int, p: String, _g: float) -> void: seen[p.get_file()] = true)
	for k in 40:
		s.update("Idle", 0.5)
		s.update("Idle", 0.0)  # restart the loop
	check(seen.size() >= 2, "more than one file is picked")
	for f: String in seen:
		check(f.begins_with("a_"), "only matching files: %s" % f)
	s.free()


func test_missing_file_is_skipped_silently() -> void:
	var dir := _import_dir(["a.wav"])
	var s := _emitter(_entries("Data/Sounds/People/Common/X/gone_*.wav", "Idle", 0.0), dir)
	var n := [0]
	s.fired.connect(func(_i: int, _p: String, _g: float) -> void: n[0] += 1)
	s.update("Idle", 1.0)
	check_eq(n[0], 0, "nothing fires")
	check_eq(s.get_child_count(), 0, "no player made")
	s.free()


func test_gain_by_camera_distance_and_zoom() -> void:
	var t := SoundTriggers.parse(_entries("x.wav", "Idle", 0.0))[0]
	check_eq(SoundTriggers.gain(t, true, 5.0, 0.2), 0.5 * 0.2, "inside Min: scalar times zoom gain")
	check_eq(SoundTriggers.gain(t, true, 100.0, 1.0), 0.0, "silent at the radius")
	check(SoundTriggers.gain(t, true, 50.0, 1.0) < 0.5 and SoundTriggers.gain(t, true, 50.0, 1.0) > 0.0,
			"falls in between")
	check_eq(SoundTriggers.gain(t, false, 5.0, 0.2), 0.125, "perspective pair (10, 2) at 5: inverse distance fade")
	check_eq(SoundTriggers.gain(t, false, 10.0, 0.2), 0.0, "perspective: silent at its own radius")
	check_eq(SoundTriggers.gain(t, false, 1.0, 0.2), 0.5, "perspective: no zoom gain")
	check(absf(SoundTriggers.zoom_gain(0.032, 0.032, 1.18) - 0.19) < 1e-5, "start zoom 0.19")
	check(SoundTriggers.zoom_gain(0.032, 0.032 / 1.18, 1.18) > 0.19, "zoomed in is louder")
	check_eq(SoundTriggers.zoom_gain(0.032, 0.09, 1.18), SoundTriggers.ZOOM_GAIN_MIN, "far out floors at 0.08")


func test_non_stackable_sound_skips_while_playing() -> void:
	var dir := _import_dir(["a.wav"])
	var wav := "Data/Sounds/People/Common/X/a.wav"
	var root := Engine.get_main_loop() as SceneTree
	for stack in [false, true]:
		var s := _emitter(_entries(wav, "Idle", 0.0, [["m_bStackablePlayedSound", "1" if stack else "0"]]), dir)
		root.root.add_child(s)
		var n := [0]
		s.fired.connect(func(_i: int, _p: String, _g: float) -> void: n[0] += 1)
		s.update("Idle", 0.05)
		s.update("Idle", 0.0)
		s.update("Idle", 0.05)
		check_eq(n[0], 2 if stack else 1, "stackable=%s" % stack)
		root.root.remove_child(s)
		s.free()


func test_bully_triggers_from_the_import() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	SoundTriggers.clear_cache()
	var t := SoundTriggers.for_mesh(import_dir, "Data/People/Students/Bully/Bully.mesh")
	check_eq(t.size(), 84, "Bully has 84 triggers")
	var typing := 0
	for x in t:
		if (String(x["wav"]).to_lower().contains("keyboardtype")
				and not SoundTriggers.resolve(import_dir, x["wav"]).is_empty()):
			typing += 1
	check(typing > 0, "the keyboard sounds resolve to imported files")
