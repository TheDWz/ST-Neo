# SPDX-License-Identifier: GPL-3.0-or-later
class_name NeoSettingsPage
extends RefCounted
## ST-Neo's own settings, opened by the main menu's ST-Neo title (ShellTitle). It is built from the original options screen's
## art (the background and the Done button, the radio buttons, the font) and ST-Neo's own text; the original
## has no such settings, so nothing here is measured.

const KEY := "shell/neosettings"
const _OPTIONS_DIR := "ui/shell/optionsmenu"
const _PANEL_IMAGE := "neo/panel"
const _FONT := "fonts/comixheavy_1.res"
const _PANEL := Rect2(12, 92, 776, 400)
## Flat patches in the background's blue over the original page's "Detail" and "Color Depth" headings.
const _COVERS := {"neo/cover_l": Rect2(8, 34, 270, 56), "neo/cover_r": Rect2(526, 34, 266, 56)}
## The unlit radio the original page has in its background art (measured on the render): a dark ring and a dark
## green dot, centred 14.5, 14 from the radio's position.
const _DOT_CENTRE := Vector2(14.5, 14.0)
const _DOT_RING := 13.0
const _DOT_FILL := 9.5
const _NOT_AVAILABLE := "Re-import is not available here."
## Shown on Android only, under the interface row (two lines: a text field does not wrap).
const ANDROID_NOTE := ["The original interface is small on", "phones. Chunky is easier to tap."]
## One radio button per row: where it sits on the 800x600 canvas, its text, and what pressing it does.
const _ROWS: Array[Dictionary] = [
	{"key": "scale_up", "at": Vector2(36, 150), "text": "Scale up to fit the window"},
	{"key": "original_size", "at": Vector2(36, 190), "text": "Original size, never enlarged"},
	{"key": "sharp", "at": Vector2(36, 230), "text": "Sharp whole-number scaling"},
	{"key": "theme", "at": Vector2(36, 330), "text": "Interface: Original"},
	{"key": "intro", "at": Vector2(36, 370), "text": "Play the original intro"},
	{"key": "windowed", "at": Vector2(420, 150), "text": "Windowed"},
	{"key": "fullscreen", "at": Vector2(420, 190), "text": "Fullscreen"},
	{"key": "borderless", "at": Vector2(420, 230), "text": "Borderless window"},
	{"key": "reimport", "at": Vector2(420, 330), "text": "Re-import the game files"},
	{"key": "prompts", "at": Vector2(36, 410), "text": "Controller icons: Auto"},
	{"key": "export_logs", "at": Vector2(420, 370), "text": "Export logs"},
	{"key": "updates", "at": Vector2(420, 410), "text": "Check for updates"},
	{"key": "mods", "at": Vector2(36, 450), "text": "Mods..."},
]
const _HEADINGS := [
	["UI SIZE", Vector2(36, 108)], ["WINDOW", Vector2(420, 108)],
	["OPTIONS", Vector2(36, 290)], ["GAME FILES", Vector2(420, 290)],
]

## The rows and headings this page shows (the Android build's rows and headings, set by build()): a phone has no
## window to size, so the Window block goes and Game files moves up into its place.
static var _rows: Array[Dictionary] = _ROWS
static var _headings: Array = _HEADINGS
## Whether this is the Android build (tests and renders set it).
static var android := OS.has_feature("android")
const _WINDOW_KEYS := ["windowed", "fullscreen", "borderless"]
const _GAME_FILES_UP := {
	"reimport": Vector2(420, 150), "export_logs": Vector2(420, 190), "updates": Vector2(420, 230),
	"mods": Vector2(420, 270),
}

## What "Re-import" calls: the shell sets it to ImporterScreen.reimport; unset, pressing it only says so.
static var reimport := Callable()
## What "Mods..." calls: the shell sets it to open its Mods window (ModernModsList).
static var open_mods := Callable()
## What "Check for updates" calls with a newer release (UpdateCheck.verdict()): the shell opens its update prompt.
static var open_update := Callable()


