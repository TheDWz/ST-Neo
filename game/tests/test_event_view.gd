extends TestCase
## Integration tests for M5.5 EventView: disaster visuals (tornado, earthquake, hurricane),
## tornado tracking, fire emitters and ticker, and damaged-building wrench markers.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _place_near(session: BuildSession, def_id: String, start_cell: Vector2i) -> int:
	var def := session.catalog.get_def(def_id)
	if def == null:
		return 0
	for dy in range(-24, 25, 2):
		for dx in range(-24, 25, 2):
			var c := start_cell + Vector2i(dx, dy)
			if session.check(def, c, 0).is_empty():
				return session.place(def, c, 0)
	return 0


func _load_farmland(imp_dir: String) -> Control:
	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return null
	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	return view


func test_disasters_add_and_remove_visual_nodes() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _load_farmland(imp_dir)
	if view == null:
		return

	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var world: World = view.call("get_world")
	var cam: GameCamera = view.call("get_camera")
	var event_view: EventView = view.call("get_event_view")
	check(event_view != null and event_view.get_parent() == world, "EventView sits under World")
	if event_view == null or session == null or sim == null:
		view.free()
		return

	session.clock.start()
	check(event_view.get_disaster_node() == null, "no disaster visual before havoc")

	for kind: String in SchoolEvents.KINDS:
		check(bool(view.call("create_havoc", kind)), "create_havoc(%s) succeeds" % kind)
		var dnode := event_view.get_disaster_node()
		check(dnode != null and dnode.get_parent() == event_view,
				"%s adds its visual node under World/Events" % kind)
		if dnode != null:
			var emitters := dnode.find_children("*", "PsysEmitter", true, false)
			check(not emitters.is_empty(), "%s spawns particle emitters" % kind)
			var total_particles := 0
			for em_var: Variant in emitters:
				total_particles += (em_var as PsysEmitter).get_particle_count()
			check(total_particles > 0, "%s emitters have live particles (got %d)" % [kind, total_particles])
			if kind == "tornado":
				check(dnode.get_node_or_null("TornadoModel") != null, "tornado loads TornadoModel")
			elif kind == "hurricane":
				check(dnode.get_node_or_null("HurricaneModel") != null, "hurricane loads HurricaneModel")

		view.call("step", 0.25)
		if kind == "earthquake":
			check(event_view.get_camera_shake().length() > 0.0, "earthquake shakes camera")
			check(absf(cam.h_offset) > 0.0 or absf(cam.v_offset) > 0.0, "earthquake offsets camera")

		# Advance past the full disaster duration (20 s max).
		for _i in 50:
			view.call("step", 0.5)

		check_eq(sim.events.kind, "", "%s ended in sim" % kind)
		check(event_view.get_disaster_node() == null, "%s visual node removed after ending" % kind)
		check_eq(event_view.get_camera_shake(), Vector2.ZERO, "camera shake zero after %s" % kind)
		check_eq(cam.h_offset, 0.0, "camera h_offset restored after %s" % kind)
		check_eq(cam.v_offset, 0.0, "camera v_offset restored after %s" % kind)

	view.free()


func test_tornado_follows_tornado_xz() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _load_farmland(imp_dir)
	if view == null:
		return

	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var world: World = view.call("get_world")
	var event_view: EventView = view.call("get_event_view")
	if event_view == null or session == null or sim == null:
		view.free()
		return

	session.clock.start()
	check(bool(view.call("create_havoc", "tornado")), "start tornado")
	var dnode := event_view.get_disaster_node()
	check(dnode != null, "tornado node exists")
	if dnode != null:
		var start_xz := sim.events.tornado_xz
		check(Vector2(dnode.position.x, dnode.position.z).distance_to(start_xz) < 1e-3,
				"tornado starts at tornado_xz")
		check(absf(dnode.position.y - world.start_point().y) < 1e-3, "tornado stands on ground")
		var model := dnode.get_node_or_null("TornadoModel") as Node3D
		var rot0 := model.rotation.y if model != null else 0.0

		for _i in 6:
			view.call("step", 0.25)

		var moved_xz := sim.events.tornado_xz
		check(moved_xz.distance_to(start_xz) > 1.0, "tornado_xz advanced over 1.5 s")
		check(Vector2(dnode.position.x, dnode.position.z).distance_to(moved_xz) < 1e-3,
				"tornado node follows moved tornado_xz")
		if model != null:
			check(absf(model.rotation.y - rot0) > 0.1, "tornado model spins")

	view.free()


