# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## UiMetrics (docs/android.md): the touch UI scale from the DPI, the safe area, and Android's default theme.


func test_desktop_scale_is_the_height_over_720() -> void:
	check(is_equal_approx(UiMetrics.scale_for(720.0, Vector2(1280, 720), false, 420.0), 1.0),
			"720 px is scale 1 whatever the DPI")
	check(is_equal_approx(UiMetrics.scale_for(1080.0, Vector2(1920, 1080), false, 420.0), 1.5), "1080 px is 1.5")
	check(is_equal_approx(UiMetrics.scale_for(100.0, Vector2(178, 100), false), 0.25), "never below a quarter")


func test_touch_scale_gives_a_nine_mm_button_within_the_cap() -> void:
	# 9 mm at 274 dpi is 97.1 px: a 32 px button needs scale 3.03, which a 3840x2160 screen has room for.
	var wanted := UiMetrics.scale_for(2160.0, Vector2(3840, 2160), true, 274.0)
	check(is_equal_approx(wanted, UiMetrics.mm_to_px(9.0, 274.0) / UiMetrics.BUTTON_PX), "the button is 9 mm")
	check(UiMetrics.BUTTON_PX * wanted >= 97.0, "97 px or more")
	# A phone (2208 px of safe width, 420 dpi) wants 4.65, but its top bar needs 932 logical px of width.
	check(is_equal_approx(UiMetrics.scale_for(1080.0, Vector2(2208, 1080), true, 420.0),
			2208.0 / UiMetrics.MIN_LOGICAL_WIDTH),
			"phone: capped by the top bar's width, not by the rail")
	check(UiMetrics.scale_for(1080.0, Vector2(2208, 1080), true, 420.0) > 1080.0 / 610.0,
			"...which is more than the rail allowed")
	check(UiMetrics.scale_for(1080.0, Vector2(2208, 1080), true, 420.0) >= 1.5, "...and never below the plain scale")
	# A square-ish foldable (2176x1812, 373 dpi) wants 4.1 and its width allows 2176 / 932 = 2.3: the plain 1812 / 720
	# (today's scale, which it never goes below) is higher, so that is what it gets.
	check(is_equal_approx(UiMetrics.scale_for(1812.0, Vector2(2176, 1812), true, 373.0), 1812.0 / 720.0),
			"foldable keeps the floor")
	check(is_equal_approx(UiMetrics.scale_for(1000.0, Vector2(1900, 1000), true, 373.0),
			1900.0 / UiMetrics.MIN_LOGICAL_WIDTH),
			"capped by width")


func test_touch_scale_never_goes_below_the_plain_scale() -> void:
	check(is_equal_approx(UiMetrics.scale_for(2160.0, Vector2(3840, 2160), true, 96.0), 3.0),
			"a low-DPI big screen keeps height / 720")
	check(is_equal_approx(UiMetrics.scale_for(720.0, Vector2(1280, 720), true, 20.0), 1.0), "so does a tiny DPI")


func test_mm_to_px() -> void:
	check(is_equal_approx(UiMetrics.mm_to_px(25.4, 300.0), 300.0), "an inch is the DPI in px")
	check(is_equal_approx(UiMetrics.mm_to_px(1.5, 420.0), 1.5 * 420.0 / 25.4), "1.5 mm")


func test_safe_rect() -> void:
	var window := Vector2(2400, 1080)
	var cutout := Rect2(100, 0, 2200, 1000)  # a camera cutout left, rounded corners right and bottom
	check_eq(UiMetrics.safe_rect(window, cutout, true), cutout, "inside the window it is the safe area")
	check_eq(UiMetrics.safe_rect(window, Rect2(-50, -20, 3000, 2000), true), Rect2(Vector2.ZERO, window),
			"clipped to the window")
	check_eq(UiMetrics.safe_rect(window, Rect2(), true), Rect2(Vector2.ZERO, window), "no safe area: the whole window")
	check_eq(UiMetrics.safe_rect(window, Rect2(5000, 5000, 10, 10), true), Rect2(Vector2.ZERO, window),
			"off the window: all of it")
	check_eq(UiMetrics.safe_rect(window, cutout, false), Rect2(Vector2.ZERO, window), "a desktop ignores it")


