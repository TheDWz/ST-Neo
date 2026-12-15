extends TestCase
## Touch: TouchInput's gestures and long press, what the cameras and the build bar do with them, and that a
## mouse still works as before.

const _TouchScript := preload("res://util/touch_input.gd")


static func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e


static func _drag(index: int, pos: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = relative
	return e


static func _click(index: MouseButton, pos: Vector2, pressed: bool, device := 0) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = pressed
	e.position = pos
	e.device = device
	return e


## A fresh recogniser (not the autoload) recording what it reports.
class Recorder extends RefCounted:
	var touch: Node
	var pans: Array = []  # [relative, fingers]
	var pinches: Array[float] = []
	var twists: Array[int] = []
	var longs: Array[Vector2] = []
	var sent: Array[InputEvent] = []
	var ended := 0

	func _init() -> void:
		touch = _TouchScript.new()
		touch.sink = func(e: InputEvent) -> void: sent.append(e)
		touch.pan.connect(func(r: Vector2, n: int) -> void: pans.append([r, n]))
		touch.pinch.connect(func(f: float) -> void: pinches.append(f))
		touch.twist.connect(func(d: int) -> void: twists.append(d))
		touch.long_pressed.connect(func(p: Vector2) -> void: longs.append(p))
		touch.ended.connect(func() -> void: ended += 1)

	func input(e: InputEvent) -> void:
		touch._input(e)


func test_one_finger_pans_only_past_the_slop() -> void:
	UiMetrics.dpi_override = 170.0  # 1.5 mm is 10 px
	var r := Recorder.new()
	r.input(_touch(0, Vector2(100, 100), true))
	r.input(_drag(0, Vector2(105, 100), Vector2(5, 0)))
	check(r.pans.is_empty(), "a small wobble is not a pan")
	check(r.touch.is_tap(), "...and still a tap")
	r.input(_drag(0, Vector2(120, 100), Vector2(15, 0)))
	check_eq(r.pans.size(), 1, "past the slop it pans")
	check_eq(r.pans[0], [Vector2(20, 0), 1], "the first report carries the travel so far, so nothing jumps")
	r.input(_drag(0, Vector2(130, 110), Vector2(10, 10)))
	check_eq(r.pans[1], [Vector2(10, 10), 1], "then each drag's own relative")
	check(not r.touch.is_tap(), "a pan is not a tap")
	r.input(_touch(0, Vector2(130, 110), false))
	check_eq(r.ended, 1, "lifting the last finger ends the gesture")
	check(is_equal_approx(_TouchScript.slop(), 10.0 * 170.0 / 169.33333), "the slop is 1.5 mm")
	UiMetrics.dpi_override = 0.0
	r.touch.free()


func test_pinch_and_two_finger_pan() -> void:
	var r := Recorder.new()
	r.input(_touch(0, Vector2(100, 100), true))
	r.input(_touch(1, Vector2(200, 100), true))
	r.input(_drag(1, Vector2(250, 100), Vector2(50, 0)))
	check_eq(r.pinches.size(), 1, "a finger moving apart is a pinch")
	check(is_equal_approx(r.pinches[0], 1.5), "100 px apart to 150 px is a factor of 1.5")
	check_eq(r.pans[0], [Vector2(25, 0), 2], "each of the two fingers carries half the midpoint's travel")
	check(r.twists.is_empty(), "moving along the line is no twist")
	r.input(_drag(1, Vector2(200, 100), Vector2(-50, 0)))
	check(is_equal_approx(r.pinches[1], 1.0 / 1.5), "back together")
	check(not r.touch.is_tap(), "two fingers are no tap")
	r.input(_touch(1, Vector2(200, 100), false))
	r.input(_touch(0, Vector2(100, 100), false))
	check_eq(r.ended, 1, "ended once, when the last finger left")
	r.touch.free()


func test_twist_fires_once_past_thirty_degrees() -> void:
	var r := Recorder.new()
	r.input(_touch(0, Vector2(0, 0), true))
	r.input(_touch(1, Vector2(100, 0), true))
	# Swing the second finger round the first in 10-degree steps.
	var angle := 0.0
	for i in 5:
		angle += deg_to_rad(10.0)
		var to := Vector2(cos(angle), sin(angle)) * 100.0
		var from := Vector2(cos(angle - deg_to_rad(10.0)), sin(angle - deg_to_rad(10.0))) * 100.0
		r.input(_drag(1, to, to - from))
	check_eq(r.twists, [1] as Array[int], "50 degrees clockwise on the screen: one twist, not one per step")
	# A second gesture twists again, the other way.
	r.input(_touch(1, Vector2(100, 0), false))
	r.input(_touch(0, Vector2(0, 0), false))
	r.input(_touch(0, Vector2(0, 0), true))
	r.input(_touch(1, Vector2(100, 0), true))
	r.input(_drag(1, Vector2(100, 0).rotated(deg_to_rad(-35.0)), Vector2(-5, -57)))
	check_eq(r.twists, [1, -1] as Array[int], "the next gesture can twist the other way")
	r.touch.free()


func test_long_press_sends_a_right_click() -> void:
	var r := Recorder.new()
	r.input(_touch(0, Vector2(40, 60), true))
	r.touch._process(0.3)
	check(r.sent.is_empty(), "0.3 s is not a long press")
	r.touch._process(0.3)
	check_eq(r.longs, [Vector2(40, 60)] as Array[Vector2], "0.6 s is")
	check_eq(r.sent.size(), 3, "a pointer move, then the right button down and up")
	if r.sent.size() == 3:
		var down := r.sent[1] as InputEventMouseButton
		var up := r.sent[2] as InputEventMouseButton
		check(down.button_index == MOUSE_BUTTON_RIGHT and down.pressed and down.position == Vector2(40, 60),
				"right press at the finger")
		check(up.button_index == MOUSE_BUTTON_RIGHT and not up.pressed, "right release")
	r.touch._process(1.0)
	check_eq(r.sent.size(), 3, "only once per press")
	check(not r.touch.is_tap(), "a long press is not a tap")
	r.touch.free()
	# A finger that moved, or a second finger, is no long press.
	r = Recorder.new()
	r.input(_touch(0, Vector2(40, 60), true))
	r.input(_drag(0, Vector2(80, 60), Vector2(40, 0)))
	r.touch._process(1.0)
	check(r.sent.is_empty(), "a moving finger does not long-press")
	r.touch.free()
	r = Recorder.new()
	r.input(_touch(0, Vector2(40, 60), true))
	r.input(_touch(1, Vector2(90, 60), true))
	r.input(_touch(1, Vector2(90, 60), false))
	r.touch._process(1.0)
	check(r.sent.is_empty(), "nor does a finger that had company")
	r.touch.free()


func test_active_follows_the_last_device() -> void:
	var r := Recorder.new()
	check(not r.touch.active, "idle at the start")
	r.input(_click(MOUSE_BUTTON_LEFT, Vector2(5, 5), true, InputEvent.DEVICE_ID_EMULATION))
	check(r.touch.active, "Godot's mouse-from-touch click means a finger")
	r.input(_touch(0, Vector2(5, 5), true))
	r.input(_click(MOUSE_BUTTON_LEFT, Vector2(5, 5), false))
	check(r.touch.active, "a mouse event echoing the finger's own spot (touch emulated from the mouse) changes nothing")
	r.input(_click(MOUSE_BUTTON_LEFT, Vector2(300, 5), true))
	check(not r.touch.active, "a real mouse elsewhere takes over")
	r.input(_touch(0, Vector2(9, 9), true))
	check(r.touch.active, "a finger takes it back")
	r.touch.free()


func test_game_camera_touch() -> void:
	var cam := GameCamera.new()
	cam.rotate_duration = 0.0
	cam.zoom_fov = 0.05
	cam.target = Vector3.ZERO
	cam.drag_pan(Vector2(100, 0))
	check(cam.target.dot(cam._horizontal_right()) < 0.0, "dragging the ground right moves the view left")
	cam.touch_pinch(2.0)
	check(is_equal_approx(cam.zoom_fov, 0.025), "spreading zooms in, continuously")
	cam.touch_pinch(1000.0)
	check_eq(cam.zoom_fov, cam.min_fov, "...down to min_fov")
	cam.touch_pinch(0.0001)
	check_eq(cam.zoom_fov, cam.max_fov, "...and out to max_fov")
	cam.touch_twist(1)
	check_eq(cam.yaw_deg, 45.0, "a clockwise twist rotates left once")
	cam.touch_twist(-1)
	check_eq(cam.yaw_deg, 315.0, "a counter-clockwise one rotates right")
	cam.free()


func test_orbit_camera_touch() -> void:
	var cam := OrbitCamera.new()
	cam.distance = 10.0
	cam._on_touch_pinch(2.0)
	check_eq(cam.distance, 10.0, "a pinch that began elsewhere does nothing")
	cam.handle_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, true, InputEvent.DEVICE_ID_EMULATION))
	var touch := _TouchScript.new()
	touch.active = true
	cam._touch_on_view = true
	cam._on_touch_pinch(2.0)
	check_eq(cam.distance, 5.0, "spreading brings the model closer")
	var before := cam.target
	cam._on_touch_pan(Vector2(10, 0), 2)
	check(cam.target != before, "two fingers pan")
	before = cam.target
	cam._on_touch_pan(Vector2(10, 0), 1)
	check_eq(cam.target, before, "one finger orbits instead (its emulated mouse)")
	cam._on_touch_ended()
	cam._on_touch_pinch(2.0)
	check_eq(cam.distance, 5.0, "lifting the fingers ends the gesture")
	touch.free()
	cam.free()


