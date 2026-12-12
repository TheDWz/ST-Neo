# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## MusicDirector against docs/audio.md section 2, on a fake clock: no playback, only the segment state.

const _STEP := 1.0 / 60.0
const _TOLERANCE := 0.001

var _clock := 0.0
var _starts: Array = []  # [segment, start time] in order
var _step_starts: Array[String] = []


func _director(seed_value := 1) -> MusicDirector:
	_clock = 0.0
	_starts = []
	var m := MusicDirector.new()
	m.rng.seed = seed_value
	m.segment_started.connect(func(segment: String) -> void: _step_starts.append(segment))
	return m


# Runs the fake clock to `until` in 1/60 s frames. A segment that starts inside a frame is logged at its exact time:
# the frame's end less the position it has reached.
func _run(m: MusicDirector, until: float) -> void:
	_step_starts.clear()
	_log_starts(m)
	while _clock < until - 1e-9:
		var dt := minf(_STEP, until - _clock)
		m.advance(dt)
		_clock += dt
		_log_starts(m)


func _log_starts(m: MusicDirector) -> void:
	for segment in _step_starts:
		_starts.append([segment, _clock - m.position()])
	_step_starts.clear()


func _call(m: MusicDirector, method: StringName, args: Array = []) -> void:
	m.callv(method, args)
	_log_starts(m)


func _check_starts(expected: Array, message: String) -> void:
	var ok := _starts.size() == expected.size()
	for i in mini(_starts.size(), expected.size()):
		ok = ok and _starts[i][0] == expected[i][0] and absf(float(_starts[i][1]) - float(expected[i][1])) < _TOLERANCE
	check(ok, "%s: expected %s, got %s" % [message, expected, _starts])


func test_menu_plays_a_then_loops_b() -> void:
	var m := _director()
	_call(m, &"music_menu")
	_run(m, 120.0)
	_check_starts([["music_menu_part_a", 0.0], ["music_menu_part_b", 7.651]], "menu A, then B at A's end")
	check_eq(m.current(), "music_menu_part_b", "B loops on past its 109.7 s")
	check_eq(m.mode, MusicDirector.Mode.MENU, "menu mode")
	m.free()


func test_start_loads_then_the_intro_follows_c_then_the_loop() -> void:
	var m := _director()
	_call(m, &"music_menu")
	_run(m, 10.0)
	_call(m, &"music_load")  # B is 2.349 s in: C waits for B's marker at 6.857 s
	check_eq(m.pending(), "music_menu_part_c", "C waits for B's next marker")
	_run(m, 16.0)
	_call(m, &"map_music", ["farm"])  # the world loaded while C plays: the intro waits for C's end
	check_eq(m.mode, MusicDirector.Mode.FARM, "farm mode")
	_run(m, 40.0)
	var c_at := 7.651 + 16.0 * 60.0 / 140.0
	_check_starts([["music_menu_part_a", 0.0], ["music_menu_part_b", 7.651], ["music_menu_part_c", c_at],
			["intro_farm", c_at + 18.817], ["ingame_farm", c_at + 18.817 + 4.0]], "START, load, intro, loop")
	check(m.variation() >= 0 and m.variation() < 8, "a farm variation is picked")
	_call(m, &"map_music", ["farm"])
	check_eq(m.current(), "ingame_farm", "a second map call in farm mode does nothing")
	check_eq(m.pending(), "", "nothing waits after the second map call")
	m.free()


func test_menu_b_has_no_marker_at_34_seconds() -> void:
	var m := _director()
	_call(m, &"music_menu")
	_run(m, 7.651 + 30.0)
	_call(m, &"music_load")
	_run(m, 60.0)
	var c_at := 7.651 + 6.0 * 16.0 * 60.0 / 140.0
	check(_starts.size() == 3 and _starts[2][0] == "music_menu_part_c" and absf(float(_starts[2][1]) - c_at) < _TOLERANCE,
			"C skips the missing 34.3 s marker for the one at 41.1 s: %s" % [_starts])
	m.free()


