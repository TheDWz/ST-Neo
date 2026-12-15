extends TestCase
## Unit and integration tests for M5 phase F: PersonView, Crowd, StaffPanel, ReportCardPanel,
## thought bubbles, and WorldView sim/nav/people lifecycle on Farmland.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _make_dummy_model() -> Node3D:
	var root := Node3D.new()
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	var lib := AnimationLibrary.new()
	for cname in ["Walk", "Idle"]:
		var anim := Animation.new()
		anim.length = 1.0
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(cname, anim)
	ap.add_animation_library("", lib)
	return root


func test_report_card_grades_and_panel() -> void:
	check_eq(ReportCardPanel.grade_for(100), "A", "100 -> A")
	check_eq(ReportCardPanel.grade_for(90), "A", "90 -> A")
	check_eq(ReportCardPanel.grade_for(89), "B", "89 -> B")
	check_eq(ReportCardPanel.grade_for(80), "B", "80 -> B")
	check_eq(ReportCardPanel.grade_for(79), "C", "79 -> C")
	check_eq(ReportCardPanel.grade_for(70), "C", "70 -> C")
	check_eq(ReportCardPanel.grade_for(69), "D", "69 -> D")
	check_eq(ReportCardPanel.grade_for(60), "D", "60 -> D")
	check_eq(ReportCardPanel.grade_for(59), "F", "59 -> F")
	check_eq(ReportCardPanel.grade_for(0), "F", "0 -> F")

	var panel := ReportCardPanel.new()
	panel.update_card({"academics": 92, "athletics": 65, "obedience": 81, "happiness": 54})
	check_eq(panel.stat_text("academics"), "92% (A)", "academics formatted")
	check_eq(panel.stat_text("athletics"), "65% (D)", "athletics formatted")
	check_eq(panel.stat_text("obedience"), "81% (B)", "obedience formatted")
	check_eq(panel.stat_text("happiness"), "54% (F)", "happiness formatted")
	panel.free()


func test_person_view_movement_facing_clips_and_bubble() -> void:
	var pt := PersonType.new()
	pt.id = "MaleNormal"
	pt.type = "MaleNormal"
	pt.walk_speed = 2.0

	var student := Person.new()
	student.id = 1
	student.type = pt
	student.happiness = 55.0

	var pv := PersonView.new()
	pv.setup(student, _make_dummy_model(), 1.5)
	pv.place_at(Vector2(0.0, 0.0))
	check(absf(pv.position.y - 1.5) < 1e-5, "sits on ground height")

	var ap := pv.get_animation_player()
	check(ap != null and ap.current_animation == "Idle", "starts playing Idle")
	var bubble := pv.get_thought_bubble()
	check(bubble != null and not bubble.visible, "bubble hidden when happiness >= 25")

	# Walk along -Z: model faces +X so rotation.y should be +PI/2.
	pv.state = PersonView.State.WANDERING
	pv.set_path(PackedVector2Array([Vector2(0.0, -4.0)]))
	var done := pv.step(1.0)
	check(not done, "still walking after 1 s of 2 s path")
	check(pv.is_moving(), "is_moving true while walking")
	check(absf(pv.position.z - (-2.0)) < 1e-4, "moved 2 m along -Z (got %.3f)" % pv.position.z)
	check(absf(pv.rotation.y - PI * 0.5) < 1e-4, "faces -Z direction (rot=%.3f)" % pv.rotation.y)
	check(ap != null and ap.is_playing() and ap.current_animation == "Walk", "Walk clip playing while moving")

	done = pv.step(1.1)
	check(done, "finishes path on arrival")
	check(not pv.is_moving(), "not moving after arrival")
	check(absf(pv.position.z - (-4.0)) < 1e-4, "landed on target waypoint")
	check(ap != null and ap.current_animation == "Idle", "returns to Idle on arrival")

	student.happiness = 20.0
	pv.step(0.1)
	check(bubble != null and bubble.visible, "bubble visible when happiness < 25")
	pv.set_inside(true)
	check(not pv.visible and not bubble.visible, "hidden inside hides both character and bubble")
	pv.free()

	var teacher := Person.new()
	teacher.id = 2
	teacher.is_staff = true
	teacher.type = pt
	var tv := PersonView.new()
	tv.setup(teacher, _make_dummy_model(), 0.0)
	check(tv.get_thought_bubble() == null, "staff have no thought bubble")
	tv.free()