## The page as a UiScreen, or null when the import has no options screen.
static func build(import_dir: String) -> UiScreen:
	_rows = _ROWS
	_headings = _HEADINGS
	if android:
		_rows = []
		for row in _ROWS:
			if row["key"] in _WINDOW_KEYS or row["key"] == "prompts":  # the Android note sits where prompts would
				continue
			if row["key"] in _GAME_FILES_UP:  # up into the Window block's place
				row = row.merged({"at": _GAME_FILES_UP[row["key"]]}, true)
			_rows.append(row)
		_headings = [_headings[0], _headings[2], ["GAME FILES", Vector2(420, 108)]]
	var dir := import_dir.path_join(_OPTIONS_DIR)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("layout.json")))
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	var original := {}
	for w: Dictionary in parsed["widgets"]:
		original[String(w["name"])] = w
	if not (original.has("background") and original.has("radial") and original.has("done")):
		return null
	var background: Dictionary = original["background"]
	var radial: Dictionary = (original["radial"] as Dictionary).duplicate()
	var instances: Array = []
	for row in _rows:
		instances.append([row["at"].x, row["at"].y])
	radial["instances"] = instances
	radial["hit_rect"] = [36, 108, 370, 30]  # the label's row presses too, not only the round button
	var panel_rect := [_PANEL.position.x, _PANEL.position.y, _PANEL.size.x, _PANEL.size.y]
	var layout := {"screen": KEY, "widgets": [
		{"name": "background", "kind": "image", "rect": [0, 0, 800, 600], "frames": [background["frames"][0]]},
		{"name": "panel", "kind": "image", "rect": panel_rect, "frames": [{"rect": panel_rect, "layers": [
			{"image": _PANEL_IMAGE, "rect": panel_rect, "src": [0, 0, _PANEL.size.x, _PANEL.size.y]}]}]},
		_cover("neo/cover_l"), _cover("neo/cover_r"),
		radial,
		original["done"],
	], "texts": _texts()}
	var cache := {}
	var textures := func(rel: String) -> Texture2D:
		if not cache.has(rel):
			var img: Image
			if rel == _PANEL_IMAGE:
				img = _panel_image()
			elif _COVERS.has(rel):
				img = Image.create(int(_COVERS[rel].size.x), int(_COVERS[rel].size.y), false, Image.FORMAT_RGBA8)
				img.fill(Color8(82, 164, 255))
			else:
				img = Image.load_from_file(dir.path_join(rel))
			cache[rel] = ImageTexture.create_from_image(img) if img != null else null
		return cache[rel]
	var fonts := func(rel: String) -> Font:
		var f := import_dir.path_join(rel)
		return load(f) as Font if FileAccess.file_exists(f) else null
	var screen := UiScreen.new()
	screen.build(layout, textures, fonts)
	screen.widget("background").mouse_filter = Control.MOUSE_FILTER_IGNORE
	for still: String in ["panel", "cover_l", "cover_r"]:
		screen.widget(still).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for row in _rows.size():
		screen.set_text("row%d" % row, _rows[row]["text"])
	for i in _headings.size():
		screen.set_text("heading%d" % i, _headings[i][0])
	if android:
		for i in ANDROID_NOTE.size():
			screen.set_text("note%d" % i, ANDROID_NOTE[i])
	return screen


## A flat panel in the options screen's blue with a lighter edge (its own panels are baked into the background).
static func _panel_image() -> Image:
	var img := Image.create(int(_PANEL.size.x), int(_PANEL.size.y), false, Image.FORMAT_RGBA8)
	img.fill(Color8(82, 164, 255))
	img.fill_rect(Rect2i(2, 2, img.get_width() - 4, img.get_height() - 4), Color8(74, 148, 238))
	for row in _rows:
		var c: Vector2 = row["at"] + _DOT_CENTRE - _PANEL.position
		_disc(img, c, _DOT_RING, Color8(32, 74, 139))
		_disc(img, c, _DOT_FILL, Color8(0, 148, 0))
	return img


static func _disc(img: Image, centre: Vector2, radius: float, color: Color) -> void:
	for y in range(floori(centre.y - radius), ceili(centre.y + radius) + 1):
		for x in range(floori(centre.x - radius), ceili(centre.x + radius) + 1):
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) <= radius:
				img.set_pixel(x, y, color)


static func _cover(rel: String) -> Dictionary:
	var r: Rect2 = _COVERS[rel]
	var rect := [r.position.x, r.position.y, r.size.x, r.size.y]
	return {"name": rel.get_file(), "kind": "image", "rect": rect, "frames": [{"rect": rect, "layers": [
		{"image": rel, "rect": rect, "src": [0, 0, r.size.x, r.size.y]}]}]}


