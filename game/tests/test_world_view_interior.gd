extends TestCase
## Integration test for WorldView interior entry/exit: selecting a placed building,
## "Inside" button and open_interior(), Escape and Back button exit, unchanged map camera,
## and live simulation stepping while inside.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


class FallbackWorld extends "res://scenes/world/world_view.gd":
	func _load_world_screen(key: String, parent: Control = null) -> UiScreen:
		if key == "ingameui/buildingstats":
			return null
		return super(key, parent)


func test_world_view_interior_entry_exit_and_sim() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return

	var view: Control = packed.instantiate()
	view.set_script(FallbackWorld)
	view.call("set_import_dir", imp_dir)

	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	check(session != null, "BuildSession exists")
	if session == null:
		view.free()
		return

	var world: World = view.call("get_world")
	var cam: GameCamera = view.call("get_camera")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var math_pt := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	var soda_pt := Vector3(mid_2d.x + 25.0, world.start_point().y, mid_2d.y)

	# Place a classroom (has interior) and a soda machine (no interior).
	check(bool(view.call("begin_placement", "Math_Small")), "begin_placement Math_Small")
	view.call("set_ghost_ground_point", math_pt)
	var math_id: int = int(view.call("confirm_placement", false))
	check(math_id > 0, "placed Math_Small")

	check(bool(view.call("begin_placement", "SodaMachineA")), "begin_placement SodaMachineA")
	view.call("set_ghost_ground_point", soda_pt)
	var soda_id: int = int(view.call("confirm_placement", false))
	check(soda_id > 0, "placed SodaMachineA")

	# Selecting SodaMachineA shows info panel with "No peeking" card, no Inside button, and refuses open_interior().
	var sel_soda: int = int(view.call("select_building_at", soda_pt))
	check_eq(sel_soda, soda_id, "select_building_at finds SodaMachineA")
	var info_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel") as PanelContainer
	var inside_btn := view.get_node(("MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/Buttons/"
			+ "InsideButton")) as Button
	var expand_btn := view.get_node(("MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/"
			+ "PreviewFrame/ExpandButton")) as Button
	check(info_panel.visible, "BuildingInfoPanel visible for selected building")
	check(not inside_btn.visible, "Inside button hidden for building without interior")
	check(not expand_btn.visible, "Expand button hidden for building without interior")
	check(bool(view.call("is_no_peeking_visible")), "No peeking card visible for building without interior")
	check(not bool(view.call("is_preview_interior_active")), "live preview hidden for building without interior")
	check(not bool(view.call("open_interior", soda_id)), "open_interior refuses building without interior")
	check(not bool(view.call("is_interior_open")), "interior remains closed")

	# Move the map camera to a non-default pose so we can verify it returns unchanged.
	cam.zoom_in()
	cam.rotate_left()
	cam.finish_rotation()
	cam.pan_step(Vector2(0.5, -0.3), 1.0)
	var cam_target_before := cam.target
	var cam_yaw_before := cam.yaw_deg
	var cam_fov_before := cam.zoom_fov
	var cam_xf_before := cam.transform

	# Selecting Math_Small shows the live preview and Inside/Expand buttons; pressing Inside enters full-size view.
	var sel_math: int = int(view.call("select_building_at", math_pt))
	check_eq(sel_math, math_id, "select_building_at finds Math_Small")
	check(inside_btn.visible and not inside_btn.disabled, "Inside button enabled for Math_Small")
	check(expand_btn.visible, "Expand button visible for Math_Small")
	check(bool(view.call("is_preview_interior_active")), "live preview active for Math_Small")
	check(not bool(view.call("is_no_peeking_visible")), "No peeking card hidden for Math_Small")
	var preview_iview: InteriorView = view.call("get_preview_interior_view")
	check(preview_iview != null and preview_iview.is_compact_mode(), "preview InteriorView runs in compact mode")
	check(preview_iview != null and preview_iview.is_room_in_frustum(), "preview camera sees Math_Small")
	inside_btn.pressed.emit()
	check(not bool(view.call("is_preview_interior_active")), "live preview clears when full-size interior opens")

	check(bool(view.call("is_interior_open")), "Inside button opens interior view")
	check_eq(int(view.call("get_interior_building_id")), math_id, "interior tracks open building id")
	var iview: InteriorView = view.call("get_interior_view")
	var vp_container := view.get_node("MarginContainer/VBoxContainer/Content/ViewportContainer") as Control
	var build_panel := view.get_node("MarginContainer/VBoxContainer/Content/BuildPanel") as Control
	check(iview.visible, "InteriorView is visible")
	check(not vp_container.visible, "map ViewportContainer hidden while inside")
	check(not build_panel.visible, "BuildPanel hidden while inside")
	check(iview.is_room_in_frustum(), "interior camera sees Math_Small")

	# Simulation keeps advancing while inside; TopBar controls route to interior, not map camera.
	var sim_time_before := session.clock.total_seconds
	view.call("step", 5.0)
	view.call("step", 5.0)
	check(session.clock.total_seconds > sim_time_before + 9.0, "clock advances while inside interior")

	var top_zoom_in := view.get_node("MarginContainer/VBoxContainer/TopBar/ZoomInButton") as Button
	var top_rot_r := view.get_node("MarginContainer/VBoxContainer/TopBar/RotateRightButton") as Button
	var iview_cam_before := iview.get_camera_index()
	top_zoom_in.pressed.emit()
	top_rot_r.pressed.emit()
	if iview.get_camera_count() > 1:
		check(iview.get_camera_index() != iview_cam_before, "TopBar Rotate R cycles interior camera")

	# Back button returns to the map with the camera unchanged.
	var back_btn := iview.get_node("MarginContainer/VBoxContainer/TopBar/BackButton") as Button
	back_btn.pressed.emit()
	check(not bool(view.call("is_interior_open")), "Back button closes interior view")
	check(vp_container.visible, "map ViewportContainer restored on Back")
	var imported_build := view.find_child("ingameui_buildmenu", true, false) as UiScreen
	check_eq(build_panel.visible, imported_build == null, "Back restores the build panel when it is the fallback")
	if imported_build != null:
		var hud := view.find_child("ingameui_hud", true, false) as UiScreen
		check(hud.visible, "Back restores the HUD that opens the imported build menu")
	check(cam.target.is_equal_approx(cam_target_before), "camera target unchanged after Back")
	check(absf(cam.yaw_deg - cam_yaw_before) < 1e-4, "camera yaw unchanged after Back")
	check(absf(cam.zoom_fov - cam_fov_before) < 1e-6, "camera zoom unchanged after Back")
	check(cam.transform.is_equal_approx(cam_xf_before), "camera transform unchanged after Back")

	# Re-open via open_interior() and exit via Escape key.
	check(bool(view.call("open_interior", math_id)), "open_interior reopens Math_Small")
	check(bool(view.call("is_interior_open")), "interior is open before Escape")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	check(bool(view.call("handle_key_input", esc)), "Escape key is handled while interior is open")
	check(not bool(view.call("is_interior_open")), "Escape closes interior view")
	check(vp_container.visible, "map ViewportContainer restored on Escape")
	check(cam.transform.is_equal_approx(cam_xf_before), "camera transform unchanged after Escape")

	view.free()


