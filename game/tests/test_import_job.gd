extends TestCase
## Unit tests and full-ST_DATA verification for ImportJob and the importer scene.


static func _tmp_dir(name: String) -> String:
	return TestCase.tmp_dir().path_join(name)


static func _write_file(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


func test_terrain_texture_cap() -> void:
	var img := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	ImportJob._cap_size(img)
	check(img.get_width() == 256 and img.get_height() == 128,
			"terrain texture capped to 256 keeping aspect (got %dx%d)" % [img.get_width(), img.get_height()])
	var small := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	ImportJob._cap_size(small)
	check(small.get_width() == 128 and small.get_height() == 64, "textures within the cap are untouched")


func test_fake_install_import() -> void:
	var src_dir := _tmp_dir("fake_install")
	var out_dir := _tmp_dir("out")
	ImportJob.remove_dir_recursive(src_dir)
	ImportJob.remove_dir_recursive(out_dir)

	var wav_bytes := PackedByteArray([0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00, 0x57, 0x41, 0x56, 0x45])
	check(_write_file(src_dir.path_join("Data/a.ini"), "[S]\nk=v\n".to_utf8_buffer()), "write Data/a.ini")
	check(_write_file(src_dir.path_join("Data/x.wav"), wav_bytes), "write Data/x.wav")
	check(_write_file(src_dir.path_join("Data/y.nvo"), "shader".to_utf8_buffer()), "write Data/y.nvo")

	check(not ImportJob.is_current(src_dir, out_dir), "not current before import")
	check(not ImportJob.has_current_import(out_dir), "missing import cannot start the shell")

	var job := ImportJob.new(src_dir, out_dir)
	var report := job.run()

	check_eq((report["errors"] as Array).size(), 0, "no errors")
	check_eq(report["cancelled"], false, "not cancelled")
	var imported: Dictionary = report["imported"]
	check_eq(int(imported.get("ini", 0)), 1, "1 ini imported")
	check_eq(int(imported.get("wav", 0)), 1, "1 wav imported")

	var skipped: Dictionary = report["skipped"]
	check(skipped.has("nvo"), "nvo reported as skipped")
	if skipped.has("nvo"):
		var nvo_info: Dictionary = skipped["nvo"]
		check_eq(int(nvo_info.get("count", 0)), 1, "1 nvo skipped")
		check(not String(nvo_info.get("reason", "")).is_empty(), "nvo skip has reason")

	var json_path := out_dir.path_join("a.json")
	check(FileAccess.file_exists(json_path), "a.json written")
	if FileAccess.file_exists(json_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		check_eq(parsed, [["S", [["k", "v"]]]], "a.json content")

	var out_wav := out_dir.path_join("x.wav")
	check(FileAccess.file_exists(out_wav), "x.wav copied")
	if FileAccess.file_exists(out_wav):
		check_eq(FileAccess.get_file_as_bytes(out_wav), wav_bytes, "x.wav byte-identical")

	check(not FileAccess.file_exists(out_dir.path_join("y.nvo")), "y.nvo not copied")
	check(FileAccess.file_exists(out_dir.path_join("report.json")), "report.json written")
	check(FileAccess.file_exists(out_dir.path_join("manifest.json")), "manifest.json written")
	check(ImportJob.is_current(src_dir, out_dir), "is_current() true after import")
	check(ImportJob.has_current_import(out_dir), "current import can start without a source")

	# Second run must return immediately from the stored report without re-importing.
	var sentinel := "UNCHANGED".to_utf8_buffer()
	check(_write_file(json_path, sentinel), "mark a.json before second run")
	var t0 := Time.get_ticks_usec()
	var second_job := ImportJob.new(src_dir, out_dir)
	var second_report := second_job.run()
	var second_ms := (Time.get_ticks_usec() - t0) / 1000.0
	check_eq(FileAccess.get_file_as_bytes(json_path), sentinel, "second run did not rewrite output")
	check_eq(second_report["started"], report["started"], "second run returned stored report")
	check(second_ms < 500.0, "second run returned immediately (%.1f ms)" % second_ms)

	# A manifest from importer_version 1 must not be treated as current.
	var manifest_path := out_dir.path_join("manifest.json")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	check_eq(int(manifest.get("importer_version", 0)), ImportJob.IMPORTER_VERSION, "manifest has current importer_version")
	manifest["importer_version"] = 1
	check(_write_file(manifest_path, JSON.stringify(manifest, "\t", true).to_utf8_buffer()), "write v1 manifest")
	check(not ImportJob.is_current(src_dir, out_dir), "importer_version 1 manifest is not current")
	check(not ImportJob.has_current_import(out_dir), "old imports cannot start the shell")

	# Verify running via WorkerThreadPool.add_task (as the UI does) works cleanly.
	ImportJob.remove_dir_recursive(out_dir)
	var bg_job := ImportJob.new(src_dir, out_dir)
	var bg_result: Array[Dictionary] = []
	var bg_mutex := Mutex.new()
	var tid := WorkerThreadPool.add_task(func() -> void:
		var r := bg_job.run()
		bg_mutex.lock()
		bg_result.append(r)
		bg_mutex.unlock()
	)
	WorkerThreadPool.wait_for_task_completion(tid)
	check_eq(bg_result.size(), 1, "background task completed")
	if bg_result.size() == 1:
		check_eq((bg_result[0]["errors"] as Array).size(), 0, "background task 0 errors")
		check(ImportJob.is_current(src_dir, out_dir), "background task wrote current manifest")

	# Verify importer scene loads and instantiates cleanly.
	var packed: PackedScene = load("res://scenes/importer/importer.tscn")
	check(packed != null, "importer.tscn loads")
	if packed != null:
		var ui := packed.instantiate()
		check(ui != null, "importer.tscn instantiates")
		if ui != null:
			ui.free()
		# reimport() keeps the importer open once instead of forwarding to the shell.
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame  # the runner's root joins the tree only once the main loop runs
		ImporterScreen._stay_open = true
		var reopened := packed.instantiate()
		tree.root.add_child(reopened)
		check(not ImporterScreen._stay_open, "importer consumed the stay-open request")
		reopened.free()

	ImportJob.remove_dir_recursive(src_dir)
	ImportJob.remove_dir_recursive(out_dir)


func test_full_import_st_data() -> void:
	var data_root := TestCase.st_data()
	if data_root.is_empty():
		skip("ST_DATA is not set")
		return

	var out_dir := _tmp_dir("full")
	ImportJob.remove_dir_recursive(out_dir)

	var t0 := Time.get_ticks_usec()
	var job := ImportJob.new(data_root, out_dir)
	var report := job.run()
	var elapsed := float(Time.get_ticks_usec() - t0) / 1_000_000.0
	print("Full ST_DATA import finished in %.2fs" % elapsed)

	var errors: Array = report.get("errors", [])
	check_eq(errors.size(), 0, "0 errors on full ST_DATA import")
	if not errors.is_empty():
		for i in mini(errors.size(), 10):
			print("  import error: ", errors[i])

	var expected := {
		"tex": 160,
		"mob": 411,
		"mesh": 306,
		"ini": 179,
		"psys": 94,
		"sndt": 64,
		"eng": 27,
		"sgt": 23,
		"wav": 1023,
		"tga": 65,
		"jpg": 3,
		"ogg": 1,
		"bin": 54,
		"cdf": 2,
	}
	var imported: Dictionary = report.get("imported", {})
	for ext: String in expected:
		check_eq(int(imported.get(ext, 0)), expected[ext], "imported count for .%s" % ext)

	var unsupported: Array = report.get("unsupported", [])
	check_eq(unsupported.size(), 168, "total unsupported entries")
	var unsup_by_file := {}
	for entry in unsupported:
		var fname := String((entry as Dictionary).get("path", "")).get_file().to_lower()
		unsup_by_file[fname] = int(unsup_by_file.get(fname, 0)) + 1
	check_eq(int(unsup_by_file.get("catsplash.bin", 0)), 168, "catsplash.bin unsupported count")
	check_eq(int(unsup_by_file.get("progress.bin", 0)), 0, "progress.bin unsupported count")
	check_eq(int(unsup_by_file.get("tutorial.bin", 0)), 0, "tutorial.bin unsupported count")

	check(ImportJob.is_current(data_root, out_dir), "full import manifest is current")
	_check_imported_fonts(out_dir)
	ImportJob.remove_dir_recursive(out_dir)


func _check_imported_fonts(out_dir: String) -> void:
	var widths := {"comixheavy.res": 89.5, "comixheavy_1.res": 70.4}
	for name: String in widths:
		var path := out_dir.path_join("fonts").path_join(name)
		check(FileAccess.file_exists(path), name + " was saved")
		if not FileAccess.file_exists(path):
			continue
		var font := ResourceLoader.load(path, "FontFile", ResourceLoader.CACHE_MODE_IGNORE) as FontFile
		check(font != null, name + " loads as a FontFile")
		if font == null:
			continue
		for character in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789$:.,!?":
			check(font.has_char(character.unicode_at(0)), "%s has '%s'" % [name, character])
		var line := TextLine.new()
		check(line.add_string("Salary: $864", font, 14), name + " shapes the salary line")
		var width := line.get_line_width()
		check(absf(width - float(widths[name])) < 5.0, "%s salary line width: %.2f px" % [name, width])
		var canvas := RenderingServer.canvas_item_create()
		line.draw(canvas, Vector2(0, line.get_line_ascent()))
		RenderingServer.free_rid(canvas)
