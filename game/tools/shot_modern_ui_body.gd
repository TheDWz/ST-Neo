# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## The body of shot_modern_ui.gd (see there), run as a node so the autoloads exist when its scripts compile.

var _place_def := "Math_Small"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: -- <import_dir> <out_dir> <height> [window=<kind>] [theme ...]")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	var height := int(args[2])
	var rest: Array = Array(args.slice(3))
	var window := ""
	var width := height * 16 / 9
	var dpi := 0
	var inset := PackedStringArray()
	while not rest.is_empty() and "=" in String(rest[0]):
		var kv := String(rest.pop_front()).split("=")
		match kv[0]:
			"window": window = kv[1]
			"width": width = int(kv[1])
			"dpi": dpi = int(kv[1])
			"inset": inset = kv[1].split(",")
			"place": _place_def = kv[1]  # window=building on this building (e.g. a mod's) instead of Math_Small
	if dpi > 0:  # the desktop's own safe area says nothing about the simulated screen
		UiMetrics.touch_override = 1
		UiMetrics.dpi_override = float(dpi)
		inset = inset if inset.size() == 4 else PackedStringArray(["0", "0", "0", "0"])
		UiMetrics.safe_override = Rect2(float(inset[0]), float(inset[1]),
				width - float(inset[0]) - float(inset[2]), height - float(inset[1]) - float(inset[3]))
	var themes: PackedStringArray = PackedStringArray(rest) if not rest.is_empty() else ModernTheme.ids
	for id in themes:
		var vp := SubViewport.new()
		vp.size = Vector2i(width, height)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_tree().root.add_child(vp)
		var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
		vp.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.call("set_import_dir", args[0])
		view.call("select_level", "Farmland")
		view.call("set_ui_theme", id)
		for _i in 40:
			await get_tree().process_frame
		if window.is_empty() or window == "grounds":
			(view.find_child("ModernHud", true, false) as ModernHud).open_category("grounds" if window == "grounds"
					else "academic")
		elif window == "paths" or window == "lawns":
			_paint(view, window)
		else:
			_select(view, window)
		for _i in 20:
			await get_tree().process_frame
		var shot := "world" if window.is_empty() else window
		vp.get_texture().get_image().save_png(args[1].path_join("%s_%s_%d%s.png" % [shot, id, height,
				"_dpi%d" % dpi if dpi > 0 else ""]))
		vp.queue_free()
		await get_tree().process_frame
	get_tree().quit()


# Opens the Paths card on its Paths or Lawns segment, with a stroke painted so the paint bar shows its text (and on
# Paths a Smart Paths drag under way, so its preview shows).
func _paint(view: Control, kind: String) -> void:
	var session: BuildSession = view.call("get_build_session")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	hud.open_category("paths", 0 if kind == "paths" else 1)
	view.call("begin_paint", GroundTiles.PATH if kind == "paths" else GroundTiles.FLOWERS, 4)
	var from := session.grid.size / 2
	var painter := view.get("painter") as GroundPainter
	painter.brush_to(from)
	painter.brush_to(from + Vector2i(6, 0))
	session.unlocks_enforced = false  # a located message, so the ticker shows its pin
	var room := session.place(session.catalog.get_def("Math_Small"), from + Vector2i(0, 8), 0)
	(view.call("get_school_sim") as SchoolSim).health.food_poisoning.emit(room)
	view.call("step", 0.0)
	if kind == "paths":  # a Smart Paths drag in progress: its route round the room shows as a preview
		hud.find_child("PathsWindow", true, false).call("press_mode", 3)
		var lo := Vector2i(1 << 20, 1 << 20)
		var hi := -lo
		for y in session.grid.size.y:
			for x in session.grid.size.x:
				if session.grid.state(Vector2i(x, y)) == room:
					lo = lo.min(Vector2i(x, y))
					hi = hi.max(Vector2i(x, y))
		var row := (lo.y + hi.y) / 2  # from one side of the room to the other: the route goes round it
		painter.stroke_begin(Vector2i(lo.x - 3, row))
		painter.stroke_move(Vector2i(hi.x + 3, row))
		var mid := session.grid.corner_of(Vector2i((lo.x + hi.x) / 2, row))
		(view.call("get_camera") as GameCamera).focus(Vector3(mid.x, 0.0, mid.y))


