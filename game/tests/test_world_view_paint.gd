extends TestCase
## Integration test for WorldView ground painting: BuildPanel Grounds tools and path-style picker,
## begin_paint/paint_at/end_paint, costs, erasing, refusal status, line walk, and mode handoff.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"
const _WORLD_VIEW_SCRIPT_PATH := "res://scenes/world/world_view.gd"


func test_line_cells_walk_has_no_holes() -> void:
	var script: GDScript = load(_WORLD_VIEW_SCRIPT_PATH)
	check(script != null, "world_view.gd loads")
	if script == null:
		return
	var cases: Array[Array] = [
		[Vector2i(4, 4), Vector2i(4, 4)],
		[Vector2i(0, 0), Vector2i(5, 0)],
		[Vector2i(2, 6), Vector2i(2, 1)],
		[Vector2i(0, 0), Vector2i(3, 1)],
		[Vector2i(4, 4), Vector2i(1, 0)],
	]
	for pair: Array in cases:
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		var cells: Array[Vector2i] = script.call("_line_cells", a, b)
		check(not cells.is_empty(), "line walk non-empty for %s -> %s" % [a, b])
		check_eq(cells[0], a, "line walk starts at %s" % a)
		check_eq(cells[cells.size() - 1], b, "line walk ends at %s" % b)
		check_eq(cells.size(), absi(b.x - a.x) + absi(b.y - a.y) + 1, "4-connected step count")
		for i in range(1, cells.size()):
			var step := cells[i] - cells[i - 1]
			check_eq(absi(step.x) + absi(step.y), 1, "step %d is 4-adjacent" % i)


func test_world_view_paint_mode() -> void:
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
	check(session != null, "BuildSession exists after level load")
	if session == null:
		view.free()
		return

	var money_label := view.get_node("MarginContainer/VBoxContainer/HudBar/MoneyLabel") as Label
	var status_label := view.get_node("MarginContainer/VBoxContainer/TopBar/StatusLabel") as Label
	var build_panel := view.get_node("MarginContainer/VBoxContainer/Content/BuildPanel") as BuildPanel
	var group_select := build_panel.get_node("GroupSelect") as OptionButton
	var item_list := build_panel.get_node("ItemList") as ItemList
	var style_list := build_panel.get_node("PathStyleList") as ItemList

	check_eq(group_select.get_item_text(group_select.item_count - 1), "Grounds",
			"Grounds is the last entry in GroupSelect")
	check(build_panel.select_group("grounds"), "select Grounds group")
	check_eq(item_list.item_count, 4, "Grounds lists 4 tools")
	check_eq(item_list.get_item_text(0), "Path - $%d" % session.rules.path_cost, "Path tool label")
	check_eq(item_list.get_item_text(1), "Grass - $%d" % session.rules.grass_cost, "Grass tool label")
	check_eq(item_list.get_item_text(2), "Flowers - $%d" % session.rules.flower_cost, "Flowers tool label")
	check_eq(item_list.get_item_text(3), "Erase", "Erase tool label")
	check(not style_list.visible, "path-style picker hidden until Path is chosen")

	item_list.select(0)
	item_list.item_selected.emit(0)
	check(style_list.visible, "path-style picker shown when Path is chosen")
	check_eq(style_list.item_count, 16, "path-style picker has 16 styles")
	check_eq(style_list.get_item_text(0), "Style 0", "first path style text")
	check_eq(style_list.get_item_text(15), "Style 15", "last path style text")
	check(style_list.get_item_icon(0) != null, "path style 0 has texture icon")
	check(style_list.is_selected(0), "default path style is 0")

	item_list.select(1)
	item_list.item_selected.emit(1)
	check(not style_list.visible, "path-style picker hidden when Grass is chosen")

	var world: World = view.call("get_world")
	var y := world.start_point().y
	var c := session.grid.size / 2
	var p0 := _ground_point(session.grid, c, y)
	var p1 := _ground_point(session.grid, c + Vector2i(1, 0), y)
	var p2 := _ground_point(session.grid, c + Vector2i(2, 0), y)
	var p3 := _ground_point(session.grid, c + Vector2i(0, 1), y)
	var p4 := _ground_point(session.grid, c + Vector2i(1, 1), y)

	view.call("begin_paint", GroundTiles.PATH, 3)
	check(bool(view.call("paint_at", p0)), "paint path tile 1")
	check(bool(view.call("paint_at", p1)), "paint path tile 2")
	check(bool(view.call("paint_at", p2)), "paint path tile 3")
	check_eq(session.ledger.money, 8000 - 15, "money drops by 3 x $5")
	check_eq(money_label.text, "$7,985", "HUD money updates to $7,985")
	check_eq(session.ground.count(), 3, "3 path tiles painted")
	check_eq(session.ground.tile_at(c), {"kind": GroundTiles.PATH, "style": 3}, "tile 1 reports path style 3")
	check_eq(session.ground.tile_at(c + Vector2i(1, 0)), {"kind": GroundTiles.PATH, "style": 3},
			"tile 2 reports path style 3")
	check_eq(session.ground.tile_at(c + Vector2i(2, 0)), {"kind": GroundTiles.PATH, "style": 3},
			"tile 3 reports path style 3")

	view.call("begin_paint", GroundTiles.FLOWERS)
	check(bool(view.call("paint_at", p3)), "paint flowers on 4th cell")
	check_eq(session.ledger.money, 8000 - 25, "flowers cost $10")
	check_eq(session.ground.count(), 4, "4 tiles painted")
	check_eq(session.ground.tile_at(c + Vector2i(0, 1)), {"kind": GroundTiles.FLOWERS, "style": 0},
			"tile 4 reports flowers")

	view.call("begin_paint", "erase")
	check(bool(view.call("paint_at", p0)), "erase first path tile")
	check_eq(session.ground.count(), 3, "count drops to 3 after erase")
	check_eq(session.ledger.money, 8000 - 25, "erasing leaves money unchanged")
	check(session.ground.tile_at(c).is_empty(), "erased cell has no tile")

	view.call("begin_paint", GroundTiles.GRASS)
	var off_grid := _ground_point(session.grid, Vector2i(-5, -5), y)
	check(not bool(view.call("paint_at", off_grid)), "painting off-grid is refused")
	check_eq(status_label.text, "Can't build there", "refused cell sets blocked status")

	check(bool(view.call("begin_placement", "SodaMachineA")), "begin_placement SodaMachineA")
	check(world.get_node_or_null("PlacementGhost") != null, "placement ghost created")
	check(not bool(view.call("paint_at", p4)), "begin_placement ends painting")
	check_eq(session.ground.count(), 3, "ground count unchanged after placement ended painting")
	check_eq(session.ledger.money, 8000 - 25, "money unchanged after placement ended painting")

	view.call("begin_paint", GroundTiles.GRASS)
	check(world.get_node_or_null("PlacementGhost") == null, "begin_paint ends active placement ghost")
	view.call("end_paint")
	check(not bool(view.call("paint_at", p4)), "end_paint stops painting")
	check_eq(status_label.text, "", "end_paint clears status label")

	view.free()


