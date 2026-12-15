extends TestCase
## Theme mods: ModernTheme.register merges a mod's tokens over a built-in theme, bad input is refused, and the
## loader registers the example mod's themes/sunset.json so the settings list and make() see it.

const EXAMPLE := "res://../mods/examples/example-theme"


func _copy_tree(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for sub in DirAccess.get_directories_at(from):
		_copy_tree(from.path_join(sub), to.path_join(sub))
	for file in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), to.path_join(file))


func _fresh(name: String) -> String:
	var dir := tmp_dir().path_join(name)
	if DirAccess.dir_exists_absolute(dir):
		ModLoader._remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func test_register_merges_over_the_base() -> void:
	var err := ModernTheme.register("dusk", "Dusk", {"text": "#ff000080", "muted": [0, 1, 0], "title": 30.0,
			"shadow_off": [1, 2], "accents": ["#112233", [1, 1, 1, 0.5], "#ffffff"], "glass": false}, "aero")
	check_eq(err, "", "registered")
	check(ModernTheme.ids.has("dusk") and ModernTheme.ids.find("dusk") > 3, "after the built-ins in IDS")
	check_eq(ModernTheme.names.get("dusk"), "Dusk", "its name")
	var t := ModernTheme.tokens("dusk")
	check_eq(t["text"], Color(1, 0, 0, 128.0 / 255.0), "a #rrggbbaa colour")
	check_eq(t["muted"], Color(0, 1, 0), "an [r, g, b] colour")
	check(t["title"] is int and t["title"] == 30, "a JSON number becomes the base's int")
	check_eq(t["shadow_off"], Vector2(1, 2), "an offset")
	check_eq(t["accents"], [Color.html("#112233"), Color(1, 1, 1, 0.5), Color.WHITE], "a list of colours")
	check(not t.has("glass") and t.has("gel"), "false removes a flag; the rest is the base's")
	check_eq(t["body_font"], "NotoSans.ttf", "untouched tokens come from the base")
	check(ModernTheme.tokens("aero").has("glass"), "the base is not changed")
	check_eq(ModernTheme.normalize("Dusk"), "dusk", "the setting finds it")
	check(ModernTheme.make("dusk", 1, 1.5) != null, "make() builds it")
	check(NeoSettingsPage.themes_list().has("dusk"), "the settings page cycles through it")
	ModernTheme.reset_mod_themes()
	check_eq(ModernTheme.ids, ModernTheme.BUILT_IN, "reset leaves the built-ins")
	check(not ModernTheme.names.has("dusk") and ModernTheme.tokens("dusk").is_empty(), "and nothing of it")
	check_eq(ModernTheme.normalize("dusk"), ModernTheme.ORIGINAL, "a theme not loaded falls back")


func test_bad_themes_are_refused() -> void:
	check(ModernTheme.register("glass", "G", {}).contains("built-in"), "a built-in id")
	check(ModernTheme.register("original", "O", {}) != "", "original")
	check(ModernTheme.register("my-theme", "M", {}).contains("lower-case"), "an id normalize() would change")
	check(ModernTheme.register("Big", "B", {}) != "", "upper case")
	check(ModernTheme.register("x", "X", {}, "nope").contains("no theme nope"), "an unknown base")
	check(ModernTheme.register("x", "X", {"sparkle": 1}).contains("no token sparkle"), "a token the base lacks")
	check(ModernTheme.register("x", "X", {"text": "#zz0000"}).contains("token text"), "a bad colour")
	check(ModernTheme.register("x", "X", {"text": [1, 1]}) != "", "a short colour")
	check(ModernTheme.register("x", "X", {"title": "big"}) != "", "a string for a number")
	check(ModernTheme.register("x", "X", {"accents": []}) != "", "no accents")
	check(ModernTheme.register("x", "X", {"sheen": ["#ffffff"]}) != "", "fewer sheen colours than the base reads")
	check(ModernTheme.register("x", "X", {"body_font": "../icon.svg"}) != "", "a font outside the font folder")
	check(ModernTheme.register("x", "X", {"body_font": "Missing.ttf"}, "glass", tmp_dir()) != "", "a missing font")
	check(not ModernTheme.ids.has("x"), "nothing was added")


func test_a_mod_font() -> void:
	var dir := _fresh("theme_font")
	DirAccess.make_dir_recursive_absolute(dir.path_join("fonts"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://ui/modern/fonts/Fredoka.ttf"),
			dir.path_join("fonts/my.ttf"))
	check_eq(ModernTheme.register("fonty", "", {"heading_font": "fonts/my.ttf", "body_font": "Nunito.ttf"}, "glass", dir),
			"",
			"a font in the mod's folder and a built-in one")
	check_eq(ModernTheme.names["fonty"], "Fonty", "no name: from the id")
	check_eq(ModernTheme.tokens("fonty")["heading_font"], dir.path_join("fonts/my.ttf"), "as its path")
	var theme := ModernTheme.make("fonty")
	var heading := theme.get_font("font", "HeadingLabel") as FontVariation
	check(heading != null and heading.base_font != null and heading.base_font.get_font_name().begins_with("Fredoka"),
			"the mod's font loads")
	ModernTheme.reset_mod_themes()


func test_the_loader_registers_the_example_theme() -> void:
	expected_errors = 2  # the bad theme files' warnings
	var saved := UserSettings.path
	UserSettings.path = tmp_dir().path_join("mod_themes.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var root := _fresh("mods_themes")
	_copy_tree(ProjectSettings.globalize_path(EXAMPLE).simplify_path(), root.path_join("example-theme"))
	var bad := FileAccess.open(root.path_join("example-theme/themes/broken.json"), FileAccess.WRITE)
	bad.store_string("{\"tokens\": {\"text\": 5}}")
	bad.close()
	bad = FileAccess.open(root.path_join("example-theme/themes/odd.json"), FileAccess.WRITE)
	bad.store_string("{\"name\": 5, \"base\": 7, \"tokens\": {}}")
	bad.close()
	UserSettings.set_mods_enabled(PackedStringArray(["example-theme"]))
	var loader := ModLoader.new()
	loader.start(root)
	var mod := loader.get_mod("example-theme")
	check_eq(mod.status, "", "the mod loads")
	check(ModernTheme.ids.has("sunset"), "its theme is registered")
	check_eq(ModernTheme.names.get("sunset"), "Sunset", "with its name")
	check(not ModernTheme.ids.has("broken") and not ModernTheme.ids.has("odd"), "the bad files are not")
	check_eq(mod.warnings.size(), 2, "and are noted on the mod")
	check(String(mod.warnings[0]).begins_with("themes/broken.json: token text"), "saying why: %s" % [mod.warnings])
	check(NeoSettingsPage.themes_list().has("sunset"), "the settings page offers it")
	check_eq(ModernTheme.make("sunset").get_meta("modern")["id"], "sunset", "make() builds it")
	UserSettings.set_ui_theme("sunset")
	check_eq(UserSettings.ui_theme(), "sunset", "it can be the saved choice")
	loader.started()
	loader.free()
	# Next start with the mod off: the saved choice falls back to the original interface.
	UserSettings.set_mods_enabled(PackedStringArray())
	var again := ModLoader.new()
	again.start(root)
	check(not ModernTheme.ids.has("sunset"), "a start without the mod drops its theme")
	check_eq(UserSettings.ui_theme(), ModernTheme.ORIGINAL, "and the saved choice falls back")
	again.free()
	ModContent.dirs = PackedStringArray()
	ModernTheme.reset_mod_themes()
	UserSettings.path = saved
