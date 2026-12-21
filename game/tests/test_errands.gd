extends TestCase
## Unit and Farmland integration tests for M5 break errands, action-point queues,
## mid-errand building sales, and non-teacher staff wandering near buildings.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"
const _TINY_LEVEL := "Tiny"


static func _write_text(path: String, text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


static func _save_box_glb(path: String, size: Vector3) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	root.add_child(mi)
	var saved := MeshBuilder.save_glb(root, path)
	root.free()
	return saved


static func _save_char_glb(path: String, clip_names: PackedStringArray) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 1.6, 0.5)
	mi.mesh = box
	root.add_child(mi)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	var lib := AnimationLibrary.new()
	for cname: String in clip_names:
		var anim := Animation.new()
		anim.length = 1.0
		anim.loop_mode = Animation.LOOP_LINEAR
		var track := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(track, NodePath("Body"))
		anim.position_track_insert_key(track, 0.0, Vector3.ZERO)
		anim.position_track_insert_key(track, 1.0, Vector3(0.0, 0.1, 0.0))
		lib.add_animation(cname, anim)
	ap.add_animation_library("", lib)
	var saved := MeshBuilder.save_glb(root, path)
	root.free()
	return saved


static func _find_free_cell(session: BuildSession, def: BuildingDef, near_cell: Vector2i) -> Vector2i:
	for radius in range(2, 22):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if abs(dx) != radius and abs(dy) != radius:
					continue
				var cand := near_cell + Vector2i(dx, dy)
				if session.check(def, cand, 0).is_empty():
					return cand
	return Vector2i(-1, -1)


static func _place_via_view(view: Control, session: BuildSession, def: BuildingDef,
		cell: Vector2i, y: float) -> int:
	var fp := session.footprint(def)
	var centre_cell := cell + fp.cell_size(0) / 2
	var p2 := session.grid.centre_of(centre_cell)
	if not bool(view.call("begin_placement", def.id)):
		return 0
	view.call("set_ghost_ground_point", Vector3(p2.x, y, p2.y))
	return int(view.call("confirm_placement", false))


