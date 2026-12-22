extends TestCase
## Tests for GroundsKeeping simulation (path wear, decoration decay, janitor & landscaper upkeep,
## office slots, advice) and visuals (trash decals, dirty/filthy trees, worker animations).

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


static func _place_near(session: BuildSession, def: BuildingDef, start_cell: Vector2i) -> int:
	if def == null:
		return 0
	for r in range(0, 28, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := start_cell + Vector2i(dx, dy)
				if session.check(def, c, 0).is_empty():
					return session.place(def, c, 0)
	return 0


static func _paint_strip(session: BuildSession, start_cell: Vector2i, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			if cells.size() >= count:
				return cells
			var c := start_cell + Vector2i(dx, dy)
			if session.check_paint(c, GroundTiles.PATH, 0).is_empty():
				if session.paint(c, GroundTiles.PATH, 0):
					cells.append(c)
	return cells


func test_tiers_trash_levels_and_classification() -> void:
	check_eq(GroundsKeeping.tier_for(1.0), "clean", "1.0 is clean")
	check_eq(GroundsKeeping.tier_for(0.67), "clean", "0.67 is clean")
	check_eq(GroundsKeeping.tier_for(0.66), "dirty", "0.66 is dirty")
	check_eq(GroundsKeeping.tier_for(0.33), "dirty", "0.33 is dirty")
	check_eq(GroundsKeeping.tier_for(0.32), "filthy", "0.32 is filthy")
	check_eq(GroundsKeeping.tier_for(0.0), "filthy", "0.0 is filthy")

	check_eq(GroundsKeeping.trash_level_for(1.0), 0, "clean path has no trash decal")
	check_eq(GroundsKeeping.trash_level_for(0.85), 0, "0.85 threshold has no trash decal")
	check_eq(GroundsKeeping.trash_level_for(0.84), 3, "light wear starts at trash_03")
	check_eq(GroundsKeeping.trash_level_for(0.0), 10, "zero condition reaches trash_010")
	check(GroundsKeeping.trash_level_for(0.45) > GroundsKeeping.trash_level_for(0.75),
			"trash level increases as condition drops")

	var tree := BuildingDef.new()
	tree.is_decoration = true
	tree.group = "decorative/trees"
	var bush := BuildingDef.new()
	bush.is_decoration = true
	bush.group = "decorative/bushes"
	var fountain := BuildingDef.new()
	fountain.is_decoration = true
	fountain.group = "decorative/fountains"
	var classroom := BuildingDef.new()
	classroom.is_decoration = false
	classroom.group = "academic"

	check(GroundsKeeping.is_plant(tree) and not GroundsKeeping.is_janitor_deco(tree), "tree is plant")
	check(GroundsKeeping.is_plant(bush) and not GroundsKeeping.is_janitor_deco(bush), "bush is plant")
	check(GroundsKeeping.is_janitor_deco(fountain) and not GroundsKeeping.is_plant(fountain),
			"fountain is janitor deco")
	check(not GroundsKeeping.is_plant(classroom) and not GroundsKeeping.is_janitor_deco(classroom),
			"classroom is neither plant nor decoration")


func test_wear_rates_replay_oracle_and_no_school_penalty() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return

	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.clock.day0_length = session.clock.day_length  # the wear rates below are per 100-second day
	session.ledger.earn(50000, "test")
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 7)
	sim.events.fire_chance_per_day = 0.0

	var center := session.grid.size / 2
	var math_id := _place_near(session, session.catalog.by_unique_name("MathSmall"), center)
	var tree_id := _place_near(session, session.catalog.get_def("Tree1"), center + Vector2i(14, 0))
	var fountain_id := _place_near(session, session.catalog.get_def("Fountain2"), center + Vector2i(18, 0))
	var statue_id := _place_near(session, session.catalog.get_def("Statue1"), center + Vector2i(22, 6))
	check(math_id > 0 and tree_id > 0 and fountain_id > 0 and statue_id > 0, "placed classroom, tree, fountain and statue")

	var path_cells := _paint_strip(session, center + Vector2i(-14, 0), 40)
	check_eq(path_cells.size(), 40, "painted 40 path tiles")

	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 5
	teacher.strictness = 5
	teacher.fun = 5
	teacher.salary = 400
	check(sim.hire(teacher), "hired teacher")

	# Day 0: no students during Day 0 so path wear stays 0; Day 0 end enrolls 10 students.
	for _t in 99:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check(absf(sim.grounds.mean_path_condition() - 1.0) < 1e-4, "zero-student day causes no path wear")
	session.clock.advance(1.0)
	sim.advance(1.0)
	check_eq(sim.students.size(), 10, "10 students enrolled on Day 1")

	# Decoration decay after Day 0 (100 s): Tree1 Decay=0.0007 (-0.07/day), Fountain2 Decay=0.001 (-0.10/day).
	check(absf(sim.grounds.decoration_condition(tree_id) - 0.93) < 0.005,
			"Tree1 decays 0.07/day (got %.4f)" % sim.grounds.decoration_condition(tree_id))
	check(absf(sim.grounds.decoration_condition(statue_id) - 0.90) < 0.005,
			"Statue1 decays 0.10/day (got %.4f)" % sim.grounds.decoration_condition(statue_id))
	# Fountains and fences never wear, whatever Decay their files give (docs/banners.md).
	check_eq(sim.grounds.decoration_condition(fountain_id), 1.0, "Fountain2 doesn't wear")

	# Day 1 with 10 students: expected path wear = 10 * 55 * 0.002 = 1.10 total condition (~0.0275 mean drop).
	var before_mean := sim.grounds.mean_path_condition()
	for _t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)
	var total_loss := (before_mean - sim.grounds.mean_path_condition()) * float(path_cells.size())
	check(absf(total_loss - 1.10) < 0.12,
			"10 students cause ~1.10 path condition loss/day (got %.3f)" % total_loss)

	# Wear lands where people walk: with one stepped-on tile, a day's wear all falls on it.
	for c in path_cells:
		sim.grounds.set_path_condition(c, 1.0)
	sim.grounds.stepped_on(path_cells[3])
	sim.grounds.stepped_on(Vector2i(-5, -5))  # not a path: ignored
	var wear := 0.0  # 0.11 a day for each student there: one may drop out during it
	for _t in 100:
		session.clock.advance(1.0)
		wear += sim.students.size() * 0.11 / 100.0
		sim.advance(1.0)
	check(absf(sim.grounds.path_condition(path_cells[3]) - maxf(0.0, 1.0 - wear)) < 0.02,
			"the walked tile takes the wear (got %.3f, %.3f worn)" % [sim.grounds.path_condition(path_cells[3]), wear])
	check_eq(sim.grounds.worn_paths().size(), 1, "and no other tile")

	# Verify dirty paths have no effect on facilities() or star_rating() (oracle finding).
	var fac_before := sim.facilities()
	var stars_before := sim.star_rating()
	for c in path_cells:
		sim.grounds.set_path_condition(c, 0.0)
	check_eq(sim.facilities(), fac_before, "dirty paths do not change facilities()")
	check(absf(sim.star_rating() - stars_before) < 1e-6, "dirty paths do not change star_rating()")

	# Verify disable() freezes both paths and decorations.
	sim.grounds.disable()
	sim.grounds.set_path_condition(path_cells[0], 0.8)
	sim.grounds.set_decoration_condition(tree_id, 0.8)
	for _t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)
	check(absf(sim.grounds.path_condition(path_cells[0]) - 0.8) < 1e-6, "disable() freezes path wear")
	check(absf(sim.grounds.decoration_condition(tree_id) - 0.8) < 1e-6, "disable() freezes decoration decay")

	# Verify decorations decay past 0.33 all the way to 0.0 (unlike buildings' 0.33 wear floor).
	sim.grounds.enabled = true
	sim.grounds.set_decoration_condition(statue_id, 0.5)
	for _t in 600:
		sim.grounds.advance(1.0)
	check(sim.grounds.decoration_condition(statue_id) <= 0.001,
			"decoration decays all the way to 0.0 (got %.3f)" % sim.grounds.decoration_condition(statue_id))

	session.free()
	world.free()


