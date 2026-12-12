# SPDX-License-Identifier: GPL-3.0-or-later
class_name MusicDirector
extends Node
## The soundtrack (docs/audio.md section 2): one current segment and at most one queued behind it, each new
## segment starting at its start boundary, driven by the game's DM_* calls (the methods below, same names
## without the prefix). Autoloaded as Music. Time comes from advance(), which _process calls with real time
## (music ignores game speed and pause); tests call it with a fake clock and need no playback.

signal segment_started(segment: String)

enum Mode { MENU, CITY, FARM, BEACH, EMERGENCY }
enum Boundary { IMMEDIATE, MARKER_ELSE_END, MARKER_ELSE_BAR }

const BUS := "Music"
## Volume is relative to the MUSIC slider (the bus carries the slider): 0 dB is the slider's level.
const SILENT_DB := -96.0
const FADE_OUT_SECONDS := 5.0
const FADE_IN_SECONDS := 3.0
const _MAPS := {"city": Mode.CITY, "farm": Mode.FARM, "beach": Mode.BEACH}
const _EPS := 1e-6

# Bar lengths: 140, 120 and 149 bpm in 4/4 (768 ticks a beat).
const _BAR_140 := 240.0 / 140.0
const _BAR_120 := 2.0
const _BAR_149 := 240.0 / 149.0
const _CITY_SLOT := 8.0 * _BAR_140
## ingame_city's 18 variations: pieces in 8-bar slots; a C piece fills the last two.
const _CITY_VARIATIONS := [
	["A_1", "A_2", "A_3", "B_2"], ["A_4", "A_6", "A_10", "B_3"], ["A_3", "A_6", "A_3", "B_2"],
	["A_8", "A_3", "A_5", "B_1"], ["A_9", "A_6", "A_8", "B_1"], ["A_1", "A_5", "A_4", "B_3"],
	["A_2", "A_1", "A_3", "A_11"], ["A_8", "A_6", "A_7", "A_9"], ["A_2", "A_10", "A_7", "A_4"],
	["A_5", "A_7", "A_11", "A_9"], ["A_1", "A_2", "A_3", "D_1"], ["A_8", "A_2", "A_3", "D_2"],
	["A_9", "A_5", "A_10", "D_1"], ["A_4", "A_2", "A_1", "D_2"], ["A_4", "A_7", "C_1"],
	["A_11", "A_10", "C_2"], ["A_8", "A_9", "C_1"], ["A_10", "A_7", "C_2"],
]
const _FARM_SECTIONS := [0.0, 60.0, 116.0, 152.0, 212.0, 260.0]
## ingame_farm's 8 variations, one piece per section.
const _FARM_VARIATIONS := [
	["A_1", "B_1", "C_1", "AA_1", "CC_1", "BB_1"], ["A_2", "B_2", "C_2", "AA_2", "CC_2", "BB_2"],
	["A_1", "B_2", "C_1", "AA_2", "CC_1", "BB_1"], ["AA_1", "BB_1", "C_1", "A_1", "CC_1", "B_1"],
	["A_2", "B_1", "C_2", "A_1", "CC_1", "BB_2"], ["AA_2", "B_1", "C_1", "AA_1", "CC_2", "B_1"],
	["AA_1", "B_1", "C_1", "A_1", "CC_1", "BB_1"], ["AA_2", "B_2", "C_2", "A_2", "CC_2", "B_2"],
]

## The segment table (2.2): name -> {length, loops, boundary, bar (s), markers (s into the segment),
## variations (each a list of [start s, WAV name]), cycle (repeats take the variations in order)}.
static var segments := _build_segments()

## Where the player's import is; "" plays nothing (the state still runs).
var import_dir := ""
var mode := Mode.MENU
var faded := false
var ducked := false
## The volume, in dB relative to the slider's level (SILENT_DB is silent).
var level_db := 0.0
var rng := RandomNumberGenerator.new()

var _current := ""
var _time := 0.0  # seconds into the current pass of _current
var _variation := 0
var _piece := 0  # next piece of the variation to start
var _queued := ""  # starts when _current ends
var _pending := ""  # waits _pending_wait seconds for its boundary, then replaces _current
var _pending_then := ""  # queued behind _pending once it starts
var _pending_wait := 0.0
var _menu_started := false
var _ramp_to := 0.0
var _ramp_rate := 0.0  # dB a second toward _ramp_to; 0 when not ramping
var _player: AudioStreamPlayer
var _playing_from := -1.0  # start of the piece the player should be on, -1 when none
var _streams: Dictionary = {}  # path -> AudioStream (null for a missing file)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	_player = AudioStreamPlayer.new()
	_player.bus = BUS
	add_child(_player)