func test_hud_stays_inside_the_safe_area() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 420.0
	UiMetrics.safe_override = Rect2(120, 40, 2160, 960)
	var hud := ModernHud.new()
	hud.size = Vector2(2400, 1080)
	hud.apply_theme("chunky")
	var safe := UiMetrics.safe_rect(hud.size)
	for part in ["TopBar", "BuildRail"]:
		var c := hud.find_child(part, true, false) as Control
		check(safe.encloses(Rect2(c.position, c.get_combined_minimum_size())), part + " is inside the safe area")
	check(is_equal_approx(hud.ui_scale, 2160.0 / UiMetrics.MIN_LOGICAL_WIDTH), "the phone's HUD scale fits the safe width")
	hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0
	UiMetrics.safe_override = Rect2()


func test_android_defaults_to_chunky_until_a_choice_is_made() -> void:
	var saved := UserSettings.path
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("android_default.cfg")
	check_eq(ModernTheme.setting(true), "chunky", "Android, nothing chosen: Chunky")
	check_eq(ModernTheme.setting(false), ModernTheme.ORIGINAL, "the desktop is unchanged")
	UserSettings.set_ui_theme(ModernTheme.ORIGINAL)
	check_eq(ModernTheme.setting(true), ModernTheme.ORIGINAL, "a player who chose the original keeps it")
	UserSettings.set_ui_theme("glass")
	check_eq(ModernTheme.setting(true), "glass", "so does one who chose Glass")
	UserSettings.path = saved


func test_a_window_wider_than_the_screen_gets_a_smaller_scale_of_its_own() -> void:
	UiMetrics.touch_override = 1
	UiMetrics.dpi_override = 373.0
	var hud := ModernHud.new()
	hud.size = Vector2(2176, 1812)
	hud.apply_theme("chunky")
	var win := ModernWindow.new("Staff", "Hire staff", 860.0)
	hud.open_window(win, true)
	check(win.size.x <= 2176.0 - 2.0 * 16.0 * hud.ui_scale + 0.5, "the Staff window (860 px at scale 1) fits the width")
	check(ModernWindow.scale_of(win) < hud.ui_scale, "...at a scale below the HUD's")
	hud.apply_theme("glass")
	check(win.size.x <= 2176.0, "still fits after a theme change")
	hud.free()
	UiMetrics.touch_override = -1
	UiMetrics.dpi_override = 0.0


func test_a_shrunk_window_gets_the_huds_scale_back_when_the_screen_widens() -> void:
	var hud := ModernHud.new()
	hud.size = Vector2(1280, 720)
	hud.apply_theme("chunky")
	var win := ModernWindow.new("Staff", "Hire staff", 860.0)
	hud.open_window(win, true)
	check_eq(ModernWindow.scale_of(win), hud.ui_scale, "wide enough: the HUD's scale")
	hud.size = Vector2(800, 720)
	hud._layout()
	check(ModernWindow.scale_of(win) < hud.ui_scale, "narrowed: a smaller scale of its own")
	hud.size = Vector2(1280, 720)
	hud._layout()
	check_eq(ModernWindow.scale_of(win), hud.ui_scale, "widened again: the HUD's scale back")
	hud.free()


func test_a_panel_taller_than_allowed_scrolls() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var panel := ModernPanel.new()
	var column := VBoxContainer.new()
	var box := Control.new()
	box.custom_minimum_size = Vector2(100, 900)
	column.add_child(box)
	panel.add_child(panel.scroll_content(column))
	tree.root.add_child(panel)
	panel.max_height = 400.0
	check(panel.get_combined_minimum_size().y <= 400.5, "the panel is at most max_height")
	panel.max_height = INF
	check(panel.get_combined_minimum_size().y >= 900.0, "without a limit it is as tall as its content")
	panel.free()
