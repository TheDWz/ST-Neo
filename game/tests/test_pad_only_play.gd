# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## M12-F1: a whole game with only a pad, in the original UI and in Chunky. Only synthesized joypad button and motion
## events go in, through WorldView._input (and, as the engine does for events the view leaves, PadCursor's pointer).
## No begin_placement / confirm_placement / hire / camera call: the tests read state to check, and step frames.

const _STEER_TILT := 0.9  # how far the stick is pushed toward the target
const _PAN_SPEED := 34.0  # m/s the view pans at the stick tilt used (measured)
const _STEER_DT := 0.1  # one frame of the camera's pan, s
const _STEER_CLOSE := 0.4  # m from the view's centre the target counts as under it

## The screens the play-through runs at: widescreen, and the Steam Deck's.
const _SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 800)]

var _window := Vector2i(64, 64)


static func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = pressed
	return e


static func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


static func _fake_pad() -> Array:
	return [0]


# One event into the view, as the engine delivers it.
func _send(view: Control, e: InputEvent) -> void:
	view.call("_input", e)


# One event for a screen the pad menus step aside from (a dialog): the view first, then PadCursor's fake pointer, as
# the engine passes on what the view leaves.
func _send_pointer(view: Control, e: InputEvent) -> void:
	view.call("_input", e)
	PadCursor._input(e)


# A, tapped on a dialog: PadCursor turns it into a click at the pointer.
func _click(view: Control) -> void:
	_send_pointer(view, _button(JOY_BUTTON_A, true))
	_send_pointer(view, _button(JOY_BUTTON_A, false))


func _tap(view: Control, index: JoyButton) -> void:
	_send(view, _button(index, true))
	_send(view, _button(index, false))


# D-pad down held while `index` is tapped.
func _chord(view: Control, index: JoyButton) -> void:
	_send(view, _button(JOY_BUTTON_DPAD_DOWN, true))
	_tap(view, index)
	_send(view, _button(JOY_BUTTON_DPAD_DOWN, false))


func _focused(view: Control) -> Control:
	return (view.get("_pad_menus") as Node).focused


func _name_of(c: Control) -> String:
	return "" if c == null else String(c.name)


# D-pad `index` taps (at most `tries`) until the highlight is on a control whose name starts with `prefix`.
func _tap_until(view: Control, index: JoyButton, prefix: String, tries := 8) -> bool:
	for i in tries:
		if _name_of(_focused(view)).begins_with(prefix):
			return true
		_tap(view, index)
	return _name_of(_focused(view)).begins_with(prefix)


# Tries the four d-pad directions in turn (down, right, up, left) until the highlight reaches `prefix`.
func _walk_to(view: Control, prefix: String) -> bool:
	for direction: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]:
		if _tap_until(view, direction, prefix, 6):
			return true
	return false


# Like _walk_to, for a modern Button by its text.
func _walk_to_text(view: Control, text: String) -> bool:
	for direction: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]:
		for i in 6:
			var f := _focused(view)
			if f is Button and (f as Button).text == text:
				return true
			_tap(view, direction)
	return _focused(view) is Button and (_focused(view) as Button).text == text


# A couple of real frames, as pass between a player's presses: the modern screens lay themselves out on them. The
# headless mouse sits in the window's corner: with a pad in use the view must not edge-pan to it.
func _settle(view: Control) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cam: GameCamera = view.call("get_camera")
	var at := cam.target
	await tree.process_frame
	await tree.process_frame
	check_eq(cam.target, at, "the mouse in a corner does not pan the view while a pad is in use")


func _world(theme: String, size: Vector2i) -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	_window = tree.root.size
	tree.root.size = size  # the headless window is 64 x 64, too small to lay the screens out
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	tree.root.add_child(view)
	check(bool(view.call("select_level", "Farmland")), "Farmland loads")
	view.call("set_ui_theme", theme)
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	view.connected_pads = _fake_pad
	PadCursor.active = true
	return view


func _done(view: Control) -> void:
	(Engine.get_main_loop() as SceneTree).root.size = _window
	PadCursor.active = false
	PadCursor.suspended = false
	view.free()


# One frame: the view's _process (the tool follows the centre) and the camera's pan.
func _frame(view: Control, dt := _STEER_DT) -> void:
	var cam: GameCamera = view.call("get_camera")
	view.call("_process", 0.0)
	cam.call("_process", dt)
	view.call("_process", 0.0)