static func _texts() -> Array:
	var out: Array = []
	for i in _rows.size():
		var at: Vector2 = _rows[i]["at"]
		out.append({"name": "row%d" % i, "rect": [at.x + 40, at.y, 330, 30], "font": _FONT, "size": 20,
				"color": "#14286e", "align": "left"})
	for i in _headings.size():
		var at: Vector2 = _headings[i][1]
		out.append({"name": "heading%d" % i, "rect": [at.x, at.y, 340, 30], "font": _FONT, "size": 24,
				"color": "#0c1f66", "bold": true, "align": "left"})
	for i in ANDROID_NOTE.size():
		out.append({"name": "note%d" % i, "rect": [36, 410 + i * 24, 360, 24], "font": _FONT, "size": 16,
				"color": "#14286e", "align": "left"})
	# The status line, under the Game files rows (on a phone, under Mods... at their foot).
	var below: Vector2 = _rows[_row("mods" if android else "updates")]["at"] + Vector2(0, 40)
	out.append({"name": "status", "rect": [below.x, below.y, 340, 60], "font": _FONT, "size": 16, "color": "#14286e",
			"align": "left"})
	return out


## Shows each radio as the settings have it.
static func refresh(screen: UiScreen) -> void:
	var original := UserSettings.ui_original_size()
	var mode := UserSettings.window_mode()
	var on := {
		"scale_up": not original,
		"original_size": original,
		"sharp": UserSettings.ui_sharp_scaling(),
		"theme": UserSettings.ui_theme() != ModernTheme.ORIGINAL,
		"intro": UserSettings.original_intro(),
		"windowed": mode == UserSettings.WindowMode.WINDOWED,
		"fullscreen": mode == UserSettings.WindowMode.FULLSCREEN,
		"borderless": mode == UserSettings.WindowMode.BORDERLESS,
	}
	for i in _rows.size():
		screen.widget("radial", i).selected = on.get(_rows[i]["key"], false)
	var theme := UserSettings.ui_theme()
	screen.set_text("row%d" % _row("theme"), "Interface: " + ModernTheme.NAMES.get(theme, "Original"))
	if _row("prompts") >= 0:
		screen.set_text("row%d" % _row("prompts"), "Controller icons: " + PadGlyphs.NAMES[UserSettings.pad_prompts()])
	screen.widget("radial", _row("sharp")).disabled = original  # whole numbers only matter when scaling up


## What the interface row cycles through: Original, then every modern theme, a mod's ones included.
static func themes_list() -> PackedStringArray:
	return PackedStringArray([ModernTheme.ORIGINAL]) + ModernTheme.IDS


static func _row(key: String) -> int:
	return _rows.find_custom(func(r: Dictionary) -> bool: return r["key"] == key)


## Radio `instance` was pressed: store the setting, apply it, redraw.
static func press(screen: UiScreen, instance: int, window: Window) -> void:
	var key: String = _rows[instance]["key"]
	screen.set_text("status", "")
	match key:
		"scale_up", "original_size":
			UserSettings.set_ui_original_size(key == "original_size")
		"sharp":
			UserSettings.set_ui_sharp_scaling(not UserSettings.ui_sharp_scaling())
		"theme":  # the next one; the game picks it up when a school opens
			var themes := themes_list()
			UserSettings.set_ui_theme(themes[(themes.find(UserSettings.ui_theme()) + 1) % themes.size()])
		"intro":
			UserSettings.set_original_intro(not UserSettings.original_intro())
		"prompts":  # the next choice
			UserSettings.set_pad_prompts(PadGlyphs.CHOICES[(PadGlyphs.CHOICES.find(UserSettings.pad_prompts()) + 1)
					% PadGlyphs.CHOICES.size()])
		"windowed", "fullscreen", "borderless":
			UserSettings.set_window_mode(UserSettings.WindowMode.get(key.to_upper()))
		"export_logs":
			var result := GameLog.export_for_player()
			screen.set_text("status", "Logs saved in Downloads." if result[0] else String(result[1]))
		"updates":
			screen.set_text("status", "Checking for updates...")
			UpdateCheck.start(screen, func(found: Dictionary) -> void:
				if is_instance_valid(screen):
					screen.set_text("status", found["text"])
				if found["newer"] and open_update.is_valid():
					open_update.call(found))
		"mods":
			if open_mods.is_valid():
				open_mods.call()
		"reimport":
			if reimport.is_valid():
				reimport.call()
			else:
				screen.set_text("status", _NOT_AVAILABLE)
	if key in ["windowed", "fullscreen", "borderless"]:
		UserSettings.apply_window(window)  # not the size: a window the player resized stays that size
	else:
		UserSettings.apply_display()
	screen.relayout()
	refresh(screen)
