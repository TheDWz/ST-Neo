extends SceneTree
## Dev tool: renders Farmland with the modern HUD (the build card open on Academic) in each theme, as
## world_<theme>_<height>.png; with `window=student|staff|building` it selects one (a student, a teacher, a
## classroom) instead and renders its window, as <window>_<theme>_<height>.png. Needs a GPU renderer, so not
## --headless; without a display run it under
## `gamescope --backend headless -W 1920 -H 1080 -- godot --path game --rendering-driver vulkan -s ...`:
##   godot --path game -s res://tools/shot_modern_ui.gd -- <import_dir> <out_dir> <height> [window=<kind>] [theme ...]
## The shots show the player's own game files: keep them out of the repo.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: -- <import_dir> <out_dir> <height> [window=<kind>] [theme ...]")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var height := int(args[2])
	var rest: Array = Array(args.slice(3))
	var window := ""
	if not rest.is_empty() and String(rest[0]).begins_with("window="):
		window = String(rest.pop_front()).trim_prefix("window=")
	var themes: PackedStringArray = PackedStringArray(rest) if not rest.is_empty() else ModernTheme.IDS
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
		if window.is_empty():
			(view.find_child("ModernHud", true, false) as ModernHud).open_category("academic")
		else:
			_select(view, window)
		for _i in 20:
			await process_frame
		var shot := "world" if window.is_empty() else window
		vp.get_texture().get_image().save_png(args[1].path_join("%s_%s_%d.png" % [shot, id, height]))
		vp.queue_free()
		await process_frame
	quit()


# Selects a student, a teacher or a classroom, so the modern HUD shows its window.
func _select(view: Control, kind: String) -> void:
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var room := session.place(session.catalog.get_def("Math_Small"), session.grid.size / 2, 0)
	match kind:
		"student":
			sim.create_student(sim.people.students()[0], "Alex Sample", PackedInt32Array([3, 7, 5, 8, 4, 2]), 0)
			sim.students[0].illness = SchoolHealth.FLU
			sim.banners.comments.remark(sim.students[0], SchoolComments.LUNCH)
			view.call("select_person", sim.students[0])
		"staff":
			var teacher := sim.candidates("Teacher", 1)[0]
			teacher.name = teacher.name if not teacher.name.is_empty() else "Mrs Sample"
			sim.hire(teacher)
			view.call("select_person", teacher)
		_:
			view.call("select_building", room)
