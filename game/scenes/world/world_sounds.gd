# SPDX-License-Identifier: GPL-3.0-or-later
class_name WorldSounds
extends Node
## Voices and building sounds from the player's import (docs/audio.md 4.1, 4.3-4.5): a student's select
## voice when selected (Student List or world click); a staff member's dangle loop while carried; a
## building's Select click when selected (Building List, world click, placement); its LoopWindow loop
## while the full-screen interior is open; and the hurricane when Create Havoc starts one. The place
## sound on a staff drop is the interface sounds' (UiSounds), not this node's.
## Timing runs in tick(), so tests drive a fake clock. Birds and ambience are AmbientSound's (4.5).

## A sound was chosen and started. [param kind] is "select", "dangle", "click", "loop" or "hurricane";
## [param path] is the WAV file. Emitted only when the file loaded.
signal played(kind: String, path: String)

const _SFX_BUS := "SFX"  # M8-1 creates the bus; until then Godot plays on Master
const _VOICE_DELAY := 0.5  # a select voice starts 0.5 s after the click (measured on world clicks, 0-1 s on list picks)
const _DANGLE_MIN := 1.5  # a carried person's dangle repeats every 1.5-4 s
const _DANGLE_MAX := 4.0
const _CARRY_RADIUS := 100.0  # guess: positional radius, not measured (4.6 gives only the zoom curve)
const _LOOP_DELAY := 2.0  # a LoopWindow starts about 2 s after the interior opens
const _LOOP_GAIN := 0.55  # LoopWindow gains measured at 0.5-0.6
const _HURRICANE_DELAY := 0.2  # the hurricane starts 0.2 s after the click

## Person model (the mesh's file name, lower case) -> folder under sounds/people, from the people data
## and audio.md 4.1. Jock has no folder, so jocks stay silent.
const _FOLDER_OF_MODEL := {
	"normal_male": "students/malenormal", "normal_female": "students/femalenormal",
	"nerd_male": "students/malenerd", "nerd_female": "students/femalenerd",
	"snob_female": "students/femalesnob", "bully": "students/bully",
	"cheerleader": "students/cheerleader", "rocker": "students/rocker",
	"principal": "teachers/principal",
	"teacher_female01": "teachers/femaleteacher_1", "teacher_female02": "teachers/femaleteacher_2",
	"teacher_female03": "teachers/femaleteacher_3", "teacher_male01": "teachers/maleteacher_1",
	"teacher_male02": "teachers/maleteacher_2",
	"coach_female01": "teachers/femalecoach_1", "coach_female02": "teachers/femalecoach_2",
	"coach_male01": "teachers/malecoach_1", "coach_male02": "teachers/malecoach_2",
	"janitor": "employees/janitor", "landscaper": "employees/landscaper",
	"maintenance": "employees/maintenance", "lunchlady01": "employees/lunchlady_1",
	"lunchlady02": "employees/lunchlady_2",
}

## Source of the random picks. Seed it with rng.seed in tests.
var rng := RandomNumberGenerator.new()

var _import_dir := ""
var _streams: Dictionary = {}  # path -> AudioStream, or null when the file is missing or unreadable
var _due: Array = []  # {"tag": String, "left": float, "run": Callable}, run once when left reaches 0
var _voice: AudioStreamPlayer
var _loop: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _disaster: AudioStreamPlayer
var _carrying := false
var _carry_dir := ""
var _carry_player: AudioStreamPlayer3D = null


## Creates the players and sets the import folder. Sounds stay silent until this is called.
func setup(import_dir: String) -> void:
	_import_dir = import_dir
	if _voice != null:
		return
	_voice = _new_flat_player()
	_loop = _new_flat_player()
	_sfx = _new_flat_player()
	_disaster = _new_flat_player()


## A student was selected (Student List or world click): one select voice, 0.5 s later. No cooldown;
## the caller decides when a pick counts (not while the same student stays selected).
func student_selected(student: Person) -> void:
	var dir := _person_dir(student)
	if dir.is_empty() or _voice == null:
		return
	_cancel("select")
	_later("select", _VOICE_DELAY, _say_select.bind(dir))


## A building was selected (Building List, world click, or placed and auto-selected): its Select click.
func building_selected(def: BuildingDef) -> void:
	var path := _building_file(def, "select")
	if not path.is_empty() and _sfx != null:
		_play_flat(_sfx, "click", path)


## The full-screen interior of `def` opened: its LoopWindow loop starts after 2 s and runs until
## interior_closed(). Opening another interior replaces the loop.
func interior_opened(def: BuildingDef) -> void:
	interior_closed()
	var path := _building_file(def, "loopwindow")
	if not path.is_empty() and _loop != null:
		_later("loop", _LOOP_DELAY, _start_loop.bind(path))


## The interior view closed: the loop stops and a pending start is dropped.
func interior_closed() -> void:
	_cancel("loop")
	if _loop != null:
		_loop.stop()


## A staff member was picked up with the hand: the dangle repeats while `view` (their node) is carried.
func begin_carry(member: Person, view: Node3D) -> void:
	end_carry()
	_carrying = true
	_carry_dir = _person_dir(member)
	if _carry_dir.is_empty() or view == null:
		return
	_carry_player = AudioStreamPlayer3D.new()
	_carry_player.bus = _SFX_BUS
	_carry_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_carry_player.max_distance = _CARRY_RADIUS
	view.add_child(_carry_player)
	_dangle()


