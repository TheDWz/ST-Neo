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
	check_eq(view.call("get_ticker_text"), "EARTHQUAKE!!!", "ticker reads EARTHQUAKE!!!")
	for i in havoc_menu.item_count:
		check(havoc_menu.is_item_disabled(i), "menu item %d disabled while under way" % i)

	check(not bool(view.call("create_havoc", "tornado")), "second create_havoc refused while under way")
	check_eq(sim.events.kind, "earthquake", "still the earthquake after the refusal")

	# The clock only runs once something is built, so start it before stepping.
	session.clock.start()
	for _i in 50:
		view.call("step", 0.5)

	check_eq(sim.events.kind, "", "earthquake ended after 25 game seconds")
	check(view.call("get_ticker_text") != "EARTHQUAKE!!!", "the disaster banner is gone after its 10 s")
	check(not havoc_menu.is_item_disabled(0), "menu items re-enabled after the disaster")

	view.free()


# docs/audio.md 2.3-2.4 through the Music autoload: day fades from day 1 on, and the emergency theme while a disaster
# or a fire lasts. Only the director's state is checked; the test's frames don't play it.
func test_day_fades_and_the_emergency_theme() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = (load(_WORLD_VIEW_SCENE_PATH) as PackedScene).instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	if session == null or sim == null:
		view.free()
		return
	Music.stop_everything()
	Music.reset_duck_fade()  # an earlier test may have left the music faded
	Music.mode = MusicDirector.Mode.MENU
	Music.map_music("farm")  # the shell's call once the world is loaded
	session.clock.start()
	var steps := func(seconds: float) -> void:
		for _i in roundi(seconds * 2.0):
			view.call("step", 0.5)
	steps.call(5.0)
	check(not Music.faded, "day 0 has no day fades")
	while session.clock.day == 0 and session.clock.total_seconds < 200.0:  # Day 0 lasts the bus trip (THE-131)
		view.call("step", 0.5)
	steps.call(0.5)  # day 1, 0.5 s in
	check_eq(session.clock.day, 1, "day 1")
	check(Music.faded, "the Day 0 -> 1 change fades the music out")
	steps.call(19.0)
	check(Music.faded, "silent for the first 20 s of day 1")
	steps.call(1.0)
	check(not Music.faded, "back 20 s into day 1")
	steps.call(29.0)
	check(not Music.faded, "for 30 s")
	steps.call(1.0)
	check(Music.faded, "then out 50 s into day 1")
	steps.call(50.0)  # day 2, 0.5 s in
	check_eq(session.clock.day, 2, "day 2")
	check(not Music.faded, "from day 2 the music fades in at the day change")
	steps.call(29.0)
	check(not Music.faded, "and plays for 30 s")
	steps.call(1.0)
	check(Music.faded, "then fades out")

	check(bool(view.call("create_havoc", "earthquake")), "an earthquake starts")
	steps.call(0.5)
	check(Music.mode == MusicDirector.Mode.EMERGENCY and not Music.faded and Music.level_db == 0.0,
			"the emergency theme plays at full volume")
	steps.call(25.0)
	check_eq(sim.events.kind, "", "the earthquake is over")
	check_eq(Music.mode, MusicDirector.Mode.FARM, "the farm music comes back")

	sim.events.burning[12345] = true
	steps.call(0.5)
	check_eq(Music.mode, MusicDirector.Mode.EMERGENCY, "a fire plays the emergency theme")
	sim.events.burning.clear()  # what the day end does once the building has burnt down
	steps.call(0.5)
	check_eq(Music.mode, MusicDirector.Mode.FARM, "until the fire is over")

	Music.stop_everything()
	Music.mode = MusicDirector.Mode.MENU
	Music.reset_duck_fade()
	Music.volume()
	view.free()
