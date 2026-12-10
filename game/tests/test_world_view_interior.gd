extends TestCase
## Integration test for WorldView interior entry/exit: selecting a placed building,
## "Inside" button and open_interior(), Escape and Back button exit, unchanged map camera,
## and live simulation stepping while inside.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


func test_world_view_interior_entry_exit_and_sim() -> void:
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
	check(session != null, "BuildSession exists")
	if session == null:
		view.free()
		return

	var world: World = view.call("get_world")
	var cam: GameCamera = view.call("get_camera")
	var mid_2d := session.grid.corner_of(session.grid.size / 2)
	var math_pt := Vector3(mid_2d.x, world.start_point().y, mid_2d.y)
	var soda_pt := Vector3(mid_2d.x + 25.0, world.start_point().y, mid_2d.y)

	# Place a classroom (has interior) and a soda machine (no interior).
	check(bool(view.call("begin_placement", "Math_Small")), "begin_placement Math_Small")
	view.call("set_ghost_ground_point", math_pt)
	var math_id: int = int(view.call("confirm_placement", false))
	check(math_id > 0, "placed Math_Small")

	check(bool(view.call("begin_placement", "SodaMachineA")), "begin_placement SodaMachineA")
	view.call("set_ghost_ground_point", soda_pt)
	var soda_id: int = int(view.call("confirm_placement", false))
	check(soda_id > 0, "placed SodaMachineA")

	# Selecting SodaMachineA shows info panel without Inside button and refuses open_interior().
	var sel_soda: int = int(view.call("select_building_at", soda_pt))
	check_eq(sel_soda, soda_id, "select_building_at finds SodaMachineA")
	var info_panel := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel") as PanelContainer
	var inside_btn := view.get_node("MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/Buttons/InsideButton") as Button
	check(info_panel.visible, "BuildingInfoPanel visible for selected building")
	check(not inside_btn.visible, "Inside button hidden for building without interior")
	check(not bool(view.call("open_interior", soda_id)), "open_interior refuses building without interior")
	check(not bool(view.call("is_interior_open")), "interior remains closed")

	# Move the map camera to a non-default pose so we can verify it returns unchanged.
	cam.zoom_in()
	cam.rotate_left()
	cam.finish_rotation()
	cam.pan_step(Vector2(0.5, -0.3), 1.0)
	var cam_target_before := cam.target
	var cam_yaw_before := cam.yaw_deg
	var cam_fov_before := cam.zoom_fov
	var cam_xf_before := cam.transform

	# Selecting Math_Small enables Inside button; pressing it enters the interior view.
	var sel_math: int = int(view.call("select_building_at", math_pt))
	check_eq(sel_math, math_id, "select_building_at finds Math_Small")
	check(inside_btn.visible and not inside_btn.disabled, "Inside button enabled for Math_Small")
	inside_btn.pressed.emit()

	check(bool(view.call("is_interior_open")), "Inside button opens interior view")
	check_eq(int(view.call("get_interior_building_id")), math_id, "interior tracks open building id")
	var iview: InteriorView = view.call("get_interior_view")
	var vp_container := view.get_node("MarginContainer/VBoxContainer/Content/ViewportContainer") as Control
	var build_panel := view.get_node("MarginContainer/VBoxContainer/Content/BuildPanel") as Control
	check(iview.visible, "InteriorView is visible")
	check(not vp_container.visible, "map ViewportContainer hidden while inside")
	check(not build_panel.visible, "BuildPanel hidden while inside")
	check(iview.is_room_in_frustum(), "interior camera sees Math_Small")

	# Simulation keeps advancing while inside; TopBar controls route to interior, not map camera.
	var sim_time_before := session.clock.total_seconds
	view.call("step", 5.0)
	view.call("step", 5.0)
	check(session.clock.total_seconds > sim_time_before + 9.0, "clock advances while inside interior")

	var top_zoom_in := view.get_node("MarginContainer/VBoxContainer/TopBar/ZoomInButton") as Button
	var top_rot_r := view.get_node("MarginContainer/VBoxContainer/TopBar/RotateRightButton") as Button
	var iview_cam_before := iview.get_camera_index()
	top_zoom_in.pressed.emit()
	top_rot_r.pressed.emit()
	if iview.get_camera_count() > 1:
		check(iview.get_camera_index() != iview_cam_before, "TopBar Rotate R cycles interior camera")

	# Back button returns to the map with the camera unchanged.
	var back_btn := iview.get_node("MarginContainer/VBoxContainer/TopBar/BackButton") as Button
	back_btn.pressed.emit()
	check(not bool(view.call("is_interior_open")), "Back button closes interior view")
	check(vp_container.visible, "map ViewportContainer restored on Back")
	check(build_panel.visible, "BuildPanel restored on Back")
	check(cam.target.is_equal_approx(cam_target_before), "camera target unchanged after Back")
	check(absf(cam.yaw_deg - cam_yaw_before) < 1e-4, "camera yaw unchanged after Back")
	check(absf(cam.zoom_fov - cam_fov_before) < 1e-6, "camera zoom unchanged after Back")
	check(cam.transform.is_equal_approx(cam_xf_before), "camera transform unchanged after Back")

	# Re-open via open_interior() and exit via Escape key.
	check(bool(view.call("open_interior", math_id)), "open_interior reopens Math_Small")
	check(bool(view.call("is_interior_open")), "interior is open before Escape")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	check(bool(view.call("handle_key_input", esc)), "Escape key is handled while interior is open")
	check(not bool(view.call("is_interior_open")), "Escape closes interior view")
	check(vp_container.visible, "map ViewportContainer restored on Escape")
	check(cam.transform.is_equal_approx(cam_xf_before), "camera transform unchanged after Escape")

	view.free()