# Selects a student, a teacher or a classroom, so the modern HUD shows its window.
func _select(view: Control, kind: String) -> void:
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var room := session.place(session.catalog.get_def(_place_def), session.grid.size / 2, 0)
	if room > 0 and _place_def != "Math_Small":
		var at := session.grid.corner_of(session.grid.size / 2)
		(view.call("get_camera") as GameCamera).focus(Vector3(at.x + 3.0, 0.0, at.y + 3.0))
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	match kind:
		"finances", "finances_history":
			sim.hire(sim.candidates("Teacher", 1)[0])
			for _day in 8:
				session.ledger.earn(300 * (_day % 3 + 1), "sample")
				view.call("step", session.rules.day_length)
			hud.action_requested.emit("finances")
			if kind == "finances_history":
				(hud.window() as ModernFinancesWindow).select_page(1)
		"report":
			sim.hire(sim.candidates("Teacher", 1)[0])
			for _day in 8:
				view.call("step", session.rules.day_length)
			hud.action_requested.emit("report")
		"newspaper":
			sim.offers.slots[0] = SchoolOffers.PEP_RALLY
			sim.offers.slots[2] = SchoolOffers.SCIENCE_FAIR
			for i in 12:
				sim.create_student(sim.people.students()[0], "Pupil %d" % i, PackedInt32Array([2, 3, 4, 5, 6, 7]), 0)
			view.call("step", session.rules.day_length)
			hud.action_requested.emit("newspaper")
		"objectives":
			hud.action_requested.emit("objectives")
		"school", "school_averages", "school_thoughts", "school_buildings":
			_school(view, kind)
		"history":
			for i in 14:
				sim.banners.ticker.history.insert(0, "Sample message %d" % i)
			hud.action_requested.emit("history")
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
		"settings", "mods", "save", "hire", "sure", "bankrupt":
			# The modal windows: the HUD's Options and Staff buttons (Options on its Mods tab), the save window of its
			# Save Game, the Are You Sure question and the bankruptcy notice.
			view.call("_on_modern_action", "staff" if kind == "hire" else "options")
			if kind == "mods":
				(hud.dialog() as ModernSettingsWindow).select_page(4)
			elif kind == "save":
				view.call("_open_modern_save")
			elif kind == "sure":
				view.call("_ask_sure", Callable())
			elif kind == "bankrupt":
				view.call("_open_modern_bankruptcy", 2)
		"building":
			view.call("select_building", room)
		"story":  # a mod storyline's choice (the example mod's robot club)
			view.call("_on_story_popup", "robot-club", "offer", "A Robot Club?", "Alex Sample has seen the new "
					+ "Robotics Lab and has a plan: a robot club that meets after class. Parts and a competition fee "
					+ "come to $500. Will Farmland fund it?",
					PackedStringArray(["Fund the club ($500)", "Maybe next year"]))


# A school with staff of every kind, students and buildings, then the School window on one of its pages.
func _school(view: Control, kind: String) -> void:
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	session.ledger.earn(1000000, "sample")
	var n := 0
	for type in ["Principal", "Teacher", "Teacher", "Teacher", "Coach", "Janitor", "Food", "Maintainance", "Landscaper"]:
		var member := sim.candidates(type, 1)[0]
		member.name = "%s Sample %d" % [type, n]
		n += 1
		if not sim.hire(member):
			member.id = 900 + n
			sim.staff.append(member)
		member.happiness = 40.0 + n * 6.0
	for i in 14:
		sim.create_student(sim.people.students()[0], "Pupil %d" % i, PackedInt32Array([i % 9 + 1, 3, 5, 8, 4, 2]), 0)
	for i in 3:
		sim.banners.comments.remark(sim.students[i], SchoolComments.GOOD_TEACHERS)
	sim.banners.comments.remark(sim.students[4], SchoolComments.LUNCH)
	var cell: Vector2i = session.grid.size / 2
	for def_id in ["Math_Small", "Art_Large", "SodaMachineA", "Math_Small"]:
		for k in 40:
			if session.place(session.catalog.get_def(def_id), cell + Vector2i(k * 6 - 80, k * 4 - 60), 0) > 0:
				break
	view.call("_open_modern_report", "school")
	match kind:
		"school_averages", "school_thoughts":
			view.call("_on_modern_report_action", "tab:1")
			view.call("_on_modern_report_action", "page:%d" % (1 if kind == "school_averages" else 2))
		"school_buildings":
			view.call("_on_modern_report_action", "tab:2")