# The stick push (screen directions, y down) that moves the view toward `cell`, and the ground distance left (m).
func _toward(view: Control, session: BuildSession, cell: Vector2i) -> Array:
	var centre: Vector2 = view.call("_pad_centre")
	var under: Vector3 = view.call("_ground_point_at", centre)
	var right: Vector3 = view.call("_ground_point_at", centre + Vector2(40, 0))
	var up: Vector3 = view.call("_ground_point_at", centre + Vector2(0, -40))
	var at := session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	var delta := at - Vector2(under.x, under.z)
	var rx := Vector2(right.x - under.x, right.z - under.z)
	var ry := Vector2(up.x - under.x, up.z - under.z)
	# delta = a * rx + b * ry
	var det := rx.x * ry.y - rx.y * ry.x
	var a := (delta.x * ry.y - delta.y * ry.x) / det
	var b := (rx.x * delta.y - rx.y * delta.x) / det
	return [Vector2(a, -b), delta.length()]


# Pushes the left stick toward `cell` frame by frame until it is under the view's centre; true if it got there.
# While a pad menu is open the left stick moves the highlight, so only call this once the tool owns the view.
func _steer(view: Control, session: BuildSession, cell: Vector2i, frames := 200) -> bool:
	var ok := false
	var cam: GameCamera = view.call("get_camera")
	var speed := _PAN_SPEED
	for i in frames:
		var way := _toward(view, session, cell)
		if float(way[1]) <= _STEER_CLOSE:
			ok = true
			break
		var push: Vector2 = (way[0] as Vector2).normalized() * _STEER_TILT


		_send(view, _axis(JOY_AXIS_LEFT_X, push.x))
		_send(view, _axis(JOY_AXIS_LEFT_Y, push.y))
		# A short frame near the target, so the view does not overshoot; the pan speed is learned from the last frame.
		var dt := clampf(0.7 * float(way[1]) / speed, 0.002, _STEER_DT)
		var from := cam.target
		_frame(view, dt)
		speed = maxf(cam.target.distance_to(from) / dt, 1.0)
	_send(view, _axis(JOY_AXIS_LEFT_X, 0.0))
	_send(view, _axis(JOY_AXIS_LEFT_Y, 0.0))
	_frame(view, 0.0)
	return ok


# The cell nearest the view's centre where `def` can be placed and whose middle the view can be panned to (the
# camera stays inside the map's bounds).
func _free_spot(view: Control, session: BuildSession, def: BuildingDef) -> Vector2i:
	var cam: GameCamera = view.call("get_camera")
	var under: Vector3 = view.call("_ground_point_at", view.call("_pad_centre"))
	var from := session.grid.cell_at(Vector2(under.x, under.z))
	var half := session.footprint(def).cell_size(0) / 2
	var best := Vector2i(-1, -1)
	var best_d := INF
	for x in range(2, session.grid.size.x - 2):
		for y in range(2, session.grid.size.y - 2):
			var c := Vector2i(x, y)
			var mid := session.grid.corner_of(c + half) + Vector2(0.5, 0.5)
			var d := Vector2(c - from).length()
			if d < best_d \
					and Rect2(cam.bounds.position.x, cam.bounds.position.z, cam.bounds.size.x, cam.bounds.size.z).has_point(mid) \
					and session.check(def, c, 0).is_empty():
				best = c
				best_d = d
	return best


# --- Build ---

# Steers the placing ghost (a portable classroom) onto open ground with the left stick, then A places it.
func _place_where_free(view: Control, label: String) -> void:
	var session: BuildSession = view.call("get_build_session")
	var def: BuildingDef = (view.get("placement") as PlacementGhost).def
	check(def != null, label + ": a building is being placed")
	if def == null:
		return
	var spot := _free_spot(view, session, def)
	check(spot.x >= 0, label + ": open ground exists")
	var fp := session.footprint(def)
	check(_steer(view, session, spot + fp.cell_size(0) / 2), label + ": the stick moved the view over open ground")
	var money := session.ledger.money
	var ids := session.placed_ids().size()
	_tap(view, JOY_BUTTON_A)
	check(session.ledger.money < money,
			label + ": A placed it and money went down ($%d -> $%d)" % [money, session.ledger.money])
	check_eq(session.placed_ids().size(), ids + 1, label + ": the building exists")
	check_eq(session.def_of(session.placed_ids()[-1]).id, def.id, label + ": and it is the classroom picked")
	check(def.group == "academic" and def.classification_icon.to_lower() == "portable", label + ": a portable classroom")


