# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The body of shot_original_ui.gd (see there), run as a node so the autoloads exist when its scripts compile.
## A step pad=<button> (a, b, x, y, lb, rb, up, down, left, right) taps a pad button, and chord=x / chord=y taps it
## with the d-pad held down. With SHOT_PAD_SET=xbox or deck the shot is a pad player's on a desktop: no touch, the
## pad's icons in that set, and time for the highlight's tooltip to show.

const _PAD := {
	"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y, "lb": JOY_BUTTON_LEFT_SHOULDER,
	"rb": JOY_BUTTON_RIGHT_SHOULDER, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		printerr("usage: -- <import_dir> <out_png> <width>x<height> <dpi> [<screen>:<widget>[:<instance>] ...]")
		get_tree().quit(2)
		return
	var size := Vector2i(int(args[2].get_slice("x", 0)), int(args[2].get_slice("x", 1)))
	var pad_set := OS.get_environment("SHOT_PAD_SET")
	UiMetrics.touch_override = 0 if not pad_set.is_empty() else 1
	if not pad_set.is_empty():
		UserSettings.set_pad_prompts(pad_set)
		PadCursor.active = true
	UiMetrics.dpi_override = float(args[3])
	UiMetrics.safe_override = Rect2(Vector2.ZERO, Vector2(size))
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_tree().root.add_child(vp)
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	vp.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.call("set_import_dir", args[0])
	var save := OS.get_environment("SHOT_SAVE")  # a .stsave to show instead of a new Farmland game
	if save.is_empty():
		view.call("select_level", "Farmland")
	elif not view.call("load_game", SaveGame.load_file(save)):
		printerr("failed to load save ", save)
	view.call("set_ui_theme", "original")
	if OS.get_environment("SHOT_ORIGINAL_SIZE") == "1":  # Original size, never enlarged
		UserSettings.set_ui_original_size(true)
		UserSettings.apply_display()
	for _i in 40:
		await get_tree().process_frame
	if OS.get_environment("SHOT_SHARP") == "1":  # the player turns on sharp scaling in the open game
		UserSettings.set_ui_sharp_scaling(true)
		UserSettings.apply_display()
	var resize := OS.get_environment("SHOT_RESIZE_FROM")  # e.g. 1000x500: load there, then grow to the full size
	if not resize.is_empty():
		vp.size = Vector2i(int(resize.get_slice("x", 0)), int(resize.get_slice("x", 1)))
		for _i in 5:
			await get_tree().process_frame
		vp.size = size
		for _i in 5:
			await get_tree().process_frame
	for step in args.slice(4):
		if String(step).begins_with("pad=") or String(step).begins_with("chord="):
			PadCursor.active = true
			var button: int = _PAD[String(step).get_slice("=", 1)]
			var chord := String(step).begins_with("chord=")
			var taps: Array = [[JOY_BUTTON_DPAD_DOWN, true]] if chord else []
			taps.append_array([[button, true], [button, false]])
			if chord:
				taps.append([JOY_BUTTON_DPAD_DOWN, false])
			for t: Array in taps:
				var ev := InputEventJoypadButton.new()
				ev.button_index = t[0]
				ev.pressed = t[1]
				view.call("handle_pad_input", ev)
			for _i in 5:
				await get_tree().process_frame
			continue
		var tap := String(step).begins_with("tap=")  # a mouse tap, with touch input on, instead of the widget's signal
		var parts := String(step).trim_prefix("tap=").split(":")
		var screen := view.find_child(parts[0], true, false) as UiScreen
		var w := screen.widget(parts[1], int(parts[2]) if parts.size() > 2 else 0) if screen != null else null
		if w == null:
			printerr("no widget for step ", step)
		elif tap:
			TouchInput.active = true
			var at := w.get_global_rect().get_center()
			for pressed in [null, true, false]:
				var ev: InputEvent = InputEventMouseMotion.new() if pressed == null else InputEventMouseButton.new()
				ev.position = at
				ev.global_position = at
				if pressed != null:
					(ev as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
					(ev as InputEventMouseButton).pressed = pressed
				vp.push_input(ev)
				await get_tree().process_frame
		else:
			w.pressed.emit()
		for _i in 5:
			await get_tree().process_frame
	var after := OS.get_environment("SHOT_RESIZE_TO")  # e.g. 1900x850: resize after the steps (a system bar appearing)
	if not after.is_empty():
		vp.size = Vector2i(int(after.get_slice("x", 0)), int(after.get_slice("x", 1)))
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < (2000 if not pad_set.is_empty() else 0):  # the tooltip waits 1.5 s
		await get_tree().process_frame
	for _i in 20:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(args[1])
	get_tree().quit()