func test_synthetic_errands_action_points_queues_and_staff() -> void:
	var dir := TestCase.tmp_dir().path_join("errands_synth")
	ImportJob.remove_dir_recursive(dir)

	var levels_rows := [
		["General", [["NumLevels", "1"]]],
		["Level01", [
			["Name", "Tiny"],
			["UniqueName", _TINY_LEVEL],
			["ScenarioName", "data/Scenario/Tiny.ini"],
			["Description", "Synthetic lot for break errands."],
		]],
	]
	var scenario_rows := [
		["ScenarioName", "Tiny"],
		["LightMultiplier", "1,1,1"],
		["NumTerrainMeshes", "1"],
		["TerrainMesh0", "data/terrain/Tiny/terrain.mesh"],
	]
	var buy_ap := [
		["PointInfo", [["ActionPointType", "10"], ["DecayRate", "0"]]],
		["Animation1", [["Weight", "3"], ["Animation", "BuyClip"]]],
		["Animation2", [["Weight", "1"], ["Animation", "AltBuyClip"]]],
	]
	var eat_ap := [
		["PointInfo", [["ActionPointType", "9"], ["DecayRate", "0"]]],
		["Animation1", [["Weight", "1"], ["Animation", "EatClip"]]],
	]
	var piss_ap := [
		["PointInfo", [["ActionPointType", "14"], ["DecayRate", "0"]]],
		["Animation1", [["Weight", "1"], ["Animation", "PissClip"]]],
	]
	# SnackStand: 4x4 footprint, exterior BUY_FOOD at file (0, -2.5) facing +Y (Godot -Z),
	# and exterior EAT at file (1.5, -2.5) facing +Y (Godot -Z).
	var snack_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-2, -2, 0], "max": [2, 2, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "point", "text": "gridentrance\n",
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -2.5, 0],
		},
		{
			"kind": "point", "text": "actionpoint\ninifile=data/buildings/actionpoints/test/buy.ini",
			"world": [0, 1, 0, -1, 0, 0, 0, 0, 1, 0, -2.5, 0],
		},
		{
			"kind": "point", "text": "actionpoint\ninifile=data/buildings/actionpoints/test/eat.ini",
			"world": [0, 1, 0, -1, 0, 0, 0, 0, 1, 1.5, -2.5, 0],
		},
	]
	# OpenToilet: exterior PISS point outside unwalkable.
	var open_toilet_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-1, -1, 0], "max": [1, 1, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "point", "text": "gridentrance\n",
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.5, 0],
		},
		{
			"kind": "point", "text": "actionpoint\ninifile=data/buildings/actionpoints/test/piss.ini",
			"world": [0, 1, 0, -1, 0, 0, 0, 0, 1, 0, -1.5, 0],
		},
	]
	# ClosedRestroom: no exterior PISS point (entrance errand -> hidden inside).
	var closed_restroom_nodes := [
		{
			"kind": "area", "name": "footprint",
			"min": [-1, -1, 0], "max": [1, 1, 1],
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
		},
		{
			"kind": "point", "text": "gridentrance\n",
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.5, 0],
		},
	]

	var ok := _write_text(dir.path_join("terrain/levels.json"), JSON.stringify(levels_rows))
	ok = _write_text(dir.path_join("scenario/tiny.json"), JSON.stringify(scenario_rows)) and ok
	ok = _write_text(dir.path_join("terrain/tiny/terrain.nodes.json"), "[]") and ok
	ok = _write_text(dir.path_join("buildings/actionpoints/test/buy.json"), JSON.stringify(buy_ap)) and ok
	ok = _write_text(dir.path_join("buildings/actionpoints/test/eat.json"), JSON.stringify(eat_ap)) and ok
	ok = _write_text(dir.path_join("buildings/actionpoints/test/piss.json"), JSON.stringify(piss_ap)) and ok
	ok = _write_text(dir.path_join("buildings/test/snack.nodes.json"), JSON.stringify(snack_nodes)) and ok
	ok = _write_text(dir.path_join("buildings/test/opentoilet.nodes.json"), JSON.stringify(open_toilet_nodes)) and ok
	ok = _write_text(dir.path_join("buildings/test/closedrestroom.nodes.json"), JSON.stringify(closed_restroom_nodes)) \
			and ok
	ok = _save_box_glb(dir.path_join("terrain/tiny/terrain.glb"), Vector3(60.0, 2.0, 60.0)) == OK and ok
	ok = _save_box_glb(dir.path_join("buildings/test/snack.glb"), Vector3(4.0, 2.0, 4.0)) == OK and ok
	ok = _save_box_glb(dir.path_join("buildings/test/opentoilet.glb"), Vector3(2.0, 2.0, 2.0)) == OK and ok
	ok = _save_box_glb(dir.path_join("buildings/test/closedrestroom.glb"), Vector3(2.0, 2.0, 2.0)) == OK and ok
	ok = _save_char_glb(dir.path_join("people/test/student.glb"),
			PackedStringArray(["Walk", "Idle", "BuyClip", "AltBuyClip", "EatClip", "PissClip"])) == OK and ok
	check(ok, "synthetic errand fixture written")
	if not ok:
		ImportJob.remove_dir_recursive(dir)
		return

	var world := World.new()
	check(world.load_scenario(dir, _TINY_LEVEL), "load synthetic lot")
	var session := BuildSession.new()
	session.setup(dir, world, BuildingCatalog.new())
	var nav := NavGrid.new()
	nav.setup(session)
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.new(), 7)
	var crowd := Crowd.new()
	world.add_child(crowd)
	crowd.setup(dir, world, session, sim, nav, 7)

	var snack_def := BuildingDef.from_pairs("SnackStand", "food", false, [
		["MeshExterior", "Data\\Buildings\\Test\\Snack.mesh"],
		["UniqueName", "SnackStand"],
		["Cost", "100"],
	])
	var open_def := BuildingDef.from_pairs("OpenToilet", "restrooms", false, [
		["MeshExterior", "Data\\Buildings\\Test\\OpenToilet.mesh"],
		["UniqueName", "OpenToilet"],
		["Cost", "100"],
	])
	var closed_def := BuildingDef.from_pairs("ClosedRestroom", "restrooms", false, [
		["MeshExterior", "Data\\Buildings\\Test\\ClosedRestroom.mesh"],
		["UniqueName", "ClosedRestroom"],
		["Cost", "100"],
	])
	# Place SnackStand rotated 90 deg (rot = 1) to verify action-point global transform & facing.
	var snack_id := session.place(snack_def, Vector2i(26, 26), 1)
	var open_id := session.place(open_def, Vector2i(36, 26), 0)
	var closed_id := session.place(closed_def, Vector2i(20, 26), 0)
	check(snack_id > 0 and open_id > 0 and closed_id > 0, "placed synthetic errand buildings")

	var student_type := PersonType.new()
	student_type.id = "TestStudent"
	student_type.type = "Normal"
	student_type.mesh = "Data\\People\\Test\\Student.mesh"
	student_type.walk_speed = 4.0

	var coach_type := PersonType.new()
	coach_type.id = "Coach1"
	coach_type.type = "Coach"
	coach_type.mesh = "Data\\People\\Test\\Student.mesh"
	coach_type.walk_speed = 2.0

	var students: Array[Person] = []
	for i in 4:
		var s := Person.new()
		s.id = i + 1
		s.type = student_type
		s.academics = 50.0
		s.athletics = 50.0
		s.obedience = 50.0
		s.happiness = 55.0
		sim.students.append(s)
		sim.enrolled.emit(s)
		students.append(s)
		# Start close to buildings so errands complete quickly.
		crowd.view_of(s).place_at(session.grid.centre_of(Vector2i(28 + i, 33)))

	var coach := Person.new()
	coach.is_staff = true
	coach.type = coach_type
	crowd.set_next_hire_position(session.grid.centre_of(Vector2i(30, 34)))
	sim.hire(coach)
	var coach_view := crowd.view_of(coach)
	check(coach_view != null, "coach spawned")

	# Enter break manually and assign exact errands to cover every branch:
	# s0 & s1 -> SnackStand ("eat": BUY_FOOD -> EAT + queue), s2 -> OpenToilet (exterior PISS),
	# s3 -> ClosedRestroom (entrance errand -> hidden inside).
	session.clock.time_of_day = session.clock.class_length + 0.1
	students[0].goal_building = snack_id
	students[0].goal_kind = "eat"
	students[1].goal_building = snack_id
	students[1].goal_kind = "eat"
	students[2].goal_building = open_id
	students[2].goal_kind = "wee"
	students[3].goal_building = closed_id
	students[3].goal_kind = "wee"

	var s0_saw_buy := false
	var s0_saw_eat := false
	var s0_buy_rot_ok := false
	var saw_queue := false
	var s2_saw_piss := false
	var s3_hidden_inside := false
	var s3_emerged := false
	var coach_moved := false
	var coach_start := coach_view.current_xz() if coach_view != null else Vector2.ZERO

	# Expected facing of SnackStand's BUY_FOOD when rotated rot = 1 (-PI/2 about Y):
	# local facing is (0, 0, -1); rotated -90 deg about Y -> (+1, 0, 0) -> rotation.y == 0.0.
	var v0 := crowd.view_of(students[0])
	var v1 := crowd.view_of(students[1])
	var v2 := crowd.view_of(students[2])
	var v3 := crowd.view_of(students[3])

	for _step in 120:
		crowd.advance(0.2)
		if v0.state == PersonView.State.USING_ERRAND:
			var c := v0.current_clip()
			if c == "BuyClip" or c == "AltBuyClip":
				s0_saw_buy = true
				if absf(wrapf(v0.rotation.y - 0.0, -PI, PI)) < 0.15:
					s0_buy_rot_ok = true
			elif c == "EatClip":
				s0_saw_eat = true
		if v0.state == PersonView.State.QUEUING_ERRAND or v1.state == PersonView.State.QUEUING_ERRAND:
			saw_queue = true
		if v2.state == PersonView.State.USING_ERRAND and v2.current_clip() == "PissClip":
			s2_saw_piss = true
		if v3.state == PersonView.State.IN_ERRAND and not v3.visible:
			s3_hidden_inside = true
		if s3_hidden_inside and v3.visible and v3.state != PersonView.State.IN_ERRAND:
			s3_emerged = true
		if coach_view != null and coach_view.current_xz().distance_to(coach_start) > 1.0:
			coach_moved = true

	check(s0_saw_buy, "eat errand plays weighted BUY_FOOD clip")
	check(s0_buy_rot_ok, "character faces rotated exterior action point (+X -> rot.y ~ 0)")
	check(s0_saw_eat, "eat errand advances from BUY_FOOD to EAT clip")
	check(saw_queue, "second student queues behind first student sharing the point")
	check(s2_saw_piss, "outdoor PISS point plays its clip")
	check(s3_hidden_inside, "restroom without exterior PISS hides student inside")
	check(s3_emerged, "student emerges from entrance errand and resumes wandering")
	check(coach_moved and coach_view.visible, "non-teacher staff stays visible and wanders near buildings")

	# Trigger a fresh errand at SnackStand and sell SnackStand mid-errand.
	session.clock.time_of_day = 1.0
	crowd.advance(0.1)
	session.clock.time_of_day = session.clock.class_length + 0.1
	students[0].goal_building = snack_id
	students[0].goal_kind = "eat"
	crowd.advance(0.1)
	check_eq(v0.errand_building_id, snack_id, "student started new errand at SnackStand")
	check(session.remove(snack_id) >= 0, "sell SnackStand mid-errand")
	check_eq(v0.errand_building_id, 0, "selling building drops errand id")
	check(v0.state == PersonView.State.WANDERING or v0.state == PersonView.State.IDLE,
			"selling building returns student to wandering")
	crowd.advance(0.5)

	crowd.clear()
	session.free()
	world.free()
	ImportJob.remove_dir_recursive(dir)