func test_build_bar_buttons() -> void:
	var bar := TouchBuildBar.new()
	var log: Array[String] = []
	bar.rotate_pressed.connect(func() -> void: log.append("rotate"))
	bar.place_pressed.connect(func() -> void: log.append("place"))
	bar.cancel_pressed.connect(func() -> void: log.append("cancel"))
	var buttons := bar.find_children("*", "Button", true, false)
	check_eq(buttons.size(), 4, "Rotate, Place, Cancel and the keep toggle")
	for b: Button in buttons:
		if b.toggle_mode:
			check(not bar.keep_placing, "keep placing starts off")
			b.button_pressed = true
			check(bar.keep_placing, "the toggle is shift-click")
		else:
			b.pressed.emit()
	check_eq(log, ["rotate", "place", "cancel"] as Array[String], "each button says what it is")
	bar.set_modern_theme(ModernTheme.make("glass"))
	check(bar.theme != null and bar.theme.has_meta("modern"), "takes a modern theme")
	bar.set_modern_theme(null)
	check(bar.theme != null and not bar.theme.has_meta("modern"), "or the flat one")
	bar.free()


func _world_view() -> Control:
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
	(view.call("get_build_session") as BuildSession).unlocks_enforced = false
	return view


func test_tap_moves_the_ghost_and_the_bar_places() -> void:
	var view: Control = await _world_view()
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var touch: Node = TouchInput
	check(bool(view.call("begin_placement", "SodaMachineA")), "placing a soda machine")
	var money := session.ledger.money
	var placement := view.get("placement") as PlacementGhost
	var cell_before: Vector2i = placement.cell
	var spot := Vector2(view.get("_viewport_container").size) * 0.3
	touch.active = true
	touch._input(_click(MOUSE_BUTTON_LEFT, spot, true, InputEvent.DEVICE_ID_EMULATION))
	touch._input(_touch(0, spot, true))
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, spot, true, InputEvent.DEVICE_ID_EMULATION))
	check_eq(placement.cell, cell_before, "the press alone moves nothing: the finger may be about to pan")
	touch._input(_click(MOUSE_BUTTON_LEFT, spot, false, InputEvent.DEVICE_ID_EMULATION))
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, spot, false, InputEvent.DEVICE_ID_EMULATION))
	touch._input(_touch(0, spot, false))
	check(placement.cell != cell_before, "a tap moves the ghost")
	check_eq(session.ledger.money, money, "...and does not place")
	check(placement.node != null, "the ghost stays")

	var bar: TouchBuildBar = view.get("_touch_bar")
	view.call("_sync_touch_bar")
	check(bar.visible, "the bar shows while placing, after touch")
	var rot: int = placement.rot
	_press(bar, "Rotate")
	check_eq(placement.rot, (rot + 1) % 4, "Rotate turns the ghost")
	_press(bar, "Place")
	check(session.ledger.money < money, "Place places")
	view.call("_sync_touch_bar")
	check(not bar.visible, "the bar goes with the ghost")

	check(bool(view.call("begin_placement", "SodaMachineA")), "placing again")
	view.call("_sync_touch_bar")
	_press(bar, "Cancel")
	check(placement.node == null, "Cancel drops the ghost")
	touch.active = false
	view.call("_sync_touch_bar")
	check(not bar.visible, "no bar for a mouse")
	view.free()


