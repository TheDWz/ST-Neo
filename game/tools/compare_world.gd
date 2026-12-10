extends SceneTree
## Dev check for M3: renders each map in the World view, zoomed out and zoomed in, under a row of the
## original game's in-game screenshots from the tutorial, and saves a comparison sheet. Needs a
## window (not --headless):
##   godot --path game -s res://tools/compare_world.gd -- <import_dir> <sheet.png>

const _CELL := Vector2i(640, 400)
const _TUTORIAL := "ui/shell/tutorial/tutorial.bin"
const _SHOTS: Array[String] = ["background0", "background3", "screen_teacher_Placement"]
const _ZOOM_IN_STEPS := 8


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: -- <import_dir> <sheet.png>")
		quit(2)
		return
	root.size = Vector2i(1280, 800)
	var rows: Array[Array] = [_reference_row(args[0])]
	var view: Node = load("res://scenes/world/world_view.tscn").instantiate()
	root.add_child(view)
	view.call("set_import_dir", args[0])
	for level: Dictionary in Scenario.levels(args[0]):
		if not view.call("select_level", level["unique_name"]):
			printerr("failed to load %s" % level["unique_name"])
			continue
		var cam: GameCamera = view.call("get_camera")
		var row: Array[Image] = []
		for zoomed in [false, true]:
			if zoomed:
				for i in _ZOOM_IN_STEPS:
					cam.zoom_in()
			for i in 10:
				await process_frame
			row.append((view.call("get_viewport_node") as SubViewport).get_texture().get_image())
		rows.append(row)
		print(level["unique_name"])
	var sheet := Image.create(_CELL.x * 3, _CELL.y * rows.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.15, 0.15, 0.15))
	for r in rows.size():
		for c in rows[r].size():
			var img: Image = rows[r][c]
			if img == null:
				continue
			img.convert(Image.FORMAT_RGBA8)
			var scale := minf(float(_CELL.x) / img.get_width(), float(_CELL.y) / img.get_height())
			img.resize(int(img.get_width() * scale), int(img.get_height() * scale))
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(c * _CELL.x, r * _CELL.y))
	sheet.save_png(args[1])
	quit()


func _reference_row(import_dir: String) -> Array[Image]:
	var row: Array[Image] = []
	var dir := import_dir.path_join(_TUTORIAL)
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("index.json")))
	var entries: Array = index if index is Array else []
	for shot in _SHOTS:
		var img: Image = null
		for i in entries.size():
			if String((entries[i] as Dictionary).get("name", "")) == shot:
				img = Image.load_from_file(dir.path_join("%d.png" % i))
		row.append(img)
	return row
