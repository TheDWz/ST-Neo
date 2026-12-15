# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## M12-C: the modern UI with a pad. X opens the rail's categories, Y the top bar's windows, LB / RB step through a
## group, the d-pad moves Godot focus through the open card or window, A presses and B goes back; d-pad down + X / Y
## cycle chord highlights. The buttons take focus only while a pad is in use. Pad input is synthesized joypad events.


static func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e


static func _tap(view: Control, index: JoyButton) -> void:
	view.call("handle_pad_input", _button(index, true))
	view.call("handle_pad_input", _button(index, false))


# D-pad down held while `index` is tapped.
static func _chord(view: Control, index: JoyButton) -> void:
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, true))
	_tap(view, index)
	view.call("handle_pad_input", _button(JOY_BUTTON_DPAD_DOWN, false))


static func _focused(view: Control) -> Control:
	return view.get("_pad_menus").focused


# Taps `index` until the highlight is on a control named `wanted` (at most `tries` times); true if it got there.
static func _tap_until(view: Control, index: JoyButton, wanted: String, tries := 20) -> bool:
	for i in tries:
		if _focused(view) != null and _focused(view).name == wanted:
			return true
		_tap(view, index)
	return _focused(view) != null and _focused(view).name == wanted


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


func _flow(theme: String) -> void:
	var view := await _world(theme)
	if view == null:
		return
	var menus: Node = view.get("_pad_menus")
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var card := hud.find_child("BuildingCard", true, false) as Control
	var label := theme + ": "

	# X opens the first rail category on its first building; RB and LB step, LB wraps round to Staff.
	_tap(view, JOY_BUTTON_X)
	check_eq(hud.category(), "academic", label + "X opens the first category")
	check(menus.busy(), label + "an open pad menu keeps the pad from the camera and the pointer")
	var first := _focused(view)
	check(first != null and card.is_ancestor_of(first) and first.has_focus(),
			label + "the highlight starts in the card, on Godot focus")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check_eq(hud.category(), "admin", label + "RB goes to the next category")
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check_eq(hud.category(), "academic", label + "LB goes back")
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check(hud.dialog() is ModernHireWindow and hud.category() == "",
			label + "LB wraps round to Staff, which opens the hire window")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check_eq(hud.category(), "academic", label + "RB wraps back to the first category")

	# The d-pad walks the card to its Place button, and A starts placing.
	check(_tap_until(view, JOY_BUTTON_DPAD_DOWN, "PlaceButton"), label + "the d-pad reaches the card's Place button")
	check(_focused(view).has_focus(), label + "which has Godot focus")
	_tap(view, JOY_BUTTON_A)
	var placement := view.get("placement") as PlacementGhost
	check(placement.def != null and placement.node != null, label + "A on it starts placement")
	check(hud.category() == "" and not menus.busy(), label + "the card closes and the pad is the camera's again")
	view.call("cancel_placement")

	# B closes the card.
	_tap(view, JOY_BUTTON_X)
	check_eq(hud.category(), "academic", label + "X opens it again")
	_tap(view, JOY_BUTTON_B)
	check(hud.category() == "" and not menus.busy(), label + "B closes it")
	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_X)
	check(hud.category() == "" and not menus.busy(), label + "X again closes it")

	# Y opens the top bar's first window; RB and LB go along the actions; B closes.
	_tap(view, JOY_BUTTON_Y)
	check(hud.window() is ModernSchoolWindow and menus.busy(), label + "Y opens the School window")
	check(_focused(view) != null and hud.window().is_ancestor_of(_focused(view)), label + "with the highlight in it")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check(hud.window() is ModernNewspaperWindow, label + "RB goes to the Newspaper")
	_tap(view, JOY_BUTTON_RIGHT_SHOULDER)
	check(hud.window() is ModernFinancesWindow, label + "then Finances")
	_tap(view, JOY_BUTTON_B)
	check(hud.window() == null and not menus.busy(), label + "B closes the window")
	_tap(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check(hud.dialog() is ModernSettingsWindow, label + "LB wraps round to Options, a dialog")
	_tap(view, JOY_BUTTON_B)
	check(hud.dialog() == null and not menus.busy(), label + "B closes it")

	# The chords: d-pad down + X highlights Objectives, then History (the ticker, while a message shows).
	var sim: SchoolSim = view.call("get_school_sim")
	sim.banners.ticker.current = "A message"
	view.call("step", 0.0)
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.get("_actions")["objectives"], label + "d-pad down + X highlights Objectives")
	check(menus.busy() and _focused(view).has_focus(), label + "a chord highlight keeps A and B, on Godot focus")
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.get("_ticker"), label + "then History")
	_chord(view, JOY_BUTTON_X)
	check_eq(_focused(view), hud.get("_actions")["objectives"], label + "and round again")
	_tap(view, JOY_BUTTON_A)
	check(hud.window() is ModernObjectivesWindow, label + "A opens Objectives")
	check(_focused(view) != null and hud.window().is_ancestor_of(_focused(view)),
			label + "and the highlight moves into it")
	_tap(view, JOY_BUTTON_B)
	check(hud.window() == null and not menus.busy(), label + "B closes it")
	_chord(view, JOY_BUTTON_X)
	_chord(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_A)
	check(hud.window() is ModernHistoryWindow, label + "A on History opens the message history")
	_tap(view, JOY_BUTTON_B)
	check(hud.window() == null and not menus.busy(), label + "B closes it")

	# d-pad down + Y: Pause, 1x, 2x, 3x, Newspaper; A presses, so the speed changes only then.
	var session: BuildSession = view.call("get_build_session")
	session.clock.speed = 1
	var speeds: Dictionary = hud.get("_speed_buttons")
	_chord(view, JOY_BUTTON_Y)
	check_eq(_focused(view), speeds[0], label + "d-pad down + Y highlights Pause")
	_chord(view, JOY_BUTTON_Y)
	_chord(view, JOY_BUTTON_Y)
	check_eq(_focused(view), speeds[2], label + "and cycles through the speeds")
	check_eq(session.clock.speed, 1, label + "without changing the speed")
	_tap(view, JOY_BUTTON_A)
	check_eq(session.clock.speed, 2, label + "A picks 2x")
	_chord(view, JOY_BUTTON_Y)
	_chord(view, JOY_BUTTON_Y)
	check_eq(_focused(view), hud.get("_actions")["newspaper"], label + "the Newspaper is last")
	_chord(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_A)
	check_eq(session.clock.speed, 0, label + "A on Pause pauses")
	_tap(view, JOY_BUTTON_B)
	check(_focused(view) == null and not menus.busy(), label + "B drops the highlight")
	_done(view)


