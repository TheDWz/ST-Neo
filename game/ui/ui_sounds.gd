# SPDX-License-Identifier: GPL-3.0-or-later
class_name UiSounds
extends RefCounted
## The original's interface sounds (docs/audio.md section 3): which sound each widget plays when the pointer
## enters it and when it is clicked, and the one non-positional player on the SFX bus they all go through.
## UiScreen looks widgets up here by its screen key and the widget's name. A widget with no entry, and every
## entry the doc marks "guess", "never heard" or "not measured", is silent. Sound files are the player's
## own import (<import>/sounds/ui/<name>.wav, or <name>_hi.wav at MED/HIGH detail).

const BUS := "SFX"

# [hover sound, click sound]; "" is silent. A click may be an Array: one sound per instance of the widget.
const _TOP := ["alt_rollover_c", "ingame_downclick_a"]  # HUD top bar
const _ROUND := ["alt_rollover_c", "downclick"]  # HUD bottom buttons that open a panel
const _ENTRY := ["alt_rollover_b", "ingame_downclick_b"]  # drop-down column entries
const _TILE := ["alt_rollover_b", ""]  # item tiles in an open row
const _SHELL_FORWARD := ["rollover", "downclick"]
const _SHELL_BACK := ["rollover", "back"]
const _SHELL_LABEL := ["rollover", ""]
const _CLOSE := ["ingame_rollover", "back"]
const _CLOSE_QUIET := ["ingame_rollover", ""]
const _HOVER_ALT := ["alt_rollover", ""]
const _STEP := ["alt_rollover", "ingame_downclick_b"]  # notepad Up / Down
const _TAB := ["alt_rollover", "turn"]  # side-panel tabs
const _LISTS := {"up": _STEP, "down": _STEP, "close": _CLOSE}

