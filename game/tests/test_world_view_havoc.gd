extends TestCase
## Integration test for the M5.5 Create Havoc HUD menu and disaster ticker in the WorldView.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


func test_create_havoc_menu_and_ticker() -> void:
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
	check(session != null and sim != null, "BuildSession and SchoolSim exist after level load")
	if session == null or sim == null:
		view.free()
		return

	var status_label := view.get_node("MarginContainer/VBoxContainer/TopBar/StatusLabel") as Label
	var havoc_button := view.get_node("MarginContainer/VBoxContainer/HudBar/HavocButton") as Button
	var havoc_menu := view.get_node("MarginContainer/VBoxContainer/HudBar/HavocMenu") as PopupMenu
	check(havoc_button != null and havoc_button.text == "Havoc", "HUD has a Havoc button")
	check(havoc_menu != null, "Havoc popup menu exists")
	if havoc_menu == null:
		view.free()
		return
	check_eq(havoc_menu.item_count, 3, "menu lists three disasters")
	if havoc_menu.item_count == 3:
		check_eq(havoc_menu.get_item_text(0), "Create Tornado", "first item is Create Tornado")
		check_eq(havoc_menu.get_item_text(1), "Create Earthquake", "second item is Create Earthquake")
		check_eq(havoc_menu.get_item_text(2), "Create Hurricane", "third item is Create Hurricane")
		check(not havoc_menu.is_item_disabled(0), "items enabled with no disaster under way")

	check(bool(view.call("create_havoc", "earthquake")), "create_havoc(earthquake) starts it")
	check_eq(sim.events.kind, "earthquake", "events.kind is earthquake")
	check_eq(status_label.text, "EARTHQUAKE!!!", "ticker reads EARTHQUAKE!!!")
	for i in havoc_menu.item_count:
		check(havoc_menu.is_item_disabled(i), "menu item %d disabled while under way" % i)

	check(not bool(view.call("create_havoc", "tornado")), "second create_havoc refused while under way")
	check_eq(sim.events.kind, "earthquake", "still the earthquake after the refusal")

	# The clock only runs once something is built, so start it before stepping.
	session.clock.start()
	for _i in 50:
		view.call("step", 0.5)

	check_eq(sim.events.kind, "", "earthquake ended after 25 game seconds")
	check_eq(status_label.text, "", "ticker cleared when the disaster ends")
	check(not havoc_menu.is_item_disabled(0), "menu items re-enabled after the disaster")

	view.free()
