extends TestCase
## BuildSprites: sprite names resolve through the imported widgets.json, case-insensitively.


func test_lookup_through_widgets() -> void:
	var dir := TestCase.tmp_dir().path_join("build_sprites")
	var sprites := dir.path_join(BuildSprites.DIALOG_DIR)
	DirAccess.make_dir_recursive_absolute(sprites)
	var img := Image.create(4, 3, false, Image.FORMAT_RGBA8)
	img.save_png(sprites.path_join("1.png"))
	var widgets := [
		{"name": "Empty", "frames": []},
		{"name": "WoodShop_Large", "frames": [{"rect": [-1, -1, -1, -1], "ms": 66.0,
			"layers": [{"src": [0, 0, 4, 3], "dst": [0, 0], "image": 1}]}]},
	]
	var f := FileAccess.open(sprites.path_join("widgets.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(widgets))
	f.close()

	var tex := BuildSprites.texture_for(dir, "Woodshop_Large")
	check(tex != null, "case-insensitive name resolves")
	if tex != null:
		check_eq(tex.get_size(), Vector2(4, 3), "sprite size")
	check(BuildSprites.texture_for(dir, "Empty") == null, "widget without frames")
	check(BuildSprites.texture_for(dir, "Nope") == null, "unknown name")
	check(BuildSprites.texture_for(dir, "") == null, "empty name")
	check(BuildSprites.texture_for(dir.path_join("missing"), "WoodShop_Large") == null, "not imported")
	ImportJob.remove_dir_recursive(dir)