func _process(delta: float) -> void:
	advance(delta)


## The segment playing now ("" when silent), and the one queued behind it.
func current() -> String:
	return _current


func queued() -> String:
	return _queued


## The segment waiting for its start boundary ("" when none).
func pending() -> String:
	return _pending


func variation() -> int:
	return _variation


## Seconds into the current pass of the current segment.
func position() -> float:
	return _time


# --- The game's calls (2.3) ---

## DM_volume: the slider's level, at once.
func volume() -> void:
	_set_level(0.0)


## DM_music_menu: menu A at once, then menu B looping. The second time on, the volume comes back first.
func music_menu() -> void:
	if _menu_started:
		_set_level(0.0)
	_menu_started = true
	mode = Mode.MENU
	# The original queues B as A starts unless loading was asked for meanwhile; A starts at once here, so it can't be.
	_request("music_menu_part_a", "music_menu_part_b")


## DM_music_load: the loading music, once, at its boundary.
func music_load() -> void:
	_request("music_menu_part_c", "")


## DM_music_tutorial: menu D, then the tutorial loop. The mode stays.
func music_tutorial() -> void:
	_request("menu_part_d", "tutorial")


## DM_city_music, DM_farm_music, DM_beach_music: `map` is "city", "farm" or "beach". From the menu the map's intro,
## from an emergency its return sting, then its in-game loop. Nothing in a map mode.
func map_music(map: String) -> void:
	if not _MAPS.has(map) or not (mode == Mode.MENU or mode == Mode.EMERGENCY):
		return
	var loop := "ingame_" + map
	if map == "beach":
		loop = "ingame_beach_%d" % rng.randi_range(1, 4)
	_request(("intro_" + map) if mode == Mode.MENU else ("trans_%s_2" % map), loop)
	mode = _MAPS[map]


## DM_FF_music: the emergency theme at full slider volume. Only the volume changes outside a map mode.
func ff_music() -> void:
	_set_level(0.0)
	faded = false
	if mode == Mode.MENU or mode == Mode.EMERGENCY:
		return
	var map: String = _MAPS.find_key(mode)
	_request("trans_%s_1" % map, "FF_" + map)
	mode = Mode.EMERGENCY


## DM_volume_fade_out: down to silent over 5 s, outside an emergency.
func volume_fade_out() -> void:
	if mode == Mode.EMERGENCY:
		return
	_ramp(SILENT_DB, FADE_OUT_SECONDS)
	faded = true


## DM_volume_fade_in: up to the slider's level over 3 s unless ducked.
func volume_fade_in() -> void:
	if not ducked:
		_ramp(0.0, FADE_IN_SECONDS)
	faded = false


## DM_volume_duck_out: silent at once (unless faded), outside an emergency.
func volume_duck_out() -> void:
	if mode == Mode.EMERGENCY:
		return
	if not faded:
		_set_level(SILENT_DB)
	ducked = true


## DM_volume_duck_in: back to the slider's level at once unless faded. An emergency keeps the duck flag.
func volume_duck_in() -> void:
	if not faded:
		_set_level(0.0)
	if mode != Mode.EMERGENCY:
		ducked = false


## DM_reset_duck_fade: clears both flags; the volume stays.
func reset_duck_fade() -> void:
	faded = false
	ducked = false


## DM_stop_everything: silence at once. The mode stays.
func stop_everything() -> void:
	_current = ""
	_queued = ""
	_pending = ""
	_pending_then = ""
	_stop_audio()


# --- Playback ---