func test_a_slow_load_starts_the_intro_at_once() -> void:
	var m := _director()
	_call(m, &"music_load")  # nothing plays: C starts at once
	_run(m, 25.0)
	check_eq(m.current(), "", "silence after C")
	_call(m, &"map_music", ["city"])
	_run(m, 35.0)
	_check_starts([["music_menu_part_c", 0.0], ["intro_city", 25.0], ["ingame_city", 25.0 + 6.878]],
			"intro at the map call, then the loop")
	m.free()


func test_emergency_round_trip_at_the_markers() -> void:
	var m := _director()
	_call(m, &"map_music", ["farm"])
	_run(m, 9.3)  # the farm loop is 5.3 s in
	_call(m, &"ff_music")
	check_eq(m.mode, MusicDirector.Mode.EMERGENCY, "emergency mode")
	_call(m, &"ff_music")  # the game calls it again while the disaster lasts: no new sting
	_run(m, 28.0)  # FF_farm is 10 s in
	_call(m, &"volume_fade_out")
	check(not m.faded and m.level_db == 0.0, "the emergency theme ignores a day fade")
	_call(m, &"map_music", ["farm"])
	check_eq(m.mode, MusicDirector.Mode.FARM, "back to farm mode")
	_run(m, 40.0)
	_check_starts([["intro_farm", 0.0], ["ingame_farm", 4.0], ["trans_farm_1", 10.0], ["FF_farm", 18.0],
			["trans_farm_2", 34.0], ["ingame_farm", 38.0]], "sting at the next bar, return at FF's next 8 s marker")
	m.free()


func test_beach_picks_one_of_four_loops() -> void:
	var picked := {}
	for seed_value in 40:
		var m := _director(seed_value)
		m.map_music("beach")
		picked[m.queued()] = true
		m.free()
	var names := picked.keys()
	names.sort()
	check_eq(names, ["ingame_beach_1", "ingame_beach_2", "ingame_beach_3", "ingame_beach_4"], "a uniform pick of four")


func test_beach_emergency_cycles_its_variations_and_returns_at_the_pass_end() -> void:
	var m := _director()
	_call(m, &"map_music", ["beach"])
	var bar := 240.0 / 149.0
	_run(m, 6.443 + 2.5)
	_call(m, &"ff_music")  # 2.5 s into the loop: the sting waits for its bar marker at 2 bars
	_run(m, 6.443 + 2.0 * bar + 3.221 + 0.5)
	var first := m.variation()
	_run(m, 6.443 + 2.0 * bar + 3.221 + 12.886 + 0.5)
	check_eq(m.variation(), (first + 1) % 3, "FF_beach takes its variations in order")
	_call(m, &"map_music", ["beach"])  # FF_beach has no markers: the return waits for the pass's end
	_run(m, 60.0)
	var ff_at := 6.443 + 2.0 * bar + 3.221
	check_eq(_starts.size(), 6, "intro, loop, sting, FF, return, loop: %s" % [_starts])
	if _starts.size() == 6:
		check(absf(float(_starts[2][1]) - (6.443 + 2.0 * bar)) < _TOLERANCE, "sting at the beach loop's bar marker")
		check(absf(float(_starts[3][1]) - ff_at) < _TOLERANCE, "FF_beach after the sting")
		check_eq(_starts[4][0], "trans_beach_2", "the return sting")
		check(absf(float(_starts[4][1]) - (ff_at + 2.0 * 12.886)) < 0.002, "at the end of the second FF pass")
		check(String(_starts[5][0]).begins_with("ingame_beach_"), "a beach loop follows")
	m.free()


