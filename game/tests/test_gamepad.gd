extends TestCase
## Gamepad: right stick / shoulders / triggers drive GameCamera, the left stick and buttons drive PadCursor.

const _WORLD := preload("res://scenes/world/world_view.tscn")
const _PAD_CURSOR := preload("res://util/pad_cursor.gd")


static func _motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


static func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e


func test_camera_stick_pan() -> void:
	var cam := GameCamera.new()
	cam.pad_input_active = true
	cam.pan_input_active = false  # keyboard/edge panning off: only the pad moves it
	for yaw in [315.0, 45.0]:  # the spawn view, and after one rotation
		cam.yaw_deg = yaw
		cam.target = Vector3.ZERO
		cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 1.0))
		cam._process(0.1)
		check(cam.target.dot(cam._horizontal_right()) > 0.0, "stick right pans right at yaw %s" % yaw)
		check(absf(cam.target.dot(cam._horizontal_forward())) < 1e-3, "stick right does not pan forward at yaw %s" % yaw)
		cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 0.0))
		cam.target = Vector3.ZERO
		cam.handle_input(_motion(JOY_AXIS_RIGHT_Y, -1.0))  # up
		cam._process(0.1)
		check(cam.target.dot(cam._horizontal_forward()) > 0.0, "stick up pans forward at yaw %s" % yaw)
		cam.handle_input(_motion(JOY_AXIS_RIGHT_Y, 0.0))
	# Analog: half tilt is slower than full tilt.
	cam.target = Vector3.ZERO
	cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 1.0))
	cam._process(0.1)
	var full := cam.target.length()
	cam.target = Vector3.ZERO
	cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 0.6))
	cam._process(0.1)
	check(cam.target.length() < full and cam.target.length() > 0.0, "half tilt pans slower")
	cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 0.0))
	# Dead zone holds the camera still, and the d-pad pans.
	cam.target = Vector3.ZERO
	cam.handle_input(_motion(JOY_AXIS_RIGHT_X, 0.1))
	cam.handle_input(_motion(JOY_AXIS_RIGHT_Y, 0.1))
	cam._process(0.1)
	check_eq(cam.target, Vector3.ZERO, "inside the dead zone the camera stays")
	cam.handle_input(_button(JOY_BUTTON_DPAD_LEFT, true))
	cam._process(0.1)
	check(cam.target.dot(cam._horizontal_right()) < 0.0, "d-pad left pans left")
	cam.free()


func test_camera_shoulders_and_triggers() -> void:
	var cam := GameCamera.new()
	cam.rotate_duration = 0.0
	cam.zoom_fov = 0.05
	cam.handle_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	cam.handle_input(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	check_eq(cam.yaw_deg, 45.0, "LB rotates left once")
	cam.handle_input(_button(JOY_BUTTON_RIGHT_SHOULDER, true))
	check_eq(cam.yaw_deg, 315.0, "RB rotates right once")
	cam.handle_input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.4))
	check_eq(cam.zoom_fov, 0.05, "a light pull does not zoom")
	cam.handle_input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	var one_step := cam.zoom_fov
	check(one_step < 0.05, "RT zooms in")
	cam._process(0.1)
	check_eq(cam.zoom_fov, one_step, "held trigger waits before repeating")
	cam._process(0.1)
	check(cam.zoom_fov < one_step, "held trigger repeats after 0.18 s")
	cam.handle_input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	var stopped := cam.zoom_fov
	cam._process(0.5)
	check_eq(cam.zoom_fov, stopped, "released trigger stops")
	cam.handle_input(_motion(JOY_AXIS_TRIGGER_LEFT, 1.0))
	check(cam.zoom_fov > stopped, "LT zooms out")
	cam.pad_input_active = false
	cam.handle_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	check_eq(cam.yaw_deg, 315.0, "inactive pad does not rotate")
	cam.free()