func test_fire_emitters_ticker_and_day_end_removal() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _load_farmland(imp_dir)
	if view == null:
		return

	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var event_view: EventView = view.call("get_event_view")
	if event_view == null or session == null or sim == null:
		view.free()
		return

	session.ledger.earn(20000, "test")
	var bid := _place_near(session, "Art_Small", session.grid.size / 2)
	check(bid > 0, "placed Art_Small on Farmland")
	if bid <= 0:
		view.free()
		return

	# Prevent random fires on other buildings at day end.
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	check(sim.events.start_fire(bid), "start_fire returns true")
	check_eq(view.call("get_ticker_text"), "Fire!!", "ticker reads Fire!! on fire_started")

	var fnode := event_view.get_fire_node(bid)
	check(fnode != null and fnode.get_parent() == event_view, "fire node added under EventView")
	if fnode != null:
		var emitters := fnode.find_children("*", "PsysEmitter", true, false)
		var has_fire := false
		var has_smoke := false
		for em_var: Variant in emitters:
			var em := em_var as PsysEmitter
			if em.name.begins_with("buildingfire"):
				has_fire = true
			elif em.name.begins_with("buildingsmoke"):
				has_smoke = true
			check(em.get_particle_count() > 0, "%s has live particles" % em.name)
		check(has_fire, "burning building has buildingfire emitter")
		check(has_smoke, "burning building has buildingsmoke emitter")

	# Advance past the end of the day so SchoolEvents._on_day_ended removes the burnt building.
	var steps := ceili((session.clock.day_length + 5.0) / 0.5)
	for _i in steps:
		view.call("step", 0.5)

	check(session.def_of(bid) == null, "burning building removed at day end")
	check(event_view.get_fire_node(bid) == null, "fire node removed when building is removed")
	check(event_view.get_fire_ids().is_empty(), "no lingering fire nodes")

	view.free()


func test_damage_wrench_threshold_and_repair() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _load_farmland(imp_dir)
	if view == null:
		return

	var session: BuildSession = view.call("get_build_session")
	if session != null:
		session.unlocks_enforced = false
	var sim: SchoolSim = view.call("get_school_sim")
	var event_view: EventView = view.call("get_event_view")
	if event_view == null or session == null or sim == null:
		view.free()
		return

	session.ledger.earn(50000, "test")
	var mid := session.grid.size / 2
	var id_clean := _place_near(session, "Art_Small", mid + Vector2i(-14, 0))
	var id_damaged := _place_near(session, "Port_o_potty", mid + Vector2i(8, 0))
	var id_office := _place_near(session, "Maintenance_Small", mid + Vector2i(0, 14))
	check(id_clean > 0 and id_damaged > 0 and id_office > 0, "placed clean, damaged, and maintenance buildings")
	if id_clean <= 0 or id_damaged <= 0 or id_office <= 0:
		view.free()
		return

	view.call("step", 0.05)
	check(sim.condition(id_clean) > 0.99, "clean building starts near 1.0 condition")
	check(event_view.get_wrench_node(id_clean) == null, "building at condition 1.0 has no wrench")
	check(event_view.get_wrench_node(id_damaged) == null, "undamaged building has no wrench")

	# Take id_damaged down to ~0.3 condition.
	sim.damage(id_damaged, 0.7)
	view.call("step", 0.05)
	check(sim.condition(id_damaged) < 0.35, "damaged building is near condition 0.3")
	var wnode := event_view.get_wrench_node(id_damaged)
	check(wnode != null and wnode.get_parent() == event_view, "building at condition 0.3 shows a wrench")
	check(event_view.get_wrench_node(id_clean) == null, "building at condition 1.0 still has no wrench")
	if wnode != null:
		var bnode := session.node_of(id_damaged)
		check(wnode.position.y > bnode.position.y, "wrench floats above the building")
		var lod2 := wnode.find_child("Wrench_LOD2", true, false) as Node3D
		if lod2 != null:
			check(not lod2.visible, "Wrench_LOD2 hidden so only 3D wrench shows")

	# Hire a maintenance worker and step until the building is repaired.
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	var cands := sim.candidates("Maintainance", 1)
	check(not cands.is_empty(), "maintenance candidate rolled")
	if not cands.is_empty():
		check(sim.hire(cands[0]), "hired maintenance worker")
		for _i in 80:
			view.call("step", 0.5)
		check(sim.condition(id_damaged) >= 0.5, "maintenance worker repaired damaged building")
		check(event_view.get_wrench_node(id_damaged) == null, "wrench disappears once repaired")

	view.free()