func _original_build_portable(size: Vector2i) -> void:
	var view: Control = await _world("original", size)
	if view == null:
		return
	var build := view.find_child("ingameui_buildmenu", true, false) as UiScreen
	_tap(view, JOY_BUTTON_X)
	check(build.visible, "original: X opens the Buildings menu")
	_tap(view, JOY_BUTTON_A)  # Academic
	_tap(view, JOY_BUTTON_DPAD_RIGHT)  # the row's first classroom
	_tap(view, JOY_BUTTON_A)  # drops its sizes
	_tap(view, JOY_BUTTON_DPAD_DOWN)  # Portable
	_tap(view, JOY_BUTTON_A)
	check(_walk_to(view, "build_button"), "original: the d-pad reaches the card's build button")
	_tap(view, JOY_BUTTON_A)
	_place_where_free(view, "original")
	_done(view)


func _chunky_build_portable(size: Vector2i) -> void:
	var view: Control = await _world("chunky", size)
	if view == null:
		return
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	_tap(view, JOY_BUTTON_X)
	check_eq(hud.category(), "academic", "chunky: X opens the first rail category")
	await _settle(view)
	_tap(view, JOY_BUTTON_A)  # the first family chip, a portable
	await _settle(view)
	check(_walk_to_text(view, "Small"), "chunky: the d-pad reaches the card's Small size")
	_tap(view, JOY_BUTTON_A)
	await _settle(view)
	check(_walk_to_text(view, "Place building"), "chunky: the d-pad reaches the card's Place button")
	_tap(view, JOY_BUTTON_A)
	_place_where_free(view, "chunky")
	_done(view)


# --- Hire ---

# A cell with free ground round it that the view can be panned to, nearest the view's centre.
func _free_cell(view: Control, session: BuildSession) -> Vector2i:
	var cam: GameCamera = view.call("get_camera")
	var under: Vector3 = view.call("_ground_point_at", view.call("_pad_centre"))
	var from := session.grid.cell_at(Vector2(under.x, under.z))
	var box := Rect2(cam.bounds.position.x, cam.bounds.position.z, cam.bounds.size.x, cam.bounds.size.z)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for x in range(8, session.grid.size.x - 8):
		for y in range(8, session.grid.size.y - 8):
			var c := Vector2i(x, y)
			var d := Vector2(c - from).length()
			if d >= best_d or not box.has_point(session.grid.corner_of(c)):
				continue
			var clear := true
			for dx in range(-2, 7):  # a row of free ground for the brush too
				for dy in range(-2, 3):
					clear = clear and session.grid.state(c + Vector2i(dx, dy)) == LotGrid.FREE
			if clear:
				best = c
				best_d = d
	return best


func _hire_where_free(view: Control, label: String) -> void:
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	check(view.get("_hiring_candidate") != null, label + ": a candidate is being hired")
	var cell := _free_cell(view, session)
	check(cell.x >= 0, label + ": open ground exists")
	check(_steer(view, session, cell), label + ": the stick moved the view over open ground")
	var staff := sim.staff.size()
	_tap(view, JOY_BUTTON_A)
	check_eq(sim.staff.size(), staff + 1, label + ": A hired them at the centre")
	check(sim.staff.size() > staff and sim.staff[-1].type.type == "Teacher", label + ": and they are a teacher")


func _original_hire_teacher(size: Vector2i) -> void:
	var view: Control = await _world("original", size)
	if view == null:
		return
	var hire := view.find_child("ingameui_hiremenu", true, false) as UiScreen
	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)  # Buildings -> wraps to Hire Staff
	check(hire.visible, "original: LB from Buildings wraps round to Hire Staff")
	check_eq(_name_of(_focused(view)), "teacher_button", "original: the menu starts on Teachers")
	_tap(view, JOY_BUTTON_A)
	check(_walk_to(view, "hire"), "original: the d-pad reaches the Hire button")
	_tap(view, JOY_BUTTON_A)
	_hire_where_free(view, "original")
	_done(view)


