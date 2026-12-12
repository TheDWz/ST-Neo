# SPDX-License-Identifier: GPL-3.0-or-later
class_name NeoSettingsPage
extends RefCounted
## ST-Neo's own settings, the second page of the options screen. It is built from the original options screen's
## art (the background and the Done button, the radio buttons, the font) and ST-Neo's own text; the original
## has no such settings, so nothing here is measured.

const KEY := "shell/neosettings"
const _OPTIONS_DIR := "ui/shell/optionsmenu"
const _PANEL_IMAGE := "neo/panel"
const _FONT := "fonts/comixheavy_1.res"
const _PANEL := Rect2(12, 92, 776, 400)
const _NOT_AVAILABLE := "Re-import is not available in this build yet."
## One radio button per row: where it sits on the 800x600 canvas, its text, and what pressing it does.
const _ROWS: Array[Dictionary] = [
	{"key": "scale_up", "at": Vector2(36, 150), "text": "Scale up to fit the window"},
	{"key": "original_size", "at": Vector2(36, 190), "text": "Original size, never enlarged"},
	{"key": "sharp", "at": Vector2(36, 230), "text": "Sharp whole-number scaling"},
	{"key": "modern_ui", "at": Vector2(36, 330), "text": "Modern UI (coming later)"},
	{"key": "intro", "at": Vector2(36, 370), "text": "Play the original intro"},
	{"key": "windowed", "at": Vector2(420, 150), "text": "Windowed"},
	{"key": "fullscreen", "at": Vector2(420, 190), "text": "Fullscreen"},
	{"key": "borderless", "at": Vector2(420, 230), "text": "Borderless window"},
	{"key": "reimport", "at": Vector2(420, 330), "text": "Re-import the game files"},
]
const _HEADINGS := [
	["UI SIZE", Vector2(36, 108)], ["WINDOW", Vector2(420, 108)],
	["OPTIONS", Vector2(36, 290)], ["GAME FILES", Vector2(420, 290)],
]

## Set by the importer's re-import (phase A); until then pressing "Re-import" only says so.
static var reimport := Callable()


## The page as a UiScreen, or null when the import has no options screen.
static func build(import_dir: String) -> UiScreen:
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
	for row in _ROWS:
		instances.append([row["at"].x, row["at"].y])
	radial["instances"] = instances
	var panel_rect := [_PANEL.position.x, _PANEL.position.y, _PANEL.size.x, _PANEL.size.y]
	var layout := {"screen": KEY, "widgets": [
		{"name": "background", "kind": "image", "rect": [0, 0, 800, 600], "frames": [background["frames"][0]]},
		{"name": "panel", "kind": "image", "rect": panel_rect, "frames": [{"rect": panel_rect, "layers": [
			{"image": _PANEL_IMAGE, "rect": panel_rect, "src": [0, 0, _PANEL.size.x, _PANEL.size.y]}]}]},
		radial,
		original["done"],
	], "texts": _texts()}
	var cache := {}
	var textures := func(rel: String) -> Texture2D:
		if not cache.has(rel):
			var img := _panel_image() if rel == _PANEL_IMAGE else Image.load_from_file(dir.path_join(rel))
			cache[rel] = ImageTexture.create_from_image(img) if img != null else null
		return cache[rel]
	var fonts := func(rel: String) -> Font:
		var f := import_dir.path_join(rel)
		return load(f) as Font if FileAccess.file_exists(f) else null
	var screen := UiScreen.new()
	screen.build(layout, textures, fonts)
	screen.widget("background").mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.widget("panel").mouse_filter = Control.MOUSE_FILTER_IGNORE
	for row in _ROWS.size():
		screen.set_text("row%d" % row, _ROWS[row]["text"])
	for i in _HEADINGS.size():
		screen.set_text("heading%d" % i, _HEADINGS[i][0])
	return screen


## A flat panel in the options screen's blue with a lighter edge (its own panels are baked into the background).
static func _panel_image() -> Image:
	var img := Image.create(int(_PANEL.size.x), int(_PANEL.size.y), false, Image.FORMAT_RGBA8)
	img.fill(Color8(82, 164, 255))
	img.fill_rect(Rect2i(2, 2, img.get_width() - 4, img.get_height() - 4), Color8(74, 148, 238))
	return img


static func _texts() -> Array:
	var out: Array = []
	for i in _ROWS.size():
		var at: Vector2 = _ROWS[i]["at"]
		out.append({"name": "row%d" % i, "rect": [at.x + 40, at.y, 330, 30], "font": _FONT, "size": 20,
				"color": "#14286e", "align": "left"})
	for i in _HEADINGS.size():
		var at: Vector2 = _HEADINGS[i][1]
		out.append({"name": "heading%d" % i, "rect": [at.x, at.y, 340, 30], "font": _FONT, "size": 24,
				"color": "#0c1f66", "bold": true, "align": "left"})
	out.append({"name": "status", "rect": [420, 370, 340, 60], "font": _FONT, "size": 16, "color": "#14286e",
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
		"modern_ui": UserSettings.modern_ui(),
		"intro": UserSettings.original_intro(),
		"windowed": mode == UserSettings.WindowMode.WINDOWED,
		"fullscreen": mode == UserSettings.WindowMode.FULLSCREEN,
		"borderless": mode == UserSettings.WindowMode.BORDERLESS,
	}
	for i in _ROWS.size():
		screen.widget("radial", i).selected = on.get(_ROWS[i]["key"], false)
	screen.widget("radial", _row("sharp")).disabled = original  # whole numbers only matter when scaling up


static func _row(key: String) -> int:
	return _ROWS.find_custom(func(r: Dictionary) -> bool: return r["key"] == key)


## Radio `instance` was pressed: store the setting, apply it, redraw.
static func press(screen: UiScreen, instance: int, window: Window) -> void:
	var key: String = _ROWS[instance]["key"]
	screen.set_text("status", "")
	match key:
		"scale_up", "original_size":
			UserSettings.set_ui_original_size(key == "original_size")
		"sharp":
			UserSettings.set_ui_sharp_scaling(not UserSettings.ui_sharp_scaling())
		"modern_ui":
			UserSettings.set_modern_ui(not UserSettings.modern_ui())
		"intro":
			UserSettings.set_original_intro(not UserSettings.original_intro())
		"windowed", "fullscreen", "borderless":
			UserSettings.set_window_mode(UserSettings.WindowMode.get(key.to_upper()))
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
