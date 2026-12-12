# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Objectives dialog. Instant Action has one goal and uses its own panel. In a challenge the
## panel shows the goal text and the Time Limit / Time Left / Best Time strip, and when the challenge ends it opens
## by itself as the pass or fail panel (docs/challenges.md, "Pass and fail screens").

signal closed
## PLAY on the result panel.
signal play_pressed
## QUIT on the result panel.
signal quit_requested

const _INSTANT_ACTION_KEY := "This is Instant Action mode.  Your only goal is to have fun.  You rule the school!"
# The Instant Action panel sits 25 px below the challenge panel the layout's Close button belongs to.
const _CLOSE_OFFSET := Vector2(0.0, 25.0)
# The result panels' two green boxes start at x=316 and 404; the strip's three fields start at 268, 362 and 456.
const _BEST_TIME_AT_RESULT := Vector2(-130.0, 0.0)
const _YOUR_TIME_AT_RESULT := Vector2(52.0, 0.0)

var _screen: UiScreen
var _run: ChallengeRun
var _clock: SchoolClock
var _forced := false


func setup(screen: UiScreen, texts: StringTable) -> void:
	_screen = screen
	_screen.widget("ObjectivesButton").hide()
	for field in ["description", "description_instant_action"]:
		var label := _screen.text_label(field)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_screen.widget_pressed.connect(_on_pressed)
	_screen.set_text("description_instant_action", texts.lookup(_INSTANT_ACTION_KEY, _INSTANT_ACTION_KEY))
	set_challenge(null, null)
	set_open(false)


## Switches to the panels of `run` (null: Instant Action's), reading the time from `clock`.
func set_challenge(run: ChallengeRun, clock: SchoolClock) -> void:
	_run = run
	_clock = clock
	_forced = false
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.z_index = 0
	_show_panel()


## Opens the pass or fail panel and keeps it open until PLAY or QUIT.
func show_result() -> void:
	_forced = true
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.z_index = 30
	_show_panel()
	_screen.visible = true


func is_forced() -> bool:
	return _forced


func set_open(open: bool) -> void:
	if not open and _forced:
		return
	_screen.visible = open
	if open:
		_show_panel()


func is_open() -> bool:
	return _screen != null and _screen.visible


func _process(_delta: float) -> void:
	if _run != null and _screen.visible:
		_update_times()


func _show_panel() -> void:
	var result := _run.result if _run != null else ""
	var playing := _run != null and result.is_empty()
	_screen.widget("backgroundInstantAction").visible = _run == null
	_screen.widget("backgroundInGame").visible = playing
	_screen.widget("backgroundWin").visible = result == ChallengeRun.PASS
	_screen.widget("backgroundLose").visible = result == ChallengeRun.FAIL
	for wname in ["quit", "continue"]:
		_screen.widget(wname).visible = not result.is_empty()
	_screen.widget("close").visible = result.is_empty()
	_screen.offset_widget("close", _CLOSE_OFFSET if _run == null else Vector2.ZERO)
	_screen.text_label("description_instant_action").visible = _run == null
	_screen.set_text("description", _run.description if playing else "")
	_screen.offset_text("best_time", _BEST_TIME_AT_RESULT if not result.is_empty() else Vector2.ZERO)
	_screen.offset_text("time_left", _YOUR_TIME_AT_RESULT if not result.is_empty() else Vector2.ZERO)
	_screen.set_text("time_limit", "" if _run == null or not playing else str(int(_run.time_limit)))
	_update_times()


# Time Left runs on (it goes negative on the last day); on a result panel the same field is Your Time.
func _update_times() -> void:
	if _run == null:
		for field in ["time_limit", "time_left", "best_time"]:
			_screen.set_text(field, "")
		return
	var best := "%.2f" % _run.best_time if _run.best_time >= 0.0 else ""
	if _run.result.is_empty():
		_screen.set_text("time_left", "%.2f" % (_run.time_limit - ChallengeRun.elapsed(_clock)))
	else:
		_screen.set_text("time_left", "%.2f" % _run.shown_time(_clock))
	_screen.set_text("best_time", best)


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	match wname:
		"close":
			set_open(false)
			closed.emit()
		"continue":
			_forced = false
			_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_screen.z_index = 0
			if _run != null:
				_run.panel_closed = true
			set_open(false)
			play_pressed.emit()
			closed.emit()
		"quit":
			quit_requested.emit()
