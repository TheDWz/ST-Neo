extends TestCase
## Integration test for WorldView build mode: BuildSession lifecycle, HUD, BuildPanel,
## placement ghost, rotation, bulldozing, and insufficient-money checks.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


func test_world_view_build_mode() -> void:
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
	check(session != null, "BuildSession exists after level load")
	if session == null:
		view.free()
		return

	check_eq(session.ledger.money, 8000, "starting money is 8000")
	var money_label := view.get_node("MarginContainer/VBoxContainer/HudBar/MoneyLabel") as Label
	var day_label := view.get_node("MarginContainer/VBoxContainer/HudBar/DayLabel") as Label
	var status_label := view.get_node("MarginContainer/VBoxContainer/TopBar/StatusLabel") as Label
	check_eq(money_label.text, "$8,000", "HUD formats starting money with comma")
	check_eq(day_label.text, "Day 0", "HUD starts on Day 0")

	var build_panel := view.get_node("MarginContainer/VBoxContainer/Content/BuildPanel") as BuildPanel
	var group_select := build_panel.get_node("GroupSelect") as OptionButton
	var item_list := build_panel.get_node("ItemList") as ItemList
	check_eq(group_select.item_count, BuildPanel.groups().size(), "all 13 catalog groups listed")
	check_eq(group_select.get_item_text(0), "Academic", "academic group comes first")
	check(item_list.item_count > 0, "academic group populates item list")

	var world: World = view.call("get_world")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)

	check(bool(view.call("begin_placement", "SodaMachineA")), "begin_placement SodaMachineA")
	view.call("set_ghost_ground_point", mid)
	var ghost := world.get_node_or_null("PlacementGhost") as Node3D
	check(ghost != null, "ghost node added under World")
	if ghost != null:
		var meshes := ghost.find_children("*", "MeshInstance3D", true, false)
		check(not meshes.is_empty(), "ghost has MeshInstance3D children")
		if not meshes.is_empty():
			check((meshes[0] as MeshInstance3D).material_override == null, "a building's ghost is drawn as the building")
	var brackets: SelectionBrackets = view.call("get_selection_brackets")
	check(brackets != null and not brackets.is_red(), "green corner brackets around a placeable ghost")
	check_eq(status_label.text, "", "placeable status is empty")

	view.call("rotate_ghost")
	for _i in 3:
		view.call("rotate_ghost")

	var placed_id: int = int(view.call("confirm_placement", false))
	check(placed_id > 0, "confirm_placement(false) returns placed id > 0")
	check_eq(session.ledger.money, 7200, "money drops to 7200 after soda machine")
	check_eq(money_label.text, "$7,200", "HUD updates money to $7,200")
	check(world.get_node_or_null("PlacementGhost") == null, "ghost is freed after confirm_placement(false)")
	check(view.call("get_selection_brackets") == null, "no brackets once the ghost is gone")
	check(bool(view.call("select_building", placed_id)), "select the soda machine")
	brackets = view.call("get_selection_brackets")
	check(brackets != null and not brackets.is_red(), "green corner brackets around the selected building")
	view.call("clear_building_selection")
	check(view.call("get_selection_brackets") == null, "no brackets without a selection")

	view.call("begin_bulldoze")
	var refund: int = int(view.call("bulldoze_at", mid))
	check(refund >= 380 and refund <= 400, "bulldoze refund in 380..400 (got %d)" % refund)
	check_eq(session.ledger.money, 7200 + refund, "money rises by bulldoze refund")
	check_eq(status_label.text, "Sold for $%d" % refund, "status shows Sold for $N")

	check(bool(view.call("begin_placement", "Art_Large")), "begin_placement Art_Large")
	view.call("set_ghost_ground_point", mid)
	check_eq(status_label.text, "Not enough money", "unaffordable Art_Large reports money in status")
	var art_ghost := world.get_node_or_null("PlacementGhost") as Node3D
	check(art_ghost != null, "Art_Large ghost exists")
	brackets = view.call("get_selection_brackets")
	check(brackets != null and brackets.is_red(), "red corner brackets around an unaffordable ghost")
	# Seen from afar the GPU draws the smaller mip levels: those must be red too, not the green art's.
	var red := (brackets.get_child(0) as MeshInstance3D).material_override as BaseMaterial3D
	var img := red.albedo_texture.get_image()
	if img.has_mipmaps():
		var level := img.get_mipmap_count() - 2
		var w := maxi(img.get_width() >> level, 1)
		var h := maxi(img.get_height() >> level, 1)
		var mip := Image.create_from_data(w, h, false, img.get_format(),
				img.get_data().slice(img.get_mipmap_offset(level), img.get_mipmap_offset(level + 1)))
		var r := 0.0
		var g := 0.0
		for y in h:
			for x in w:
				r += mip.get_pixel(x, y).r
				g += mip.get_pixel(x, y).g
		check(r > g, "a far-off red bracket is still red (mip %d: red %.2f, green %.2f)" % [level, r, g])
	check_eq(int(view.call("confirm_placement", false)), 0, "confirm_placement refuses unaffordable building")

	var speed_2x := view.get_node("MarginContainer/VBoxContainer/HudBar/Speed2xButton") as Button
	speed_2x.pressed.emit()
	check_eq(session.clock.speed, 2, "2x button sets clock.speed to 2")
	var speed_pause := view.get_node("MarginContainer/VBoxContainer/HudBar/SpeedPauseButton") as Button
	speed_pause.pressed.emit()
	check_eq(session.clock.speed, 0, "Pause button sets clock.speed to 0")

	view.call("cancel_placement")
	check(world.get_node_or_null("PlacementGhost") == null, "cancel_placement frees ghost")

	view.free()