func test_day_fades_ducks_and_their_flags() -> void:
	var m := _director()
	m.volume_fade_out()
	_run(m, 2.5)
	check(absf(m.level_db + 48.0) < 0.01, "a fade out is linear in dB: halfway at 2.5 s (%f)" % m.level_db)
	_run(m, 5.0)
	check(m.faded and m.level_db == MusicDirector.SILENT_DB, "silent after 5 s, faded")
	m.volume_duck_out()
	check(m.ducked and m.level_db == MusicDirector.SILENT_DB, "a duck while faded leaves the volume")
	m.volume_fade_in()
	_run(m, 10.0)
	check(not m.faded and m.level_db == MusicDirector.SILENT_DB, "a fade in while ducked stays silent")
	m.volume_duck_in()
	check(not m.ducked and m.level_db == 0.0, "the duck in restores the volume at once")

	m.volume_fade_out()
	_run(m, 15.0)
	m.volume_fade_in()
	_run(m, 16.5)
	check(absf(m.level_db + 48.0) < 0.01, "a fade in is linear in dB over 3 s (%f)" % m.level_db)
	_run(m, 18.0)
	check(m.level_db == 0.0 and not m.faded, "full after 3 s")

	m.volume_fade_out()
	_run(m, 19.0)
	m.reset_duck_fade()
	check(not m.faded and not m.ducked, "reset clears both flags")
	m.volume_fade_out()
	_run(m, 25.0)
	m.music_menu()
	check_eq(m.level_db, MusicDirector.SILENT_DB, "the first menu music leaves the volume alone")
	m.volume_fade_out()
	m.music_menu()
	check_eq(m.level_db, 0.0, "the menu music after a game restores the volume at once")

	m.map_music("city")
	m.volume_fade_out()
	_run(m, 26.0)
	m.ff_music()
	check(m.level_db == 0.0 and not m.faded, "the emergency theme cancels a fade")
	m.volume_duck_out()
	check(not m.ducked and m.level_db == 0.0, "an emergency ignores a duck")
	m.stop_everything()
	check(m.current().is_empty() and m.pending().is_empty() and m.queued().is_empty(), "stop silences everything")
	check_eq(m.mode, MusicDirector.Mode.EMERGENCY, "stop keeps the mode")
	m.free()


func test_tutorial_music_and_the_variation_layouts() -> void:
	var m := _director()
	_call(m, &"music_menu")
	_run(m, 10.0)
	_call(m, &"music_tutorial")
	_run(m, 80.0)
	var d_at := 7.651 + 16.0 * 60.0 / 140.0
	_check_starts([["music_menu_part_a", 0.0], ["music_menu_part_b", 7.651], ["menu_part_d", d_at],
			["tutorial", d_at + 1.856]], "menu D at B's marker, then the tutorial loop")
	check_eq(m.mode, MusicDirector.Mode.MENU, "the tutorial keeps menu mode")
	m.free()

	var city: Array = MusicDirector.segments["ingame_city"]["variations"]
	check_eq(city.size(), 18, "18 city variations")
	check_eq(city[14].map(func(p: Array) -> String: return p[1]), ["city_A_4", "city_A_7", "city_C_1"],
			"variation 14 ends with a two-slot C piece")
	check(absf(float(city[14][2][0]) - 16.0 * 240.0 / 140.0) < _TOLERANCE, "the C piece starts at slot 3 (27.4 s)")
	var farm: Array = MusicDirector.segments["ingame_farm"]["variations"]
	check_eq(farm.size(), 8, "8 farm variations")
	check_eq(farm[7].map(func(p: Array) -> float: return p[0]), [0.0, 60.0, 116.0, 152.0, 212.0, 260.0],
			"six farm sections")
	check_eq(farm[7][0][1], "Farm_AA_2", "farm variation 7 opens with AA_2 (heard in video C)")


func test_every_piece_is_in_the_import() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	# QOA copies come with importer 17; an older import has the WAVs only.
	var ext := ".res" if ImportJob.has_current_import(import_dir) else ".wav"
	var missing: Array[String] = []
	for segment: String in MusicDirector.segments:
		for pieces: Array in MusicDirector.segments[segment]["variations"]:
			for piece: Array in pieces:
				var path := import_dir.path_join("sounds/music/%s.sgt/%s%s" % [segment.to_lower(), piece[1], ext])
				if not FileAccess.file_exists(path) and not path in missing:
					missing.append(path)
	check_eq(missing, [] as Array[String], "every piece of the segment table is imported (%s)" % ext)
	if ext == ".res":
		var m := MusicDirector.new()
		m.import_dir = import_dir
		var stream: AudioStream = m.call("_stream", "ingame_farm", "Farm_A_1")
		check(stream is AudioStreamWAV and (stream as AudioStreamWAV).format == AudioStreamWAV.FORMAT_QOA,
				"the director loads the QOA copy")
		m.free()