static func _stat_emitters(view: InteriorView, stem: String) -> Array[PsysEmitter]:
	var out: Array[PsysEmitter] = []
	for child in view.get_occupants_root().find_children("*", "PsysEmitter", true, false):
		var em := child as PsysEmitter
		if em != null and em.name == stem:
			out.append(em)
	return out


func _place_building(view: Control, def_id: String, anchor: Vector3) -> int:
	if not bool(view.call("begin_placement", def_id)):
		return 0
	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	for ring in range(0, 45, 5):
		for dx in [-ring, 0, ring]:
			for dz in [-ring, 0, ring]:
				var pt := Vector3(anchor.x + float(dx), anchor.y, anchor.z + float(dz))
				view.call("set_ghost_ground_point", pt)
				var id: int = int(view.call("confirm_placement", false))
				if id > 0:
					return id
				if session == null:
					return 0
	view.call("cancel_placement")
	return 0


func test_interior_occupants_class_break_gym_and_live_updates() -> void:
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
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var world: World = view.call("get_world")
	check(session != null and sim != null and world != null, "session, sim, and world exist")
	if session == null or sim == null or world == null:
		view.free()
		return

	# Ensure plenty of funds so placing Math_Small, Generic_Gym, and Pizzeria never blocks on cash.
	session.ledger.earn(100000, "test_grant")

	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid_pt := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	var math_id := _place_building(view, "Math_Small", mid_pt)
	check(math_id > 0, "placed Math_Small")

	var teachers := sim.candidates("Teacher", 1)
	check(not teachers.is_empty(), "rolled Teacher candidate")
	if teachers.is_empty():
		view.free()
		return
	var teacher: Person = teachers[0]
	check(sim.hire(teacher), "hired Teacher")

	# Advance past Day 0 end so 10 students enrol into Math_Small in Day 1 class time.
	session.clock.speed = 1
	var guard := 0
	while (sim.students.size() < 10 or session.clock.phase() != "class") and guard < 200:
		view.call("step", 5.0)
		guard += 1
	check_eq(sim.students.size(), 10, "10 students enrolled for Math_Small")
	check_eq(session.clock.phase(), "class", "clock is in class phase")

	# 1. The stats preview holds all 11 occupants and the HUD button opens it full-size.
	check(bool(view.call("select_building", math_id)), "select Math_Small")
	check(bool(view.call("is_preview_interior_active")), "preview active for Math_Small")
	var preview_iview: InteriorView = view.call("get_preview_interior_view")
	check_eq(preview_iview.get_occupant_count(), 11, "preview holds 10 students + 1 teacher")
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	hud.widget("expand").pressed.emit()
	check(bool(view.call("is_interior_open")), "Expand button opens full-size interior")
	check_eq(int(view.call("get_interior_building_id")), math_id, "Math_Small is open full size")

	# 2. Math_Small in class: 10 students at 10 distinct LEARN points + 1 teacher at TEACHER_TEACH,
	#    all playing non-Walk clips.
	var iview: InteriorView = view.call("get_interior_view")
	view.call("step", 1.0)
	var entries := iview.get_occupant_entries()
	check_eq(entries.size(), 11, "Math_Small holds 11 occupants in class")

	var learn_points_seen: Dictionary = {}
	var student_entries: Array[Dictionary] = []
	var teacher_entries: Array[Dictionary] = []
	for e in entries:
		var clip := String(e["clip"])
		check(not clip.is_empty(), "occupant has an active animation clip")
		check(clip.to_lower() != "walk", "in-class occupant plays non-Walk clip (got '%s')" % clip)
		var node := e["node"] as Node3D
		var ap_node := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
		check(ap_node != null and ap_node.is_playing(), "occupant AnimationPlayer is playing")
		if bool(e["is_staff"]):
			teacher_entries.append(e)
		else:
			student_entries.append(e)
			check_eq(int(e["kind"]), ActionPointDef.Kind.LEARN, "Math_Small student placed at LEARN point")
			learn_points_seen[int(e["point_index"])] = true

	check_eq(student_entries.size(), 10, "10 students inside Math_Small in class")
	check_eq(learn_points_seen.size(), 10, "students occupy 10 distinct LEARN points")
	check_eq(teacher_entries.size(), 1, "1 teacher inside Math_Small in class")
	if not teacher_entries.is_empty():
		check_eq(int(teacher_entries[0]["kind"]), ActionPointDef.Kind.TEACHER_TEACH,
				"teacher placed at TEACHER_TEACH point")
		check_eq(teacher_entries[0]["person"], teacher, "occupant teacher matches hired Teacher")

	# 2b. Each seated student shows the green academics stat icon above the head; staff and a
	#     non-athletic room have no athletics icons. The stat rate is ~0.3/s, so step 4 s to see icons.
	view.call("step", 4.0)
	var academics := _stat_emitters(iview, "particle_academics")
	check_eq(academics.size(), 10, "Math_Small in class has 10 academics stat emitters")
	for em in academics:
		check(em.get_parent() != null and em.get_parent().get_parent() == iview.get_occupants_root(),
				"academics emitter hangs on a student in the room")
		check(em.position.y > 1.0, "academics emitter sits above the student (y=%.2f)" % em.position.y)
		check(em.get_particle_count() > 0, "academics emitter has live particles")
	check(_stat_emitters(iview, "particle_athletics").is_empty(),
			"Math_Small in class has no athletics stat emitters")

	# 3. Dynamic update without reopening: student drops out -> 9 students; re-enrol -> 10 students.
	var dropped := sim.students[sim.students.size() - 1]
	dropped.happiness = -5.0  # below 0: one class step of gains cannot lift it back
	view.call("step", 0.5)
	check_eq(sim.students.size(), 9, "unhappy student dropped out")
	check_eq(iview.get_occupant_count(), 10, "open interior drops to 9 students + 1 teacher without reopening")
	check_eq(_stat_emitters(iview, "particle_academics").size(), 9,
			"academics icons drop with the student who left")
	var re_student := Person.roll_student(sim.people.students()[0], sim.rng)
	re_student.id = 9999
	sim.students.append(re_student)
	sim.enrolled.emit(re_student)
	check_eq(iview.get_occupant_count(), 11, "open interior adds newly enrolled student without reopening")

	# 4. Break time: Math_Small has 0 students; teacher remains at idle/wandering.
	guard = 0
	while session.clock.phase() != "break" and guard < 200:
		view.call("step", 5.0)
		guard += 1
	check_eq(session.clock.phase(), "break", "clock reached break phase")
	var break_entries := iview.get_occupant_entries()
	var break_students := 0
	var break_staff := 0
	for e in break_entries:
		if bool(e["is_staff"]):
			break_staff += 1
		else:
			break_students += 1
	check_eq(break_students, 0, "Math_Small has no students at break")
	check_eq(break_staff, 1, "teacher stays in Math_Small at break")
	check(_stat_emitters(iview, "particle_academics").is_empty(),
			"Math_Small shows no academics icons at break")
	# Step several seconds so break staff wandering advances cleanly without errors.
	for _i in 6:
		view.call("step", 1.5)

	# 5. Break errands: students targeting a Pizzeria occupy its EAT/BUY_FOOD points.
	view.call("close_interior")
	var pizza_id := _place_building(view, "Pizzeria", mid_pt + Vector3(25.0, 0.0, 0.0))
	check(pizza_id > 0, "placed Pizzeria")
	if pizza_id > 0 and session.clock.phase() == "break":
		sim.students[0].goal_building = pizza_id
		sim.students[0].goal_kind = "eat"
		sim.students[1].goal_building = pizza_id
		sim.students[1].goal_kind = "eat"
		check(bool(view.call("open_interior", pizza_id)), "opened Pizzeria interior")
		var pizza_entries := iview.get_occupant_entries()
		var pizza_students := 0
		var pizza_pts: Dictionary = {}
		for e in pizza_entries:
			if not bool(e["is_staff"]):
				pizza_students += 1
				var k := int(e["kind"])
				check(k == ActionPointDef.Kind.EAT or k == ActionPointDef.Kind.BUY_FOOD,
						"errand student placed at EAT or BUY_FOOD point (got %d)" % k)
				check(String(e["clip"]).to_lower() != "walk", "errand student plays non-Walk clip")
				pizza_pts[int(e["point_index"])] = true
		check_eq(pizza_students, 2, "Pizzeria holds both errand students at break")
		check_eq(pizza_pts.size(), 2, "errand students use distinct points")
		view.call("close_interior")

	# 6. Generic_Gym with a coach: holds its gym students at distinct FITNESS points and coach at COACH_TRAIN.
	var gym_id := _place_building(view, "Generic_Gym", mid_pt + Vector3(-25.0, 0.0, 0.0))
	check(gym_id > 0, "placed Generic_Gym")
	var coaches := sim.candidates("Coach", 1)
	check(not coaches.is_empty(), "rolled Coach candidate")
	if gym_id > 0 and not coaches.is_empty():
		var coach: Person = coaches[0]
		check(sim.hire(coach), "hired Coach")
		# Advance to next day's class phase so gym students enrol (10 classroom + 12 gym = 22).
		var start_day := session.clock.day
		guard = 0
		while (session.clock.day == start_day or session.clock.phase() != "class") and guard < 400:
			view.call("step", 5.0)
			guard += 1
		check_eq(session.clock.phase(), "class", "clock is back in class phase")
		var expected_gym_students: Array[Person] = []
		for s in sim.students:
			if sim.classroom_of(s) == gym_id:
				expected_gym_students.append(s)
		check(expected_gym_students.size() > 0, "Generic_Gym has enrolled gym students (%d)" % expected_gym_students.size())

		check(bool(view.call("open_interior", gym_id)), "opened Generic_Gym interior")
		view.call("step", 1.0)
		var gym_entries := iview.get_occupant_entries()
		var gym_students_seen := 0
		var gym_pts_seen: Dictionary = {}
		var gym_coaches := 0
		for e in gym_entries:
			var clip := String(e["clip"])
			check(not clip.is_empty() and clip.to_lower() != "walk",
					"Generic_Gym occupant plays non-Walk clip (got '%s')" % clip)
			if bool(e["is_staff"]):
				gym_coaches += 1
				check_eq(int(e["kind"]), ActionPointDef.Kind.COACH_TRAIN,
						"coach placed at COACH_TRAIN point")
				check_eq(e["person"], coach, "occupant coach matches hired Coach")
			else:
				gym_students_seen += 1
				check_eq(int(e["kind"]), SchoolSim.FITNESS_POINT,
						"gym student placed at FITNESS point")
				gym_pts_seen[int(e["point_index"])] = true
		check_eq(gym_students_seen, expected_gym_students.size(),
				"Generic_Gym holds all assigned gym students")
		check_eq(gym_pts_seen.size(), expected_gym_students.size(),
				"gym students occupy distinct FITNESS points")
		check_eq(gym_coaches, 1, "Generic_Gym holds its coach")

		view.call("step", 4.0)
		var gym_athletics := _stat_emitters(iview, "particle_athletics")
		check_eq(gym_athletics.size(), expected_gym_students.size(),
				"Generic_Gym has one athletics icon per gym student")
		for em in gym_athletics:
			check(em.get_particle_count() > 0, "athletics emitter has live particles")
		check(_stat_emitters(iview, "particle_academics").is_empty(),
				"Generic_Gym has no academics icons")

		# 7. Room switch without reopening: advance across day end so SchoolSim swaps students.
		var before_ids: Array[int] = []
		for e in gym_entries:
			if not bool(e["is_staff"]):
				before_ids.append((e["person"] as Person).id)
		var gym_day := session.clock.day
		guard = 0
		while (session.clock.day == gym_day or session.clock.phase() != "class") and guard < 400:
			view.call("step", 5.0)
			guard += 1
		var after_ids: Array[int] = []
		for e in iview.get_occupant_entries():
			if not bool(e["is_staff"]):
				after_ids.append((e["person"] as Person).id)
		check(after_ids != before_ids, "room rotation updates open interior occupants without reopening")

	view.free()


func test_reopening_an_interior_keeps_the_crowds_action_points() -> void:
	# The interior borrowed Crowd's action point table and cleared it on the next open, so errands at buildings
	# first used after that lost their action points.
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = (load(_WORLD_VIEW_SCENE_PATH) as PackedScene).instantiate()
	view.set_script(FallbackWorld)
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var world: World = view.call("get_world")
	var session: BuildSession = view.call("get_build_session")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var math_id := _place_building(view, "Math_Small", Vector3(mid_2d.x, world.start_point().y, mid_2d.y))
	check(math_id > 0, "placed Math_Small")
	var crowd := view.get("_crowd") as Crowd
	var before := crowd.get_action_point_defs().size()
	check(before > 0, "the crowd has the import's action points")
	for i in 2:
		check(bool(view.call("open_interior", math_id)), "opened Math_Small (%d)" % (i + 1))
		view.call("close_interior")
	check_eq(crowd.get_action_point_defs().size(), before, "the crowd still has every action point")
	view.free()