func test_farmland_break_errands_and_mid_break_sale() -> void:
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
	var sim: SchoolSim = view.call("get_school_sim")
	var nav: NavGrid = view.call("get_nav_grid")
	var crowd: Crowd = view.call("get_crowd")
	var world: World = view.call("get_world")
	var staff_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/StaffPanel") as StaffPanel
	check(session != null and sim != null and nav != null and crowd != null, "Farmland systems ready")
	if session == null or sim == null or nav == null or crowd == null:
		view.free()
		return

	var y := world.start_point().y
	var math_def := session.catalog.by_unique_name("MathSmall")
	var potty_def := session.catalog.by_unique_name("Port_o_potty")
	var soda_def := session.catalog.by_unique_name("SodaMachineA")
	check(math_def != null and potty_def != null and soda_def != null,
			"MathSmall, Port_o_potty, and SodaMachineA exist in catalog")
	if math_def == null or potty_def == null or soda_def == null:
		view.free()
		return

	var math_cell := Vector2i(44, 165)
	var math_id := _place_via_view(view, session, math_def, math_cell, y)
	check(math_id > 0, "placed MathSmall")
	var door := nav.entrance_cell(math_id)
	var potty_cell := _find_free_cell(session, potty_def, door + Vector2i(-6, 2))
	var potty_id := _place_via_view(view, session, potty_def, potty_cell, y)
	var soda_cell := _find_free_cell(session, soda_def, door + Vector2i(6, 2))
	var soda_id := _place_via_view(view, session, soda_def, soda_cell, y)
	check(potty_id > 0 and soda_id > 0, "placed Port_o_potty and SodaMachineA near classroom")
	if math_id <= 0 or potty_id <= 0 or soda_id <= 0:
		view.free()
		return

	# Hire a Teacher and a Coach through the WorldView API.
	check(staff_panel.select_staff_type("Teacher"), "select Teacher")
	var teacher := staff_panel.current_candidate()
	check(bool(view.call("begin_hire", teacher)), "begin_hire Teacher")
	var drop_cell := nav.nearest_walkable(door + Vector2i(2, 3))
	var drop_p2 := session.grid.centre_of(drop_cell)
	check(bool(view.call("confirm_hire_at", Vector3(drop_p2.x, y, drop_p2.y))), "hire Teacher")

	check(staff_panel.select_staff_type("Coach"), "select Coach")
	var coach := staff_panel.current_candidate()
	check(bool(view.call("begin_hire", coach)), "begin_hire Coach")
	var j_cell := nav.nearest_walkable(door + Vector2i(-2, 3))
	var j_p2 := session.grid.centre_of(j_cell)
	check(bool(view.call("confirm_hire_at", Vector3(j_p2.x, y, j_p2.y))), "hire Coach")
	var coach_view := crowd.view_of(coach)
	check(coach_view != null, "Coach view spawned")

	# Advance Day 0 (the bus trip) so Day 1 opens and 10 students enrol.
	for _i in int(session.clock.day0_length * 2.0):
		view.call("step", 0.5)
	check_eq(sim.students.size(), 10, "10 students enrolled on Day 1")

	# Advance 60 s into Day 1 class so students enter MathSmall.
	for _i in 120:
		view.call("step", 0.5)
	check_eq(session.clock.phase(), "class", "still in class at t=60s")
	check(coach_view != null and coach_view.visible, "Coach stays outside wandering during class")

	# Set high needs before the first break: 0..3 bladder, 4..7 hunger, 8..9 none.
	for i in sim.students.size():
		var s := sim.students[i]
		if i < 4:
			s.bladder = 0.9
			s.hunger = 0.0
		elif i < 8:
			s.hunger = 0.9
			s.bladder = 0.0
		else:
			s.hunger = 0.0
			s.bladder = 0.0

	# Collect expected SodaMachineA exterior animation names from ActionPointDef.
	var ap_defs := ActionPointDef.load_all(imp_dir)
	var soda_nodes := BuildingCatalog.glb_path(imp_dir, soda_def.mesh_exterior).get_basename() + ".nodes.json"
	var soda_clips := PackedStringArray()
	var soda_point_world := Vector2.ZERO
	var soda_node := session.node_of(soda_id)
	for entry: Dictionary in ActionPointDef.points_in(soda_nodes):
		var ap: ActionPointDef = ap_defs.get(String(entry["def_path"])) as ActionPointDef
		if ap != null and (int(ap.kind) == ActionPointDef.Kind.BUY_FOOD or int(ap.kind) == 19):
			var xf := soda_node.transform * (entry["transform"] as Transform3D)
			soda_point_world = Vector2(xf.origin.x, xf.origin.z)
			for anim_entry: Dictionary in ap.animations:
				var cname := String(anim_entry.get("name", ""))
				if not cname.is_empty():
					soda_clips.append(cname.to_lower())
	check(not soda_clips.is_empty(), "SodaMachineA exterior action point defines animations (%s)" % str(soda_clips))

	# Step into Day 1 break (starts at t=70s) and advance 15 s into break (to t=85s).
	var saw_soda_dispatch := false
	var saw_potty_dispatch := false
	var saw_soda_reach_and_clip := false
	var saw_potty_hidden := false
	var saw_queue := false
	var no_errand_stayed_clear := true

	for _i in 100:
		view.call("step", 0.25)
		if session.clock.phase() != "break":
			continue
		for i in sim.students.size():
			var s := sim.students[i]
			var sv := crowd.view_of(s)
			if sv == null:
				continue
			if i >= 8 and sv.errand_building_id != 0:
				no_errand_stayed_clear = false
			if i < 4:
				if sv.errand_building_id == potty_id:
					saw_potty_dispatch = true
				if sv.state == PersonView.State.IN_ERRAND and not sv.visible:
					saw_potty_hidden = true
				if sv.state == PersonView.State.QUEUING_ERRAND:
					saw_queue = true
			elif i < 8:
				if sv.errand_building_id == soda_id:
					saw_soda_dispatch = true
				if sv.state == PersonView.State.QUEUING_ERRAND:
					saw_queue = true
				if sv.state == PersonView.State.USING_ERRAND \
						and sv.current_xz().distance_to(soda_point_world) < 0.6:
					var ap_player := sv.get_animation_player()
					var cur_clip: String = String(ap_player.current_animation) if ap_player != null else sv.current_clip()
					if not cur_clip.is_empty() and cur_clip.to_lower() != "walk" \
							and soda_clips.has(cur_clip.to_lower()):
						saw_soda_reach_and_clip = true
		if saw_soda_reach_and_clip and saw_potty_hidden and session.clock.time_of_day >= 79.0:
			break

	check_eq(session.clock.phase(), "break", "still mid-break before selling soda machine")
	check(saw_soda_dispatch, "hungry students dispatched to SodaMachineA")
	check(saw_potty_dispatch, "students needing restroom dispatched to Port_o_potty")
	check(saw_soda_reach_and_clip, "at least one student reached SodaMachineA point and played its non-Walk clip")
	check(saw_potty_hidden, "at least one student reached Port_o_potty entrance and hid inside")
	check(saw_queue, "multiple students sharing an errand target queued neatly")
	check(no_errand_stayed_clear, "students without errands wandered without taking errands")

	# Sell SodaMachineA mid-break via bulldoze_at and verify errands are dropped cleanly.
	var soda_p2 := session.grid.centre_of(soda_cell)
	var refund := int(view.call("bulldoze_at", Vector3(soda_p2.x, y, soda_p2.y)))
	check(refund >= 0, "sold SodaMachineA mid-break (refund=$%d)" % refund)
	for i in range(4, 8):
		var sv := crowd.view_of(sim.students[i])
		check(sv != null and sv.errand_building_id == 0 and sv.visible,
				"student %d dropped SodaMachineA errand cleanly" % i)

	# Step the rest of the break and into Day 2 class to verify clean transition with zero errors.
	for _i in 60:
		view.call("step", 0.5)
	check_eq(session.clock.day, 2, "advanced cleanly into Day 2 after mid-break sale")

	view.free()


