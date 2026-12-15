# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The modern UI's window kit and its first windows (docs/modern_ui.md, "Windows"): the pieces in all four themes,
## the student, staff and building windows showing the state they are given and reporting their buttons, the HUD
## hosting them, and the interface sounds of the HUD and the windows. No game data: states are made by hand.

var _heard: Array[String] = []


func _hud(id: String, scale_height := 720) -> ModernHud:
	var hud := ModernHud.new()
	hud.size = Vector2(scale_height * 16 / 9, scale_height)
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	hud.apply_theme(id)
	return hud


func _listen() -> void:
	_heard.clear()
	UiSounds.sink = func(sound: String) -> void: _heard.append(sound)


func _student(health := "Healthy") -> Dictionary:
	return {"kind": "student", "name": "Ann Pupil", "status": health, "where": "Math Room",
			"stats": [0.8, 0.25, 0.5, 1.0], "traits": [0.1, 0.2, 0.3, 0.4, 0.5, 0.6], "thought": "Your classrooms are nice.",
			"actions": [{"id": "cmd0", "label": "Send to nurse", "enabled": true},
				{"id": "cmd1", "label": "Goof Off", "enabled": false},
				{"id": "cmd2", "label": "Send to detention", "enabled": false},
				{"id": "cmd3", "label": "Expell", "enabled": true}]}


func _staff() -> Dictionary:
	return {"kind": "staff", "name": "Mr Teach", "role": "Teacher", "salary": "$400", "building": "Math Room",
			"stats": [0.3, 0.7, 0.9], "remarks": PackedStringArray(["Newest", "Older"]),
			"actions": [{"id": "pickUp", "label": "Move", "enabled": true}, {"id": "fire", "label": "Fire", "enabled": true}]}


func _building(decoration := false) -> Dictionary:
	var state := {"kind": "building", "decoration": decoration, "name": "Math Room", "condition": 0.75, "value": "$3,000",
			"actions": [{"id": "move", "label": "Move", "enabled": true}, {"id": "sell", "label": "Sell", "enabled": true}]}
	if not decoration:
		state.merge({"seats": "20", "staff": PackedStringArray(["Mr Teach ($400)"]),
				"students": PackedStringArray(["Ann", "Bob", "Cy"])})
	return state


func test_kit_pieces_build_in_every_theme_and_scale() -> void:
	for id in ModernTheme.ids:
		for height: int in [720, 1080]:
			var hud := _hud(id, height)
			var win := ModernWindow.new("School report", "Title", 640.0)
			hud.open_window(win)
			var bar := ModernWindow.StatRow.new("Skill")
			bar.set_value(0.4, "4")
			var trait_row := ModernWindow.TraitRow.new("Shy", "Outgoing")
			trait_row.value = 0.7
			var row := ModernWindow.ValueRow.new("Income", true)
			row.set_value("+$5", true)
			var tabs := win.tabs(PackedStringArray(["One", "Two", "Three"]))
			var toggle := win.toggle()
			var slider := ModernWindow.SliderRow.new(0.0, 10.0, 1.0, 3.0, func(v: float) -> String: return "%d%%" % (v * 10))
			var quote := ModernWindow.Quote.new("Hello there")
			var primary := win.primary("Go")
			for piece: Control in [bar, trait_row, row, tabs, toggle, slider, quote, primary, win.button("No")]:
				win.body.add_child(piece)
			hud.size = Vector2(height * 16 / 9, height)
			hud.apply_theme(id)
			var s := height / 720.0
			check_eq(win.kicker(), "SCHOOL REPORT", "%s@%d: the kicker is upper case" % [id, height])
			check_eq(win.title(), "Title", "title")
			check(is_equal_approx(win.size.x, 640.0 * s),
					"%s@%d: the window is 640 px x the scale wide, got %s" % [id, height, win.size.x])
			check(is_equal_approx(primary.custom_minimum_size.y, 44.0 * s),
					"%s@%d: buttons are 44 px tall at 720p" % [id, height])
			check(is_equal_approx(toggle.custom_minimum_size.x, 52.0 * s)
					and is_equal_approx(toggle.custom_minimum_size.y, 30.0 * s),
					"toggle is 52x30")
			check_eq(row.text(), "+$5", "the row's value")
			check_eq(slider.value_text(), "30%", "the slider shows its value")
			slider.slider.value = 5.0
			check_eq(slider.value_text(), "50%", "the slider follows its value")
			check_eq(trait_row.ends(), PackedStringArray(["Shy", "Outgoing"]), "trait ends")
			var picked := []
			tabs.selected.connect(func(i: int) -> void: picked.append(i))
			tabs.select(2)
			check_eq(picked, [2], "tabs report the choice")
			check_eq(tabs.index, 2, "tabs keep it")
			toggle.button_pressed = true
			check(toggle.button_pressed, "the toggle switches on")
			var closed := []
			win.closed.connect(func() -> void: closed.append(true))
			win.find_child("Close", true, false).pressed.emit()
			check_eq(closed.size(), 1, "the close button closes")
			check(hud.window() == null, "and the HUD drops the window")
			hud.free()