## The carried staff member was dropped or the carry was cancelled: the dangle stops. Does nothing when
## nobody is carried.
func end_carry() -> void:
	if not _carrying:
		return
	_carrying = false
	_cancel("dangle")
	if _carry_player != null:
		if is_instance_valid(_carry_player):
			if _carry_player.get_parent() != null:
				_carry_player.get_parent().remove_child(_carry_player)
			_carry_player.free()
		_carry_player = null


## Create Havoc started a hurricane: its sound after 0.2 s.
func hurricane_started() -> void:
	if _disaster != null:
		_later("hurricane", _HURRICANE_DELAY, _play_flat.bind(_disaster, "hurricane", _sound_file("general/hurricane")))


## Advances the pending starts and the repeats by [param delta] seconds.
func tick(delta: float) -> void:
	if delta <= 0.0 or _due.is_empty():
		return
	var remaining: Array = []
	var ready: Array = []
	for item: Dictionary in _due:
		item["left"] = float(item["left"]) - delta
		if item["left"] <= 0.0:
			ready.append(item)
		else:
			remaining.append(item)
	_due = remaining
	for item: Dictionary in ready:
		(item["run"] as Callable).call()


func _process(delta: float) -> void:
	tick(delta)


func _say_select(dir: String) -> void:
	var path := _pick(dir, "select_*.wav")
	if not path.is_empty():
		_play_flat(_voice, "select", path)


func _dangle() -> void:
	if _carry_player == null or not is_instance_valid(_carry_player):
		return  # the view went away with its node
	var path := _pick(_carry_dir, "dangle_*.wav")
	if not path.is_empty():
		_play_3d(_carry_player, "dangle", path)
	_later("dangle", rng.randf_range(_DANGLE_MIN, _DANGLE_MAX), _dangle)


func _start_loop(path: String) -> void:
	var source := _stream(path) as AudioStreamWAV
	if source == null or _loop == null:
		return
	# Loop a copy so the stream cached for other sources stays unlooped.
	var looped := source.duplicate() as AudioStreamWAV
	looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looped.loop_begin = 0
	looped.loop_end = roundi(looped.get_length() * float(looped.mix_rate))
	_loop.stream = looped
	_loop.volume_db = linear_to_db(_LOOP_GAIN)
	if _loop.is_inside_tree():
		_loop.play()
	played.emit("loop", path)


func _play_flat(player: AudioStreamPlayer, kind: String, path: String) -> void:
	var stream := _stream(path)
	if stream == null:
		return
	player.stream = stream
	if player.is_inside_tree():
		player.play()
	played.emit(kind, path)


func _play_3d(player: AudioStreamPlayer3D, kind: String, path: String) -> void:
	var stream := _stream(path)
	if stream == null:
		return
	player.stream = stream
	if player.is_inside_tree():
		player.play()
	played.emit(kind, path)


func _new_flat_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = _SFX_BUS
	add_child(player)
	return player


func _later(tag: String, seconds: float, run: Callable) -> void:
	_due.append({"tag": tag, "left": seconds, "run": run})


func _cancel(tag: String) -> void:
	var kept: Array = []
	for item: Dictionary in _due:
		if item["tag"] != tag:
			kept.append(item)
	_due = kept


## The loaded stream for an import path, or null when the file is missing or cannot be read.
func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = AudioCatalog.load_stream({"path": path}) if FileAccess.file_exists(path) else null
	return _streams[path]


## Folder of the person's voices under sounds/people, or "" when the model has none.
func _person_dir(person: Person) -> String:
	if person == null or person.type == null or _import_dir.is_empty():
		return ""
	var model := person.type.mesh.replace("\\", "/").get_file().get_basename().to_lower()
	var folder: String = _FOLDER_OF_MODEL.get(model, "")
	return "" if folder.is_empty() else _import_dir.path_join("sounds/people").path_join(folder)


## A fixed file under sounds/ (for example "ui/place_building"), its `_hi` variant when there is one.
func _sound_file(rel: String) -> String:
	return _hi_variant(_import_dir.path_join("sounds").path_join(rel + ".wav"))


## One file for a building key (`select` or `loopwindow`) from the building's INI. A `*` in the name
## means a random pick among the matching files. "" when the key is empty or missing.
func _building_file(def: BuildingDef, key: String) -> String:
	if def == null or _import_dir.is_empty():
		return ""
	var wav := AmbientSound.wav_path(_import_dir, String(def.raw.get(key, "")))
	if wav.get_file().is_empty():
		return ""
	return _pick(wav.get_base_dir(), wav.get_file())


## A random file in `dir` whose name matches `name_pattern` (`*` wildcards, case-insensitive). The
## `_hi` variants are left out of the pick and swapped in afterwards. Sorted first, so a seed repeats.
func _pick(dir: String, name_pattern: String) -> String:
	var names: Array = []
	for file in DirAccess.get_files_at(dir):
		if file.matchn(name_pattern) and not file.get_basename().ends_with("_hi"):
			names.append(file)
	if names.is_empty():
		return ""
	names.sort()
	var chosen := String(names[rng.randi_range(0, names.size() - 1)])
	return _hi_variant(dir.path_join(chosen))


## shortcut: always HIGH detail, so `_hi` files are preferred; UserSettings.audio_detail() (M8-1) should
## decide this once it lands, and this helper is the one place to change.
func _hi_variant(path: String) -> String:
	var hi := path.trim_suffix(".wav") + "_hi.wav"
	return hi if FileAccess.file_exists(hi) else path