func test_pad_cursor() -> void:
	var cursor := _PAD_CURSOR.new() as Node
	var sent: Array[InputEvent] = []
	cursor.sink = func(e: InputEvent) -> void: sent.append(e)
	cursor._input(_motion(JOY_AXIS_LEFT_X, 0.1))
	check(not cursor.active, "a stick inside the dead zone does not wake the cursor")
	cursor._input(_motion(JOY_AXIS_LEFT_X, 0.6))
	check(cursor.active, "the left stick wakes the cursor")
	var start: Vector2 = cursor.position
	cursor._process(0.1)
	var slow: float = cursor.position.x - start.x
	check(slow > 0.0, "left stick moves the pointer right")
	cursor.position = start
	cursor._input(_motion(JOY_AXIS_LEFT_X, 1.0))
	cursor._process(0.1)
	check(cursor.position.x - start.x > slow * 2.0, "full tilt is much faster than half")
	check(sent.size() == 2 and sent[0] is InputEventMouseMotion, "moving sends motion events so hover updates")
	sent.clear()
	cursor._input(_button(JOY_BUTTON_A, true))
	cursor._input(_button(JOY_BUTTON_A, false))
	check_eq(sent.size(), 2, "A sends press and release")
	if sent.size() == 2:
		var down := sent[0] as InputEventMouseButton
		var up := sent[1] as InputEventMouseButton
		check(down != null and down.pressed and down.button_index == MOUSE_BUTTON_LEFT and down.position == cursor.position,
				"A presses the left button at the pointer")
		check(up != null and not up.pressed and up.button_index == MOUSE_BUTTON_LEFT, "A releases it")
	sent.clear()
	cursor._input(_button(JOY_BUTTON_B, true))
	check((sent[0] as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT, "B is the right button")
	sent.clear()
	cursor._input(_button(JOY_BUTTON_START, true))
	check((sent[0] as InputEventKey).keycode == KEY_ESCAPE, "Start is Escape")
	# Our own warp echoes back at our position and is ignored; the real mouse elsewhere takes over.
	var echo := InputEventMouseMotion.new()
	echo.position = cursor.position
	cursor._input(echo)
	check(cursor.active, "the echo of our own warp is ignored")
	var real := InputEventMouseMotion.new()
	real.position = cursor.position + Vector2(40, 0)
	cursor._input(real)
	check(not cursor.active, "the real mouse idles the pad cursor")
	cursor.free()


func test_button_icons_for_xbox_and_steam_deck() -> void:
	check_eq(PadGlyphs.detect("1", []), PadGlyphs.DECK, "Steam sets SteamDeck=1 on a Deck")
	check_eq(PadGlyphs.detect("", ["Steam Deck Controller"]), PadGlyphs.DECK, "a pad that calls itself a Steam Deck")
	check_eq(PadGlyphs.detect("", ["Xbox Series Controller"]), PadGlyphs.XBOX, "an Xbox pad")
	check_eq(PadGlyphs.detect("", ["PS5 Controller"]), PadGlyphs.XBOX, "other pads show Xbox icons")
	check_eq(PadGlyphs.detect("", []), PadGlyphs.XBOX, "no pad yet")
	for set_name in [PadGlyphs.XBOX, PadGlyphs.DECK]:
		for button in PadGlyphs.BUTTONS:
			var tex := PadGlyphs.texture(button, set_name)
			check(tex != null and tex.get_width() == 100, "%s has its %s icon" % [set_name, button])
	check(PadGlyphs.texture("a", PadGlyphs.XBOX) != PadGlyphs.texture("a", PadGlyphs.DECK), "the sets differ")
	check_eq(PadGlyphs.texture("nope", PadGlyphs.XBOX), null, "an unknown button has none")
	check_eq(PadGlyphs.of_button(JOY_BUTTON_BACK), "view", "View is the Back button")
	check_eq(PadGlyphs.of_button(JOY_BUTTON_LEFT_SHOULDER), "lb", "the bumpers")

	var dir := "user://test_pad_prompts"
	DirAccess.make_dir_recursive_absolute(dir)
	var saved := UserSettings.path
	UserSettings.path = dir.path_join("settings.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	check_eq(UserSettings.pad_prompts(), PadGlyphs.AUTO, "Auto by default")
	UserSettings.set_pad_prompts(PadGlyphs.DECK)
	check_eq(PadGlyphs.family(), PadGlyphs.DECK, "the player's choice wins over detection")
	UserSettings.set_pad_prompts("ps5")
	check_eq(UserSettings.pad_prompts(), PadGlyphs.AUTO, "an unknown choice falls back to Auto")
	DirAccess.remove_absolute(UserSettings.path)
	UserSettings.path = saved


# --- Pad menus on the original HUD (PadMenus, through WorldView.handle_pad_input) ---


func _load_world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	if not bool(view.call("select_level", "Farmland")):
		check(false, "load Farmland")
		view.free()
		return null
	return view


static func _tap(view: Control, index: JoyButton) -> void:
	view.call("handle_pad_input", _button(index, true))
	view.call("handle_pad_input", _button(index, false))


# D-pad down held while `index` is tapped.
static func _chord(view: Control, index: JoyButton) -> void:
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, true))
	_tap(view, index)
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, false))


static func _focused(view: Control) -> UiWidget:
	return view.get("_pad_menus").focused


