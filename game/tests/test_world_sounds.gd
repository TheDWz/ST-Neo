extends TestCase
## Checks WorldSounds on a synthetic import: the select voice 0.5 s after a pick, the dangle repeat and
## its stop on the drop, the Select click (_hi and random picks), the LoopWindow loop and its
## cancel, and the hurricane. Time runs on a fake clock through tick(). With ST_IMPORT, checks that the
## people folders and building keys of the real import resolve.

const _SAMPLE_RATE := 22050
const _FRAMES := _SAMPLE_RATE / 10
const _STEP := 1.0 / 60.0

var _log: Array = []  # [time, kind, path] for each played event
var _clock := 0.0


static func _tmp_dir() -> String:
	return TestCase.tmp_dir().path_join("world_sounds")


static func _write_file(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


## A 0.1 s mono 16-bit silent WAV: enough for a real stream.
static func _silent_wav() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(44 + _FRAMES * 2)
	out.encode_u32(0, 0x46464952)  # "RIFF"
	out.encode_u32(4, out.size() - 8)
	out.encode_u32(8, 0x45564157)  # "WAVE"
	out.encode_u32(12, 0x20746d66)  # "fmt "
	out.encode_u32(16, 16)
	out.encode_u16(20, 1)  # PCM
	out.encode_u16(22, 1)  # mono
	out.encode_u32(24, _SAMPLE_RATE)
	out.encode_u32(28, _SAMPLE_RATE * 2)
	out.encode_u16(32, 2)
	out.encode_u16(34, 16)
	out.encode_u32(36, 0x61746164)  # "data"
	out.encode_u32(40, _FRAMES * 2)
	return out


## A synthetic import with the files the tests name.
static func _prepare_import() -> String:
	var dir := _tmp_dir()
	ImportJob.remove_dir_recursive(dir)
	var wav := _silent_wav()
	for rel in [
		"sounds/people/students/femalenerd/select_0.wav",
		"sounds/people/students/femalenerd/select_1.wav",
		"sounds/people/employees/janitor/dangle_0.wav",
		"sounds/people/employees/janitor/dangle_1.wav",
		"sounds/buildings/burger_click.wav",
		"sounds/buildings/burger_click_hi.wav",
		"sounds/buildings/vendingmachine_1_click.wav",
		"sounds/buildings/vendingmachine_2_click.wav",
		"sounds/buildings/computer_large_loop.wav",
		"sounds/general/hurricane.wav",
	]:
		_write_file(dir.path_join(rel), wav)
	return dir


static func _person(mesh: String, staff: bool) -> Person:
	var person := Person.new()
	person.type = PersonType.new()
	person.type.mesh = mesh
	person.is_staff = staff
	return person


static func _building(raw: Dictionary) -> BuildingDef:
	var def := BuildingDef.new()
	def.raw = raw
	return def


func _on_played(kind: String, path: String) -> void:
	_log.append([_clock, kind, path])


func _run(sounds: WorldSounds, seconds: float) -> void:
	var steps := roundi(seconds / _STEP)
	for _i in steps:
		_clock += _STEP
		sounds.tick(_STEP)


func _events(kind: String) -> Array:
	var out: Array = []
	for entry: Array in _log:
		if entry[1] == kind:
			out.append(entry)
	return out


func _new_sounds(dir: String, seed_value: int) -> WorldSounds:
	var sounds := WorldSounds.new()
	sounds.rng.seed = seed_value
	sounds.setup(dir)
	sounds.played.connect(_on_played)
	_log.clear()
	_clock = 0.0
	return sounds


func test_student_voice_after_a_pick() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 1)
	var nerd := _person("data\\people\\Students\\Nerd_Female\\Nerd_Female.mesh", false)
	sounds.student_selected(nerd)
	check_eq(_events("select").size(), 0, "no voice in the same frame as the click")
	_run(sounds, 1.5)
	var voices := _events("select")
	check_eq(voices.size(), 1, "one select voice per pick")
	if voices.size() == 1:
		var entry: Array = voices[0]
		check(absf(float(entry[0]) - 0.5) <= 2.0 * _STEP, "the voice starts 0.5 s after the click (at %.3f)" % float(entry[0]))
		check(String(entry[2]).ends_with("femalenerd/select_0.wav") or String(entry[2]).ends_with("femalenerd/select_1.wav"),
				"a select_* file from the student's folder (%s)" % entry[2])

	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_model_without_a_folder_stays_silent() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 2)
	sounds.student_selected(_person("data\\people\\Students\\jock\\jock.mesh", false))
	_run(sounds, 3.0)
	check_eq(_log.size(), 0, "jocks have no select voice")
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_dangle_repeats_while_carried_and_stops_on_drop() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 3)
	var janitor := _person("data\\People\\Employees\\Janitor\\Janitor.mesh", true)
	var view := Node3D.new()
	sounds.begin_carry(janitor, view)
	check_eq(_events("dangle").size(), 1, "the first dangle plays at pick-up")
	_run(sounds, 12.0)
	var dangles := _events("dangle")
	check(dangles.size() >= 4, "dangle repeats while carried (%d in 12 s)" % dangles.size())
	var previous := float(dangles[0][0])
	for i in range(1, dangles.size()):
		var gap := float(dangles[i][0]) - previous
		check(gap >= 1.5 - 2.0 * _STEP and gap <= 4.0 + 2.0 * _STEP, "repeat gap %.3f s is 1.5-4 s" % gap)
		previous = float(dangles[i][0])
	check(String(dangles[0][2]).get_file().begins_with("dangle_"), "a dangle_* file")

	sounds.end_carry()
	var before := _events("dangle").size()
	_run(sounds, 10.0)
	check_eq(_events("dangle").size(), before, "no dangle after the drop")
	sounds.end_carry()
	check_eq(_log.size(), before, "ending a carry with nobody carried is silent")
	view.free()
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_cancelled_carry_is_silent() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 4)
	var view := Node3D.new()
	sounds.begin_carry(_person("data\\People\\Employees\\Janitor\\Janitor.mesh", true), view)
	sounds.end_carry()
	_run(sounds, 10.0)
	check_eq(_events("dangle").size(), 1, "only the pick-up dangle, none after the cancel")
	view.free()
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_building_click_prefers_hi_and_picks_at_random() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 5)
	sounds.building_selected(_building({"select": "data\\sounds\\buildings\\burger_click.wav"}))
	var clicks := _events("click")
	check_eq(clicks.size(), 1, "a Select click plays at once")
	if clicks.size() == 1:
		check(String(clicks[0][2]).ends_with("buildings/burger_click_hi.wav"), "the _hi file is preferred")

	for _i in 20:
		sounds.building_selected(_building({"select": "data\\sounds\\buildings\\vendingmachine_*_click.wav"}))
	var seen := {}
	for entry: Array in _events("click"):
		seen[String(entry[2]).get_file()] = true
	check(seen.has("vendingmachine_1_click.wav") and seen.has("vendingmachine_2_click.wav"),
			"a * name picks among the matching files")
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_building_without_a_file_is_silent() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 6)
	sounds.building_selected(_building({"select": "data\\sounds\\buildings\\golf_loop_.wav"}))
	sounds.building_selected(_building({"select": "data\\sounds\\buildings\\"}))
	sounds.building_selected(_building({}))
	sounds.building_selected(null)
	check_eq(_events("click").size(), 0, "missing, empty and absent keys play nothing")
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_loop_window_starts_after_two_seconds_and_loops() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 7)
	sounds.interior_opened(_building({"loopwindow": "data\\sounds\\buildings\\computer_large_loop.wav"}))
	_run(sounds, 1.5)
	check_eq(_events("loop").size(), 0, "no loop in the first 2 s")
	_run(sounds, 1.0)
	var loops := _events("loop")
	check_eq(loops.size(), 1, "the loop starts once, about 2 s after entering")
	if loops.size() == 1:
		check(float(loops[0][0]) >= 2.0 - _STEP and float(loops[0][0]) <= 2.0 + 2.0 * _STEP,
				"the loop starts at 2 s (at %.3f)" % float(loops[0][0]))
	var player := sounds.get("_loop") as AudioStreamPlayer
	var stream := player.stream as AudioStreamWAV
	check(stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "the loop stream loops forward")
	check(is_equal_approx(player.volume_db, linear_to_db(0.55)), "the loop plays at the measured gain")
	sounds.interior_closed()
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_loop_window_cancelled_when_closed_before_it_starts() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 8)
	sounds.interior_opened(_building({"loopwindow": "data\\sounds\\buildings\\computer_large_loop.wav"}))
	_run(sounds, 1.0)
	sounds.interior_closed()
	_run(sounds, 5.0)
	check_eq(_events("loop").size(), 0, "closing before 2 s means no loop at all")
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_hurricane_starts_after_point_two_seconds() -> void:
	var dir := _prepare_import()
	var sounds := _new_sounds(dir, 9)
	sounds.hurricane_started()
	_run(sounds, 0.1)
	check_eq(_events("hurricane").size(), 0, "silent in the first 0.1 s")
	_run(sounds, 0.2)
	var winds := _events("hurricane")
	check_eq(winds.size(), 1, "the hurricane starts once, 0.2 s after the click")
	if winds.size() == 1:
		check(String(winds[0][2]).ends_with("sounds/general/hurricane.wav"), "the hurricane file")
	ImportJob.remove_dir_recursive(dir)
	sounds.free()


func test_every_person_folder_resolves_in_the_import() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	for model: String in WorldSounds._FOLDER_OF_MODEL:
		var folder: String = WorldSounds._FOLDER_OF_MODEL[model]
		var dir := imp_dir.path_join("sounds/people").path_join(folder)
		check(DirAccess.dir_exists_absolute(dir), "%s folder %s exists" % [model, folder])
		var prefix := "select_" if folder.begins_with("students/") else "dangle_"
		var found := false
		for file in DirAccess.get_files_at(dir):
			found = found or file.begins_with(prefix)
		check(found, "%s has %s* files" % [model, prefix])


func test_real_building_click_resolves() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var sounds := WorldSounds.new()
	sounds.rng.seed = 10
	sounds.setup(imp_dir)
	sounds.played.connect(_on_played)
	_log.clear()
	sounds.building_selected(_building({"select": "data\\sounds\\buildings\\burger_click.wav"}))
	var clicks := _events("click")
	check_eq(clicks.size(), 1, "BurgerJoint's Select click plays from the import")
	if clicks.size() == 1:
		check(String(clicks[0][2]).ends_with("buildings/burger_click_hi.wav"), "the import's _hi click")
	sounds.free()