func _chunky_hire_teacher(size: Vector2i) -> void:
	var view: Control = await _world("chunky", size)
	if view == null:
		return
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)  # the first category wraps round to Staff
	check(hud.dialog() is ModernHireWindow, "chunky: LB wraps round to the Staff hire window")
	await _settle(view)
	var rows := (hud.dialog() as ModernHireWindow).get("_rows") as Node
	_tap(view, JOY_BUTTON_DPAD_DOWN)
	check(_focused(view) != null and rows.is_ancestor_of(_focused(view)),
			"chunky: Down from the tabs reaches the first candidate")
	_tap(view, JOY_BUTTON_A)  # picks them
	await _settle(view)
	check(_walk_to_text(view, "Hire"), "chunky: the d-pad reaches the Hire button")
	_tap(view, JOY_BUTTON_A)
	_hire_where_free(view, "chunky")
	_done(view)


# --- Paint ---

# Paints with the tool in hand: A is held while the left stick moves the view along the ground, then let go.
func _paint_a_stroke(view: Control, label: String) -> void:
	var session: BuildSession = view.call("get_build_session")
	var painter := view.get("painter") as GroundPainter
	check(not String(painter.kind).is_empty(), label + ": a paving tool is on")
	var cell := _free_cell(view, session)
	check(cell.x >= 0, label + ": open ground exists")
	check(_steer(view, session, cell), label + ": the stick moved the view over open ground")
	var money := session.ledger.money
	var painted := _path_cells(session)
	_send(view, _button(JOY_BUTTON_A, true))  # held
	check(bool(view.get("_pad_painting")), label + ": A held starts a stroke")
	check(_steer(view, session, cell + Vector2i(4, 0)), label + ": the stick carries the view 4 cells along")
	_send(view, _button(JOY_BUTTON_A, false))
	var spent := money - session.ledger.money
	var cost := session.ground_cost(String(painter.kind))
	check(cost > 0 and spent >= 3 * cost, label + ": 3 or more cells were painted (spent $%d, $%d each)" % [spent, cost])
	check(_path_cells(session) - painted >= 3,
			label + ": 3 or more path cells now exist (%d -> %d)" % [painted, _path_cells(session)])
	check(not bool(view.get("_pad_painting")), label + ": letting go ends the stroke")
	_frame(view, 0.0)
	_steer(view, session, cell + Vector2i(6, 0))
	check_eq(money - session.ledger.money, spent, label + ": and nothing more is painted")


func _path_cells(session: BuildSession) -> int:
	var n := 0
	for x in session.grid.size.x:
		for y in session.grid.size.y:
			n += int(String(session.ground.tile_at(Vector2i(x, y)).get("kind", "")) == GroundTiles.PATH)
	return n


func _original_paint_path(size: Vector2i) -> void:
	var view: Control = await _world("original", size)
	if view == null:
		return
	var paths := view.find_child("ingameui_pathsmenu", true, false) as UiScreen
	_tap(view, JOY_BUTTON_X)
	for i in 3:
		_tap(view, JOY_BUTTON_RIGHT_SHOULDER)  # Objects, Landscape, Paths
	check(paths != null and paths.visible, "original: RB three times reaches Paths")
	check(_name_of(_focused(view)).begins_with("Path1"), "original: the menu opens with the highlight on a path swatch")
	_tap(view, JOY_BUTTON_A)
	check_eq((view.get("painter") as GroundPainter).kind, GroundTiles.PATH,
			"original: A on the swatch takes the path brush")
	check(not paths.visible and not view.get("_pad_menus").busy(),
			"original: and closes the Paths menu, giving the view back")
	_paint_a_stroke(view, "original")
	_done(view)


func _chunky_paint_path(size: Vector2i) -> void:
	var view: Control = await _world("chunky", size)
	if view == null:
		return
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	_tap(view, JOY_BUTTON_X)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check_eq(hud.category(), "paths", "chunky: LB twice reaches Paths")
	await _settle(view)
	var win := view.find_children("*", "ModernPathsWindow", true, false)
	var swatch: Button = (win[0] as ModernPathsWindow).swatch("path0")
	var tries := 0
	while _focused(view) != swatch and tries < 12:
		_tap(view, JOY_BUTTON_DPAD_DOWN)
		tries += 1
	check(_focused(view) == swatch, "chunky: the d-pad reaches a path swatch")
	_tap(view, JOY_BUTTON_A)
	check_eq((view.get("painter") as GroundPainter).kind, GroundTiles.PATH, "chunky: A on a swatch takes the path brush")
	check(hud.category() == "" and not view.get("_pad_menus").busy(),
			"chunky: and closes the Paths card, giving the view back")
	_paint_a_stroke(view, "chunky")
	_done(view)