func test_world_view_people_on_farmland() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return

	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")

	var session: BuildSession = view.call("get_build_session")
	session.clock.day0_length = session.clock.day_length  # the timings below assume 100-second days from the start
	var sim: SchoolSim = view.call("get_school_sim")
	var nav: NavGrid = view.call("get_nav_grid")
	var crowd: Crowd = view.call("get_crowd")
	var world: World = view.call("get_world")
	check(session != null and sim != null and nav != null and crowd != null,
			"BuildSession, SchoolSim, NavGrid, and Crowd exist after level load")
	if session == null or sim == null or nav == null or crowd == null:
		view.free()
		return
	check_eq(crowd.get_parent(), world, "Crowd is a child of World")

	var students_label := view.get_node("MarginContainer/VBoxContainer/HudBar/StudentsLabel") as Label
	var stars_label := view.get_node("MarginContainer/VBoxContainer/HudBar/StarsLabel") as Label
	var staff_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/StaffPanel") as StaffPanel
	var report_panel := \
			view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/ReportCardPanel") as ReportCardPanel
	check_eq(students_label.text, "Students: 0", "HUD starts with 0 students")

	# Verify StaffPanel lists staff types and cycles candidates.
	var type_select := staff_panel.get_node("Margin/Root/StaffTypeSelect") as OptionButton
	check_eq(type_select.item_count, 8, "StaffPanel lists all 8 staff types")
	check(staff_panel.select_staff_type("Teacher"), "select Teacher staff type")
	var cands := staff_panel.candidates_list()
	check_eq(cands.size(), 5, "5 Teacher candidates rolled")
	var first_cand := staff_panel.current_candidate()
	staff_panel.next_candidate()
	check(staff_panel.current_candidate() != first_cand, "next_candidate advances candidate")
	staff_panel.prev_candidate()
	check_eq(staff_panel.current_candidate(), first_cand, "prev_candidate returns to first candidate")

	# Place MathSmall near the entrance courtyard so students arrive well within Day 1 class.
	var y := world.start_point().y
	var math_def := session.catalog.by_unique_name("MathSmall")
	check(math_def != null, "MathSmall exists in catalog")
	if math_def == null:
		view.free()
		return
	var room_cell := Vector2i(44, 165)
	var placed_id := 0
	if session.check(math_def, room_cell, 0).is_empty():
		var fp := session.footprint(math_def)
		var centre_cell := room_cell + fp.cell_size(0) / 2
		var p2 := session.grid.corner_of(centre_cell) + Vector2(0.5, 0.5)
		check(bool(view.call("begin_placement", math_def.id)), "begin_placement MathSmall")
		view.call("set_ghost_ground_point", Vector3(p2.x, y, p2.y))
		placed_id = int(view.call("confirm_placement", false))
	check(placed_id > 0, "placed MathSmall near courtyard")
	if placed_id <= 0:
		view.free()
		return

	# Paint a short path tile in front of the entrance to verify nav.refresh_cell runs cleanly.
	var door := nav.entrance_cell(placed_id)
	var path_cell := nav.nearest_walkable(door + Vector2i(0, 2))
	if path_cell.x >= 0 and session.grid.state(path_cell) == LotGrid.FREE:
		var path_p2 := session.grid.corner_of(path_cell) + Vector2(0.5, 0.5)
		view.call("begin_paint", GroundTiles.PATH, 0)
		check(bool(view.call("paint_at", Vector3(path_p2.x, y, path_p2.y))), "paint path tile near entrance")
		view.call("end_paint")

	# Hire a teacher through WorldView's drop-mode API (test cancel, blocked cell, and valid drop).
	var teacher := first_cand
	check(bool(view.call("begin_hire", teacher)), "begin_hire enters drop mode")
	check(world.get_node_or_null("HireGhost") != null, "HireGhost added under World")
	view.call("cancel_hire")
	check(world.get_node_or_null("HireGhost") == null, "cancel_hire frees HireGhost")

	check(bool(view.call("begin_hire", teacher)), "re-enter begin_hire")
	var off_grid := Vector3(-500.0, y, -500.0)
	check(not bool(view.call("confirm_hire_at", off_grid)), "confirm_hire_at refuses off-lot cell")
	var drop_cell := nav.nearest_walkable(door + Vector2i(3, 3))
	var drop_p2 := session.grid.corner_of(drop_cell) + Vector2(0.5, 0.5)
	check(bool(view.call("confirm_hire_at", Vector3(drop_p2.x, y, drop_p2.y))), "confirm_hire_at places teacher")
	check_eq(sim.staff.size(), 1, "1 staff member hired in sim")
	check(crowd.view_of(teacher) != null, "teacher character node exists under Crowd")
	check(world.get_node_or_null("HireGhost") == null, "HireGhost freed after drop")

	# Advance Day 0 (100 s of game time) in 0.5 s steps so Day 1 opens and students enrol.
	for _i in 200:
		view.call("step", 0.5)

	check_eq(session.clock.day, 1, "advanced to Day 1")
	check_eq(sim.students.size(), 10, "10 students enrolled in SchoolSim")
	var student_nodes := crowd.student_views()
	check_eq(student_nodes.size(), 10, "10 student character nodes exist under World/People")
	check_eq(students_label.text, "Students: 10", "HUD student label reads 10")
	check(stars_label.text.begins_with("Stars ") and sim.star_rating() >= 0.2,
			"HUD star rating readout updated (%s)" % stars_label.text)

	# Open report card and verify percentages and letter grades are populated.
	view.call("set_report_card_visible", true)
	var card := sim.report_card()
	check_eq(report_panel.stat_text("academics"),
			"%d%% (%s)" % [int(card["academics"]), ReportCardPanel.grade_for(int(card["academics"]))],
			"report card academics matches sim")

	# Advance 60 s into Day 1 class phase (class_length = 70 s): students reach classroom and vanish inside.
	for _i in 120:
		view.call("step", 0.5)
	check_eq(session.clock.phase(), "class", "still in class phase at t=60s")
	var hidden_in_class := 0
	for sv in crowd.student_views():
		if not sv.visible:
			hidden_in_class += 1
	check(hidden_in_class >= 8, "most students hidden inside classroom during class (%d/10)" % hidden_in_class)

	# Advance 14 s into Day 1 break phase (t = 74 s, break starts at 70 s): students emerge and walk.
	for _i in 28:
		view.call("step", 0.5)
	check_eq(session.clock.phase(), "break", "in break phase at t=74s")
	var visible_at_break := 0
	var walking_with_clip := 0
	for sv in crowd.student_views():
		if sv.visible:
			visible_at_break += 1
			if sv.is_moving():
				var ap := sv.get_animation_player()
				if ap != null and ap.is_playing() and ap.current_animation == "Walk":
					walking_with_clip += 1
	check_eq(visible_at_break, 10, "all 10 students visible during break")
	# The original's teachers spend the break in their room, and never sit on their desk clip outdoors.
	var teacher_view := crowd.view_of(teacher)
	check(teacher_view != null and not teacher_view.visible, "the teacher stays in the classroom at break")
	if teacher_view != null and teacher_view.get_animation_player() != null:
		teacher_view.clear_path()
		var teacher_clip := teacher_view.get_animation_player().current_animation.to_lower()
		check(teacher_clip == "walk", "a teacher standing outdoors plays walk, not its seated idle (%s)" % teacher_clip)
	# Imports older than importer v7 carry no animation clips.
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(imp_dir.path_join("manifest.json")))
	if manifest is Dictionary and int((manifest as Dictionary).get("importer_version", 0)) >= 7:
		check(walking_with_clip >= 1,
				"at least one visible moving student is playing Walk (%d walking)" % walking_with_clip)

	# Verify unhappy thought bubble uses the imported emoticon sprite and toggles at happiness < 25.
	var sample_student := sim.students[0]
	var sample_view := crowd.view_of(sample_student)
	check(sample_view != null, "sample student view exists")
	if sample_view != null:
		var bubble := sample_view.get_thought_bubble()
		check(bubble is Sprite3D, "imported emoticon_sad.png loads as Sprite3D thought bubble")
		sample_student.happiness = 20.0
		view.call("step", 0.1)
		check(bubble != null and bubble.visible, "thought bubble shown when happiness < 25")

	# Fire the teacher via WorldView API and verify their node is removed.
	check(bool(view.call("fire_staff", teacher)), "fire_staff succeeds")
	check_eq(sim.staff.size(), 0, "teacher removed from sim.staff")
	check(crowd.view_of(teacher) == null, "teacher node removed from Crowd")
	check_eq(crowd.staff_views().size(), 0, "no staff character nodes remain")

	view.free()