# Taps `index` until the highlight is on a widget named `prefix`... (at most `tries` times); true if it got there.
static func _tap_until(view: Control, index: JoyButton, prefix: String, tries := 8) -> bool:
	for i in tries:
		if _focused(view) != null and String(_focused(view).name).begins_with(prefix):
			return true
		_tap(view, index)
	return _focused(view) != null and String(_focused(view).name).begins_with(prefix)


func test_pad_menus_groups_and_build() -> void:
	var view := _load_world()
	if view == null:
		return
	var menus: Node = view.get("_pad_menus")
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var build := view.find_child("ingameui_buildmenu", true, false) as UiScreen
	var objects := view.find_child("ingameui_objectsmenu", true, false) as UiScreen
	var hire := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	_tap(view, JOY_BUTTON_X)
	check(build.visible and hud.widget("StucturesButton").selected, "X opens the build menu")
	check(menus.busy(), "an open pad menu keeps the pad from the camera and the pointer")
	check_eq(_focused(view), build.widget("academic_button"), "the highlight starts on the first group")
	check(build.widget("academic_button").pad_focused, "the highlighted widget knows it")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check(objects.visible and not build.visible and hud.widget("ObjectsButton").selected, "RB goes to Objects")
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check(build.visible and not objects.visible, "LB goes back to Buildings")
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check(hire.visible and not build.visible, "LB wraps round to Hire Staff")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check(build.visible and not hire.visible, "RB wraps back to Buildings")

	# A disabled widget is skipped: Administrative is passed over on the way down.
	build.widget("admin_button").disabled = true
	_tap(view, JOY_BUTTON_DPAD_DOWN)
	check_eq(_focused(view), build.widget("athletic_button"), "the d-pad skips a disabled widget")
	build.widget("admin_button").disabled = false
	_tap(view, JOY_BUTTON_DPAD_UP)
	check_eq(_focused(view), build.widget("admin_button"), "and lands on it once it is enabled")
	_tap(view, JOY_BUTTON_DPAD_UP)
	_tap(view, JOY_BUTTON_A)
	check(build.widget("Acad_English").visible, "A on Academic opens its row")
	_tap(view, JOY_BUTTON_DPAD_RIGHT)
	var first := _focused(view)
	check(first != null and String(first.name).begins_with("Acad_"), "d-pad right goes to the row's first icon")
	_tap(view, JOY_BUTTON_DPAD_RIGHT)
	var second := _focused(view)
	check(second != null and String(second.name).begins_with("Acad_") and second.canvas_origin.x > first.canvas_origin.x,
			"d-pad right again goes to the next building icon")
	_tap(view, JOY_BUTTON_DPAD_LEFT)
	_tap(view, JOY_BUTTON_A)
	check(build.widget("build_small").visible, "A on a building drops its sizes")
	_tap(view, JOY_BUTTON_DPAD_DOWN)
	check_eq(_focused(view), build.widget("build_small"), "d-pad down goes to the first size")
	_tap(view, JOY_BUTTON_B)
	check(build.visible and not build.widget("build_small").visible, "B closes the drop-down first")
	check(_focused(view) != null and _focused(view).visible, "the highlight stays on something shown")
	_tap(view, JOY_BUTTON_B)
	check(not build.visible and not menus.busy(), "B again closes the menu")

	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_A)
	_tap(view, JOY_BUTTON_DPAD_RIGHT)
	_tap(view, JOY_BUTTON_A)
	_tap(view, JOY_BUTTON_DPAD_DOWN)
	_tap(view, JOY_BUTTON_A)
	check(build.widget("build_button").visible, "A on a size shows its card")
	check(_tap_until(view, JOY_BUTTON_DPAD_RIGHT, "build_button"), "the card's build button is reachable")
	_tap(view, JOY_BUTTON_A)
	check((view.get("placement") as PlacementGhost).node != null, "A on the card starts placement")
	check(not build.visible and not menus.busy(), "the menu closes and the pad is the camera's again")
	view.free()


