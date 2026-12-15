# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The body of shot_scene.gd (see there), run as a node so the autoloads exist when its scripts compile. Dev tool:
## renders the shell main menu and the Farmland world view (map plus HUD, then with the finance summary, finance history
## and academic graphs open after a few days) at 1920x1080 and saves one PNG each. Needs a window (not --headless):
##   godot --path game -s res://tools/shot_scene.gd -- <import_dir> <out_dir> [<screen>:<widget>[:<instance>] ...]
## Each optional step clicks (or, with a leading ~, hovers) a widget of a UiScreen node such as
## ingameui_hud:ObjectsButton before the world shot, which is then saved as world_farmland_menu_*.png. With SHOT_SAVE=<a
## .stsave file> (e.g. <import>/challenges/games/e0010.stsave) the world shots show that save. With
## SHOT_SHELL=<screen>[:<button>...] (e.g. neosettings:_open_mods:Settings) the shell shot shows that screen, after
## pressing each of our buttons named (or calling the shell method of that name), and is the only shot.
## SHOT_SIZE=<w>x<h> renders at that size and SHOT_DPI=<n> as a touch screen of that DPI (a Pixel
## 9a: SHOT_SIZE=2424x1080 SHOT_DPI=422).

const _SHELL_SCENE := "res://scenes/shell/shell.tscn"
const _WORLD_SCENE := "res://scenes/world/world_view.tscn"
const _LEVEL := "Farmland"
## The world builds its terrain, crowd, and HUD over its first frames; give it a second of them.
const _WORLD_FRAMES := 60
var _size := Vector2i(1920, 1080)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("usage: -- <import_dir> <out_dir>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var size := OS.get_environment("SHOT_SIZE").split("x")
	if size.size() == 2:
		_size = Vector2i(int(size[0]), int(size[1]))
	if OS.get_environment("SHOT_DPI").to_int() > 0:
		UiMetrics.touch_override = 1
		UiMetrics.dpi_override = OS.get_environment("SHOT_DPI").to_float()
	var shell_step := OS.get_environment("SHOT_SHELL")
	if not shell_step.is_empty():
		_save(await _render_shell(args[0], shell_step), args[1].path_join("shell_%s_%dx%d.png" % [
				shell_step.replace(":", "_"), _size.x, _size.y]))
		get_tree().quit(0)
		return
	_save(await _render_shell(args[0]), args[1].path_join("shell_main_%dx%d.png" % [_size.x, _size.y]))
	var steps := args.slice(2)
	if not steps.is_empty():
		_save(await _render_world(args[0], steps), args[1].path_join("world_farmland_menu_%dx%d.png" % [_size.x, _size.y]))
		get_tree().quit(0)
		return
	_save(await _render_world(args[0]), args[1].path_join("world_farmland_%dx%d.png" % [_size.x, _size.y]))
	for page in ["Summary", "History", "academic_button"]:
		_save(await _render_world(args[0], PackedStringArray(), page),
				args[1].path_join("world_graphs_%s_%dx%d.png" % [page.to_lower(), _size.x, _size.y]))
	get_tree().quit(0)


func _save(img: Image, path: String) -> void:
	if img == null:
		printerr("failed to render ", path)
		return
	img.save_png(path)
	print("wrote ", path)


func _viewport() -> SubViewport:
	# An off-screen viewport renders the exact size; a real window is clamped to the monitor.
	var vp := SubViewport.new()
	vp.size = _size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_tree().root.add_child(vp)
	return vp


func _render_shell(import_dir: String, step := "") -> Image:
	var vp := _viewport()
	var shell: Node = load(_SHELL_SCENE).instantiate()
	# Shell._ready() globalises import_dir and opens its first screen, so set it before the tree.
	shell.set("import_dir", import_dir)
	vp.add_child(shell)
	for _i in 3:
		await get_tree().process_frame
	if not step.is_empty():
		var parts := step.split(":")
		shell.call("_show_screen", parts[0])
		for part in parts.slice(1):  # our buttons, pressed in turn, or a shell method (_open_mods)
			var button := shell.find_child(part, true, false) as Button
			if button != null:
				button.pressed.emit()
			else:
				shell.call(part)
			await get_tree().process_frame
		for _i in 5:
			await get_tree().process_frame
	var img := vp.get_texture().get_image()
	vp.queue_free()
	await get_tree().process_frame
	return img


## `steps`: widgets to click or hover (see above). `graphs_page`: a Graphs column button to press
## after a teacher, a classroom and a few days.
func _render_world(import_dir: String, steps := PackedStringArray(), graphs_page := "") -> Image:
	var vp := _viewport()
	var view: Node = load(_WORLD_SCENE).instantiate()
	vp.add_child(view)
	view.call("set_import_dir", import_dir)
	var save_path := OS.get_environment("SHOT_SAVE")
	if not save_path.is_empty():
		if not view.call("load_game", SaveGame.load_file(save_path)):
			printerr("failed to load save ", save_path)
	elif not view.call("select_level", _LEVEL):
		printerr("failed to load level ", _LEVEL)
	if not graphs_page.is_empty():
		var sim: SchoolSim = view.call("get_school_sim")
		sim.hire(sim.candidates("Teacher", 1)[0])
		sim.session.place(sim.session.catalog.get_def("Math_Small"), sim.session.grid.size / 2, 0)
		for _i in 5:
			view.call("step", sim.session.rules.day_length)
		var hud := view.find_child("ingameui_hud", true, false) as UiScreen
		hud.widget("GraphsButton").pressed.emit()
		(view.find_child("ingameui_graphsmenu", true, false) as UiScreen).widget(graphs_page).pressed.emit()
	for _i in _WORLD_FRAMES:
		await get_tree().process_frame
	for step in steps:
		var parts := step.trim_prefix("~").split(":")
		var screen := view.find_child(parts[0], true, false) as UiScreen
		var w := screen.widget(parts[1], int(parts[2]) if parts.size() > 2 else 0) if screen != null else null
		if w == null:
			printerr("no widget for step ", step)
		elif step.begins_with("~"):
			w.mouse_entered.emit()
		else:
			w.pressed.emit()
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	vp.queue_free()
	await get_tree().process_frame
	return img
