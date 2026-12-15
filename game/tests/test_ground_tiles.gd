extends TestCase
## GroundTiles: the path piece rules for all 16 neighbour combinations, tile bookkeeping on a bare
## grid, and painting on Farmland through BuildSession (costs as measured in the original).


func test_path_piece_covers_all_neighbour_combinations() -> void:
	for mask in 16:
		var n := (mask & 1) != 0
		var e := (mask & 2) != 0
		var s := (mask & 4) != 0
		var w := (mask & 8) != 0
		var want := {}
		var neighbours := int(n) + int(e) + int(s) + int(w)
		if neighbours == 0:
			want = {"piece": "solo", "rot": 0}
		elif neighbours == 1:
			# The end piece is open at the image top, which the base quad puts at -z.
			want = {"piece": "end", "rot": 0 if n else (3 if e else (2 if s else 1))}
		elif neighbours == 2 and not ((n and s) or (e and w)):
			# The corner is open at the image top (-z) and left (-x); turns move that pair
			# (n, w) -> (w, s) -> (s, e) -> (e, n).
			var rot := 0
			if s and w:
				rot = 1
			elif s and e:
				rot = 2
			elif n and e:
				rot = 3
			want = {"piece": "corner", "rot": rot}
		else:
			want = {"piece": "full", "rot": 0}
		check_eq(GroundTiles.path_piece(n, e, s, w), want,
				"neighbours n=%s e=%s s=%s w=%s" % [n, e, s, w])
	# A few by hand, so the table above is not just the implementation restated.
	check_eq(GroundTiles.path_piece(true, false, false, false), {"piece": "end", "rot": 0}, "north end")
	check_eq(GroundTiles.path_piece(false, true, false, false), {"piece": "end", "rot": 3}, "east end")
	check_eq(GroundTiles.path_piece(false, false, false, true), {"piece": "end", "rot": 1}, "west end")
	check_eq(GroundTiles.path_piece(true, false, false, true), {"piece": "corner", "rot": 0}, "north-west corner")
	check_eq(GroundTiles.path_piece(true, true, false, false), {"piece": "corner", "rot": 3}, "north-east corner")
	check_eq(GroundTiles.path_piece(false, true, true, false), {"piece": "corner", "rot": 2}, "south-east corner")
	check_eq(GroundTiles.path_piece(true, false, true, false), {"piece": "full", "rot": 0}, "north-south is full")
	check_eq(GroundTiles.path_piece(true, true, true, true), {"piece": "full", "rot": 0}, "all four is full")


func test_path_piece_art_is_open_where_path_piece_assumes() -> void:
	# The pieces' rounded (transparent) corners, as path_piece() turns them: the end is round at the image bottom,
	# the corner at the bottom right only. A corner drawn a quarter turn off showed a bump at every turn.
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	for style in [0, 3, 8]:
		var dir := import_dir.path_join("textures/pathtextures")
		var corner := Image.load_from_file(dir.path_join("walkway_%02d_corner.png" % style))
		var end := Image.load_from_file(dir.path_join("walkway_%02d_end.png" % style))
		var w := corner.get_width() - 2
		var h := corner.get_height() - 2
		var round_at := func(img: Image) -> Array:
			return [img.get_pixel(1, 1).a < 0.5, img.get_pixel(w, 1).a < 0.5, img.get_pixel(1, h).a < 0.5,
					img.get_pixel(w, h).a < 0.5]
		check_eq(round_at.call(corner), [false, false, false, true], "walkway %d: the corner is round bottom right" % style)
		check_eq(round_at.call(end), [false, false, true, true], "walkway %d: the end is round at the bottom" % style)