func test_student_window_shows_its_state_and_reports_commands() -> void:
	for id in ModernTheme.ids:
		var hud := _hud(id)
		var asked: Array[String] = []
		hud.window_action.connect(func(a: String) -> void: asked.append(a))
		hud.show_selection(_student())
		var win := hud.window() as ModernPersonWindow
		check(win != null and win.kind() == "student", id + ": a student opens the person window")
		check_eq(win.title(), "Ann Pupil", id + ": the name")
		check_eq(win.kicker(), "STUDENT", id + ": the kicker")
		check_eq(win.row_text("health"), "Healthy", id + ": health status")
		check_eq(win.row_text("where"), "Math Room", id + ": where they are")
		check_eq(win.bar(0).caption(), "Academics", id + ": first bar")
		check(is_equal_approx(win.bar(1).fraction(), 0.25), id + ": athletics bar")
		check(is_equal_approx(win.trait_row(3).value, 0.4), id + ": a personality trait")
		check_eq(win.thought(), "Your classrooms are nice.", id + ": the thought")
		check_eq(win.action_button("cmd0").text, "Send to nurse", id + ": the command's label")
		check(win.action_button("cmd1").disabled, id + ": a command that can't be used is disabled")
		win.action_button("cmd3").pressed.emit()
		win.action_button("cmd0").pressed.emit()
		check_eq(asked, ["cmd3", "cmd0"] as Array[String], id + ": the buttons report their commands")
		var again := _student("Sick")
		again["thought"] = ""
		hud.show_selection(again)
		check(hud.window() == win, id + ": the same kind of selection updates the window in place")
		check_eq(win.row_text("health"), "Sick", id + ": updated status")
		check_eq(win.thought(), "", id + ": no thought hides the box")
		hud.free()


func test_staff_window_shows_its_state_and_reports_actions() -> void:
	var hud := _hud("aero")
	var asked: Array[String] = []
	hud.window_action.connect(func(a: String) -> void: asked.append(a))
	hud.show_selection(_staff())
	var win := hud.window() as ModernPersonWindow
	check_eq(win.kind(), "staff", "staff opens the person window")
	check_eq(win.kicker(), "STAFF", "kicker")
	check_eq(win.row_text("role"), "Teacher", "job")
	check_eq(win.row_text("salary"), "$400", "salary")
	check_eq(win.row_text("building"), "Math Room", "building assigned")
	check_eq(win.bar(2).caption(), "Skill", "skill bar")
	check(is_equal_approx(win.bar(2).fraction(), 0.9), "skill value")
	check_eq(win.remarks(), "Newest\nOlder", "the comments, newest first")
	win.action_button("fire").pressed.emit()
	win.action_button("pickUp").pressed.emit()
	check_eq(asked, ["fire", "pickUp"] as Array[String], "fire and move are reported by their original names")
	var principal := _staff()
	principal["stats"] = []
	principal["remarks"] = PackedStringArray()
	hud.show_selection(principal)
	check(not win.bar(0).visible, "no bars for staff the original shows none for")
	check_eq(win.remarks(), "", "no comments hides the box")
	hud.show_selection(_student())
	check_eq((hud.window() as ModernPersonWindow).kind(), "student", "a student replaces a staff member")
	hud.free()