# --- Pause ---

func _pause_flow(theme: String, size: Vector2i) -> void:
	var view: Control = await _world(theme, size)
	if view == null:
		return
	var label := theme + ": "
	var session: BuildSession = view.call("get_build_session")
	var original := theme == "original"
	var hud := view.get("_modern_hud") as ModernHud
	var panel := view.get("_pad_panel") as PadControlsPanel
	_tap(view, JOY_BUTTON_BACK)  # View
	check_eq(session.clock.speed, 0, label + "View pauses")
	var shown := panel.visible if original else hud.dialog() is ModernPadControlsWindow
	check(shown, label + "the controls popup shows")
	_tap(view, JOY_BUTTON_B)
	shown = panel.visible if original else hud.dialog() is ModernPadControlsWindow
	check(not shown, label + "B hides the popup")
	check_eq(session.clock.speed, 0, label + "and the game stays paused")
	_tap(view, JOY_BUTTON_BACK)
	check(session.clock.speed > 0, label + "View resumes")
	_done(view)


func _original_pause(size: Vector2i) -> void:
	await _pause_flow("original", size)


func _chunky_pause(size: Vector2i) -> void:
	await _pause_flow("chunky", size)


# --- Save ---

# The pad reaches Save Game from the Y group's Options menu.
func _open_save_dialog(view: Control, dialog: Object) -> void:
	_tap(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)  # the first right-hand menu wraps round to Options
	_tap(view, JOY_BUTTON_A)  # Save Game
	check(dialog.is_open(), "original: A on Save Game opens the Save dialog")


func _original_save(size: Vector2i) -> void:
	var view: Control = await _world("original", size)
	if view == null:
		return
	var saved_dir := SaveGame.dir
	SaveGame.dir = TestCase.tmp_dir().path_join("pad_only_%d" % Time.get_ticks_usec())
	SaveGame.save("NewSave", "Farmland", 1, 0, 0, {"marker": "mine"})
	var before := FileAccess.get_file_as_bytes(SaveGame.path_of("NewSave"))
	var dialog = view.get("_save_dialog")
	var screen := view.get("_save_screen") as UiScreen
	_open_save_dialog(view, dialog)
	check_eq(String(dialog.get("_name")), "NewSave 2", "original: the name is the next free one")
	check(_focused(view) != null and screen.is_ancestor_of(_focused(view)), "original: the highlight is on the dialog")
	check(_walk_to(view, "back"), "original: the d-pad reaches CANCEL")
	check(_walk_to(view, "hilite"), "original: the d-pad reaches the saved-games list")
	_tap(view, JOY_BUTTON_B)
	check(not dialog.is_open(), "original: B cancels the dialog")
	check(not FileAccess.file_exists(SaveGame.path_of("NewSave 2")), "original: and nothing was saved")
	_open_save_dialog(view, dialog)
	check(_walk_to(view, "save"), "original: the d-pad reaches SAVE")
	_tap(view, JOY_BUTTON_A)
	check(not dialog.is_open(), "original: A on SAVE saves and closes the dialog")
	check(FileAccess.file_exists(SaveGame.path_of("NewSave 2")), "original: it saved as NewSave 2")
	check_eq(FileAccess.get_file_as_bytes(SaveGame.path_of("NewSave")), before,
			"original: and NewSave was not overwritten")
	SaveGame.dir = saved_dir
	_done(view)


# Opening the dialog, A at once saves the default name: the highlight starts on SAVE.
func _original_save_default(size: Vector2i) -> void:
	var view: Control = await _world("original", size)
	if view == null:
		return
	var saved_dir := SaveGame.dir
	SaveGame.dir = TestCase.tmp_dir().path_join("pad_only_d_%d" % Time.get_ticks_usec())
	var dialog = view.get("_save_dialog")
	_open_save_dialog(view, dialog)
	_tap(view, JOY_BUTTON_A)
	check(not dialog.is_open() and FileAccess.file_exists(SaveGame.path_of("NewSave")),
			"original: A on the dialog's first highlight saves the default name")
	SaveGame.dir = saved_dir
	_done(view)


