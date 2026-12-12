# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The interface sounds (docs/audio.md section 3): the per-screen table, hover and click on UiScreen widgets,
## and the non-click sounds. The sink catches sound names, so nothing is played.

const _WORLD := preload("res://scenes/world/world_view.tscn")

var _heard: Array[String] = []


func _view() -> Dictionary:
	return {"layers": []}


func _btn(wname: String, instances := 1, container := "") -> Dictionary:
	var e := {"name": wname, "kind": "button", "rect": [0, 0, 4, 4], "hit_rect": [0, 0, 4, 4],
		"frames": [_view()], "states": {"normal": _view()}, "container": container}
	if instances > 1:
		e["instances"] = range(instances).map(func(i: int) -> Array: return [i * 10, 0, 4, 4])
	return e


func _screen(key: String, widgets: Array) -> UiScreen:
	var s := UiScreen.new()
	s.build({"screen": key, "widgets": widgets}, func(_p: String) -> Texture2D: return null)
	_heard.clear()
	UiSounds.sink = func(sound: String) -> void: _heard.append(sound)
	return s


func _hover(w: UiWidget) -> void:
	w.notification(Control.NOTIFICATION_MOUSE_ENTER)


func _done(s: Node) -> void:
	UiSounds.sink = Callable()
	s.free()


func test_hover_and_press_play_the_tables_sounds() -> void:
	var s := _screen("ingameui/hud", [_btn("StucturesButton"), _btn("newspaper"), _btn("trash"), _btn("background")])
	_hover(s.widget("StucturesButton"))
	s.widget("StucturesButton").pressed.emit()
	check_eq(_heard, ["alt_rollover_c", "ingame_downclick_a"] as Array[String], "a top-bar button")
	_heard.clear()
	_hover(s.widget("trash"))
	s.widget("trash").pressed.emit()
	check_eq(_heard, ["open_lid", "destroy_building"] as Array[String], "the trash can")
	_heard.clear()
	_hover(s.widget("background"))
	s.widget("background").pressed.emit()
	check(_heard.is_empty(), "a widget with no entry is silent")
	_done(s)


func test_screens_re_emit_hover() -> void:
	var s := _screen("shell/main", [_btn("Play")])
	var got: Array = []
	s.widget_hovered.connect(func(n: String, i: int) -> void: got.append([n, i]))
	_hover(s.widget("Play"))
	check_eq(got, [["Play", 0]], "widget_hovered carries the name and instance")
	check_eq(_heard, ["rollover"] as Array[String], "the main menu's Play hovers with rollover")
	s.widget("Play").pressed.emit()
	check_eq(_heard, ["rollover", "downclick"] as Array[String], "and clicks with downclick")
	_done(s)


func test_speed_lamps_click_a_b_c_and_the_selected_one_is_silent() -> void:
	var s := _screen("ingameui/hud", [_btn("radial", 3), _btn("pause")])
	for i in 3:
		s.widget("radial", i).pressed.emit()
	check_eq(_heard, ["ingame_downclick_a", "ingame_downclick_b", "ingame_downclick_c"] as Array[String], "1x, 2x, 4x")
	_heard.clear()
	s.widget("radial", 1).selected = true
	s.widget("radial", 1).pressed.emit()
	check(_heard.is_empty(), "the lamp already selected is silent")
	s.widget("pause").pressed.emit()
	check(_heard.is_empty(), "the click that pauses is a guess, so silent")
	s.widget("pause").selected = true
	s.widget("pause").pressed.emit()
	check_eq(_heard, ["back"] as Array[String], "the click that unpauses")
	_done(s)


func test_tiles_follow_their_container() -> void:
	var s := _screen("ingameui/objectsmenu", [_btn("Lamp", 1, "_objectsslideout.bin"),
			_btn("OakGreenMed", 1, "_plantsslideout.bin"), _btn("fences", 1, "objectsmenu.bin")])
	s.widget("Lamp").pressed.emit()
	s.widget("OakGreenMed").pressed.emit()
	s.widget("fences").pressed.emit()
	check_eq(_heard, ["buy", "ingame_downclick_c", "ingame_downclick_b"] as Array[String], "object, tree, group")
	_done(s)