func test_janitor_and_landscaper_restoration_rates() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return

	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	session.ledger.earn(50000, "test")
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 11)
	sim.events.fire_chance_per_day = 0.0
	sim.grounds.wear_rate = 0.0  # isolate restoration cadence

	var center := session.grid.size / 2
	var path_cells := _paint_strip(session, center, 20)
	check_eq(path_cells.size(), 20, "painted 20 path tiles")
	for c in path_cells:
		sim.grounds.set_path_condition(c, 0.2)

	var tree_ids: Array[int] = []
	for i in 8:
		var tid := _place_near(session, session.catalog.get_def("Tree1"), center + Vector2i(14 + i * 3, 0))
		check(tid > 0, "placed tree %d" % i)
		tree_ids.append(tid)
		sim.grounds.set_decoration_condition(tid, 0.2)

	var fountain_id := _place_near(session, session.catalog.get_def("Fountain2"), center + Vector2i(14, 10))
	check(fountain_id > 0, "placed fountain")
	sim.grounds.set_decoration_condition(fountain_id, 0.1)

	# Office slots gate hiring for Janitor and Landscaper.
	var janitor := sim.candidates("Janitor", 1)[0]
	var landscaper := sim.candidates("Landscaper", 1)[0]
	check(not sim.hire(janitor), "cannot hire Janitor without Janitors Office")
	check(not sim.hire(landscaper), "cannot hire Landscaper without Landscaping Office")

	check(_place_near(session, session.catalog.by_unique_name("JantitorSmall"), center + Vector2i(-14, -10)) > 0,
			"placed Small Janitors Office")
	check(_place_near(session, session.catalog.by_unique_name("Landscaping"), center + Vector2i(14, -10)) > 0,
			"placed Landscaping Office")
	check(sim.hire(janitor), "hired Janitor with office slot")
	check(sim.hire(landscaper), "hired Landscaper with office slot")

	# Advance 1 full day (100 s): at 15 s per restoration, each worker completes 6 restorations/day.
	for _t in 100:
		session.clock.advance(1.0)
		sim.advance(1.0)

	var cleaned_paths := 0
	for c in path_cells:
		# Placing the offices may have cleared some of the strip (a building over path clears it).
		if String(session.ground.tile_at(c).get("kind", "")) == GroundTiles.PATH and sim.grounds.path_condition(c) >= 0.999:
			cleaned_paths += 1
	var cleaned_janitor_total := cleaned_paths + (1 if sim.grounds.decoration_condition(fountain_id) >= 0.999 else 0)
	check(cleaned_janitor_total >= 6 and cleaned_janitor_total <= 7,
			"one janitor restores ~6.67 items/day (got %d: %d paths + fountain)" % [cleaned_janitor_total, cleaned_paths])
	check(sim.grounds.decoration_condition(fountain_id) >= 0.999,
			"janitor restored dirtiest bucket-17 fountain")

	var cleaned_trees := 0
	for tid in tree_ids:
		if sim.grounds.decoration_condition(tid) >= 0.999:
			cleaned_trees += 1
	check(cleaned_trees >= 6 and cleaned_trees <= 7,
			"one landscaper restores ~6.67 trees/day (got %d)" % cleaned_trees)

	session.free()
	world.free()


