# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## M12-D: placing, hiring and painting with a pad (the tool sits under the view's centre; A, B, X, Y act on it), the
## controls popup while paused, and Steam's keyboard for save names. Pad input is synthesized joypad events.


static func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e


static func _stick(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


static func _fake_pad() -> Array:
	return [0]


static func _no_pad() -> Array:
	return []


func _press(view: Control, index: JoyButton) -> void:
	view.call("_input", _button(index, true))
	view.call("_input", _button(index, false))


func _world(theme: String) -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	tree.root.add_child(view)
	check(bool(view.call("select_level", "Farmland")), "Farmland loads")
	view.call("set_ui_theme", theme)
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	PadCursor.active = true
	return view


func _done(view: Control) -> void:
	PadCursor.active = false
	PadCursor.suspended = false
	view.free()


## A cell with free ground all round it (5x5).
func _open_cell(session: BuildSession) -> Vector2i:
	for x in range(10, session.grid.size.x - 10):
		for y in range(10, session.grid.size.y - 10):
			var ok := true
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					ok = ok and session.grid.state(Vector2i(x + dx, y + dy)) == LotGrid.FREE
			if ok:
				return Vector2i(x, y)
	return Vector2i.ZERO


## Slides the camera so the centre of cell `cell` is under the view's centre.
func _centre_on(view: Control, session: BuildSession, cell: Vector2i) -> void:
	var cam: GameCamera = view.call("get_camera")
	cam.bounds = AABB()
	var under: Vector3 = \
			view.call("_ground_point_at", (view.get("_viewport") as SubViewport).get_visible_rect().size * 0.5)
	var want := session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	cam.focus(cam.target + Vector3(want.x - under.x, 0, want.y - under.z))


func _centre_cell(view: Control, session: BuildSession) -> Vector2i:
	var under: Vector3 = \
			view.call("_ground_point_at", (view.get("_viewport") as SubViewport).get_visible_rect().size * 0.5)
	return session.grid.cell_at(Vector2(under.x, under.z))


func test_steam_is_present_when_steam_set_its_variables() -> void:
	check(not SteamKeyboard.steam_present("", "", ""), "no Steam variable, no Steam")
	check(SteamKeyboard.steam_present("480", "", ""), "SteamAppId")
	check(SteamKeyboard.steam_present("", "12345", ""), "SteamGameId")
	check(SteamKeyboard.steam_present("", "", "1"), "SteamDeck")


func test_keyboard_opens_only_with_steam_and_the_pad() -> void:
	var calls: Array = []
	var saved := SteamKeyboard.opener
	SteamKeyboard.opener = func(url: String) -> void: calls.append(url)
	check(SteamKeyboard.open(true, "480", "", ""), "Steam and a pad: it opens")
	check_eq(calls, ["steam://open/keyboard"], "with Steam's keyboard URL")
	check(not SteamKeyboard.open(false, "480", "", ""), "no pad in use: nothing")
	check(not SteamKeyboard.open(true, "", "", ""), "no Steam: nothing")
	check_eq(calls.size(), 1, "and nothing else was opened")
	# Through the environment: the save windows ask the same way.
	PadCursor.active = true
	OS.set_environment("SteamDeck", "1")
	check(SteamKeyboard.open_for_pad(), "the Deck's environment opens it")
	PadCursor.active = false
	check(not SteamKeyboard.open_for_pad(), "the mouse in use: nothing")
	OS.unset_environment("SteamDeck")
	PadCursor.active = true
	if OS.get_environment("SteamAppId").is_empty() and OS.get_environment("SteamGameId").is_empty():
		check(not SteamKeyboard.open_for_pad(), "no Steam in the environment: nothing")
	PadCursor.active = false
	SteamKeyboard.opener = saved


func test_keyboard_kind_android_wins_and_needs_the_pad() -> void:
	check_eq(SteamKeyboard.kind(true, "480", "", "1", true), "android", "Android wins over the Steam variables")
	check_eq(SteamKeyboard.kind(true, "", "", "", true), "android", "Android alone")
	check_eq(SteamKeyboard.kind(false, "480", "", "", true), "steam", "Steam")
	check_eq(SteamKeyboard.kind(false, "", "", "", true), "none", "neither")
	check_eq(SteamKeyboard.kind(true, "480", "", "", false), "none", "no pad in use: none, even on Android")
	var shown: Array = []
	var hidden: Array = [0]
	var saved_show := SteamKeyboard.android_show
	var saved_hide := SteamKeyboard.android_hide
	SteamKeyboard.android_show = func(text: String) -> void: shown.append(text)
	SteamKeyboard.android_hide = func() -> void: hidden.append(1)
	check(SteamKeyboard.open(true, "", "", "", true, "NewSave 2"), "Android's keyboard opens")
	check_eq(shown, ["NewSave 2"], "starting on the current name")
	check(not SteamKeyboard.open(false, "", "", "", true, "x"), "not without the pad")
	SteamKeyboard.close(false)
	check_eq(hidden.size(), 1, "closing off Android hides nothing")
	SteamKeyboard.close(true)
	check_eq(hidden.size(), 2, "closing on Android hides it")
	SteamKeyboard.android_show = saved_show
	SteamKeyboard.android_hide = saved_hide


func test_save_name_is_the_next_free_number() -> void:
	var folder := TestCase.tmp_dir().path_join("free_names_%d" % Time.get_ticks_usec())
	check_eq(SaveGame.free_name("NewSave", folder), "NewSave", "a free name stays")
	SaveGame.save("NewSave", "Farmland", 1, 0, 0, {}, folder)
	check_eq(SaveGame.free_name("NewSave", folder), "NewSave 2", "the next number")
	SaveGame.save("NewSave 2", "Farmland", 1, 0, 0, {}, folder)
	check_eq(SaveGame.free_name("NewSave", folder), "NewSave 3", "and the next")
	# The modern window starts with it when a pad is in use, and with the plain name for the mouse.
	var saved_dir := SaveGame.dir
	SaveGame.dir = folder
	PadCursor.active = true
	var win := ModernSaveWindow.new("NewSave")
	check_eq(win.name_text(), "NewSave 3", "a pad's Save window starts on a free name")
	win.free()
	PadCursor.active = false
	win = ModernSaveWindow.new("NewSave")
	check_eq(win.name_text(), "NewSave", "the mouse's keeps the original's name")
	# Picking the name field with a pad and Steam opens the keyboard.
	var calls: Array = []
	var saved := SteamKeyboard.opener
	SteamKeyboard.opener = func(url: String) -> void: calls.append(url)
	PadCursor.active = true
	OS.set_environment("SteamAppId", "480")
	(win.get("_name_edit") as LineEdit).focus_entered.emit()
	check_eq(calls.size(), 1, "the name field opens Steam's keyboard")
	OS.unset_environment("SteamAppId")
	PadCursor.active = false
	SteamKeyboard.opener = saved
	SaveGame.dir = saved_dir
	win.free()


func test_original_save_dialog_name_and_keyboard() -> void:
	var view: Control = await _world("original")
	if view == null:
		return
	var saved_dir := SaveGame.dir
	SaveGame.dir = TestCase.tmp_dir().path_join("dlg_%d" % Time.get_ticks_usec())
	SaveGame.save("NewSave", "Farmland", 1, 0, 0, {})
	var dialog = view.get("_save_dialog")
	var calls: Array = []
	var saved := SteamKeyboard.opener
	SteamKeyboard.opener = func(url: String) -> void: calls.append(url)
	OS.set_environment("SteamAppId", "480")
	PadCursor.active = false
	dialog.set_open(true)
	check_eq(String(dialog.get("_name")), "NewSave", "the mouse's name is the original's")
	check_eq(calls.size(), 0, "no keyboard for the mouse")
	dialog.set_open(false)
	PadCursor.active = true
	dialog.set_open(true)
	check_eq(String(dialog.get("_name")), "NewSave 2", "a pad's name is free")
	check_eq(calls.size(), 1, "and Steam's keyboard opens with the dialog")
	OS.unset_environment("SteamAppId")
	SteamKeyboard.opener = saved
	# On Android the same dialog hands its name to Android's keyboard and hides it again on close.
	var shown: Array = []
	var hid := [0]
	var saved_show := SteamKeyboard.android_show
	var saved_hide := SteamKeyboard.android_hide
	SteamKeyboard.android_show = func(text: String) -> void: shown.append(text)
	SteamKeyboard.android_hide = func() -> void: hid[0] += 1
	SteamKeyboard.android_platform = true
	dialog.set_open(false)
	check_eq(hid[0], 1, "closing hides Android's keyboard")
	dialog.set_open(true)
	check_eq(shown, ["NewSave 2"], "opening shows it on the current name")
	check_eq(calls.size(), 1, "and Steam's did not open as well")
	dialog.set_open(false)
	check_eq(hid[0], 2, "hidden again on close")
	PadCursor.active = false
	# The modern window: its focused LineEdit brings Android's keyboard up itself, so nothing is shown twice.
	var win := ModernSaveWindow.new("NewSave")
	view.add_child(win)
	(win.get("_name_edit") as LineEdit).focus_entered.emit()
	check_eq(shown.size(), 1, "no second show from the modern field")
	PadCursor.active = true
	(win.get("_name_edit") as LineEdit).focus_entered.emit()
	check_eq(shown.size(), 1, "the field's own focus is left to Android")
	win.free()
	check_eq(hid[0], 3, "closing the modern window hides the keyboard")
	SteamKeyboard.android_platform = false
	SteamKeyboard.android_show = saved_show
	SteamKeyboard.android_hide = saved_hide
	SaveGame.dir = saved_dir
	_done(view)


func test_pad_places_turns_keeps_placing_and_cancels() -> void:
	var view: Control = await _world("chunky")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var cam: GameCamera = view.call("get_camera")
	var reticle := view.get("_pad_reticle") as PadReticle
	var open := _open_cell(session)
	check(session.grid.state(open) == LotGrid.FREE, "an open patch exists")
	check(not reticle.visible, "no reticle before a tool is on")
	check(bool(view.call("begin_placement", "SodaMachineA")), "placing a soda machine")
	_centre_on(view, session, open)
	view.call("_pad_follow_centre")
	check(reticle.visible, "the reticle shows while a pad places")
	var placement := view.get("placement") as PlacementGhost
	var last: Vector3 = placement.point
	check_eq(session.grid.cell_at(Vector2(last.x, last.z)), open, "the ghost is under the view's centre")
	# The view moves under the ghost: the d-pad and the left stick pan, and the ghost goes with them.
	view.call("_input", _button(JOY_BUTTON_DPAD_RIGHT, true))
	cam.call("_process", 0.4)
	view.call("_input", _button(JOY_BUTTON_DPAD_RIGHT, false))
	check(_centre_cell(view, session) != open, "the d-pad moved the view")
	view.call("_pad_follow_centre")
	last = placement.point
	check_eq(session.grid.cell_at(Vector2(last.x, last.z)), _centre_cell(view, session), "the ghost followed the d-pad")
	var before: Vector3 = cam.target
	view.call("_input", _stick(JOY_AXIS_LEFT_X, 1.0))
	cam.call("_process", 0.4)
	view.call("_input", _stick(JOY_AXIS_LEFT_X, 0.0))
	check(cam.target.distance_to(before) > 0.01, "the left stick pans while placing")
	check(PadCursor.suspended, "and the pointer is left alone")
	# Y turns, A places and ends, X places and keeps going, B cancels.
	_centre_on(view, session, open)
	view.call("_pad_follow_centre")
	check_eq(placement.rot, 0, "not turned yet")
	_press(view, JOY_BUTTON_Y)
	check_eq(placement.rot, 1, "Y turns the building")
	var money := session.ledger.money
	_press(view, JOY_BUTTON_A)
	check(session.ledger.money < money, "A places it")
	check(placement.node == null, "and the placing ends")
	check(not reticle.visible or not view.call("_pad_owns_view"), "no tool, no pad ownership")
	view.call("_pad_follow_centre")
	check(not reticle.visible, "the reticle goes with the tool")
	check(bool(view.call("begin_placement", "SodaMachineA")), "placing again")
	var far := _open_cell(session) + Vector2i(0, 8)
	_centre_on(view, session, far)
	view.call("_pad_follow_centre")
	money = session.ledger.money
	_press(view, JOY_BUTTON_X)
	check(session.ledger.money < money, "X places")
	check(placement.node != null, "and keeps placing")
	_press(view, JOY_BUTTON_B)
	check(placement.node == null, "B cancels")
	_done(view)


func test_pad_hires_and_cancels() -> void:
	var view: Control = await _world("chunky")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var teacher := sim.candidates("Teacher", 1)[0]
	var open := _open_cell(session)
	check(bool(view.call("begin_hire", teacher)), "hiring")
	_centre_on(view, session, open)
	view.call("_pad_follow_centre")
	var ghost := (view.get("_world") as Node).get_node("HireGhost") as Node3D
	check_eq(session.grid.cell_at(Vector2(ghost.position.x, ghost.position.z)), open, "the hire ghost is at the centre")
	_press(view, JOY_BUTTON_B)
	check(view.get("_hiring_candidate") == null, "B cancels the hire")
	check(not sim.staff.has(teacher), "and nobody is hired")
	check(bool(view.call("begin_hire", teacher)), "hiring again")
	_centre_on(view, session, open)
	view.call("_pad_follow_centre")
	_press(view, JOY_BUTTON_A)
	check(sim.staff.has(teacher), "A hires here")
	# Moving a person is the same A and B.
	view.call("select_person", teacher)
	view.call("_on_stats_action", "pickUp")
	check(view.get("_moving_staff") != null, "picked up")
	_centre_on(view, session, open + Vector2i(3, 3))
	view.call("_pad_follow_centre")
	_press(view, JOY_BUTTON_A)
	check(view.get("_moving_staff") == null, "A drops them at the centre")
	_done(view)


func test_pad_moves_and_bulldozes_a_building() -> void:
	var view: Control = await _world("chunky")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var open := _open_cell(session)
	var id := session.place(session.catalog.get_def("SodaMachineA"), open, 0)
	check(id > 0, "a soda machine to move")
	view.call("select_building", id)
	view.call("_on_stats_action", "move")
	check_eq((view.get("placement") as PlacementGhost).moving, id, "moving it")
	var target := open + Vector2i(0, 6)
	_centre_on(view, session, target)
	view.call("_pad_follow_centre")
	_press(view, JOY_BUTTON_A)
	check_eq(session.building_at(target), id, "A puts it down at the centre")
	view.call("begin_bulldoze")
	_press(view, JOY_BUTTON_B)
	check(not bool(view.get("_bulldozing")), "B ends bulldozing")
	view.call("begin_bulldoze")
	_centre_on(view, session, target)
	view.call("_pad_follow_centre")
	_press(view, JOY_BUTTON_A)
	check((view.get("_modern_hud") as ModernHud).dialog() != null, "A on a building asks to sell it")
	_done(view)


func test_pad_paints_a_stroke_while_a_is_held() -> void:
	var view: Control = await _world("chunky")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var open := _open_cell(session)
	view.call("begin_paint", GroundTiles.PATH, 0)
	_centre_on(view, session, open)
	view.call("_pad_follow_centre")
	var money := session.ledger.money
	view.call("_input", _button(JOY_BUTTON_A, true))
	check(bool(view.get("_pad_painting")), "A held starts a stroke")
	for step in 4:  # the view moves a cell or two at a time and the brush follows
		_centre_on(view, session, open + Vector2i(step + 1, 0))
		view.call("_pad_follow_centre")
	view.call("_input", _button(JOY_BUTTON_A, false))
	var spent := money - session.ledger.money
	check(spent >= 3 * session.ground_cost(GroundTiles.PATH), "the stroke painted 3 or more cells (spent $%d)" % spent)
	check(not bool(view.get("_pad_painting")), "letting go ends the stroke")
	_centre_on(view, session, open + Vector2i(8, 0))
	view.call("_pad_follow_centre")
	check_eq(money - session.ledger.money, spent, "and nothing more is painted")
	var painter := view.get("painter") as GroundPainter
	check(painter.kind != "", "the brush is still on")
	_press(view, JOY_BUTTON_B)
	check_eq(painter.kind, "", "B ends painting")
	_done(view)


func test_original_ui_pad_popup() -> void:
	var view: Control = await _world("original")
	if view == null:
		return
	var panel := view.get("_pad_panel") as PadControlsPanel
	var hud: UiScreen = view.get("_hud")
	check(panel != null and panel.get_parent() == hud, "the HUD carries the controls panel")
	view.connected_pads = _no_pad
	view.call("_select_speed", 0)
	check(not panel.visible, "paused without a pad: no popup")
	view.call("_select_speed", 1)
	view.connected_pads = _fake_pad
	view.call("_select_speed", 0)
	check(panel.visible, "paused with a pad: the popup shows")
	var sub := hud.text_label("pause_subtitle")
	check(not sub.text.contains("SPACEBAR"), "the subtitle drops the space bar for the pad")
	var icon := view.get("_pad_subtitle_icon") as TextureRect
	check(icon != null and icon.visible and icon.texture == PadGlyphs.texture("view"), "and shows the View icon")
	_press(view, JOY_BUTTON_B)
	check(not panel.visible, "B hides it")
	view.call("step", 0.0)
	check(not panel.visible, "and it stays hidden for the rest of the pause")
	view.call("_select_speed", 1)
	check(not panel.visible, "resuming leaves it hidden")
	view.call("_select_speed", 0)
	check(panel.visible, "the next pause shows it again")
	view.call("_select_speed", 1)
	# The newspaper's pause is not the pad's.
	if view.call("open_newspaper"):
		check(not panel.visible, "the newspaper's pause shows no popup")
		view.call("close_newspaper")
	# The mouse in use: the old subtitle.
	PadCursor.active = false
	view.call("_select_speed", 0)
	check(sub.text.contains("SPACEBAR"), "the mouse keeps 'press SPACEBAR to continue'")
	_done(view)


func test_modern_ui_pad_popup() -> void:
	var view: Control = await _world("chunky")
	if view == null:
		return
	var hud := view.get("_modern_hud") as ModernHud
	view.connected_pads = _no_pad
	view.call("_select_speed", 0)
	check(hud.dialog() == null, "paused without a pad: no window")
	view.call("_select_speed", 1)
	view.connected_pads = _fake_pad
	view.call("_select_speed", 0)
	check(hud.dialog() is ModernPadControlsWindow, "paused with a pad: the controls window")
	_press(view, JOY_BUTTON_B)
	check(hud.dialog() == null, "B hides it")
	view.call("step", 0.0)
	check(hud.dialog() == null, "and it stays hidden for the pause")
	view.call("_select_speed", 1)
	view.call("_select_speed", 0)
	check(hud.dialog() is ModernPadControlsWindow, "the next pause shows it again")
	view.call("_select_speed", 1)
	check(hud.dialog() == null, "resuming closes it")
	if view.call("open_newspaper"):
		check(not hud.dialog() is ModernPadControlsWindow, "the newspaper's pause shows no controls window")
	_done(view)


func test_a_suspended_pad_cursor_neither_clicks_nor_moves() -> void:
	var cursor := load("res://util/pad_cursor.gd").new() as Node
	var sent: Array[InputEvent] = []
	cursor.sink = func(e: InputEvent) -> void: sent.append(e)
	cursor.suspended = true
	cursor._input(_stick(JOY_AXIS_LEFT_X, 1.0))
	cursor._process(0.1)
	cursor._input(_button(JOY_BUTTON_A, true))
	cursor._input(_button(JOY_BUTTON_B, true))
	check(sent.is_empty(), "no pointer motion and no clicks while a pad tool owns A, B and the stick")
	cursor.suspended = false
	cursor._input(_button(JOY_BUTTON_A, true))
	check_eq(sent.size(), 1, "and A clicks again once it is back")
	cursor.free()


func test_original_ui_pad_tool_takes_x_and_y_from_the_menus() -> void:
	var view: Control = await _world("original")
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var menus: Node = view.get("_pad_menus")
	check(bool(view.call("begin_placement", "SodaMachineA")), "placing a soda machine")
	_centre_on(view, session, _open_cell(session))
	view.call("_pad_follow_centre")
	var placement := view.get("placement") as PlacementGhost
	var rot := placement.rot
	_press(view, JOY_BUTTON_Y)
	check(placement.rot == (rot + 1) % 4, "Y turns the building while placing")
	check(not menus.busy(), "Y does not open the right-hand menus while placing")
	_press(view, JOY_BUTTON_X)
	check(placement.node != null and not menus.busy(), "X keeps placing and opens no menu")
	_press(view, JOY_BUTTON_B)
	check(placement.node == null, "B cancels placing")
	view.call("_pad_follow_centre")
	_press(view, JOY_BUTTON_X)
	check(menus.busy(), "with no tool on, X opens the left-hand menus again")
	_done(view)
