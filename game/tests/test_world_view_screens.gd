# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Tests for the imported Options dropdown, Save Game, Objectives and Full Screen Viewport screens,
## and the thought-bubble emoticons.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_person_view_emoticon_follows_state() -> void:
	var pt := PersonType.new()
	var student := Person.new()
	student.type = pt
	student.happiness = 55.0
	var icons := {}
	for key in ["sad", "food", "restroom"]:
		icons[key] = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var view := PersonView.new()
	view.setup(student, null, 0.0, icons)
	var bubble := view.get_thought_bubble() as Sprite3D
	check(bubble != null and not bubble.visible, "content student shows no emoticon")
	student.goal_kind = "eat"
	view.step(0.1)
	check_eq(view.current_emoticon(), "food", "hungry student wants food")
	check(bubble.visible and bubble.texture == icons["food"], "food icon shown for an eat errand")
	student.goal_kind = "wee"
	view.step(0.1)
	check(bubble.visible and bubble.texture == icons["restroom"], "restroom icon shown for a wee errand")
	student.happiness = 10.0
	view.step(0.1)
	check(bubble.visible and bubble.texture == icons["sad"], "unhappy beats a pending errand")
	view.free()


func test_options_save_objectives_and_exit() -> void:
	var view := _load_world()
	if view == null:
		return
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var options := view.find_child("ingameui_optionsmenu", true, false) as UiScreen
	var save := view.find_child("ingameui_savedialog", true, false) as UiScreen
	var objectives := view.find_child("ingameui_objectives", true, false) as UiScreen
	var sure := view.find_child("ingameui_areyousurescreen", true, false) as UiScreen
	check(hud != null and options != null and save != null and objectives != null and sure != null,
			"options, save, objectives and are-you-sure screens are loaded")
	if hud == null or options == null or save == null or objectives == null or sure == null:
		view.free()
		return
	check(not options.visible and not save.visible and not objectives.visible, "the screens start hidden")

	# Objectives: Instant Action shows its one goal.
	hud.widget("ObjectivesButton").pressed.emit()
	check(objectives.visible, "ObjectivesButton opens objectives")
	check(hud.widget("ObjectivesButton").selected, "HUD ObjectivesButton stays selected while open")
	check(objectives.text_label("description_instant_action").text.contains("Instant Action"),
			"objectives show the Instant Action goal")
	check(not objectives.widget("backgroundInGame").visible and not objectives.widget("continue").visible,
			"challenge panels stay hidden")
	objectives.widget("close").pressed.emit()
	check(not objectives.visible and not hud.widget("ObjectivesButton").selected, "close hides objectives")

	# Options dropdown -> Save Game: a dialog with a name, the saved games and SAVE.
	var saves := TestCase.tmp_dir().path_join("saves_screens")
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = saves
	hud.widget("SaveButton").pressed.emit()
	check(options.visible, "the Options button drops down Save Game and Exit Game")
	hud.widget("StucturesButton").pressed.emit()
	check(not options.visible, "opening the build menu closes the Options dropdown")
	hud.widget("SaveButton").pressed.emit()
	check(options.visible and not view.find_child("ingameui_buildmenu", true, false).visible,
			"opening the Options dropdown closes the build menu")
	options.widget("save").pressed.emit()
	check(save.visible and not options.visible, "Save Game opens the save dialog and closes the dropdown")
	check_eq(save.text_label("save_name").text, "NewSave", "the name field starts with the original's default")
	check_eq(save.text_label("save_info").vertical_alignment, VERTICAL_ALIGNMENT_TOP,
			"the info box text starts at its top")
	check(not save.widget("save").disabled, "SAVE is enabled with a name in the field")
	check_eq(save.text_label("save_info").text, "Saved Game Info:", "the info box starts with its heading")
	check(not save.widget("hilite", 0).visible, "no saves, no highlight rows")
	save.widget("save").pressed.emit()
	check(not save.visible, "SAVE closes the dialog with no confirmation")
	check_eq(SaveGame.list().size(), 1, "and wrote the save")
	check_eq(SaveGame.list()[0]["name"], "NewSave", "under the typed name")
	hud.widget("SaveButton").pressed.emit()
	options.widget("save").pressed.emit()
	check_eq(save.text_label("save_list_rows").text, "NewSave", "the list shows it")
	check(save.widget("hilite", 0).visible and not save.widget("hilite", 0).selected, "one row, not selected")
	check(not save.widget("hilite", 1).visible, "no second row")
	save.widget("hilite", 0).pressed.emit()
	check(save.widget("hilite", 0).selected, "a clicked row is highlighted")
	check(save.text_label("save_info").text.begins_with("Saved Game Info:\n"), "its info shows under the heading")
	check(save.text_label("save_info").text.contains("Day 0") and save.text_label("save_info").text.contains("$8,000"),
			"with its day and money")
	check_eq(save.text_label("save_name").text, "NewSave", "and its name fills the field")
	var money_before: int = view.call("get_build_session").ledger.money
	view.call("get_build_session").ledger.earn(500, "test")
	save.widget("save").pressed.emit()
	check_eq(SaveGame.list().size(), 1, "saving under the same name overwrites")
	check_eq(int(SaveGame.list()[0]["money"]), money_before + 500, "with the newer state")
	# A longer list scrolls.
	for i in 9:
		SaveGame.save("extra %d" % i, "Farmland", 1, 1, 1, {})
	hud.widget("SaveButton").pressed.emit()
	options.widget("save").pressed.emit()
	check(save.widget("hilite", 6).visible, "seven rows show")
	check(save.widget("scrollUp").disabled and not save.widget("scrollDown").disabled, "scrolling starts at the top")
	save.widget("scrollDown").pressed.emit()
	check_eq(save.text_label("save_list_rows").text.split("\n")[0], "extra 1", "scrolling moves the rows up")
	save.widget("scrollDown").pressed.emit()
	save.widget("scrollDown").pressed.emit()
	check(save.widget("scrollDown").disabled, "the list ends")
	check_eq(save.text_label("save_list_rows").text.split("\n")[-1], "NewSave", "with the last name")
	save.widget("back").pressed.emit()
	check(not save.visible, "BACK closes the save dialog")
	ImportJob.remove_dir_recursive(saves)
	SaveGame.dir = "user://saves"

	# Exit Game asks first; No stays, Yes quits to the shell.
	var quits: Array[int] = []
	view.connect("quit_requested", func() -> void: quits.append(1))
	hud.widget("SaveButton").pressed.emit()
	options.widget("exit").pressed.emit()
	check(sure.visible and quits.is_empty(), "Exit Game asks are-you-sure first")
	sure.widget("No").pressed.emit()
	check(quits.is_empty(), "No stays in the game")
	hud.widget("SaveButton").pressed.emit()
	options.widget("exit").pressed.emit()
	sure.widget("Yes").pressed.emit()
	check_eq(quits.size(), 1, "Yes returns to the main menu")
	view.free()