const _TABLE := {
	"shell/main": {"Play": _SHELL_FORWARD, "Settings": _SHELL_FORWARD, "Credits": _SHELL_FORWARD,
		"Update": _SHELL_LABEL, "Quit": _SHELL_LABEL},
	# Tutorial isn't in the doc's list; it is treated like its sibling buttons.
	"shell/playselect": {"Challenge": _SHELL_FORWARD, "InstantAction": _SHELL_FORWARD,
		"LoadGame": _SHELL_FORWARD, "Tutorial": _SHELL_FORWARD, "Back": _SHELL_BACK},
	"shell/challenge": {"Back": _SHELL_BACK, "Start": _SHELL_LABEL},  # difficulty tabs: guess, silent
	"shell/instantaction": {"Back": _SHELL_BACK, "Start": _SHELL_LABEL},
	"shell/loadgame": {"Back": _SHELL_BACK, "Start": _SHELL_LABEL},
	"shell/creditsscreen": {"Back": _SHELL_BACK},
	"shell/optionsmenu": {"done": _SHELL_BACK, "radial": ["ingame_rollover", "downclick"],
		"soundeffectsbknd": _CLOSE_QUIET, "musicbknd": _CLOSE_QUIET, "ambientbknd": _CLOSE_QUIET},
	"ingameui/savedialog": {"save": _SHELL_LABEL, "back": _SHELL_LABEL},

	"ingameui/hud": {
		"StucturesButton": _TOP, "ObjectsButton": _TOP, "LandscapeButton": _TOP, "PathsButton": _TOP,
		"HireStaffButton": _TOP, "StaffStatsButton": _TOP, "StudentStatsButton": _TOP,
		"StructureStatsButton": _TOP, "GraphsButton": _TOP, "SaveButton": _TOP,
		"newspaper": _ROUND, "ObjectivesButton": _ROUND, "HistoryButton": _ROUND,
		# Pausing is a guess (silent): UiSounds.click plays this only for the click that unpauses.
		"pause": ["alt_rollover_c", "back"],
		"radial": ["alt_rollover", ["ingame_downclick_a", "ingame_downclick_b", "ingame_downclick_c"]],
		"expand": _HOVER_ALT,
		"zoom_in_z0": ["rollover", "rollover"], "zoom_in_z1": ["rollover", "rollover"],
		"zoom_in_z2": ["rollover", "rollover"], "zoom_out_z0": ["rollover", "rollover"],
		"zoom_out_z1": ["rollover", "rollover"], "zoom_out_z2": ["rollover", "rollover"],
		"rotate_left_z0_over": ["rollover", "ingame_downclick_a"],
		"rotate_left_z1_over": ["rollover", "ingame_downclick_a"],
		"rotate_left_z2_over": ["rollover", "ingame_downclick_a"],
		"rotate_right_z0_over": ["rollover", "ingame_downclick_a"],
		"rotate_right_z1_over": ["rollover", "ingame_downclick_a"],
		"rotate_right_z2_over": ["rollover", "ingame_downclick_a"],
		"trash": ["open_lid", "destroy_building"],
	},
	"ingameui/fullscreenviewport": {"expand": _HOVER_ALT},
	"ingameui/buildmenu": {
		"admin_button": _ENTRY, "academic_button": _ENTRY, "food_button": _ENTRY, "toilet_button": _ENTRY,
		"fun_button": _ENTRY, "athletic_button": _ENTRY,
		"build_button": _HOVER_ALT,  # the card's picture: its click ("buy") is a guess
		"close": _CLOSE_QUIET, "@icons/icons.bin": _TILE,
	},
	"ingameui/objectsmenu": {
		"statues": _ENTRY, "fountains": _ENTRY, "fences": _ENTRY, "objects": _ENTRY, "trees": _ENTRY,
		"flowers": _ENTRY, "bushes": _ENTRY, "editSigns": _ENTRY,
		"@_objectsslideout.bin": ["alt_rollover_b", "buy"],
		"@_plantsslideout.bin": ["alt_rollover_b", "ingame_downclick_c"],
	},
	"ingameui/pathsmenu": {"dozer": _ENTRY, "paths": _ENTRY, "terrain": _ENTRY, "Path1": _TILE, "close": _CLOSE},
	"ingameui/optionsmenu": {"save": _ENTRY, "exit": _ENTRY},
	"ingameui/graphsmenu": {"morale_button": _ENTRY, "academic_button": _ENTRY, "athletic_button": _ENTRY,
		"condition_button": _ENTRY, "obedience_button": _ENTRY, "graph_button": _ENTRY, "report_card": _ENTRY},
	"ingameui/hiremenu": {
		"principal_button": _ENTRY, "teacher_button": _ENTRY, "coach_button": _ENTRY, "food_button": _ENTRY,
		"janitor_button": _ENTRY, "landscaper_button": _ENTRY, "maintainance_button": _ENTRY,
		"createStudent_button": _ENTRY, "Havok_Button": _ENTRY,
		"scroll_left": _ENTRY, "scroll_right": _ENTRY, "hire": _HOVER_ALT, "close": _CLOSE,
	},
	"ingameui/allstaffmenu": {"teachers": _ENTRY, "principals": _ENTRY, "cafeteria": _ENTRY, "coaches": _ENTRY,
		"janitors": _ENTRY, "landscapers": _ENTRY, "maintainence": _ENTRY, "list": _ENTRY,
		"up": _STEP, "down": _STEP, "close": _CLOSE},
	"ingameui/allstudentsmenu": {"thoughts": _ENTRY, "list": _ENTRY, "averages": _ENTRY,
		"up": _STEP, "down": _STEP, "close": _CLOSE},
	"ingameui/allbuildingsmenu": _LISTS,
	"ingameui/buildinglistmenu": {"full_list": _ENTRY, "academic_list": _ENTRY, "athletic_list": _ENTRY,
		"entertainment_list": _ENTRY, "other_list": _ENTRY},
	"ingameui/newspapermenu": {"Prev": ["alt_rollover", "turn_newspaper"], "Next": ["alt_rollover", "turn_newspaper"],
		"Close": _CLOSE, "EventButton": ["alt_rollover", "downclick"]},
	"ingameui/eventdescription": {"Purchase": _CLOSE_QUIET, "Cancel": _CLOSE},
	"ingameui/objectives": {"ObjectivesButton": _CLOSE},
	"ingameui/bannerhistorymenu": {"HistoryButton": _CLOSE},
	"ingameui/areyousurescreen": {"Yes": _CLOSE_QUIET, "No": _CLOSE},
	"ingameui/buildingstats": {"tab1": _TAB, "tab2": _TAB, "close": _CLOSE_QUIET},
	"ingameui/staffstats": {"tab1": _TAB, "tab2": _TAB, "close": _CLOSE_QUIET, "pickUp": _CLOSE_QUIET,
		"fire": ["ingame_rollover", "fire"]},
	"ingameui/studentstats": {"tab1": _TAB, "tab2": _TAB, "tab3": _TAB, "close": _CLOSE_QUIET},
	"ingameui/decorationstats": {"close": _CLOSE_QUIET, "move": _HOVER_ALT, "sell": ["alt_rollover", "sell"]},
}

