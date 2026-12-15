# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Hiring and moving under a modern theme: the paint bar says what to do (Tap or Click free ground to place the
## person or building), refuses in words, and Cancel ends it (docs/modern_ui.md "Paint bar").


func _world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	tree.root.add_child(view)
	check(bool(view.call("select_level", "Farmland")), "Farmland loads")
	view.call("set_ui_theme", "chunky")
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	return view


func _name(p: Person) -> String:
	return p.name if not p.name.is_empty() else p.type.type


func _bar(view: Control) -> ModernPaintBar:
	view.call("step", 0.0)
	return view.find_child("PaintBar", true, false) as ModernPaintBar


## Slides the camera so ground cell `cell` is under the view's centre; returns that point in the view.
func _centre_on(view: Control, session: BuildSession, cell: Vector2i) -> Vector2:
	var cam: GameCamera = view.call("get_camera")
	cam.bounds = AABB()
	var at := (view.get("_viewport") as SubViewport).get_visible_rect().size * 0.5
	var under: Vector3 = view.call("_ground_point_at", at)
	var want := session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	cam.focus(cam.target + Vector3(want.x - under.x, 0, want.y - under.z))
	return at


func _click(view: Control, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	view.call("_on_viewport_gui_input", e)


func _blocked_cell(session: BuildSession) -> Vector2i:
	for x in session.grid.size.x:
		for y in session.grid.size.y:
			if session.grid.state(Vector2i(x, y)) != LotGrid.FREE:
				return Vector2i(x, y)
	return Vector2i.ZERO


func _free_cell(session: BuildSession, from: Vector2i) -> Vector2i:
	for r in 40:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var c := from + Vector2i(dx, dy)
				if session.grid.in_bounds(c) and session.grid.state(c) == LotGrid.FREE:
					return c
	return from


func test_hire_shows_a_prompt_refuses_in_words_and_cancels() -> void:
	var view: Control = await _world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	var teacher := sim.candidates("Teacher", 1)[0]
	var bar := _bar(view)
	check(bar != null and not bar.visible, "no bar before hiring")
	check(bool(view.call("begin_hire", teacher)), "begin_hire")
	bar = _bar(view)
	check(bar.visible, "the bar shows while hiring")
	check_eq(bar.text_label.text, "Click free ground to place %s" % _name(teacher), "the prompt names the person")
	check_eq(bar.done.text, "Cancel", "the button cancels")
	var ghost := (view.get("_world") as Node).get_node("HireGhost") as Node3D
	var under: Vector3 = \
			view.call("_ground_point_at", (view.get("_viewport") as SubViewport).get_visible_rect().size * 0.5)
	var cell := session.grid.cell_at(Vector2(under.x, under.z))
	if session.grid.in_bounds(cell):
		check_eq(session.grid.cell_at(Vector2(ghost.position.x, ghost.position.z)), cell,
				"the ghost starts under the view's centre")
	check(not bool(view.call("confirm_hire_at", Vector3(-500.0, 0.0, -500.0))), "a drop off the lot is refused")
	bar = _bar(view)
	check(bar.visible, "a refusal keeps the bar")
	check_eq(bar.text_label.text, "Can't place staff there", "and says so in words")
	bar.done.pressed.emit()
	check(view.get("_hiring_candidate") == null and sim.staff.is_empty(), "Cancel ends the hire without hiring")
	check(not _bar(view).visible, "and the bar goes")
	# Esc cancels too; a good drop hires and the bar goes.
	check(bool(view.call("begin_hire", teacher)) and _bar(view).visible, "hire again")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	check(bool(view.call("handle_key_input", esc)) and view.get("_hiring_candidate") == null, "Esc cancels")
	check(not _bar(view).visible, "and the bar goes")
	check(bool(view.call("begin_hire", teacher)), "hire a third time")
	var free := _free_cell(session, session.grid.size / 2)
	var p := session.grid.corner_of(free) + Vector2(0.5, 0.5)
	check(bool(view.call("confirm_hire_at", Vector3(p.x, 0.0, p.y))), "a drop on free ground hires")
	check(sim.staff.has(teacher), "the teacher is hired")
	check(not _bar(view).visible, "and the bar goes")
	view.free()


func test_moving_a_person_or_building_shows_the_bar() -> void:
	var view: Control = await _world()
	if view == null:
		return
	var sim: SchoolSim = view.call("get_school_sim")
	var session: BuildSession = view.call("get_build_session")
	var teacher := sim.candidates("Teacher", 1)[0]
	view.call("begin_hire", teacher)
	var free := _free_cell(session, session.grid.size / 2)
	var p := session.grid.corner_of(free) + Vector2(0.5, 0.5)
	check(bool(view.call("confirm_hire_at", Vector3(p.x, 0.0, p.y))), "teacher hired")
	var id := session.place(session.catalog.get_def("Math_Small"), _free_cell(session, session.grid.size / 4), 0)
	check(id > 0, "a classroom to drop on")
	var blocked := _blocked_cell(session)
	check(session.grid.state(blocked) != LotGrid.FREE, "a blocked cell exists")
	# A person: Move shows the prompt; a click on a building is refused; a click on free ground moves them.
	view.call("select_person", teacher)
	view.call("_on_stats_action", "pickUp")
	var bar := _bar(view)
	check(bar.visible and bar.text_label.text == "Click free ground to place %s" % _name(teacher), "Move shows the prompt")
	check_eq(bar.done.text, "Cancel", "with a Cancel")
	_click(view, _centre_on(view, session, blocked))
	bar = _bar(view)
	check(bar.visible and view.get("_moving_staff") != null, "a refused drop keeps the move and the bar")
	check_eq(bar.text_label.text, "Can't place staff there", "and says why in words")
	bar.done.pressed.emit()
	check(view.get("_moving_staff") == null and not _bar(view).visible, "Cancel ends the move and the bar")
	view.call("select_person", teacher)
	view.call("_on_stats_action", "pickUp")
	_click(view, _centre_on(view, session, free))
	check(view.get("_moving_staff") == null and not _bar(view).visible,
			"a drop on free ground moves them and the bar goes")
	# A building: the same through Move.
	view.call("select_building", id)
	view.call("_on_stats_action", "move")
	bar = _bar(view)
	check(bar.visible and bar.text_label.text.begins_with("Click free ground to place "),
			"Move on a building shows the prompt")
	view.call("set_ghost_ground_point", Vector3(-500.0, 0.0, -500.0))
	check_eq(_bar(view).text_label.text, "Can't place building there", "a ghost on a bad spot says so")
	_bar(view).done.pressed.emit()
	check((view.get("placement") as PlacementGhost).moving == 0 and not _bar(view).visible,
			"Cancel ends the move and the bar")
	check(session.placed_ids().has(id), "the building stays where it was")
	view.free()
