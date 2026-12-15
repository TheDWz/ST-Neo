extends TestCase
## LotGrid and Footprint: cell coverage, rotation, overlap, release; plus placement on a real map.


static func _area(name: String, mn: Array, mx: Array, t := Vector3.ZERO) -> Dictionary:
	return {"kind": "area", "name": name, "min": mn, "max": mx,
			"world": [1, 0, 0, 0, 1, 0, 0, 0, 1, t.x, t.y, t.z]}


func test_box_to_rect_converts_axes() -> void:
	# File space is Z-up: file (x, y) -> Godot (x, -z).
	var r := Footprint.box_to_rect(_area("footprint", [-1.0, -2.0, 0.0], [1.0, 2.0, 1.0], Vector3(10, 20, 0)))
	check(r.position.is_equal_approx(Vector2(9, -22)) and r.size.is_equal_approx(Vector2(2, 4)), "box -> rect %s" % str(r))


func test_cells_and_overlap() -> void:
	var g := LotGrid.create(Rect2(0, 0, 20, 10))
	check_eq(g.size, Vector2i(20, 10), "grid size")
	# A 2.9 x 1.9 box at (0.05, 0.05) covers 3 x 2 cells.
	var cells := g.cells_under([Rect2(0.05, 0.05, 2.9, 1.9)])
	check_eq(cells.size(), 6, "near-whole box covers whole cells")
	var id := g.take(cells)
	check(id > 0, "take free cells")
	check_eq(g.state(Vector2i(2, 1)), id, "cell held by the new id")
	check(not g.can_take(g.cells_under([Rect2(2.05, 1.05, 2, 2)])), "overlap refused")
	check(not g.can_take(g.cells_under([Rect2(19.05, 0.05, 2, 1)])), "off the lot refused")
	check_eq(g.take(cells), 0, "taking held cells fails")
	check(g.release(id), "release")
	check(g.can_take(cells), "cells free again")
	check(not g.release(id), "second release fails")
	g.block_rect(Rect2(5, 5, 2, 2))
	check_eq(g.state(Vector2i(6, 6)), LotGrid.BLOCKED, "blocked cell")


func test_footprint_rotation_and_placement() -> void:
	var fp := Footprint.new()
	fp.rects.append(Rect2(0.05, 0.05, 3.9, 1.9))  # 4 x 2 m
	check_eq(fp.cell_size(0), Vector2i(4, 2), "size unturned")
	check_eq(fp.cell_size(1), Vector2i(2, 4), "size after a quarter turn")
	var g := LotGrid.create(Rect2(0, 0, 10, 10))
	for rot in 4:
		var xf := fp.placement(g.corner_of(Vector2i(3, 3)), rot)
		var cells := g.cells_under(fp.placed_rects(xf))
		var want := fp.cell_size(rot)
		check_eq(cells.size(), want.x * want.y, "rot %d covers its cells" % rot)
		var lo := Vector2i(99, 99)
		for c in cells:
			lo = lo.min(c)
		check_eq(lo, Vector2i(3, 3), "rot %d starts at the chosen cell" % rot)


func test_imported_placement() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var catalog := BuildingCatalog.load_from(import_dir)
	var art := Footprint.for_def(import_dir, catalog.get_def("Art_Large"))
	check_eq(art.cell_size(0), Vector2i(18, 18), "Art_Large covers 18 x 18 cells")
	var soda := Footprint.for_def(import_dir, catalog.get_def("SodaMachineA"))
	check_eq(soda.cell_size(0).x * soda.cell_size(0).y, 6, "soda machine covers 2 x 3 cells")
	check_eq(Footprint.for_def(import_dir, catalog.get_def("Fence1")).cell_size(0), Vector2i(1, 1),
			"a fence panel takes one cell")

	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var g := LotGrid.for_world(world)
	check(g.size.x >= 199 and g.size.y >= 199, "Farmland lot is ~200 m square (%s)" % str(g.size))
	var blocked := 0
	for y in g.size.y:
		for x in g.size.x:
			if g.state(Vector2i(x, y)) == LotGrid.BLOCKED:
				blocked += 1
	check(blocked > 100 and blocked < g.size.x * g.size.y / 4,
			"the map's own school and obstacles block some cells (%d)" % blocked)
	# The school gate (spawn) is on the pre-built school: a soda machine can't go there...
	var gate := g.cell_at(Vector2(world.start_point().x, world.start_point().z))
	var at_gate := g.cells_under(soda.placed_rects(soda.placement(g.corner_of(gate), 0)))
	check(not g.can_take(at_gate), "can't build on the pre-built school")
	# ...but the middle of the lot is open.
	var mid := g.cells_under(art.placed_rects(art.placement(g.corner_of(g.size / 2), 1)))
	check(g.can_take(mid), "Art_Large fits in the middle of the lot")
	world.free()