func test_tiles_on_a_bare_grid() -> void:
	# No import directory: rendering must cope with missing textures.
	var grid := LotGrid.create(Rect2(0, 0, 10, 10))
	var tiles := GroundTiles.new()
	tiles.setup("", grid, 2.0)
	check_eq(tiles.count(), 0, "starts empty")
	check(tiles.tile_at(Vector2i(3, 3)).is_empty(), "no tile yet")
	check(tiles.set_tile(Vector2i(3, 3), GroundTiles.PATH, 2), "paint a path")
	check(tiles.set_tile(Vector2i(4, 3), GroundTiles.PATH, 2), "paint a neighbour")
	check_eq(tiles.count(), 2, "two tiles")
	check_eq(tiles.tile_at(Vector2i(3, 3)), {"kind": GroundTiles.PATH, "style": 2}, "tile kind and style")
	check_eq(grid.state(Vector2i(3, 3)), LotGrid.FREE, "painting does not take the grid cell")
	check(tiles.set_tile(Vector2i(4, 3), GroundTiles.GRASS), "grass replaces a path")
	check_eq(tiles.tile_at(Vector2i(4, 3)), {"kind": GroundTiles.GRASS, "style": 0}, "grass has no style")
	check(not tiles.set_tile(Vector2i(-1, 0), GroundTiles.GRASS), "off-grid refused")
	check(not tiles.set_tile(Vector2i(0, 0), GroundTiles.PATH, 16), "unknown path style refused")
	check(not tiles.set_tile(Vector2i(0, 0), "road"), "unknown kind refused")
	grid.block_rect(Rect2(5, 5, 1, 1))
	check(not tiles.set_tile(Vector2i(5, 5), GroundTiles.FLOWERS), "blocked cell refused")
	check(tiles.clear_tile(Vector2i(3, 3)), "clear a tile")
	check(not tiles.clear_tile(Vector2i(3, 3)), "already clear")
	check_eq(tiles.count(), 1, "one tile left")
	tiles.free()


func test_painting_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	check_eq(session.ledger.money, 8000, "Instant Action starts at $8,000")

	var c := session.grid.size / 2
	check(session.paint(c, GroundTiles.PATH, 3), "paint a path")
	check(session.paint(c + Vector2i(1, 0), GroundTiles.PATH, 3), "paint a second path")
	check(session.paint(c + Vector2i(2, 0), GroundTiles.PATH, 3), "paint a third path")
	check_eq(session.ledger.money, 7985, "$8,000 - 3 x $5")
	check_eq(session.grid.state(c), LotGrid.FREE, "paths leave the grid cell free")
	check(session.paint(c, GroundTiles.PATH, 3), "the same path again is allowed")
	check_eq(session.ledger.money, 7985, "painting the same tile costs nothing")
	check_eq(session.ground.count(), 3, "still three path tiles")

	check(session.paint(c + Vector2i(0, 1), GroundTiles.FLOWERS), "paint flowers")
	check_eq(session.ledger.money, 7975, "flowers cost $10")
	check_eq(session.ground.count(), 4, "three paths and one flower tile")
	session.ground.flush()
	check(session.ground.get_child_count() > 0, "the tiles are rendered from the imported textures")

	var soda := session.catalog.get_def("SodaMachineA")
	check_eq(session.check(soda, c, 0), "", "a building can go over a path")

	check(session.unpaint(c), "unpaint one path")
	check_eq(session.ground.count(), 3, "two paths and the flowers remain")
	check_eq(session.ledger.money, 7975, "unpainting refunds nothing")
	check(session.unpaint(c + Vector2i(1, 0)), "unpaint the second path")
	check(session.unpaint(c + Vector2i(2, 0)), "unpaint the third path")
	check_eq(session.ground.count(), 1, "only the flowers remain")
	check(not session.unpaint(c), "nothing left to unpaint")
	check(session.paint(c, GroundTiles.PATH, 3), "paint the path again")
	var soda_id := session.place(soda, c, 0)
	check(soda_id > 0, "the soda machine goes over the path")
	for cell: Vector2i in session.plan(soda, c, 0)["cells"]:
		check(String(session.ground.tile_at(cell).get("kind", "")) != GroundTiles.PATH, "no painted path under it")
	check_eq(session.ground.count(), 1, "placing cleared the path; the flowers stay")
	var tree := session.catalog.get_def("Tree1")
	var free := c + Vector2i(0, 6)
	check(session.paint(free, GroundTiles.PATH, 3), "paint a path for a tree")
	check(session.place(tree, free, 0) > 0, "a tree goes on the path")
	check_eq(String(session.ground.tile_at(free).get("kind", "")), GroundTiles.PATH, "and the path stays under it")

	session.free()
	check(world.get_children().filter(func(c: Node) -> bool: return c is GroundTiles).is_empty()
			and world.get_node_or_null("Placed") == null,
			"freeing the session takes its tiles and buildings with it")
	world.free()