## Tests set this to hear the sound names instead of playing them; it takes the name.
static var sink := Callable()

static var _player: AudioStreamPlayer
static var _streams := {}  # file path -> AudioStream


## The sound `wname` (in `container`, instance `instance`) plays when the pointer enters it, or "".
static func hover(screen_key: String, wname: String, container := "") -> String:
	return String(_entry(screen_key, wname, container)[0])


## The sound a click on that widget plays, or "". `selected` is the widget's state before the click.
static func click(screen_key: String, wname: String, container := "", instance := 0, selected := false) -> String:
	var value: Variant = _entry(screen_key, wname, container)[1]
	var sound := String((value as Array)[mini(instance, (value as Array).size() - 1)] if value is Array else value)
	if screen_key == "ingameui/hud":
		if (wname == "radial" and selected) or (wname == "pause" and not selected):
			return ""
	return sound


static func _entry(screen_key: String, wname: String, container: String) -> Array:
	var screen: Dictionary = _TABLE.get(screen_key, {})
	return screen.get(wname, screen.get("@" + container, ["", ""]))


## Plays interface sound `sound` from the import at `import_root`. Silent for "", a missing file, or no root.
static func play(import_root: String, sound: String) -> void:
	if sound.is_empty():
		return
	if sink.is_valid():
		sink.call(sound)
		return
	if import_root.is_empty() or DisplayServer.get_name() == "headless":
		return
	var stream := _stream(import_root, sound)
	if stream == null:
		return
	if not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.bus = BUS  # Godot falls back to Master until the bus exists
		_player.max_polyphony = 8  # a hover and the click 0.2 s later overlap
		(Engine.get_main_loop() as SceneTree).root.add_child(_player)
	_player.stream = stream
	_player.play()


static func _stream(import_root: String, sound: String) -> AudioStream:
	# A bare name is in sounds/ui; "general/fire_alarm" names another folder.
	var base := import_root.path_join("sounds").path_join(sound if "/" in sound else "ui/" + sound)
	var path := base + ("_hi" if _use_stereo() else "") + ".wav"
	if not FileAccess.file_exists(path):
		path = base + ".wav"
	if not _streams.has(path):
		_streams[path] = AudioCatalog.load_stream({"path": path}) if FileAccess.file_exists(path) else null
	return _streams[path]


# MED and HIGH Detail play the stereo `_hi` file; LOW the plain mono one (docs/audio.md section 1).
# shortcut: always HIGH until UserSettings.audio_detail() lands (THE-136), then ask it here.
static func _use_stereo() -> bool:
	return true
