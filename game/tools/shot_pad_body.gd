# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The body of shot_pad.gd (see there), run as a node so the autoloads exist when its scripts compile.

static func _fake_pad() -> Array:
	return [0]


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
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var tag := "%s_%s_%dx%d" % [args[4], args[5], size.x, size.y]
	for _i in 40:
		await get_tree().process_frame
	# Placing: a classroom's ghost under the reticle, a little way up the lot from the middle.
	var cam: GameCamera = view.call("get_camera")
	var open := _open_cell(session)
	cam.bounds = AABB()
	for _i in 3:
		cam.zoom_in()  # a little closer than the start, so the ghost reads
	var under: Vector3 = view.call("_ground_point_at", vp.get_visible_rect().size * 0.5)
	var want := session.grid.corner_of(open) + Vector2(0.5, 0.5)
	cam.focus(cam.target + Vector3(want.x - under.x, 0, want.y - under.z))
	view.call("begin_placement", "Math_Small")
	for _i in 30:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(args[1].path_join("pad_place_%s.png" % tag))
	view.call("cancel_placement")
	# Paused with a pad: the controls popup.
	view.call("_select_speed", 0)
	for _i in 30:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(args[1].path_join("pad_pause_%s.png" % tag))
	get_tree().quit()


# A cell with free ground all round it (5x5), clear of the school's own buildings.
func _open_cell(session: BuildSession) -> Vector2i:
	for x in range(10, session.grid.size.x - 10):
		for y in range(10, session.grid.size.y - 10):
			var ok := true
			for dx in range(-3, 4):
				for dy in range(-3, 4):
					ok = ok and session.grid.state(Vector2i(x + dx, y + dy)) == LotGrid.FREE
			if ok:
				return Vector2i(x, y)
	return session.grid.size / 2
