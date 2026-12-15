extends TestCase
## Mods: ModContent's merge and overlay, ModLoader's scan, order, zip install, safe start and code mods.


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _fresh(name: String) -> String:
	var dir := tmp_dir().path_join(name)
	if DirAccess.dir_exists_absolute(dir):
		ModLoader._remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _mod(root: String, id: String, manifest := {}) -> String:
	var dir := root.path_join(id)
	var m := {"id": id, "name": id.capitalize(), "version": "1.0"}
	m.merge(manifest, true)
	_write(dir.path_join("mod.json"), JSON.stringify(m))
	return dir


func test_merge_adds_sections_and_overrides_keys() -> void:
	var base := [["Bench", [["Cost", "100"], ["Mesh", "a.mesh"]]], ["Desk", [["Cost", "5"]]]]
	var extra := [["bench", [["COST", "120"], ["Seats", "4"]]], ["Lamp", [["Cost", "9"]]]]
	var out := ModContent.merge_rows(base, extra)
	check_eq(out.size(), 3, "one section added")
	check_eq(out[0][1], [["Cost", "120"], ["Mesh", "a.mesh"], ["Seats", "4"]], "keys match case-insensitively")
	check_eq(out[2], ["Lamp", [["Cost", "9"]]], "a new section goes last")
	check_eq(base[0][1][0][1], "100", "the base is not changed")


func test_rows_find_and_overlay_follow_load_order() -> void:
	var root := _fresh("mods_import")
	_write(root.path_join("buildings/academic.json"), JSON.stringify([["Math", [["Cost", "10"]]]]))
	_write(root.path_join("models/a.glb"), "import")
	var a := _mod(_fresh("mods_a"), "a")
	var b := _mod(_fresh("mods_b"), "b")
	_write(a.path_join("content/buildings/academic.json"), JSON.stringify([["Math", [["Cost", "20"]]], ["Art", []]]))
	_write(b.path_join("content/buildings/academic.json"), JSON.stringify([["math", [["Cost", "30"]]]]))
	_write(a.path_join("content/models/a.glb"), "a")
	ModContent.dirs = PackedStringArray([a, b])
	ModContent.import_root = root
	var rows: Array = ModContent.rows(root, "buildings/academic.json")
	check_eq(rows, [["Math", [["Cost", "30"]]], ["Art", []]], "later mods win")
	check_eq(ModContent.find(root, "models/a.glb"), a.path_join("content/models/a.glb"), "a mod's file replaces")
	check_eq(ModContent.overlay(root.path_join("models/a.glb")), a.path_join("content/models/a.glb"), "overlay")
	check_eq(ModContent.overlay("/elsewhere/x.png"), "/elsewhere/x.png", "outside the import is left alone")
	check_eq(ModContent.rows(root, "missing.json"), null, "nothing anywhere")
	ModContent.dirs = PackedStringArray()
	check_eq(ModContent.rows(root, "buildings/academic.json"), [["Math", [["Cost", "10"]]]], "no mods: the import")
	ModContent.import_root = ProjectSettings.globalize_path("user://import")


func test_a_mod_building_and_string_reach_the_catalogs() -> void:
	expected_errors = 12  # the fixture import has only the academic group: a warning for each other group
	var root := _fresh("mods_import2")
	_write(root.path_join("buildings/academic.json"), JSON.stringify([["Math", [["Cost", "10"], ["Type", "Academic"]]]]))
	_write(root.path_join("ui/t.json"), JSON.stringify({"strings": {"hi": "Hello", "bye": "Bye"}}))
	var a := _mod(_fresh("mods_c"), "c")
	_write(a.path_join("content/buildings/academic.json"), JSON.stringify([["Robotics", [["Cost", "900"]]]]))
	_write(a.path_join("content/ui/t.json"), JSON.stringify({"strings": {"hi": "Howdy"}}))
	ModContent.dirs = PackedStringArray([a])
	var catalog := BuildingCatalog.load_from(root)
	check(catalog.get_def("robotics") != null, "the mod's building is in the catalog")
	check_eq(catalog.get_def("robotics").cost, 900, "with its cost")
	check_eq(catalog.in_group("academic").size(), 2, "in the academic group")
	var table := StringTable.load_from(root, ["ui/t.json"])
	check_eq(table.lookup("hi"), "Howdy", "a mod string overrides")
	check_eq(table.lookup("bye"), "Bye", "the rest stay")
	ModContent.dirs = PackedStringArray()