## The Paths menu's mode row: Line Snap paints a straight grid line, Area a filled rectangle and Smart Paths a route
## round what is built; each shows its cells while dragging and paints them on release.
func test_line_area_and_smart_strokes() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = (load(_WORLD_VIEW_SCENE_PATH) as PackedScene).instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var c := session.grid.size / 2
	view.call("begin_paint", GroundTiles.PATH, 2)
	var money := session.ledger.money

	view.call("set_paint_mode", "line")
	view.call("_stroke_begin", c)
	view.call("_stroke_move", c + Vector2i(4, 1))  # mostly along x: snaps to the row
	var preview: Array[Vector2i] = view.call("stroke_preview")
	check_eq(preview.size(), 5, "Line shows five cells along the row")
	check_eq(preview[-1], c + Vector2i(4, 0), "the line snaps to the anchor's row")
	check_eq(session.ground.preview_count(), 5, "the ground shows the preview")
	check_eq(session.ground.count(), 0, "nothing is painted while dragging")
	view.call("_stroke_end")
	check_eq(session.ground.count(), 5, "release paints the line")
	check_eq(session.ground.preview_count(), 0, "and the preview goes")
	check_eq(session.ledger.money, money - 5 * session.rules.path_cost, "the line is paid per tile")

	view.call("set_paint_mode", "box")
	var corner := c + Vector2i(0, 2)
	view.call("_stroke_begin", corner)
	view.call("_stroke_move", corner + Vector2i(2, 1))
	view.call("_stroke_end")
	for y in 2:
		for x in 3:
			check_eq(session.ground.tile_at(corner + Vector2i(x, y)).get("kind", ""), GroundTiles.PATH,
					"Area fills %d,%d" % [x, y])
	check_eq(session.ground.count(), 11, "Area painted a 3x2 rectangle")

	# A wall of blocked cells between the ends: the smart route goes round it.
	var a := c + Vector2i(0, 8)
	var b := a + Vector2i(6, 0)
	session.grid.block_rect(Rect2(session.grid.corner_of(a + Vector2i(3, -3)), Vector2(1, 7)))
	view.call("set_paint_mode", "smart")
	view.call("_stroke_begin", a)
	view.call("_stroke_move", b)
	var route: Array[Vector2i] = view.call("stroke_preview")
	check_eq(route[0], a, "the route starts at the press")
	check_eq(route[-1], b, "and ends under the pointer")
	check(route.size() > 7, "it is longer than the straight line: it goes round the wall")
	var ok := true
	for i in route.size():
		ok = ok and session.grid.state(route[i]) == LotGrid.FREE
		if i > 0:
			ok = ok and absi(route[i].x - route[i - 1].x) + absi(route[i].y - route[i - 1].y) == 1
	check(ok, "every step is a free, 4-adjacent cell")
	view.call("_stroke_end")
	check_eq(session.ground.tile_at(b).get("kind", ""), GroundTiles.PATH, "release paints the route")

	view.call("set_paint_mode", "nonsense")
	check_eq(String(view.get("paint_mode")), "brush", "an unknown mode is the brush")
	view.free()


static func _ground_point(grid: LotGrid, cell: Vector2i, y: float) -> Vector3:
	var p2 := grid.corner_of(cell) + Vector2(0.5, 0.5)
	return Vector3(p2.x, y, p2.y)
