extends SceneTree
## Dev check for M6: renders original UI screens with UiScreen at 800x600, each beside a screenshot of
## the original (local reference only), and the HUD at 1280x720 to show its edge pinning. Needs a window
## (not --headless):
##   godot --path game -s res://tools/compare_ui.gd -- <import_dir> <out_dir> <screen>=<reference.png>...
## A screen with an empty reference ("ingameui/hud=") renders alone.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: -- <import_dir> <out_dir> <screen>=<reference.png>...")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	for pair in args.slice(2):
		var key := String(pair).get_slice("=", 0)
		var ref := String(pair).get_slice("=", 1)
		for win in [Vector2i(800, 600), Vector2i(1280, 720)]:
			if win.x != 800 and key != "ingameui/hud":
				continue
			var shot := await _render(args[0], key, win)
			if shot == null:
				continue
			var out := shot
			if win.x == 800 and not ref.is_empty() and FileAccess.file_exists(ref):
				var reference := Image.load_from_file(ref)
				reference.convert(shot.get_format())
				out = Image.create(1600, 600, false, shot.get_format())
				out.blit_rect(reference, Rect2i(0, 0, 800, 600), Vector2i.ZERO)
				out.blit_rect(shot, Rect2i(0, 0, 800, 600), Vector2i(800, 0))
			var path := args[1].path_join("%s_%dx%d.png" % [key.replace("/", "_"), win.x, win.y])
			out.save_png(path)
			print("wrote ", path)
	quit(0)


func _render(import_dir: String, key: String, win: Vector2i) -> Image:
	root.size = win
	var screen := UiScreen.load_screen(import_dir, key)
	if screen == null:
		return null
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.45, 0.25)  # stands in for the world behind the HUD
	bg.size = Vector2(win)
	root.add_child(bg)
	root.add_child(screen)
	screen.size = Vector2(win)
	screen.relayout()
	for _i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	bg.queue_free()
	screen.queue_free()
	await process_frame
	return img