func test_building_window_shows_its_state_and_reports_actions() -> void:
	var hud := _hud("notebook")
	var asked: Array[String] = []
	hud.window_action.connect(func(a: String) -> void: asked.append(a))
	hud.show_selection(_building())
	var win := hud.window() as ModernBuildingWindow
	check(win != null, "a building opens the building window")
	check_eq(win.title(), "Math Room", "name")
	check(is_equal_approx(win.condition_bar().fraction(), 0.75), "condition")
	check_eq(win.row_text("value"), "$3,000", "sale value")
	check_eq(win.row_text("seats"), "20", "seats")
	check_eq(win.tab(), 0, "opens on the overview")
	win.select_tab(1)
	check_eq(win.tab(), 1, "the occupants tab")
	check_eq(win.lines("staff"), PackedStringArray(["Mr Teach ($400)"]), "staff list")
	check_eq(win.lines("students").size(), 3, "student list")
	var changed := _building()
	changed["students"] = PackedStringArray(["Ann", "Bob", "Cy", "Di"])
	hud.show_selection(changed)
	check_eq(win.lines("students").size(), 4, "the list follows the state")
	win.action_button("sell").pressed.emit()
	win.action_button("move").pressed.emit()
	check_eq(asked, ["sell", "move"] as Array[String], "sell and move")
	hud.show_selection(_building(true))
	var deco := hud.window() as ModernBuildingWindow
	check_eq(deco.kicker(), "DECORATION", "a decoration has its own window")
	check_eq(deco.tab(), 0, "and no occupants tab")
	hud.free()


func test_window_takes_the_build_cards_place_and_gives_it_back() -> void:
	var hud := _hud("glass")
	var closed := []
	hud.window_closed.connect(func() -> void: closed.append(true))
	hud.show_selection(_student())
	var win := hud.window()
	check(not hud.find_child("BuildingCard", true, false).visible, "the card is not shown under a window")
	check(is_equal_approx(win.position.x + win.size.x, hud.size.x - 16.0), "the window sits at the right edge, 16 px in")
	check(win.size.x == 440.0, "the student window is 440 px wide at 720p, got %s" % win.size.x)
	hud.close_selection()
	check(hud.window() == null and closed.is_empty(), "the world dropping the selection closes it quietly")
	hud.show_selection(_student())
	win = hud.window()
	win.closed.emit()
	check(hud.window() == null and closed.size() == 1, "the player closing it is reported")
	var modal := ModernWindow.new("Options", "Settings", 640.0)
	hud.open_window(modal, true)
	var dim := hud.find_child("Dim", true, false) as ColorRect
	check(dim != null and is_equal_approx(dim.color.a, 0.28), "a modal window dims the world 28 %")
	var bar := hud.find_child("TopBar", true, false) as Control
	check(modal.position.y >= bar.position.y + bar.size.y, "and sits below the top bar")
	check(is_equal_approx(modal.position.x + modal.size.x * 0.5, hud.size.x * 0.5), "centred")
	hud.close_window()
	check(hud.find_child("Dim", true, false) == null or hud.find_child("Dim", true, false).is_queued_for_deletion(),
			"the dim goes with it")
	hud.free()


func test_switching_theme_with_a_window_open_keeps_it() -> void:
	var hud := _hud("glass", 1080)
	hud.show_selection(_building())
	var win := hud.window() as ModernBuildingWindow
	win.select_tab(1)
	for id in ["aero", "chunky", "notebook", "glass"]:
		hud.apply_theme(id, 1)
		check(hud.window() == win, id + ": the window stays")
		check_eq(win.tab(), 1, id + ": on its tab")
		check_eq(win.title(), "Math Room", id + ": with its state")
		check(is_equal_approx(win.size.x, 440.0 * 1.5), id + ": at the scale of the window")
		hud.show_selection(_building())
		check(hud.window() == win, id + ": and updates in place")
	hud.free()


