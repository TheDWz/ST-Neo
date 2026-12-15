extends TestCase
## Android: Back is Escape, the All files access gate before the importer's dialogs, a half import is never current,
## and the importer's phone scale.


func test_back_is_escape() -> void:
	var cursor := load("res://util/pad_cursor.gd").new() as Node
	var sent: Array[InputEvent] = []
	cursor.sink = func(e: InputEvent) -> void: sent.append(e)
	cursor.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check_eq(sent.size(), 2, "Back sends a key press and release")
	if sent.size() == 2:
		var down := sent[0] as InputEventKey
		var up := sent[1] as InputEventKey
		check(down != null and down.pressed and down.keycode == KEY_ESCAPE and down.physical_keycode == KEY_ESCAPE,
				"Back presses Escape")
		check(up != null and not up.pressed and up.keycode == KEY_ESCAPE, "Back releases Escape")
	cursor.free()
	check_eq(ProjectSettings.get_setting("application/config/quit_on_go_back"), false, "Back never quits the game")


func _importer() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.size = Vector2i(1280, 720)  # the headless window is too small to pop a dialog up in
	ImporterScreen._stay_open = true  # no forwarding to the shell
	var ui: Node = (load("res://scenes/importer/importer.tscn") as PackedScene).instantiate()
	tree.root.add_child(ui)
	return ui


func test_storage_gate() -> void:
	var ui: ImporterScreen = await _importer()
	var requested := [0]
	var granted := [false]
	ui.storage_granted = func() -> bool: return granted[0]
	ui.request_storage = func() -> void: requested[0] += 1
	var dialog: FileDialog = ui.get_node("ImageDialog")

	ui.is_android = false
	ui._on_choose_image_pressed()
	check(dialog.visible and requested[0] == 0, "desktop: the dialog opens, no permission asked")
	dialog.hide()

	ui.is_android = true
	ui._on_choose_image_pressed()
	check(requested[0] == 1, "Android without All files access: it is requested")
	check(not dialog.visible, "the dialog waits for the settings screen")
	check((ui.get_node("MarginContainer/VBoxContainer/StatusLabel") as Label).visible, "the player is told why")
	ui.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(dialog.visible, "back from settings the dialog opens")
	check_eq(dialog.current_dir,
			"/storage/emulated/0/Download" if DirAccess.dir_exists_absolute("/storage/emulated/0/Download")
			else dialog.current_dir,
			"it starts in Download")
	dialog.hide()
	ui.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not dialog.visible, "a later resume does not reopen it")

	granted[0] = true
	ui._on_choose_image_pressed()
	check(requested[0] == 1 and dialog.visible, "granted: no new request, the dialog opens")
	ui.is_android = false  # keeps _exit_tree off the window
	ui.free()


func test_phone_scale() -> void:
	check_eq(ImporterScreen.phone_scale(160), 1.0, "160 dpi is 1x")
	check_eq(ImporterScreen.phone_scale(420), 2.625, "420 dpi is 2.625x")
	check_eq(ImporterScreen.phone_scale(96), 1.0, "never below 1x")
	var h := ImporterScreen.min_button_height(420, ImporterScreen.phone_scale(420)) * ImporterScreen.phone_scale(420)
	check(absf(h / 420.0 * 25.4 - 9.0) < 0.01, "a button is 9 mm high on screen")


func test_half_import_is_not_current() -> void:
	expected_errors = 1  # TexDecoder pushes one error for the bad texture
	var src_a := TestCase.tmp_dir().path_join("android_src_a")
	var src_b := TestCase.tmp_dir().path_join("android_src_b")
	var out := TestCase.tmp_dir().path_join("android_out")
	for d in [src_a, src_b, out]:
		ImportJob.remove_dir_recursive(d)
	for src in [src_a, src_b]:
		DirAccess.make_dir_recursive_absolute(src.path_join("Data"))
		FileAccess.open(src.path_join("Data/a.ini"), FileAccess.WRITE).store_string("[S]\nk=%s\n" % src.get_file())
	check_eq((ImportJob.new(src_a, out).run()["errors"] as Array).size(), 0, "import A")
	check(ImportJob.has_current_import(out), "A is current")

	# B (one file it can't read, so it ends without a manifest, as a killed import would) goes over A's files:
	# A's manifest must not vouch for the mix.
	FileAccess.open(src_b.path_join("Data/bad.tex"), FileAccess.WRITE).store_string("garbage")
	check_eq((ImportJob.new(src_b, out).run()["errors"] as Array).is_empty(), false, "B has an error")
	check(not ImportJob.has_current_import(out), "an import that did not finish leaves nothing current")

	# A half-written folder re-imports cleanly.
	DirAccess.remove_absolute(out.path_join("ini/a.ini"))  # (if the importer put it there)
	check(not ImportJob.is_current(src_b, out), "half import is not current")
	DirAccess.remove_absolute(src_b.path_join("Data/bad.tex"))
	check_eq((ImportJob.new(src_b, out).run()["errors"] as Array).size(), 0, "re-import B")
	check(ImportJob.is_current(src_b, out) and ImportJob.has_current_import(out), "B is current")
	for d in [src_a, src_b, out]:
		ImportJob.remove_dir_recursive(d)
