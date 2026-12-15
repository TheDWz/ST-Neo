# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The imported Objects, Landscape, Paths and Create Havoc menus drive the existing tools.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_objects_menu_places_a_decoration() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_objectsmenu", true, false) as UiScreen
	check(hud != null and menu != null, "imported objects menu and HUD are available")
	if hud == null or menu == null:
		view.free()
		return

	hud.widget("ObjectsButton").pressed.emit()
	check(menu.visible and menu.widget("fences").visible and menu.widget("editSigns").visible, "Objects opens its column")
	check(not menu.widget("trees").visible, "the landscape column stays closed")
	check(hud.widget("ObjectsButton").selected, "the HUD button shows the open menu")
	check(not menu.widget("Fountain_one").visible, "icons stay hidden until a group opens")
	menu.widget("fountains").pressed.emit()
	check(menu.widget("Fountain_one").visible and menu.widget("Fountain_Four").visible, "Fountains opens its row")
	check(not menu.widget("FenceA").visible, "other rows stay closed")
	check_eq(menu.widget("Fountain_one").popup_text, "$500.00", "the item tooltip is its price")
	menu.widget("Fountain_one").pressed.emit()
	var world: World = view.call("get_world")
	check(world.get_node_or_null("PlacementGhost") != null, "choosing an object starts placement")
	check(not menu.visible, "the menu closes for placement")
	view.free()


func test_landscape_menu_places_a_tree() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_objectsmenu", true, false) as UiScreen
	if hud == null or menu == null:
		check(false, "imported objects menu and HUD are available")
		view.free()
		return

	hud.widget("LandscapeButton").pressed.emit()
	check(menu.widget("trees").visible and menu.widget("bushes").visible, "Landscape opens its column")
	check(not menu.widget("fences").visible, "the objects column stays closed")
	menu.widget("trees").pressed.emit()
	var oak := menu.widget("OakGreenMed")
	check(oak.visible and menu.widget("PalmMedium").visible, "Trees opens one icon per family")
	check(not menu.widget("OakGreenLrg").visible, "variants stay in their dropdown")
	oak.mouse_entered.emit()
	var huge := menu.widget("OakGreenLrg")
	check(huge.visible and menu.widget("OakGreenLrg", 1).visible, "hover opens the family's five sizes")
	check_eq(huge.canvas_origin + huge.canvas_offset, Vector2(146, 91), "the dropdown hangs under its row icon")
	check_eq(huge.popup_text, "Huge Green Oak", "dropdown tooltips name the tree")
	huge.pressed.emit()
	var world: World = view.call("get_world")
	check(world.get_node_or_null("PlacementGhost") != null, "choosing a tree starts placement")
	view.free()


func test_paths_menu_paints_and_clears() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_pathsmenu", true, false) as UiScreen
	if hud == null or menu == null:
		check(false, "imported paths menu and HUD are available")
		view.free()
		return

	hud.widget("PathsButton").pressed.emit()
	check(menu.visible and menu.widget("paths").visible and menu.widget("dozer").visible, "Paths opens its column")
	check(not menu.widget("PathBackground").visible, "the palette waits for a tool")
	menu.widget("paths").pressed.emit()
	check(menu.widget("PathBackground").visible and menu.widget("Path1", 15).visible, "Paths shows 16 swatches")
	check_eq(menu.text_label("paths_title").text, "Paths, $5 each", "the palette title shows the cost as money")
	menu.widget("Path1", 5).pressed.emit()
	var session: BuildSession = view.call("get_build_session")
	var cell := _free_cell(session)
	var world: World = view.call("get_world")
	var at := session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	var money := session.ledger.money
	check(bool(view.call("paint_at", Vector3(at.x, world.start_point().y, at.y))), "a swatch starts path painting")
	check_eq(session.ground.tile_at(cell), {"kind": GroundTiles.PATH, "style": 5}, "the chosen path style is painted")
	check(session.ledger.money < money, "painting is paid for")

	menu.widget("mode_line").pressed.emit()
	var painter := view.get("painter") as GroundPainter
	check_eq(painter.mode, "line", "Line Snap picks the line mode")
	check(menu.widget("mode_line").selected and not menu.widget("mode_brush").selected, "and is marked as picked")
	menu.widget("mode_brush").pressed.emit()
	check_eq(painter.mode, "brush", "Free Brush goes back to the brush")

	menu.widget("terrain").pressed.emit()
	check(menu.widget("LawnBackground").visible and not menu.widget("Path1", 8).visible, "Terrain shows the lawns")
	check(menu.widget("Path1", 1).disabled and not menu.widget("Path1", 0).disabled, "only paintable lawns are enabled")
	menu.widget("dozer").pressed.emit()
	check(bool(view.call("paint_at", Vector3(at.x, world.start_point().y, at.y))), "Clear Area erases")
	check(session.ground.tile_at(cell).is_empty(), "the path is cleared")
	view.free()


func test_havoc_menu_tornado() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var menu := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	var havoc := view.find_child("ingameui_havokmenu", true, false) as UiScreen
	if hud == null or menu == null or havoc == null:
		check(false, "imported hire and havoc menus are available")
		view.free()
		return

	hud.widget("HireStaffButton").pressed.emit()
	menu.widget("Havok_Button").pressed.emit()
	check(havoc.visible and havoc.widget("tornado").visible, "Create Havoc opens the slide-out")
	havoc.widget("tornado").pressed.emit()
	var sim: SchoolSim = view.call("get_school_sim")
	check_eq(sim.events.kind, "tornado", "the slide-out's tornado starts a tornado")
	view.free()


static func _free_cell(session: BuildSession) -> Vector2i:
	var mid := session.grid.size / 2
	for r in maxi(session.grid.size.x, session.grid.size.y) / 2:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var cell := mid + Vector2i(dx, dy)
				if session.check_paint(cell, GroundTiles.PATH, 5).is_empty():
					return cell
	return mid


func _load_world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	var loaded := bool(view.call("select_level", "Farmland"))
	check(loaded, "load Farmland")
	if not loaded:
		view.free()
		return null
	return view