func test_fullscreen_viewport_opens_and_shrinks() -> void:
	var view := _load_world()
	if view == null:
		return
	var frame := view.find_child("ingameui_fullscreenviewport", true, false) as UiScreen
	check(frame != null, "full-screen viewport screen is loaded")
	if frame == null:
		view.free()
		return
	check(not frame.visible, "the frame starts hidden")
	var session: BuildSession = view.call("get_build_session")
	var world: World = view.call("get_world")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var mid := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	check(bool(view.call("begin_placement", "Math_Small")), "begin placement Math_Small")
	view.call("set_ghost_ground_point", mid)
	var id := int(view.call("confirm_placement", false))
	check(id > 0, "placed Math_Small")
	view.call("select_building_at", mid)

	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	hud.widget("expand").pressed.emit()
	check(bool(view.call("is_interior_open")), "the HUD expand button opens the interior")
	check(frame.visible, "the full-screen frame shows over the interior")
	var interior: InteriorView = view.call("get_interior_view")
	var before := interior.get_camera_index()
	frame.widget("camera").pressed.emit()
	if interior.get_camera_count() > 1:
		check(interior.get_camera_index() != before, "the camera button cycles the room's camera")
	frame.widget("expand").pressed.emit()
	check(not bool(view.call("is_interior_open")), "the shrink button closes the interior")
	check(not frame.visible, "the frame hides again")
	view.free()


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