func test_staff_panel_refuses_hires_without_office_slots() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return

	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var staff_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/StaffPanel") as StaffPanel
	check(session != null and staff_panel != null, "BuildSession and StaffPanel exist after level load")
	if session == null or staff_panel == null:
		view.free()
		return

	var rows := "Margin/Root/CandidateCard/CardMargin/CardRows"
	var message := staff_panel.get_node(rows + "/OfficeMessageLabel") as Label
	var slots_label := staff_panel.get_node(rows + "/OfficeSlotsLabel") as Label
	var hire_button := staff_panel.get_node(rows + "/NavRow/HireButton") as Button
	var fun_label := staff_panel.get_node(rows + "/FunLabel") as Label

	view.call("set_staff_panel_visible", true)
	check(staff_panel.select_staff_type("Maintainance"), "select Maintainance")
	check(message.visible, "no office: refusal message shown")
	check_eq(message.text,
			"You must build more Maintenance buildings in order to hire more staff.",
			"no office: the original's refusal text")
	check(hire_button.disabled, "no office: Hire is disabled")
	check(not slots_label.visible, "no office: no free-slot line")
	check(not fun_label.visible, "no office: candidate stats are hidden")

	var office_def := session.catalog.by_unique_name("MaintenanceSmall")
	check(office_def != null, "MaintenanceSmall exists in catalog")
	if office_def == null:
		view.free()
		return
	var office := session.place(office_def, session.grid.size / 2 + Vector2i(0, 25), 0)
	check(office > 0, "placed MaintenanceSmall through the session")
	check(not message.visible, "with an office: refusal message hidden")
	check(slots_label.visible, "with an office: free-slot line shown")
	check_eq(slots_label.text, "Office slots free: 2", "small office: 2 free slots")
	check(not hire_button.disabled, "with an office: Hire is enabled")
	check_eq(fun_label.text, "Fun: -", "maintenance candidates show no Fun, like the original")

	view.free()