## Moves the music on by `dt` seconds: ramps, boundaries, piece starts, loops and queued segments.
func advance(dt: float) -> void:
	if _ramp_rate != 0.0:
		level_db = move_toward(level_db, _ramp_to, _ramp_rate * dt)
		if is_equal_approx(level_db, _ramp_to):
			_set_level(_ramp_to)
	var left := maxf(dt, 0.0)
	while true:
		if _current.is_empty():
			if _pending.is_empty():
				break
			_start(_pending, _pending_then)  # nothing playing: no boundary to wait for
			continue
		var seg: Dictionary = segments[_current]
		var pieces: Array = seg["variations"][_variation]
		var to_end: float = float(seg["length"]) - _time
		var to_piece: float = float(pieces[_piece][0]) - _time if _piece < pieces.size() else INF
		var to_pending := _pending_wait if not _pending.is_empty() else INF
		var step := maxf(minf(minf(to_end, to_piece), to_pending), 0.0)
		if step > left:
			_time += left
			_pending_wait -= left
			break
		_time += step
		_pending_wait -= step
		left -= step
		if to_pending <= step + _EPS:
			_start(_pending, _pending_then)
		elif to_piece <= step + _EPS:
			_playing_from = float(pieces[_piece][0])
			_piece += 1
		elif bool(seg["loops"]):
			_time = 0.0
			_piece = 0
			_variation = _next_variation(seg, _variation)
		elif not _queued.is_empty():
			_start(_queued, "")
		else:
			_current = ""
			_stop_audio()
	_sync_audio()


# Starts `segment` at its boundary (now if nothing plays), with `then` queued behind it. Replaces anything pending.
func _request(segment: String, then: String) -> void:
	_pending = segment
	_pending_then = then
	_pending_wait = _wait_for(segments[segment]["boundary"])
	if _pending_wait <= _EPS or _current.is_empty():
		_start(segment, then)
		advance(0.0)  # its first piece starts now


# Seconds from now until `boundary` against the current segment (2.1).
func _wait_for(boundary: Boundary) -> float:
	if _current.is_empty() or boundary == Boundary.IMMEDIATE:
		return 0.0
	var seg: Dictionary = segments[_current]
	var length: float = seg["length"]
	var markers: PackedFloat64Array = seg["markers"]
	for m in markers:
		if m >= _time - _EPS:
			return maxf(m - _time, 0.0)
	if not markers.is_empty() and bool(seg["loops"]):
		return length - _time + markers[0]
	if boundary == Boundary.MARKER_ELSE_BAR and markers.is_empty():
		var bar: float = seg["bar"]
		return minf(ceilf((_time - _EPS) / bar) * bar, length) - _time
	return length - _time


func _start(segment: String, then: String) -> void:
	_current = segment
	_queued = then
	_pending = ""
	_pending_then = ""
	_time = 0.0
	_piece = 0
	var seg: Dictionary = segments[segment]
	_variation = rng.randi_range(0, (seg["variations"] as Array).size() - 1)
	segment_started.emit(segment)


func _next_variation(seg: Dictionary, was: int) -> int:
	var count := (seg["variations"] as Array).size()
	# shortcut: city and farm re-pick at random on each repeat (likely, docs/audio.md open question 3).
	return (was + 1) % count if bool(seg["cycle"]) else rng.randi_range(0, count - 1)


func _set_level(db: float) -> void:
	level_db = db
	_ramp_rate = 0.0


# A ramp is linear in dB over `seconds`.
func _ramp(to_db: float, seconds: float) -> void:
	_ramp_to = to_db
	_ramp_rate = absf(to_db - level_db) / seconds
	if _ramp_rate == 0.0:
		level_db = to_db


# Puts the piece due now on the player, at the right offset; the player only plays inside the tree.
func _sync_audio() -> void:
	if _player == null:
		return
	_player.volume_db = level_db
	if _playing_from < 0.0 or _current.is_empty():
		return
	var pieces: Array = segments[_current]["variations"][_variation]
	var wav := String(pieces[_piece - 1][1])
	var stream := _stream(_current, wav)
	_player.stream = stream
	if stream != null and _player.is_inside_tree():
		_player.play(_time - _playing_from)
	_playing_from = -1.0


func _stop_audio() -> void:
	_playing_from = -1.0
	if _player != null:
		_player.stop()


# Music is imported as QOA resources next to the disc's WAVs (importer 16); an older import plays nothing.
func _stream(segment: String, wav: String) -> AudioStream:
	if import_dir.is_empty():
		return null
	var path := import_dir.path_join("sounds/music/%s.sgt/%s.res" % [segment.to_lower(), wav])
	if not _streams.has(path):
		_streams[path] = ResourceLoader.load(path) as AudioStream if FileAccess.file_exists(path) else null
	return _streams[path]