func test_manifests_and_load_order() -> void:
	var root := _fresh("mods_scan")
	_mod(root, "base")
	_mod(root, "addon", {"depends": ["base"]})
	_mod(root, "late", {"load_after": ["addon"]})
	_mod(root, "Bad Id")
	_mod(root, "future", {"game": "99.0"})
	_write(root.path_join("broken/mod.json"), "{not json")
	_write(root.path_join("no_manifest/readme.txt"), "x")
	var found := ModLoader.scan(root)
	check_eq(found.size(), 6, "every folder with a mod.json")
	var by := {}
	for m in found:
		by[m.id] = m
	check(String(by["Bad Id"].status).begins_with("id must"), "a bad id says so")
	check(String(by["future"].status).begins_with("needs ST-Neo 99.0"), "a newer game version says so")
	check_eq(by["broken"].status, "mod.json is not valid JSON", "broken json says so")
	var order := ModLoader.arrange(found, PackedStringArray(["late", "addon", "base"]),
			PackedStringArray(["addon", "late"]))
	var ids := order.map(func(m: Dictionary) -> String: return m.id)
	check(ids.find("base") < ids.find("addon") and ids.find("addon") < ids.find("late"),
			"dependencies load first: %s" % [ids])
	check_eq(by["addon"].status, "needs the mod base turned on", "a dependency that is off")
	check_eq(by["late"].status, "", "load_after is only an order")
	check(not by["base"].enabled and by["addon"].enabled, "enabled from the settings")
	check(ModLoader.version_less("1.2", "1.10") and not ModLoader.version_less("1.2", "1.2"), "versions compare by number")


func test_zip_install_stays_inside_the_mod_folder() -> void:
	var root := _fresh("mods_zip")
	var zip_path := tmp_dir().path_join("pack.zip")
	var zip := ZIPPacker.new()
	zip.open(zip_path)
	for entry in [["cool/mod.json", JSON.stringify({"id": "cool"})], ["cool/content/a.txt", "a"],
			["cool/../../evil.txt", "x"]]:
		zip.start_file(entry[0])
		zip.write_file(String(entry[1]).to_utf8_buffer())
		zip.close_file()
	zip.close()
	check_eq(ModLoader.install_zip(zip_path, root), "", "installs")
	check(FileAccess.file_exists(root.path_join("cool/content/a.txt")), "a mod's file is unpacked")
	check(not FileAccess.file_exists(tmp_dir().path_join("evil.txt"))
			and not FileAccess.file_exists(root.path_join("evil.txt")),
			"a path that climbs out is skipped")
	_write(tmp_dir().path_join("bad.zip"), "not a zip")
	check_eq(ModLoader.install_zip(tmp_dir().path_join("bad.zip"), root), "not a zip file", "a bad file")


func test_start_loads_enabled_mods_and_safe_start_turns_them_off() -> void:
	var saved := UserSettings.path
	UserSettings.path = tmp_dir().path_join("mods_settings.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var root := _fresh("mods_start")
	var on := _mod(root, "on")
	_mod(root, "off")
	UserSettings.set_mods_enabled(PackedStringArray(["on"]))
	var loader := ModLoader.new()
	loader.start(root)
	check_eq(ModContent.dirs, PackedStringArray([on]), "only the enabled mod's content")
	check(FileAccess.file_exists(root.path_join(".loading")), "the start is marked until the menu shows")
	loader.free()
	# The game never reached the menu: the next start turns every mod off.
	var again := ModLoader.new()
	again.start(root)
	check_eq(again.safe_start, PackedStringArray(["on"]), "safe start names the mods")
	check_eq(UserSettings.mods_enabled(), PackedStringArray(), "and turns them off")
	check(ModContent.dirs.is_empty(), "no content loads")
	again.started()
	again.free()
	ModContent.dirs = PackedStringArray()
	UserSettings.path = saved


func test_a_code_mod_mounts_and_starts() -> void:
	var saved := UserSettings.path
	UserSettings.path = tmp_dir().path_join("mods_code.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var root := _fresh("mods_code")
	var dir := _mod(root, "codetest")
	var zip := ZIPPacker.new()
	zip.open(dir.path_join("code.zip"))
	zip.start_file("mods/codetest/main.gd")
	zip.write_file(("extends StNeoMod\nvar loaded := false\nfunc _mod_loaded() -> void:"
			+ "\n\tloaded = true\n").to_utf8_buffer())
	zip.close_file()
	zip.close()
	UserSettings.set_mods_enabled(PackedStringArray(["codetest"]))
	ModLoader.trust(ModLoader.read_manifest(dir))  # the player agreed to this code
	var loader := ModLoader.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(loader)  # its _enter_tree starts the real root: harmless
	loader.start(root)
	check(loader.get_mod("codetest").code, "a code.zip makes it a code mod")
	check(loader.scripts.has("codetest"), "main.gd started: %s" % loader.get_mod("codetest").status)
	if loader.scripts.has("codetest"):
		check(loader.scripts["codetest"].get("loaded"), "_mod_loaded ran")
	loader.started()
	loader.queue_free()
	ModContent.dirs = PackedStringArray()
	UserSettings.path = saved