func test_table_samples() -> void:
	check_eq(UiSounds.hover("ingameui/newspapermenu", "Next"), "alt_rollover", "newspaper hover")
	check_eq(UiSounds.click("ingameui/newspapermenu", "Next"), "turn_newspaper", "newspaper turn")
	check_eq(UiSounds.click("ingameui/decorationstats", "sell"), "sell", "decoration sell")
	check_eq(UiSounds.click("ingameui/staffstats", "fire"), "fire", "fire")
	check_eq(UiSounds.click("ingameui/areyousurescreen", "Yes"), "", "YES is silent")
	check_eq(UiSounds.click("ingameui/areyousurescreen", "No"), "back", "NO goes back")
	check_eq(UiSounds.click("shell/challenge", "Difficulty1"), "", "challenge tabs are a guess: silent")
	check_eq(UiSounds.click("ingameui/hud", "StucturesButton", "", 0), "ingame_downclick_a", "plain lookup")
	check_eq(UiSounds.hover("no/such/screen", "x"), "", "an unknown screen is silent")


func test_popup_lines() -> void:
	var banners := SchoolBanners.new()
	var heard: Array[String] = []
	banners.popup.connect(func(sound: String) -> void: heard.append(sound))
	banners.post(SchoolBanners.FIRE)
	check_eq(heard, ["general/fire_alarm"] as Array[String], "Fire!! sounds the fire alarm")
	banners.post(SchoolBanners.NEWSPAPER)
	check_eq(heard.size(), 1, "other lines don't")
	banners.post(SchoolBanners.NEED_DETENTION, false)
	check_eq(heard.size(), 1, "a droppable line that is dropped doesn't")
	banners.post(SchoolBanners.FOOD_POISONING)
	banners.post(SchoolBanners.DISASTERS["tornado"])
	banners.post(SchoolBanners.DISASTERS["earthquake"])
	banners.post(SchoolBanners.DISASTERS["hurricane"])
	check_eq(heard, ["general/fire_alarm", "popup", "popup", "popup"] as Array[String],
			"food poisoning, tornado and earthquake pop up, hurricane doesn't")


func test_placement_sounds() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	if not bool(view.call("select_level", "Farmland")):
		check(false, "load Farmland")
		view.free()
		return
	var session: BuildSession = view.call("get_build_session")
	session.unlocks_enforced = false
	var world: World = view.call("get_world")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	_heard.clear()
	UiSounds.sink = func(sound: String) -> void: _heard.append(sound)
	check(bool(view.call("begin_placement", "Art_Large")), "begin_placement Art_Large")
	view.call("set_ghost_ground_point", mid)
	check_eq(int(view.call("confirm_placement", false)), 0, "an unaffordable building is refused")
	check_eq(_heard, ["cannot_do"] as Array[String], "the red ghost's click")
	var placed := false
	for def in session.catalog.all():
		if not def.is_decoration or not bool(view.call("begin_placement", def.id)):
			continue
		view.call("set_ghost_ground_point", mid)
		_heard.clear()
		if int(view.call("confirm_placement", false)) > 0:
			placed = true
			check_eq(_heard, ["place_building"] as Array[String], "a decoration placed")
			break
	check(placed, "some decoration could be placed")
	placed = false
	for def in session.catalog.all():
		if def.is_decoration or not bool(view.call("begin_placement", def.id)):
			continue
		view.call("set_ghost_ground_point", mid + Vector3(40, 0, 40))
		_heard.clear()
		if int(view.call("confirm_placement", false)) > 0:
			placed = true
			check(not _heard.is_empty() and _heard[0] == "place_building", "a building placed plays it too")
			break
	check(placed, "some building could be placed")
	UiSounds.sink = Callable()
	view.free()
