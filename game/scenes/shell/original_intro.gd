# SPDX-License-Identifier: GPL-3.0-or-later
class_name OriginalIntro
extends Control
## The original game's startup sequence, played from the player's import when UserSettings.original_intro()
## is on: the logo screens of ui/shell/splash, then the intro cartoon. It is the original's intro, not
## ST-Neo branding. Any key or click ends it.

signal finished
## A step begins: a logo container ("globalsplash.bin", ...) or MOVIE. Sound is M8: it plays
## Sounds/Other/splash_catdaddy.wav with "catsplash.bin" and intro_movie.ogg with MOVIE from here.
signal step_started(step: String)

const SCREEN := "shell/splash"
## The logo screens in the order the plan gives (publisher, developer, rating). Not yet checked against
## the original: docs/plans/m6-ui-text.md, "Intro decision".
const LOGOS: Array[String] = ["globalsplash.bin", "catsplash.bin", "rpsplash.bin"]
const MOVIE := "tmovie.bin"
const TICK_MS := 1000.0 / 30.0
const _DEFAULT_MS := 66.67

var import_dir := ""
var _steps: Array[Dictionary] = []
var _step := -1
var _view: Control
var _logo: UiWidget
var _elapsed_ms := 0.0
var _done := false


## How long the original shows a frame stored with `ms`: the containers' default 66.67 ms frames play at
## 30 a second, longer holds as stored. Measured: tmovie.bin's 1890 frames against the 63.15 s of
## Sounds/Other/intro_movie.ogg, and catsplash.bin's 164 short frames plus four 1500 ms holds against the
## 11.50 s of splash_catdaddy.wav (both 66.67 ms per frame would take twice as long).
static func frame_ms(ms: float) -> float:
	return TICK_MS if ms <= _DEFAULT_MS else ms


## The steps the import can play, in order: [{"name", "ms": [frame durations]}] for each logo whose
## pictures were all decoded (catsplash.bin's animation isn't yet: docs/formats.md), then the movie
## ({"name": MOVIE}) when its file is there.
static func steps(root: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir := root.path_join("ui").path_join(SCREEN)
	var path := dir.path_join("layout.json")
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var widgets: Array = layout.get("widgets", []) if layout is Dictionary else []
	for container in LOGOS:
		for w: Dictionary in widgets:
			if w.get("container") != container or w.get("name") != "Opening":
				continue
			var ms := PackedFloat32Array()
			for frame: Dictionary in w.get("frames", []):
				if String(frame.get("image", "")).is_empty():
					ms.clear()
					break
				ms.append(frame_ms(float(frame.get("ms", 0.0))))
			if not ms.is_empty():
				out.append({"name": container, "ms": ms})
	if FileAccess.file_exists(dir.path_join(MOVIE)):
		out.append({"name": MOVIE})
	return out


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_steps = steps(import_dir)
	_next_step()


## Ends the sequence at once (any key or click).
func skip() -> void:
	if _done:
		return
	_done = true
	_close_view()
	set_process(false)
	finished.emit()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var click := event as InputEventMouseButton
	if (key != null and key.pressed and not key.echo) or (click != null and click.pressed):
		get_viewport().set_input_as_handled()
		skip()


func _next_step() -> void:
	_close_view()
	_step += 1
	_elapsed_ms = 0.0
	if _step >= _steps.size():
		skip()
		return
	var step := String(_steps[_step]["name"])
	if step == MOVIE:
		var movie := IntroMovie.open(import_dir.path_join("ui").path_join(SCREEN).path_join(MOVIE))
		if movie == null:
			_next_step()
			return
		movie.finished.connect(_next_step)
		_view = movie
	else:
		var screen := UiScreen.load_screen(import_dir, SCREEN, step)
		if screen == null:
			_next_step()
			return
		_logo = screen.widget("Opening")
		_view = screen
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _logo != null:
		_logo.set_process(false)  # stepped here at the original's rate; after add_child, since _ready re-enables it
	step_started.emit(step)


func _close_view() -> void:
	if _view != null:
		remove_child(_view)
		_view.queue_free()
		_view = null
		_logo = null


func _process(delta: float) -> void:
	if _logo == null:
		return
	_elapsed_ms += delta * 1000.0
	var t := _elapsed_ms
	var ms: PackedFloat32Array = _steps[_step]["ms"]
	for i in ms.size():
		if t < ms[i]:
			_logo.frame = i
			return
		t -= ms[i]
	_next_step()