func test_pause_banner_asks_for_a_tap_and_a_tap_resumes() -> void:
	var view: Control = await _world_view()
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	if hud == null:
		skip("no original HUD in this import")
		view.free()
		return
	var touch: Node = TouchInput
	var subtitle := hud.text_label("pause_subtitle")
	var overlay := hud.widget("pause_overlay")
	touch.active = false
	hud.widget("radial", 0).pressed.emit()
	hud.widget("pause").pressed.emit()
	check(overlay.visible and subtitle.text.contains("SPACEBAR"), "a mouse sees the original's text: " + subtitle.text)
	check_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "...and the banner takes its clicks")
	touch.active = true
	view.call("_refresh_hud_speed", 0)
	check_eq(subtitle.text, "tap to continue", "a finger sees ours")
	check_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "...and a tap on the banner reaches the world")
	var spot := Vector2(view.get("_viewport_container").size) * 0.3
	touch._input(_click(MOUSE_BUTTON_LEFT, spot, true, InputEvent.DEVICE_ID_EMULATION))
	touch._input(_touch(0, spot, true))
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, spot, true, InputEvent.DEVICE_ID_EMULATION))
	check_eq(session.clock.speed, 0, "the press alone does not resume")
	touch._input(_click(MOUSE_BUTTON_LEFT, spot, false, InputEvent.DEVICE_ID_EMULATION))
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, spot, false, InputEvent.DEVICE_ID_EMULATION))
	touch._input(_touch(0, spot, false))
	check(session.clock.speed > 0, "a tap on the world resumes")
	check(not overlay.visible and subtitle.text.is_empty(), "...and takes the banner down")
	touch.active = false
	view.free()


