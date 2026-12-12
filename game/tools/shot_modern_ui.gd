extends SceneTree
## Dev tool: renders Farmland with the modern HUD (the build card open on Academic) in each theme, as
## world_<theme>_<height>.png. Needs a GPU renderer, so not --headless; without a display run it under
## `gamescope --backend headless -W 1920 -H 1080 -- godot --path game --rendering-driver vulkan -s ...`:
##   godot --path game -s res://tools/shot_modern_ui.gd -- <import_dir> <out_dir> <height> [theme ...]
## The shots show the player's own game files: keep them out of the repo.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: -- <import_dir> <out_dir> <height> [theme ...]")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var height := int(args[2])
	var themes: PackedStringArray = args.slice(3) if args.size() > 3 else ModernTheme.IDS
	for id in themes:
		var vp := SubViewport.new()
		vp.size = Vector2i(height * 16 / 9, height)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
		vp.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.call("set_import_dir", args[0])
		view.call("select_level", "Farmland")
		view.call("set_ui_theme", id)
		for _i in 40:
			await process_frame
		(view.find_child("ModernHud", true, false) as ModernHud).open_category("academic")
		for _i in 20:
			await process_frame
		vp.get_texture().get_image().save_png(args[1].path_join("world_%s_%d.png" % [id, height]))
		vp.queue_free()
		await process_frame
	quit()