func test_hud_buttons_sound_like_the_originals() -> void:
	var hud := _hud("chunky")
	_listen()
	var speeds := {}
	for button in hud.find_children("*", "Button", true, false):
		speeds[(button as Button).tooltip_text] = button
	hud.show_state({"speed": 1})
	# Speed lamps are the original's "radial": the first is 1x, and the lamp already on is silent.
	(speeds["Speed 2x (2)"] as Button).mouse_entered.emit()
	(speeds["Speed 2x (2)"] as Button).pressed.emit()
	check_eq(_heard, ["alt_rollover", "ingame_downclick_b"] as Array[String], "the 2x lamp")
	_heard.clear()
	(speeds["Speed 1x (1)"] as Button).pressed.emit()
	check(_heard.is_empty(), "the lamp that is on is silent")
	(speeds["Pause (Space)"] as Button).pressed.emit()
	check(_heard.is_empty(), "pausing is silent (a guess in the table)")
	hud.show_state({"speed": 0})
	(speeds["Pause (Space)"] as Button).pressed.emit()
	check_eq(_heard, ["back"] as Array[String], "the click that unpauses")
	_heard.clear()
	(speeds["Newspaper"] as Button).mouse_entered.emit()
	(speeds["Newspaper"] as Button).pressed.emit()
	check_eq(_heard, ["alt_rollover_c", "downclick"] as Array[String], "a round button")
	_heard.clear()
	(speeds["Finances"] as Button).pressed.emit()
	check_eq(_heard, ["ingame_downclick_a"] as Array[String], "Finances is the original's Graphs button")
	_heard.clear()
	(speeds["Staff"] as Button).mouse_entered.emit()
	(speeds["Staff"] as Button).pressed.emit()
	check_eq(_heard, ["alt_rollover_c", "ingame_downclick_a"] as Array[String], "the rail's Staff is Hire Staff")
	_heard.clear()
	(speeds["Academic"] as Button).mouse_entered.emit()
	check_eq(_heard, ["alt_rollover_b"] as Array[String], "a category's hover")
	UiSounds.sink = Callable()
	hud.free()


func test_window_buttons_sound_only_with_an_original_counterpart() -> void:
	var hud := _hud("aero")
	_listen()
	hud.show_selection(_staff())
	var win := hud.window() as ModernPersonWindow
	win.action_button("fire").mouse_entered.emit()
	win.action_button("fire").pressed.emit()
	check_eq(_heard, ["ingame_rollover", "fire"] as Array[String], "Fire sounds like the original's fire")
	_heard.clear()
	win.find_child("Close", true, false).mouse_entered.emit()
	check_eq(_heard, ["ingame_rollover"] as Array[String], "Close hovers like the original's close")
	_heard.clear()
	hud.show_selection(_student())
	win = hud.window() as ModernPersonWindow
	win.action_button("cmd0").mouse_entered.emit()
	win.action_button("cmd0").pressed.emit()
	check(_heard.is_empty(), "the command buttons have no counterpart: silent")
	hud.show_selection(_building())
	var building := hud.window() as ModernBuildingWindow
	var tabs := building.find_children("*", "Button", true, false).filter(
			func(b: Node) -> bool: return (b as Button).text == "Occupants")
	(tabs[0] as Button).mouse_entered.emit()
	(tabs[0] as Button).pressed.emit()
	check_eq(_heard, ["alt_rollover", "turn"] as Array[String], "a tab sounds like the original's tab")
	_heard.clear()
	hud.show_selection(_building(true))
	var deco := hud.window() as ModernBuildingWindow
	deco.action_button("sell").pressed.emit()
	check_eq(_heard, ["sell"] as Array[String], "Sell on a decoration")
	var toggle := deco.toggle(PackedStringArray(["ingameui/decorationstats", "move"]))
	_heard.clear()
	toggle.mouse_entered.emit()
	check_eq(_heard, ["alt_rollover"] as Array[String], "a toggle with a counterpart hovers")
	var silent := deco.toggle()
	check(silent.get_signal_connection_list("mouse_entered").is_empty(), "a toggle without one is silent")
	UiSounds.sink = Callable()
	toggle.free()
	silent.free()
	hud.free()