func test_long_press_rotates_the_ghost_and_mouse_still_places() -> void:
	var view: Control = await _world_view()
	if view == null:
		return
	var session: BuildSession = view.call("get_build_session")
	var touch: Node = TouchInput
	check(bool(view.call("begin_placement", "SodaMachineA")), "placing")
	var placement := view.get("placement") as PlacementGhost
	var rot: int = placement.rot
	touch.active = true
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_RIGHT, Vector2(50, 50), true, InputEvent.DEVICE_ID_EMULATION))
	check_eq(placement.rot, (rot + 1) % 4, "the long press's right click rotates the ghost")
	view.call("_on_touch_long_pressed", Vector2.ZERO)
	check(view.get("_touch_tip"), "and asks for the HUD tooltip")
	touch.active = false
	var money := session.ledger.money
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	# The click reads the pointer's position: slide the camera so that spot is the lot's middle.
	var cam: GameCamera = view.call("get_camera")
	cam.bounds = AABB()  # the pointer is at the top edge, far from the lot: the camera must be free to go there
	var viewport: SubViewport = view.get("_viewport")
	var at := viewport.get_mouse_position()
	var under: Vector3 = view.call("_ground_point_at", at)
	cam.focus(cam.target + Vector3(mid_2d.x, 0, mid_2d.y) - Vector3(under.x, 0, under.z))
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, at, true))
	check(session.ledger.money < money, "a mouse click still places at once")
	check(placement.node == null, "...and frees the ghost without shift")
	view.free()


