extends SceneTree
## Dev check for M2: renders one model per building category in the viewer, next to the original
## game's build-menu render of it, and saves a comparison sheet. Needs a window (not --headless):
##   godot --path game -s res://tools/compare_renders.gd -- <import_dir> <sheet.png>

const _ROW_H := 200


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: -- <import_dir> <sheet.png>")
		quit(2)
		return
	var viewer: Node = load("res://scenes/viewer/viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer.call("set_import_dir", args[0])
	var picks := {}  # group -> entry: the first building with an original render, plus decorations
	for entry: Dictionary in viewer.call("get_entries"):
		var group: String = entry["group"]
		if not group.begins_with("buildings/") or picks.has(group) or group.ends_with("actionpoints"):
			continue
		if not String(entry["sprite"]).is_empty() or group == "buildings/decorative":
			picks[group] = entry
	var rows: Array[Image] = []
	for group: String in picks:
		var entry: Dictionary = picks[group]
		viewer.call("select_entry", entry)
		for i in 10:
			await process_frame
		var render: Image = (viewer.call("get_model_viewport") as SubViewport).get_texture().get_image()
		var sprite := BuildSprites.texture_for(args[0], entry["sprite"])
		rows.append(_row(sprite.get_image() if sprite != null else null, render))
		print("%-26s %s" % [group, entry["title"]])
	var width := 0
	for r in rows:
		width = maxi(width, r.get_width())
	var sheet := Image.create(width, _ROW_H * rows.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.15, 0.15, 0.15))
	for i in rows.size():
		sheet.blit_rect(rows[i], Rect2i(Vector2i.ZERO, rows[i].get_size()), Vector2i(0, i * _ROW_H))
	sheet.save_png(args[1])
	print("saved ", args[1])
	quit()


func _row(sprite: Image, render: Image) -> Image:
	var row := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	var parts: Array[Image] = []
	for img in [sprite, render]:
		if img == null:
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(int(img.get_width() * float(_ROW_H) / img.get_height()), _ROW_H)
		parts.append(img)
	var w := 0
	for p in parts:
		w += p.get_width()
	row = Image.create(w, _ROW_H, false, Image.FORMAT_RGBA8)
	var x := 0
	for p in parts:
		row.blit_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), Vector2i(x, 0))
		x += p.get_width()
	return row