func _chunky_save(size: Vector2i) -> void:
	var view: Control = await _world("chunky", size)
	if view == null:
		return
	var hud := view.find_child("ModernHud", true, false) as ModernHud
	var saved_dir := SaveGame.dir
	SaveGame.dir = TestCase.tmp_dir().path_join("pad_only_c_%d" % Time.get_ticks_usec())
	SaveGame.save("NewSave", "Farmland", 1, 0, 0, {"marker": "mine"})
	var before := FileAccess.get_file_as_bytes(SaveGame.path_of("NewSave"))
	_tap(view, JOY_BUTTON_Y)
	_tap(view, JOY_BUTTON_LEFT_SHOULDER)
	check(hud.dialog() is ModernSettingsWindow, "chunky: LB from the first top-bar window wraps round to Options")
	await _settle(view)
	check(_walk_to_text(view, "Save Game"), "chunky: the d-pad reaches Save Game")
	_tap(view, JOY_BUTTON_A)
	check(hud.dialog() is ModernSaveWindow, "chunky: A opens the Save window")
	await _settle(view)
	check_eq((hud.dialog() as ModernSaveWindow).name_text(), "NewSave 2", "chunky: the name is the next free one")
	check(_walk_to_text(view, "Save"), "chunky: the d-pad reaches Save")
	_tap(view, JOY_BUTTON_A)
	check(FileAccess.file_exists(SaveGame.path_of("NewSave 2")), "chunky: A saved it as NewSave 2")
	check_eq(FileAccess.get_file_as_bytes(SaveGame.path_of("NewSave")), before, "chunky: and NewSave was not overwritten")
	SaveGame.dir = saved_dir
	_done(view)


func test_original_build_portable() -> void:
	for size in _SIZES:
		print("  original_build_portable at %dx%d" % [size.x, size.y])
		await _original_build_portable(size)


func test_chunky_build_portable() -> void:
	for size in _SIZES:
		print("  chunky_build_portable at %dx%d" % [size.x, size.y])
		await _chunky_build_portable(size)


func test_original_hire_teacher() -> void:
	for size in _SIZES:
		print("  original_hire_teacher at %dx%d" % [size.x, size.y])
		await _original_hire_teacher(size)


func test_chunky_hire_teacher() -> void:
	for size in _SIZES:
		print("  chunky_hire_teacher at %dx%d" % [size.x, size.y])
		await _chunky_hire_teacher(size)


func test_original_paint_path() -> void:
	for size in _SIZES:
		print("  original_paint_path at %dx%d" % [size.x, size.y])
		await _original_paint_path(size)


func test_chunky_paint_path() -> void:
	for size in _SIZES:
		print("  chunky_paint_path at %dx%d" % [size.x, size.y])
		await _chunky_paint_path(size)


func test_original_save() -> void:
	for size in _SIZES:
		print("  original_save at %dx%d" % [size.x, size.y])
		await _original_save(size)


func test_chunky_save() -> void:
	for size in _SIZES:
		print("  chunky_save at %dx%d" % [size.x, size.y])
		await _chunky_save(size)


func test_original_pause() -> void:
	for size in _SIZES:
		print("  original_pause at %dx%d" % [size.x, size.y])
		await _original_pause(size)


func test_chunky_pause() -> void:
	for size in _SIZES:
		print("  chunky_pause at %dx%d" % [size.x, size.y])
		await _chunky_pause(size)


func test_edge_pan_follows_the_pad() -> void:
	var view: Control = await _world("original", _SIZES[0])
	if view == null:
		return
	var cam: GameCamera = view.call("get_camera")
	view.call("_process", 0.0)
	check(not cam.edge_pan_active, "with a pad in use the mouse at an edge does not pan the view")
	PadCursor.active = false  # the mouse moved
	view.call("_process", 0.0)
	check(cam.edge_pan_active, "and it pans again once the mouse is used")
	_done(view)


func test_original_save_default() -> void:
	for size in _SIZES:
		await _original_save_default(size)