static func _seg(length: float, loops: bool, boundary: Boundary, bar: float, wavs: Array,
		marker_step := 0.0, missing: Array = []) -> Dictionary:
	var markers := PackedFloat64Array()
	if marker_step > 0.0:
		for i in roundi(length / marker_step):
			if not i in missing:
				markers.append(i * marker_step)
	var variations: Array = []
	for wav: String in wavs:
		variations.append([[0.0, wav]])
	return {"length": length, "loops": loops, "boundary": boundary, "bar": bar, "markers": markers,
			"variations": variations, "cycle": false}


static func _build_segments() -> Dictionary:
	var once := false
	var loops := true
	var end := Boundary.MARKER_ELSE_END
	var bar := Boundary.MARKER_ELSE_BAR
	var s := {
		"music_menu_part_a": _seg(7.651, once, Boundary.IMMEDIATE, _BAR_140, ["menu_part_a"]),
		# Menu B's marker at 34.3 s (the sixth) is missing from the data.
		"music_menu_part_b": _seg(109.719, loops, end, _BAR_140, ["menu_part_b"], 16 * 60.0 / 140.0, [5]),
		"music_menu_part_c": _seg(18.817, once, end, _BAR_140, ["menu_part_c"]),
		"menu_part_d": _seg(1.856, once, end, _BAR_120, ["menu_part_d"]),
		"tutorial": _seg(60.0, loops, end, _BAR_120, ["tutorial"]),
		"intro_city": _seg(6.878, once, end, _BAR_140, ["city_intro"]),
		"intro_farm": _seg(4.0, once, end, _BAR_120, ["farm_intro"]),
		"intro_beach": _seg(6.443, once, end, _BAR_149, ["beach_intro"]),
		"ingame_city": _seg(32 * _BAR_140, loops, end, _BAR_140, [], _BAR_140),
		"ingame_farm": _seg(316.0, loops, end, _BAR_120, [], _BAR_120),
		"ingame_beach_1": _seg(56 * _BAR_149, loops, end, _BAR_149, ["beach_a"], _BAR_149),
		"ingame_beach_2": _seg(60 * _BAR_149, loops, end, _BAR_149, ["beach_b"], _BAR_149),
		"ingame_beach_3": _seg(44 * _BAR_149, loops, end, _BAR_149, ["beach_c"], _BAR_149),
		"ingame_beach_4": _seg(88 * _BAR_149, loops, end, _BAR_149, ["beach_d"], _BAR_149),
		"trans_city_1": _seg(_BAR_140, once, bar, _BAR_140, ["city_T_1"]),
		# shortcut: its WAV runs 0.86 s past the segment and is cut at the segment's end (open question 4).
		"trans_city_2": _seg(6.0, once, bar, _BAR_140, ["city_T_2"]),
		"trans_farm_1": _seg(8.0, once, bar, _BAR_120, ["Farm_T_1"]),
		"trans_farm_2": _seg(4.0, once, bar, _BAR_120, ["Farm_T_2"]),
		"trans_beach_1": _seg(2 * _BAR_149, once, bar, _BAR_149, ["beach_T_1"]),
		"trans_beach_2": _seg(2 * _BAR_149, once, end, _BAR_149, ["beach_T_2"]),
		"FF_city": _seg(24 * _BAR_140, loops, bar, _BAR_140, ["city_FF_1"], 2 * _BAR_140),
		"FF_farm": _seg(48.0, loops, bar, _BAR_120, ["Farm_FF_1"], 4 * _BAR_120),
		"FF_beach": _seg(8 * _BAR_149, loops, bar, _BAR_149, ["beach_FF_1", "beach_FF_2", "beach_FF_3"]),
	}
	s["FF_beach"]["cycle"] = true
	for layout: Array in _CITY_VARIATIONS:
		var pieces: Array = []
		for i in layout.size():
			pieces.append([i * _CITY_SLOT, "city_" + String(layout[i])])
		s["ingame_city"]["variations"].append(pieces)
	for layout: Array in _FARM_VARIATIONS:
		var pieces: Array = []
		for i in layout.size():
			pieces.append([_FARM_SECTIONS[i], "Farm_" + String(layout[i])])
		s["ingame_farm"]["variations"].append(pieces)
	return s