func test_two_fingers_pan_the_world_camera() -> void:
	var view: Control = await _world_view()
	if view == null:
		return
	var cam: GameCamera = view.call("get_camera")
	var touch: Node = TouchInput
	touch.active = true
	cam.target = Vector3.ZERO
	view.call("_on_touch_pan", Vector2(30, 0), 2)
	check_eq(cam.target, Vector3.ZERO, "a gesture that did not begin on the view does not move it")
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, Vector2(300, 300), true, InputEvent.DEVICE_ID_EMULATION))
	view.call("_on_touch_pan", Vector2(30, 0), 2)
	check(cam.target != Vector3.ZERO, "one that did, pans")
	view.call("_on_touch_ended")
	cam.target = Vector3.ZERO
	view.call("_on_touch_pan", Vector2(30, 0), 2)
	check_eq(cam.target, Vector3.ZERO, "and stops when the fingers lift")
	touch.active = false
	view.free()


func test_one_finger_paints_two_pan() -> void:
	var view: Control = await _world_view()
	if view == null:
		return
	var cam: GameCamera = view.call("get_camera")
	var touch: Node = TouchInput
	view.call("begin_paint", "path", 0)
	touch.active = true
	view.call("_on_viewport_gui_input", _click(MOUSE_BUTTON_LEFT, Vector2(300, 300), true, InputEvent.DEVICE_ID_EMULATION))
	var painter := view.get("painter") as GroundPainter
	check(painter.stroking, "a finger begins a stroke on touching down")
	cam.target = Vector3.ZERO
	view.call("_on_touch_pan", Vector2(30, 0), 1)
	check_eq(cam.target, Vector3.ZERO, "and one finger does not pan")
	touch._input(_touch(0, Vector2(300, 300), true))
	touch._input(_touch(1, Vector2(340, 300), true))
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.device = InputEvent.DEVICE_ID_EMULATION
	motion.position = Vector2(310, 300)
	view.call("_on_viewport_gui_input", motion)
	check(not painter.stroking, "a second finger ends the stroke")
	view.call("_on_touch_pan", Vector2(30, 0), 2)
	check(cam.target != Vector3.ZERO, "and two fingers pan")
	touch._input(_touch(1, Vector2(340, 300), false))
	touch._input(_touch(0, Vector2(300, 300), false))
	touch.active = false
	view.free()


func _press(bar: TouchBuildBar, label: String) -> void:
	for b: Button in bar.find_children("*", "Button", true, false):
		if b.text == label:
			b.pressed.emit()
			return
	check(false, "bar has a %s button" % label)


func test_long_press_on_a_hud_button_does_not_press_it() -> void:
	var touch: Node = TouchInput
	var button := UiWidget.new()
	button.kind = "button"
	button.set("_hovered", true)
	var presses: Array[int] = [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	touch.active = true
	touch.set("_moved", false)  # the previous test's pan leaves these set
	touch.set("_multi", false)
	touch.set("_long", true)
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, true, InputEvent.DEVICE_ID_EMULATION))
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, false, InputEvent.DEVICE_ID_EMULATION))
	check_eq(presses[0], 0, "lifting after a long press (the tooltip) does not press the button")
	touch.set("_long", false)
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, true, InputEvent.DEVICE_ID_EMULATION))
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, false, InputEvent.DEVICE_ID_EMULATION))
	check_eq(presses[0], 1, "a tap does")
	touch.active = false
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, true))
	button._gui_input(_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, false))
	check_eq(presses[0], 2, "and so does a mouse click")
	button.free()


