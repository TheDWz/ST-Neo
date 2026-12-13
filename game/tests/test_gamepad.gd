extends TestCase
## Gamepad: right stick / shoulders / triggers drive GameCamera, the left stick and buttons drive PadCursor.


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
	var cursor := load("res://util/pad_cursor.gd").new() as Node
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
		check(down != null and down.pressed and down.button_index == MOUSE_BUTTON_LEFT and down.position == cursor.position, "A presses the left button at the pointer")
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
	for set in [PadGlyphs.XBOX, PadGlyphs.DECK]:
		for button in PadGlyphs.BUTTONS:
			var tex := PadGlyphs.texture(button, set)
			check(tex != null and tex.get_width() == 100, "%s has its %s icon" % [set, button])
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