func test_pad_menus_lists_and_chords() -> void:
	var view := _load_world()
	if view == null:
		return
	var menus: Node = view.get("_pad_menus")
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	var staff := view.find_child("ingameui_allstaffmenu", true, false) as UiScreen
	var hire := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	# Hire a teacher with the pad, so the staff list has a row.
	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check_eq(_focused(view), hire.widget("teacher_button"), "Hire Staff starts on Teachers")
	_tap(view, JOY_BUTTON_A)
	check(_tap_until(view, JOY_BUTTON_DPAD_RIGHT, "hire") or _tap_until(view, JOY_BUTTON_DPAD_DOWN, "hire"),
			"the d-pad reaches the Hire button")
	_tap(view, JOY_BUTTON_A)
	var world: World = view.call("get_world")
	check(world.get_node_or_null("HireGhost") != null and not menus.busy(), "A on Hire starts drop-to-hire")
	var session: BuildSession = view.call("get_build_session")
	var nav: NavGrid = view.call("get_nav_grid")
	var point := session.grid.corner_of(nav.nearest_walkable(session.grid.size / 2)) + Vector2(0.5, 0.5)
	check(view.call("confirm_hire_at", Vector3(point.x, world.start_point().y, point.y)), "the teacher is hired")

	_tap(view, JOY_BUTTON_Y)
	check(staff.visible and hud.widget("StaffStatsButton").selected, "Y opens the staff list")
	_tap(view, JOY_BUTTON_A)
	check(staff.widget("highlight", 0).visible, "A on All Staff lists them")
	check(_tap_until(view, JOY_BUTTON_DPAD_LEFT, "highlight"), "the d-pad reaches the rows")
	var row := _focused(view)
	_tap(view, JOY_BUTTON_A)
	check(row.selected and (view.get("_stats_panels") as Node).get("person") != null, "A on a row selects that person")
	_tap(view, JOY_BUTTON_B)
	check(not staff.visible and not menus.busy(), "B closes the list")

	_chord(view, JOY_BUTTON_Y)
	check_eq(_focused(view), hud.widget("pause"), "d-pad down + Y highlights Pause")
	check(menus.busy(), "a chord highlight keeps A and B")
	_chord(view, JOY_BUTTON_Y)
	_chord(view, JOY_BUTTON_Y)
	check_eq(_focused(view), hud.widget("radial", 1), "and cycles through the speeds")
	_tap(view, JOY_BUTTON_A)
	check_eq(session.clock.speed, 2, "A picks 2x")
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.widget("ObjectivesButton"), "d-pad down + X highlights Objectives")
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.widget("HistoryButton"), "then History")
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.widget("ObjectivesButton"), "Full Screen is skipped while nothing is selected")
	_chord(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_A)
	var history: Node = view.get("_banner_history_dialog")
	check(history.is_open(), "A opens the banner history")
	_tap(view, JOY_BUTTON_B)
	check(_focused(view) == null and not menus.busy(), "B drops the highlight")
	view.free()


func test_pad_cursor_hands_off_to_menus() -> void:
	var view := _load_world()
	if view == null:
		return
	var menus: Node = view.get("_pad_menus")
	var cursor := _PAD_CURSOR.new() as Node
	var sent: Array[InputEvent] = []
	cursor.sink = func(e: InputEvent) -> void: sent.append(e)
	cursor.claims = menus.claims
	for pressed: bool in [true, false]:
		var a := _button(JOY_BUTTON_A, pressed)
		view.call("handle_pad_input", a)
		cursor._input(a)
	check(sent.size() == 2 and sent[0] is InputEventMouseButton, "with no menu open A is still a left click")
	sent.clear()
	_tap(view, JOY_BUTTON_X)
	for e: InputEvent in [_button(JOY_BUTTON_A, true), _button(JOY_BUTTON_A, false), _button(JOY_BUTTON_B, true),
			_motion(JOY_AXIS_LEFT_X, 1.0)]:
		view.call("handle_pad_input", e)
		cursor._input(e)
	check(sent.is_empty(), "with a pad menu open A, B and the left stick are the menu's")
	cursor.free()
	view.free()


func test_pad_menu_stick_repeats() -> void:
	var view := _load_world()
	if view == null:
		return
	var menus: Node = view.get("_pad_menus")
	var build := view.find_child("ingameui_buildmenu", true, false) as UiScreen
	var was_active: bool = PadCursor.active
	PadCursor.active = true  # a pad in use: the menus keep their highlight
	_tap(view, JOY_BUTTON_X)
	view.call("handle_pad_input", _motion(JOY_AXIS_LEFT_Y, 0.3))
	check_eq(_focused(view), build.widget("academic_button"), "a light tilt does not move the highlight")
	view.call("handle_pad_input", _motion(JOY_AXIS_LEFT_Y, 1.0))
	check_eq(_focused(view), build.widget("admin_button"), "the left stick moves the highlight at once")
	menus._process(0.2)
	check_eq(_focused(view), build.widget("admin_button"), "and waits before repeating")
	menus._process(0.2)
	check_eq(_focused(view), build.widget("athletic_button"), "then repeats while held")
	view.call("handle_pad_input", _motion(JOY_AXIS_LEFT_Y, 0.0))
	menus._process(1.0)
	check_eq(_focused(view), build.widget("athletic_button"), "letting go stops it")
	PadCursor.active = false
	menus._process(0.0)
	check(not menus.busy() and _focused(view) == null and build.visible, "the mouse takes over and the menu stays open")
	PadCursor.active = was_active
	view.free()