func test_modern_pad_menus_chunky() -> void:
	await _flow("chunky")


func test_modern_pad_menus_glass() -> void:
	await _flow("glass")


func test_modern_buttons_are_focusable_only_while_a_pad_is_in_use() -> void:
	var view := await _world("chunky")
	if view == null:
		return
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var rail := hud.get("_rail_buttons") as Dictionary
	hud.sync_pad_focus()
	check_eq((rail["academic"] as Button).focus_mode, Control.FOCUS_ALL, "a pad in use: the rail's buttons take focus")
	_tap(view, JOY_BUTTON_X)
	var chip := _focused(view)
	check(chip != null and chip.focus_mode == Control.FOCUS_ALL, "and so do the card's, made after")
	PadCursor.active = false  # the mouse moved
	hud.sync_pad_focus()
	view.get("_pad_menus")._process(0.0)
	for b: Node in hud.find_children("*", "BaseButton", true, false):
		if (b as BaseButton).focus_mode != Control.FOCUS_NONE:
			check(false, "%s keeps focus with the mouse" % b.name)
	check(hud.get_viewport().gui_get_focus_owner() == null, "no focus ring is left behind")
	check(hud.category() == "academic" and not view.get("_pad_menus").busy(), "the card stays open and the pad lets go")
	var window := (Engine.get_main_loop() as SceneTree).root
	var window_size := window.size
	window.size = Vector2i(1280, 720)  # give the layout a screen to click on
	await (Engine.get_main_loop() as SceneTree).process_frame
	await (Engine.get_main_loop() as SceneTree).process_frame
	var rail_button := rail["admin"] as Button
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = rail_button.get_global_rect().get_center()
	click.pressed = true
	hud.get_viewport().push_input(click)
	click.pressed = false
	hud.get_viewport().push_input(click)
	check_eq(hud.category(), "admin", "a mouse click on a rail button still opens its category")
	check(not rail_button.has_focus(), "without leaving it focused")
	window.size = window_size
	_done(view)


func test_modern_themes_draw_a_focus_ring() -> void:
	for id in ModernTheme.ids:
		for accent in 3:
			var theme := ModernTheme.make(id, accent, 1.0)
			for type_name in ["Button", "SelectedButton", "RoundButton", "RailButton", "AccentButton", "TabButton"]:
				var ring := theme.get_stylebox("focus", type_name)
				check(ring is ModernStyle and (ring as ModernStyle).kind == ModernStyle.RING, "%s %s has a ring" % [id, type_name])
				if ring is ModernStyle:
					check_eq((ring as ModernStyle).base.border_color, ModernTheme.accent_color(id, accent),
							"%s's ring is its accent" % id)
			check(theme.get_stylebox("focus", "ModernTicker") is ModernStyle, "%s: the ticker pill has one too" % id)
			check(theme.get_stylebox("focus", "HSlider") is ModernStyle, "%s: so does a slider" % id)


func test_pad_focus_helper_switches_buttons_and_panels() -> void:
	var root := Control.new()
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	var panel := ModernPanel.new(true)
	panel.set_meta("pad_press", func() -> void: pass)
	var field := LineEdit.new()  # a text field takes focus whatever the input
	root.add_child(button)
	root.add_child(panel)
	root.add_child(field)
	ModernStyle.set_pad_focus(root, true)
	check_eq(button.focus_mode, Control.FOCUS_ALL, "a button takes focus for the pad")
	check_eq(panel.focus_mode, Control.FOCUS_ALL, "so does a panel that presses with the pad")
	ModernStyle.set_pad_focus(root, false)
	check_eq(button.focus_mode, Control.FOCUS_NONE, "and gives it back")
	check_eq(panel.focus_mode, Control.FOCUS_NONE, "panel too")
	check_eq(field.focus_mode, Control.FOCUS_ALL, "a text field is left as it is")
	root.free()


func test_the_first_pad_press_wakes_the_pad() -> void:
	var view := await _world("chunky")
	if view == null:
		return
	PadCursor.active = false  # nothing from the pad yet
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	Input.parse_input_event(_button(JOY_BUTTON_X, true))
	Input.parse_input_event(_button(JOY_BUTTON_X, false))
	await (Engine.get_main_loop() as SceneTree).process_frame
	await (Engine.get_main_loop() as SceneTree).process_frame
	check_eq(hud.category(), "academic", "X from a cold start opens the first category")
	check(PadCursor.active and view.get("_pad_menus").busy(), "and the pad is awake, so its highlight stays")
	_done(view)
