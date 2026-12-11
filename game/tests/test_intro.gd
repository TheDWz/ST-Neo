# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The optional original intro: its setting, the logo steps and skipping (synthetic), and the intro
## cartoon decoded from the player's import (ST_IMPORT).

const _STEP_MS := 1000.0 / 30.0


func test_setting_is_off_by_default_and_persists() -> void:
	var dir := tmp_dir().path_join("user_settings")
	DirAccess.make_dir_recursive_absolute(dir)
	var saved := UserSettings.path
	UserSettings.path = dir.path_join("settings.cfg")
	check(not UserSettings.original_intro(), "the original intro is off without a settings file")
	check_eq(UserSettings.set_original_intro(true), OK, "the setting saves")
	check(UserSettings.original_intro(), "the setting is read back from the file")
	UserSettings.set_original_intro(false)
	check(not UserSettings.original_intro(), "the setting turns off again")
	UserSettings.path = saved


func test_frame_durations() -> void:
	check_eq(OriginalIntro.frame_ms(66.6666), _STEP_MS, "default frames play at 30 a second")
	check_eq(OriginalIntro.frame_ms(1500.0), 1500.0, "holds keep their stored time")


func _logo(container: String, image: String, ms: Array) -> Dictionary:
	var frames: Array = []
	for m: float in ms:
		frames.append({"image": image, "ms": m, "rect": [0, 0, 2, 2],
			"layers": [{"image": image, "rect": [0, 0, 2, 2], "src": [0, 0, 2, 2]}] if image else []})
	return {"container": container, "name": "Opening", "kind": "variants", "rect": [0, 0, 2, 2], "frames": frames}


## A synthetic import with three logo screens; the developer logo has no decoded pictures.
func _fake_import() -> String:
	var root := tmp_dir().path_join("intro_import")
	var dir := root.path_join("ui/shell/splash")
	DirAccess.make_dir_recursive_absolute(dir.path_join("globalsplash.bin"))
	DirAccess.make_dir_recursive_absolute(dir.path_join("rpsplash.bin"))
	var png := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	png.save_png(dir.path_join("globalsplash.bin/0.png"))
	png.save_png(dir.path_join("rpsplash.bin/0.png"))
	var layout := {"screen": "shell/splash", "canvas": [800, 600], "widgets": [
		_logo("rpsplash.bin", "rpsplash.bin/0.png", [66.67, 4000.0]),
		_logo("catsplash.bin", "", [66.67, 1500.0]),
		_logo("globalsplash.bin", "globalsplash.bin/0.png", [66.67, 6000.0]),
	]}
	var f := FileAccess.open(dir.path_join("layout.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(layout))
	f.close()
	return root


func test_steps_follow_the_plan_order_and_skip_undecoded_logos() -> void:
	var steps := OriginalIntro.steps(_fake_import())
	var names: Array = steps.map(func(s: Dictionary) -> String: return s["name"])
	check_eq(names, ["globalsplash.bin", "rpsplash.bin"], "logo order; no pictures, no step; no movie file, no movie")
	if steps.size() == 2:
		check_eq(steps[0]["ms"], PackedFloat32Array([_STEP_MS, 6000.0]), "publisher logo frame times")


func test_sequence_plays_in_order_and_any_key_skips() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var intro := OriginalIntro.new()
	intro.import_dir = _fake_import()
	intro.set_process(false)  # driven by hand below
	var started: Array[String] = []
	var ended := [0]
	intro.step_started.connect(func(s: String) -> void: started.append(s))
	intro.finished.connect(func() -> void: ended[0] += 1)
	tree.root.add_child(intro)
	check_eq(started, ["globalsplash.bin"] as Array[String], "the publisher logo comes first")
	intro._process(6.0)
	check_eq(started.size(), 1, "the publisher logo is held for 6 s")
	intro._process(0.2)
	check_eq(started, ["globalsplash.bin", "rpsplash.bin"] as Array[String], "then the rating logo")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_SPACE
	intro._input(key)
	check_eq(ended[0], 1, "a key ends the intro")
	intro._input(key)
	intro._process(10.0)
	check_eq(ended[0], 1, "it ends only once")
	intro.free()

	intro = OriginalIntro.new()
	intro.import_dir = _fake_import()
	intro.set_process(false)
	intro.finished.connect(func() -> void: ended[0] += 1)
	tree.root.add_child(intro)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	intro._input(click)
	check_eq(ended[0], 2, "a click ends the intro too")
	intro.free()

	intro = OriginalIntro.new()
	intro.import_dir = _fake_import()
	intro.set_process(false)
	intro.finished.connect(func() -> void: ended[0] += 1)
	tree.root.add_child(intro)
	for i in 120:
		intro._process(0.1)
	check_eq(ended[0], 3, "left alone, the intro ends after its last step")
	intro.free()


func test_imported_intro() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var steps := OriginalIntro.steps(import_dir)
	var names: Array = steps.map(func(s: Dictionary) -> String: return s["name"])
	check_eq(names, ["globalsplash.bin", "rpsplash.bin", "tmovie.bin"],
		"the logos with decoded pictures, then the cartoon (catsplash's animation is not decoded)")

	var movie := IntroMovie.open(import_dir.path_join("ui/shell/splash/tmovie.bin"))
	check(movie != null, "the intro cartoon opens")
	if movie == null:
		return
	check_eq(roundi(movie.length_ms()), 63000, "1890 frames at 30 a second")
	check_eq(movie.change_count(), 709, "the picture changes 709 times")
	var first := movie.decode_change(0)
	check(first != null and first.get_size() == Vector2i(800, 600), "the first picture decodes at 800x600")

	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(movie)
	for i in 400:
		if movie.texture != null:
			break
		OS.delay_msec(5)
		await tree.process_frame
	check(movie.texture != null, "the worker decodes the first picture while playing")
	movie.free()