func test_world_view_worn_visuals_and_worker_animations() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return
	var view: Control = packed.instantiate()
	view.call("set_import_dir", import_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")

	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var crowd: Crowd = view.call("get_crowd")
	var gview: GroundsView = view.call("get_grounds_view")
	var eview: EventView = view.call("get_event_view")
	check(gview != null, "GroundsView exists under World")
	if gview == null or session == null or sim == null or crowd == null:
		view.free()
		return

	session.ledger.earn(50000, "test")
	sim.events.fire_chance_per_day = 0.0
	sim.grounds.wear_rate = 0.0

	var center := session.grid.size / 2
	check(_place_near(session, session.catalog.by_unique_name("JantitorSmall"), center + Vector2i(-12, -10)) > 0,
			"placed JantitorSmall")
	check(_place_near(session, session.catalog.by_unique_name("Landscaping"), center + Vector2i(12, -10)) > 0,
			"placed Landscaping")
	var oak_id := _place_near(session, session.catalog.get_def("Tree1"), center + Vector2i(6, 0))
	var bush_id := _place_near(session, session.catalog.get_def("Bush1"), center + Vector2i(10, 0))
	check(oak_id > 0 and bush_id > 0, "placed Oak tree and Flower Bush")

	var path_cells := _paint_strip(session, center, 6)
	check_eq(path_cells.size(), 6, "painted 6 path tiles")
	for c in path_cells:
		sim.grounds.set_path_condition(c, 0.1)
	sim.grounds.set_decoration_condition(oak_id, 0.1)
	sim.grounds.set_decoration_condition(bush_id, 0.1)
	session.ground.flush()
	eview.sync_wrenches()

	check_eq(session.ground.trash_decal_count(), 6, "dirty path tiles show trash decals")
	check_eq(gview.decoration_tier(oak_id), "filthy", "worn oak switches to filthy tier")
	check_eq(gview.decoration_tier(bush_id), "filthy", "worn bush switches to filthy tier")
	check(gview.leaf_emitter_count(oak_id) > 0, "filthy oak spawns LeafsFallingFilthy emitters")
	check(eview.get_wrench_node(oak_id) == null, "worn decoration does not get repair wrench")

	# Hire a Janitor and Landscaper right beside the targets so they reach and animate promptly.
	var j_xz := session.grid.centre_of(path_cells[0])
	crowd.set_next_hire_position(j_xz)
	var janitor := sim.candidates("Janitor", 1)[0]
	check(sim.hire(janitor), "hire janitor")

	var oak_node := session.node_of(oak_id)
	crowd.set_next_hire_position(Vector2(oak_node.position.x - 1.5, oak_node.position.z))
	var landscaper := sim.candidates("Landscaper", 1)[0]
	check(sim.hire(landscaper), "hire landscaper")

	session.clock.speed = 1
	var jview := crowd.view_of(janitor)
	var lview := crowd.view_of(landscaper)
	check(jview != null and lview != null, "worker PersonViews spawned")

	var saw_sweep := false
	var saw_spray := false
	for _i in 40:
		view.call("step", 0.5)
		if jview != null and jview.state == PersonView.State.USING_ERRAND \
				and jview.current_clip().to_lower() == "sweep":
			saw_sweep = true
		if lview != null and lview.state == PersonView.State.USING_ERRAND \
				and lview.current_clip().to_lower().begins_with("spray"):
			saw_spray = true
		if saw_sweep and saw_spray:
			break
	check(saw_sweep, "janitor reaches dirty path and plays Sweep clip")
	check(saw_spray, "landscaper reaches filthy tree and plays Spray clip")

	# Advance until all 6 paths and both plants are restored.
	for _i in 220:
		view.call("step", 0.5)
	session.ground.flush()
	check_eq(session.ground.trash_decal_count(), 0, "all trash decals cleared once paths are swept")
	check_eq(gview.decoration_tier(oak_id), "clean", "restored oak returns to clean tier")
	check_eq(gview.decoration_tier(bush_id), "clean", "restored bush returns to clean tier")
	check_eq(gview.leaf_emitter_count(oak_id), 0, "clean oak removes filthy leaf emitters")

	view.free()
