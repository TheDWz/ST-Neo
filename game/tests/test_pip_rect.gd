# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The building/person preview (PIP) sits exactly over the report card's art at every window size and UI scale.

const _WORLD := preload("res://scenes/world/world_view.tscn")
const _SIZES: Array[Vector2i] = \
		[Vector2i(800, 600), Vector2i(1280, 960), Vector2i(2560, 1338), Vector2i(1920, 1080), Vector2i(1024, 768)]


func test_preview_covers_report_card_at_any_size() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	check(bool(view.call("select_level", "Farmland")), "load Farmland")
	var tree := Engine.get_main_loop() as SceneTree
	var holder := SubViewport.new()
	holder.size = _SIZES[0]
	tree.root.add_child(holder)
	holder.add_child(view)
	await tree.process_frame
	var sim: SchoolSim = view.call("get_school_sim")
	var session := sim.session
	var cell := session.grid.size / 2
	var _id := session.place(session.catalog.get_def("Math_Small"), cell, 0)
	var corner := session.grid.corner_of(cell)
	var point := Vector3(corner.x + 2.5, session.world.start_point().y, corner.y + 2.5)
	var camera: GameCamera = view.call("get_camera")
	camera.focus(point)
	var camera_viewport: SubViewport = view.call("get_viewport_node")
	var container := camera_viewport.get_parent() as Control
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = camera.unproject_position(point) * container.size / Vector2(camera_viewport.size)
	container.gui_input.emit(click)
	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	for original in [false, true]:
		for s in _SIZES:
			holder.size = s
			UiScreen.original_size = original
			await tree.process_frame
			await tree.process_frame
			var card := hud.widget("reportcard")
			var pip := view.call("get_preview_interior_view") as Control
			var want := card.get_global_transform() * Rect2(Vector2.ZERO, card.size)
			var got := pip.get_global_transform() * Rect2(Vector2.ZERO, pip.size)
			check(pip.visible, "preview shown at %s" % s)
			check(got.position.is_equal_approx(want.position) and got.size.is_equal_approx(want.size),
					"preview %s is the card %s at %s, original size %s" % [got, want, s, original])
	UiScreen.original_size = false
	holder.free()