# A student sent to the nurse mid-class walks to the office, waits inside out of sight, and comes back out
# cured and heading for class once the visit ends.
func test_farmland_nurse_visit_walks_there_and_back() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = (load(_WORLD_VIEW_SCENE_PATH) as PackedScene).instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var nav: NavGrid = view.call("get_nav_grid")
	var crowd: Crowd = view.call("get_crowd")
	var y := (view.call("get_world") as World).start_point().y
	session.unlocks_enforced = false
	sim.health.disable()
	var math_id := _place_via_view(view, session, session.catalog.by_unique_name("MathSmall"), Vector2i(44, 165), y)
	var nurse_def := session.catalog.by_unique_name("NursesOfficeSmall")
	var nurse_id := _place_via_view(view, session, nurse_def,
			_find_free_cell(session, nurse_def, nav.entrance_cell(math_id) + Vector2i(6, 2)), y)
	check(math_id > 0 and nurse_id > 0, "classroom and nurse's office placed")
	var teacher := sim.candidates("Teacher", 1)[0]
	var drop := session.grid.centre_of(nav.nearest_walkable(nav.entrance_cell(math_id) + Vector2i(2, 3)))
	check(bool(view.call("begin_hire", teacher)) and bool(view.call("confirm_hire_at", Vector3(drop.x, y, drop.y))),
			"teacher hired")
	for _i in int(session.clock.day0_length * 2.0) + 40:
		view.call("step", 0.5)
	check(sim.students.size() > 0 and session.clock.phase() == "class", "Day 1 class with students")
	if sim.students.is_empty():
		view.free()
		return

	var s := sim.students[0]
	s.illness = SchoolHealth.FLU
	sim.health.treat(s)
	var sv := crowd.view_of(s)
	check_eq(sv.state, PersonView.State.WALKING_TO_ERRAND, "the sent student sets off")
	var went_in := false
	var t := 0.0
	while s.visit_left > 0.0 and t < SchoolSim.VISIT_SECONDS + 5.0:
		view.call("step", 0.5)
		t += 0.5
		went_in = went_in or (sv.state == PersonView.State.IN_ERRAND and sv.errand_building_id == nurse_id
				and not sv.visible)
	check(went_in, "the student went inside the nurse's office")
	view.call("step", 1.0)
	check_eq([s.illness, sv.visible, sv.errand_kind], [0, true, ""], "back out, cured")
	check(sv.state == PersonView.State.WALKING_TO_CLASS or sv.state == PersonView.State.IN_CLASS,
			"heading back to class (state %d)" % sv.state)
	view.free()