func _motion(pos: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.position = pos
	e.global_position = pos
	e.relative = relative
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e


## What Godot does for a finger: the emulated mouse press, then the touch; then drags and motions; then both lifts.
func _finger(root: Viewport, path: Array[Vector2], lift := true) -> void:
	var mouse := _click(MOUSE_BUTTON_LEFT, path[0], true, InputEvent.DEVICE_ID_EMULATION)
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mouse)  # the engine sends the emulated mouse first
	root.push_input(_touch(0, path[0], true))
	for i in range(1, path.size()):
		root.push_input(_drag(0, path[i], path[i] - path[i - 1]))
		root.push_input(_motion(path[i], path[i] - path[i - 1]))
	if lift:
		root.push_input(_click(MOUSE_BUTTON_LEFT, path[-1], false, InputEvent.DEVICE_ID_EMULATION))
		root.push_input(_touch(0, path[-1], false))


func test_a_finger_drag_scrolls_over_buttons_and_a_tap_presses() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	UiMetrics.dpi_override = 170.0  # a slop of 10 px
	var vp := SubViewport.new()  # the headless window is 64 px wide
	vp.size = Vector2i(600, 400)
	var scroll := TouchScroll.new()
	vp.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(20, 20)
	scroll.size = Vector2(200, 300)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var presses: Array[int] = []
	for i in 20:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 50)
		b.pressed.connect(func() -> void: presses.append(i))
		column.add_child(b)
	tree.root.add_child(vp)
	await tree.process_frame
	await tree.process_frame
	_finger(vp, [Vector2(100, 120)])  # button 1 spans y 70-120 from the container's top at 20
	check_eq(presses, [1] as Array[int], "a tap presses the button")
	check_eq(scroll.scroll_vertical, 0, "and does not scroll")
	_finger(vp, [Vector2(100, 145), Vector2(100, 140)])  # inside the slop
	check_eq(presses, [1, 2] as Array[int], "a wobble inside the slop is still a tap")
	_finger(vp, [Vector2(100, 200), Vector2(100, 190), Vector2(100, 160), Vector2(100, 150)])
	check_eq(scroll.scroll_vertical, 50, "a drag over a button scrolls by the finger's travel")
	check_eq(presses, [1, 2] as Array[int], "and does not press the button it started on")
	_finger(vp, [Vector2(100, 150), Vector2(100, 200)])
	check_eq(scroll.scroll_vertical, 0, "dragging down scrolls back")
	_finger(vp, [Vector2(500, 200), Vector2(500, 100)])
	check_eq(scroll.scroll_vertical, 0, "a finger that landed outside does nothing")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(100, 100)
	wheel.global_position = wheel.position
	vp.push_input(wheel)
	check(scroll.scroll_vertical > 0, "the mouse wheel still scrolls")
	UiMetrics.dpi_override = 0.0
	vp.free()


func test_touch_scroll_keeps_the_engines_drag_off_a_touch_screen() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var vp := SubViewport.new()
	var scroll := TouchScroll.new()
	vp.add_child(scroll)
	tree.root.add_child(vp)
	await tree.process_frame
	# On a device the engine drags from these; they are taken so only TouchScroll's own drag scrolls.
	for e: InputEvent in [_click(MOUSE_BUTTON_LEFT, Vector2(5, 5), true, InputEvent.DEVICE_ID_EMULATION),
			_motion(Vector2(5, 9), Vector2(0, 4)), _touch(0, Vector2(5, 5), true), _drag(0, Vector2(5, 9), Vector2(0, 4))]:
		scroll.gui_input.emit(e)
		check(vp.is_input_handled(), "%s is taken" % e.get_class())
		vp.push_input(InputEventKey.new())  # a new event clears the flag
	scroll.gui_input.emit(_click(MOUSE_BUTTON_WHEEL_DOWN, Vector2(5, 5), true))
	check(not vp.is_input_handled(), "the wheel is left alone")
	scroll.gui_input.emit(_click(MOUSE_BUTTON_LEFT, Vector2(5, 5), true))
	check(not vp.is_input_handled(), "and so is a real mouse click")
	vp.free()
