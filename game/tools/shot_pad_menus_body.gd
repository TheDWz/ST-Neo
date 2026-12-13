# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The body of shot_pad_menus.gd (see there), run as a node so the autoloads exist when its scripts compile.


static func _fake_pad() -> Array:
	return [0]


static func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e


func _tap(view: Control, index: JoyButton) -> void:
	view.call("handle_pad_input", _button(index, true))
	view.call("handle_pad_input", _button(index, false))


func _frames(n := 20) -> void:
	for _i in n:
		await get_tree().process_frame


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 6:
		printerr("usage: -- <import_dir> <out_dir> <width> <height> <theme> <xbox|deck>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var size := Vector2i(int(args[2]), int(args[3]))
	UserSettings.set_pad_prompts(args[5])
	PadCursor.active = true
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_tree().root.add_child(vp)
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	vp.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.call("set_import_dir", args[0])
	view.call("select_level", "Farmland")
	view.call("set_ui_theme", args[4])
	view.connected_pads = _fake_pad
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	var tag := "%s_%s_%dx%d" % [args[4], args[5], size.x, size.y]
	var out: String = args[1]
	var sim: SchoolSim = view.call("get_school_sim")
	sim.banners.ticker.current = "Mr. Pembleton has joined the staff."
	await _frames(40)
	vp.get_texture().get_image().save_png(out.path_join("pad_menus_hud_%s.png" % tag))
	_tap(view, JOY_BUTTON_X)  # the first category, its first building focused
	await _frames()
	_tap(view, JOY_BUTTON_DPAD_RIGHT)
	await _frames()
	vp.get_texture().get_image().save_png(out.path_join("pad_menus_rail_%s.png" % tag))
	_tap(view, JOY_BUTTON_Y)  # School window
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)  # Finances
	await _frames(30)
	_tap(view, JOY_BUTTON_DPAD_DOWN)
	await _frames(5)
	vp.get_texture().get_image().save_png(out.path_join("pad_menus_window_%s.png" % tag))
	_tap(view, JOY_BUTTON_B)
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, true))
	_tap(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_Y)
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, false))
	await _frames()
	vp.get_texture().get_image().save_png(out.path_join("pad_menus_chord_%s.png" % tag))
	get_tree().quit()
