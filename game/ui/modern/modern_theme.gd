# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernTheme
extends RefCounted
## The modern UI's four themes (docs/modern_ui.md): Glass, Aero, Chunky and Notebook. `make()` turns a
## theme's token table into a Godot Theme at a UI scale; every pixel size below is for a 720 px high window.
##
## Theme types it defines (beside Label and Button):
##   Label variations  HeadingLabel (heading font, title size), BoldLabel, MutedLabel, BodyLabel
##   Button variations SelectedButton (open category, active speed), AccentButton (Place building),
##                     RoundButton (the top bar's round icon buttons), RailButton (icon over label), SwatchButton and
##                     SwatchSelectedButton (a picture swatch: small corner radius)
##   ModernPanel / ModernTicker  see ModernPanel; StatCell (a PanelContainer)
## The window kit's types (ModernWindow): Label variations KickerLabel, GoodLabel; Button variation TabButton (an
## unselected segmented tab; the selected one is SelectedButton); PanelContainer variation TabTrack; ProgressBar
## variation StatBar; PanelContainer variation QuoteBox; the HSeparator, HSlider and VScrollBar styles.

const ORIGINAL := "original"
const BUILT_IN: PackedStringArray = ["glass", "aero", "chunky", "notebook"]
const _FONT_DIR := "res://ui/modern/fonts/"
const _BUTTON_STATES: PackedStringArray = ["normal", "hover", "pressed", "disabled", "focus"]

## Every theme: the built-in ones first (in that order), then those mods registered (register()).
static var ids: PackedStringArray = BUILT_IN.duplicate()  # a copy: appending to it would change the constant
static var names: Dictionary = {"glass": "Glass", "aero": "Aero", "chunky": "Chunky", "notebook": "Notebook"}

# Each token follows docs/modern_ui.md. Colours are Color8 (r, g, b, a 0-255). "glass" themes blur what is behind
# their panels; "gel" puts the gloss layer on buttons; "outline" is Chunky's dark border; "ruled" is Notebook's lines.
static var _tokens: Dictionary = {
	"glass": {
		"body_font": "Inter.ttf", "heading_font": "Inter.ttf", "bold": 600, "regular": 400, "title": 24,
		"text": Color8(255, 255, 255), "muted": Color8(225, 234, 242), "body": Color8(240, 245, 249),
		"negative": Color8(255, 154, 150), "good": Color8(143, 240, 190),
		"panel_fill": Color8(16, 30, 46, 77), "panel_radius": 30, "ctl_radius": 999,
		"ctl_fill": Color8(255, 255, 255, 41), "cell_fill": Color8(255, 255, 255, 31),
		"sel_fill": Color8(255, 255, 255, 235), "sel_text": Color8(16, 32, 46),
		"accents": [Color8(143, 240, 224), Color8(255, 212, 121), Color8(185, 168, 255)], "on_accent": Color8(6, 40, 58),
		"glass": true, "blur": 24.0, "saturate": 1.9, "brightness": 0.9, "sheen_angle": 140.0, "sheen_mid": 0.45,
		"sheen": [Color8(255, 255, 255, 71), Color8(255, 255, 255, 15), Color8(255, 255, 255, 36)],
		"rim": Color8(255, 255, 255, 115), "hi1": Color8(255, 255, 255, 179), "hi1_off": Vector2(1, 1),
		"hi2": Color8(255, 255, 255, 51), "hi2_off": Vector2(-1, -1), "glow": Color8(0, 0, 0, 0), "glow_px": 0.0,
		"shadow": Color8(0, 20, 40, 89), "shadow_off": Vector2(0, 16), "shadow_blur": 40.0,
		"ctl_border": Color8(255, 255, 255, 90), "ctl_shadow": Color8(0, 0, 0, 64),
		"ticker_fill": Color8(16, 30, 46, 89), "ticker_text": Color8(255, 255, 255), "focus_edge": Color8(6, 40, 58),
	},
	"aero": {
		"body_font": "NotoSans.ttf", "heading_font": "NotoSans.ttf", "bold": 700, "regular": 400, "title": 24,
		"negative": Color8(200, 50, 50), "good": Color8(30, 140, 60), "text": Color8(11, 42, 69),
				"muted": Color8(47, 85, 116), "body": Color8(23, 58, 88),
		"panel_fill": Color8(235, 248, 255, 107), "panel_radius": 22, "ctl_radius": 14,
		"ctl_fill": Color8(255, 255, 255, 115), "cell_fill": Color8(255, 255, 255, 102),
		"sel_fill": Color8(21, 147, 216), "sel_text": Color8(255, 255, 255),
		"accents": [Color8(26, 163, 232), Color8(60, 191, 90), Color8(242, 161, 46)], "on_accent": Color8(255, 255, 255),
		"glass": true, "gel": true, "blur": 18.0, "saturate": 1.7, "brightness": 1.0, "sheen_angle": 180.0,
		"sheen_mid": 1.0, "sheen": [Color8(255, 255, 255, 158), Color8(255, 255, 255, 56), Color8(255, 255, 255, 56)],
		"rim": Color8(255, 255, 255, 204), "hi1": Color8(255, 255, 255, 242), "hi1_off": Vector2(0, 1),
		"hi2": Color8(0, 0, 0, 0), "hi2_off": Vector2(0, 0), "glow": Color8(120, 200, 255, 46), "glow_px": 20.0,
		"shadow": Color8(0, 50, 100, 71), "shadow_off": Vector2(0, 12), "shadow_blur": 32.0,
		"ctl_border": Color8(255, 255, 255, 153), "ctl_shadow": Color8(0, 60, 110, 77),
		"ticker_fill": Color8(21, 147, 216), "ticker_text": Color8(255, 255, 255), "focus_edge": Color8(11, 42, 69),
	},
	"chunky": {
		"body_font": "Fredoka.ttf", "heading_font": "Fredoka.ttf", "bold": 700, "regular": 500, "title": 26,
		"negative": Color8(200, 50, 50), "good": Color8(30, 140, 60), "text": Color8(31, 35, 64),
				"muted": Color8(90, 95, 128), "body": Color8(58, 63, 96),
		"panel_fill": Color8(255, 248, 236), "panel_radius": 20, "ctl_radius": 12,
		"ctl_fill": Color8(239, 228, 207), "cell_fill": Color8(244, 234, 214),
		"sel_fill": Color8(31, 35, 64), "sel_text": Color8(255, 255, 255),
		"accents": [Color8(255, 197, 61), Color8(92, 200, 255), Color8(255, 122, 89)], "on_accent": Color8(31, 35, 64),
		"outline": Color8(31, 35, 64), "outline_w": 3.0, "shadow_off": Vector2(0, 6), "shadow": Color8(31, 35, 64),
		"bottom_edge": 4.0, "ctl_shadow": Color8(0, 0, 0, 0),
		"ticker_fill": Color8(31, 35, 64), "ticker_text": Color8(255, 248, 236), "ticker_border": Color8(255, 248, 236),
		"focus_edge": Color8(31, 35, 64), "badge_px": 32.0,
	},
	"notebook": {
		"body_font": "Nunito.ttf", "heading_font": "Kalam-Bold.ttf", "bold": 800, "regular": 500, "title": 28,
		"negative": Color8(200, 50, 50), "good": Color8(30, 130, 70), "text": Color8(34, 48, 90),
				"muted": Color8(86, 97, 138), "body": Color8(52, 64, 106),
		"panel_fill": Color8(253, 252, 247), "panel_radius": 6, "ctl_radius": 6,
		"ctl_fill": Color8(238, 240, 247), "cell_fill": Color8(243, 244, 249),
		"sel_fill": Color8(34, 48, 90), "sel_text": Color8(255, 255, 255),
		"accents": [Color8(255, 216, 77), Color8(138, 209, 194), Color8(244, 165, 176)], "on_accent": Color8(34, 48, 90),
		"margin": Color8(229, 107, 111), "margin_w": 6.0, "ruled": Color8(80, 120, 200, 41), "ruled_pitch": 28.0,
		"shadow_off": Vector2(2, 3), "shadow": Color8(34, 48, 90, 64), "ctl_shadow": Color8(0, 0, 0, 0),
		"ticker_fill": Color8(255, 243, 168), "ticker_text": Color8(34, 48, 90), "ticker_radius": 4,
		"focus_edge": Color8(34, 48, 90), "badge_px": 26.0,
	},
}

static var _fonts: Dictionary = {}  # file name -> FontFile


## On a phone or tablet the glass themes hide more of the map behind their panels: a busy, bright world under a thin
## tint made their text hard to read there.
static var _touch_tokens: Dictionary = {
	"glass":
			{"panel_fill": Color8(16, 30, 46, 184), "ticker_fill": Color8(16, 30, 46, 200), "saturate": 1.0, "brightness": 0.6},
	"aero": {"panel_fill": Color8(235, 248, 255, 215), "saturate": 1.0},
}
static var _touch_cache: Dictionary = {}


## The tokens of theme `id` (empty for an unknown id); a touch device's glass overrides included.
static func tokens(id: String) -> Dictionary:
	if not UiMetrics.is_touch() or not _touch_tokens.has(id):
		return _tokens.get(id, {})
	if not _touch_cache.has(id):
		_touch_cache[id] = (_tokens[id] as Dictionary).merged(_touch_tokens[id], true)
	return _touch_cache[id]


## Normalises a setting value ("Glass", " glass ") to an id: one of ids or ORIGINAL (also for a mod theme whose mod
## is not loaded).
static func normalize(value: String) -> String:
	var id := value.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	return id if id in ids else ORIGINAL


## Adds a mod's theme `id` called `name`: theme `base`'s tokens with `changes` over them, so a mod lists only what it
## changes, and only tokens the base has. Values are as JSON gives them, converted by the base token's type: a colour is
## "#rrggbb", "#rrggbbaa" or [r, g, b] / [r, g, b, a] from 0 to 1; a list of colours (accents, sheen) is as many of
## those as the base has; an offset is [x, y]; false removes a look flag (glass, gel); a font (body_font, heading_font)
## is a built-in font's file name or a .ttf/.otf path inside the mod's folder `dir`. Registering an id again replaces
## it. Returns "" or what was wrong (nothing is added then).
static func register(id: String, name: String, changes: Dictionary, base := "glass", dir := "") -> String:
	# normalize() must give the id back unchanged, or the saved setting would never find it
	if not id.is_valid_ascii_identifier() or id != id.to_lower() or id == ORIGINAL:
		return "the theme id %s must be lower-case letters, digits and _" % id
	if id in BUILT_IN:
		return "%s is a built-in theme" % id
	if not _tokens.has(base) or base == id:
		return "there is no theme %s to base it on" % base
	var t: Dictionary = (_tokens[base] as Dictionary).duplicate()
	for key: Variant in changes:
		if not t.has(key):
			return "%s has no token %s" % [base, key]
		var value: Variant = _token_value(t[key], changes[key], dir)
		if value == null:
			return "token %s: %s is not a %s" % [key, JSON.stringify(changes[key]),
					"font in the game or the mod" if t[key] is String else type_string(typeof(t[key]))]
		if value is bool and not value:
			t.erase(key)  # the look flags are read by has()
		else:
			t[key] = value
	_tokens[id] = t
	names[id] = name.strip_edges() if not name.strip_edges().is_empty() else id.capitalize()
	if not id in ids:
		ids.append(id)
	return ""


## Removes every mod theme (the loader starts over; tests clean up).
static func reset_mod_themes() -> void:
	for id in ids:
		if not id in BUILT_IN:
			_tokens.erase(id)
			names.erase(id)
	ids = BUILT_IN.duplicate()


# A JSON value `v` as the type of the base token `like`, or null when it is not one.
static func _token_value(like: Variant, v: Variant, dir: String) -> Variant:
	var nums := func(a: Variant, sizes: Array) -> bool:
		return a is Array and (a as Array).size() in sizes \
				and (a as Array).all(func(n: Variant) -> bool: return n is float or n is int)
	match typeof(like):
		TYPE_COLOR:
			if v is String and Color.html_is_valid(v):
				return Color.html(v)
			if nums.call(v, [3, 4]):
				return Color(v[0], v[1], v[2], v[3] if (v as Array).size() == 4 else 1.0)
		TYPE_ARRAY:
			if v is Array and (v as Array).size() == (like as Array).size():  # read by position (sheen, accents)
				var out := (v as Array).map(func(c: Variant) -> Variant: return _token_value(Color.WHITE, c, dir))
				return null if out.has(null) else out
		TYPE_INT:
			return int(v) if v is float or v is int else null
		TYPE_FLOAT:
			return float(v) if v is float or v is int else null
		TYPE_BOOL:
			return v if v is bool else null
		TYPE_VECTOR2:
			return Vector2(v[0], v[1]) if nums.call(v, [2]) else null
		TYPE_STRING:  # a font file
			if not v is String:
				return null
			var file := v as String
			if file.is_valid_filename() and ResourceLoader.exists(_FONT_DIR + file):
				return file
			var path := dir.path_join(file)
			if not dir.is_empty() and not file.is_absolute_path() and not ".." in file.split("/") \
					and file.get_extension().to_lower() in ["ttf", "otf"] and FileAccess.file_exists(path):
				return path
	return null


## The player's choice: `ui/theme` in the user settings (ORIGINAL when unset or unknown; Chunky, the one with the
## largest targets, when unset on a phone or tablet).
static func setting(on_android: bool = OS.has_feature("android")) -> String:
	var cfg := ConfigFile.new()
	cfg.load(UserSettings.path)
	return normalize(String(cfg.get_value("ui", "theme", "chunky" if on_android else ORIGINAL)))


## The accent (0-2) the player picked for the theme: `ui/accent` in the user settings.
static func accent_setting() -> int:
	var cfg := ConfigFile.new()
	cfg.load(UserSettings.path)
	return clampi(int(cfg.get_value("ui", "accent", 0)), 0, 2)


static func accent_color(id: String, accent: int = 0) -> Color:
	var list: Array = tokens(id).get("accents", [])
	return list[clampi(accent, 0, list.size() - 1)] if not list.is_empty() else Color.WHITE


## Font `file` (a file name in the built-in font folder, or a mod's font as an absolute path) at `weight`.
static func font(file: String, weight: int) -> Font:
	var key := "%s@%d" % [file, weight]
	if not _fonts.has(key):
		var base: FontFile
		if file.is_absolute_path():  # a mod's font file (register() checked it is one)
			base = FontFile.new()
			base.load_dynamic_font(file)
		else:
			base = load(_FONT_DIR + file) as FontFile
		var variation := FontVariation.new()
		variation.base_font = base
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = variation if file != "Kalam-Bold.ttf" else base  # Kalam ships a single (bold) weight
	return _fonts[key]


## The Theme for `id` (one of ids) with accent colour number `accent`, at UI scale `scale` (window height / 720).
static func make(id: String, accent: int = 0, scale: float = 1.0) -> Theme:
	var t: Dictionary = tokens(id).duplicate()
	assert(not t.is_empty(), "unknown modern theme: " + id)
	var theme := Theme.new()
	var ac := accent_color(id, accent)
	t["ring"] = ac  # the pad's focus ring (see _button_boxes)
	var on_ac: Color = t["on_accent"]
	var text: Color = t["text"]
	var body_font := font(t["body_font"], t["regular"])
	theme.default_font = body_font
	theme.default_font_size = roundi(14 * scale)

	# Labels
	theme.set_color("font_color", "Label", text)
	theme.set_font("font", "Label", body_font)
	theme.set_font_size("font_size", "Label", roundi(14 * scale))
	_label_variation(theme, "HeadingLabel", font(t["heading_font"], t["bold"]), roundi(int(t["title"]) * scale * 0.75),
			text)
	_label_variation(theme, "BoldLabel", font(t["body_font"], t["bold"]), roundi(14 * scale), text)
	_label_variation(theme, "MutedLabel", body_font, roundi(12 * scale), t["muted"])
	_label_variation(theme, "BodyLabel", body_font, roundi(13 * scale), t["body"])
	_label_variation(theme, "ValueLabel", font(t["heading_font"], t["bold"]), roundi(int(t["title"]) * scale * 0.65), text)
	_label_variation(theme, "AccentLabel", body_font, roundi(14 * scale), ac)
	_label_variation(theme, "NegativeLabel", body_font, roundi(12 * scale), t["negative"])
	_label_variation(theme, "GoodLabel", font(t["body_font"], t["bold"]), roundi(14 * scale), t["good"])
	_label_variation(theme, "KickerLabel", _spaced(font(t["body_font"], t["bold"]), roundi(0.72 * scale)),
			roundi(12 * scale), t["muted"])
	_label_variation(theme, "TickerLabel", font(t["body_font"], t["bold"]), roundi(13 * scale), t["ticker_text"])

	# Buttons
	_button(theme, "Button", _button_boxes(t, t["ctl_fill"], scale), text, body_font, 13, scale)
	_button(theme, "SelectedButton", _button_boxes(t, t["sel_fill"], scale), t["sel_text"],
			font(t["body_font"], t["bold"]), 13, scale, "Button")
	_button(theme, "AccentButton", _button_boxes(t, ac, scale), on_ac, font(t["body_font"], t["bold"]), 14, scale,
			"Button")
	_button(theme, "RoundButton", _button_boxes(t, t["ctl_fill"], scale, 999), text, body_font, 12, scale, "Button")
	_button(theme, "RailButton",
			_button_boxes(t, Color(t["ctl_fill"], 0.0), scale, int(t["ctl_radius"]) if t["ctl_radius"] < 100 else 22, true),
			text, font(t["body_font"], t["bold"]), 10, scale, "Button")
	_button(theme, "RailSelectedButton",
			_button_boxes(t, ac, scale, int(t["ctl_radius"]) if t["ctl_radius"] < 100 else 22, true),
			on_ac, font(t["body_font"], t["bold"]), 10, scale, "Button")
	# a picture swatch: a small corner radius, so the square picture inside it leaves no curved background showing
	var swatch_radius := mini(int(t["ctl_radius"]), 6)
	_button(theme, "SwatchButton", _button_boxes(t, t["ctl_fill"], scale, swatch_radius), text, body_font, 13, scale,
			"Button")
	_button(theme, "SwatchSelectedButton", _button_boxes(t, t["sel_fill"], scale, swatch_radius), t["sel_text"],
			font(t["body_font"], t["bold"]), 13, scale, "Button")
	_button(theme, "TabButton", _button_boxes(t, Color(t["ctl_fill"], 0.0), scale), text, font(t["body_font"], t["bold"]),
			13, scale, "Button")
	theme.set_constant("icon_max_width", "Button", roundi(24 * scale))
	_kit(theme, t, ac, scale)

	# Panels
	theme.set_type_variation("ModernPanel", "PanelContainer")
	theme.set_type_variation("ModernTicker", "PanelContainer")
	theme.set_type_variation("StatCell", "PanelContainer")
	var cell := _flat(t["cell_fill"], roundi(min(int(t["ctl_radius"]), 14) * scale))
	_margins(cell, roundi(10 * scale), roundi(4 * scale))
	theme.set_stylebox("panel", "StatCell", cell)
	_panel_items(theme, "ModernPanel", t, scale, false)
	_panel_items(theme, "ModernTicker", t, scale, true)
	theme.set_meta("modern", {"id": id, "scale": scale, "accent": accent})
	return theme


## The {"id", "scale", "accent"} of the modern theme `node` is under, or {} (a ModernPanel reads its glass
## parameters from the tokens with it).
static func info_of(node: Control) -> Dictionary:
	var c: Node = node
	while c != null:
		if c is Control and (c as Control).theme != null and (c as Control).theme.has_meta("modern"):
			return (c as Control).theme.get_meta("modern")
		c = c.get_parent()
	return {}


# The window kit's own pieces: the segmented tabs' track, the stat bar, dividers, the slider and its knob.
static func _kit(theme: Theme, t: Dictionary, ac: Color, scale: float) -> void:
	var cell: Color = t["cell_fill"]
	theme.set_type_variation("TabTrack", "PanelContainer")
	var track := _flat(t["ctl_fill"], roundi(minf(float(t["ctl_radius"]), 18.0) * scale))
	_margins(track, roundi(4 * scale), roundi(4 * scale))
	theme.set_stylebox("panel", "TabTrack", track)
	theme.set_type_variation("QuoteBox", "PanelContainer")
	var quote := _flat(cell, roundi(minf(float(t["ctl_radius"]), 14.0) * scale))
	_margins(quote, roundi(14 * scale), roundi(10 * scale))
	theme.set_stylebox("panel", "QuoteBox", quote)
	theme.set_type_variation("StatBar", "ProgressBar")
	theme.set_stylebox("background", "StatBar", _flat(cell, roundi(6 * scale)))
	theme.set_stylebox("fill", "StatBar", _flat(ac, roundi(6 * scale)))
	var line := _flat(cell, 0)
	line.content_margin_top = maxf(1.0, scale)  # the divider is as thick as its stylebox is tall
	theme.set_stylebox("separator", "HSeparator", line)
	theme.set_constant("separation", "HSeparator", roundi(7 * scale))
	# The track and fill are 0 px tall without a vertical margin (a StyleBoxFlat has no height of its own): only
	# the knob showed.
	var track_box := _flat(cell, roundi(4 * scale))
	_margins(track_box, 0, roundi(3 * scale))
	theme.set_stylebox("slider", "HSlider", track_box)
	for fill_state in ["grabber_area", "grabber_area_highlight"]:
		var fill_box := _flat(ac, roundi(4 * scale))
		_margins(fill_box, 0, roundi(3 * scale))
		theme.set_stylebox(fill_state, "HSlider", fill_box)
	theme.set_constant("center_grabber", "HSlider", 0)
	theme.set_stylebox("focus", "HSlider", _focus_ring(t, 6, scale))
	# Text field (the save name): the control's fill, the body font and text colour.
	var field := _flat_button(t, t["ctl_fill"], int(t["ctl_radius"]), scale)
	_margins(field, roundi(10 * scale), roundi(6 * scale))
	for state: String in ["normal", "focus", "read_only"]:
		theme.set_stylebox(state, "LineEdit", field)
	theme.set_font("font", "LineEdit", font(t["body_font"], t["regular"]))
	theme.set_font_size("font_size", "LineEdit", roundi(14 * scale))
	theme.set_color("font_color", "LineEdit", t["text"])
	theme.set_color("font_placeholder_color", "LineEdit", t["muted"])
	theme.set_color("caret_color", "LineEdit", ac)
	var knob := knob_texture(ac, roundi(20 * scale))
	theme.set_icon("grabber", "HSlider", knob)
	theme.set_icon("grabber_highlight", "HSlider", knob)
	theme.set_icon("grabber_disabled", "HSlider", knob)
	var bar := _flat(Color(t["muted"], 0.18), roundi(5 * scale))  # a visible track, so a long list shows it scrolls
	bar.content_margin_left = 5 * scale
	bar.content_margin_right = 5 * scale
	for part in ["scroll", "scroll_focus"]:
		theme.set_stylebox(part, "VScrollBar", bar)
	theme.set_stylebox("grabber", "VScrollBar", _flat(Color(t["muted"], 0.7), roundi(5 * scale)))
	theme.set_stylebox("grabber_highlight", "VScrollBar", _flat(Color(t["muted"], 0.85), roundi(5 * scale)))
	theme.set_stylebox("grabber_pressed", "VScrollBar", _flat(t["muted"], roundi(5 * scale)))


## A round `px` knob in `color` (the slider's grabber), with a thin dark rim so it shows on any panel.
static func knob_texture(color: Color, px: int) -> Texture2D:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var edge := clampf(c.x - d, 0.0, 1.0)  # one pixel of anti-aliasing
			var rim := clampf(d - (c.x - 1.5), 0.0, 1.0)
			img.set_pixel(x, y, Color(color.lerp(Color(0, 0, 0, 1), 0.35 * rim), edge))
	return ImageTexture.create_from_image(img)


# `f` with `px` extra pixels between its glyphs (the kicker's letter spacing).
static func _spaced(f: Font, px: int) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = px
	return v


static func _label_variation(theme: Theme, vname: String, f: Font, size: int, color: Color) -> void:
	theme.set_type_variation(vname, "Label")
	theme.set_font("font", vname, f)
	theme.set_font_size("font_size", vname, size)
	theme.set_color("font_color", vname, color)


static func _button(theme: Theme, vname: String, boxes: Dictionary, color: Color, f: Font, size: int, scale: float,
		base: String = "") -> void:
	if not base.is_empty():
		theme.set_type_variation(vname, base)
	for state: String in _BUTTON_STATES:
		theme.set_stylebox(state, vname, boxes[state])
	theme.set_font("font", vname, f)
	theme.set_font_size("font_size", vname, roundi(size * scale))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		theme.set_color(key, vname, color)
	theme.set_color("font_disabled_color", vname, Color(color, 0.45))
	theme.set_color("icon_disabled_color", vname, Color(color, 0.45))
	theme.set_constant("h_separation", vname, roundi(6 * scale))
	theme.set_constant("icon_max_width", vname, roundi(24 * scale))


# The five Button states. `tall` is the build rail's icon-over-label button (more padding).
static func _button_boxes(t: Dictionary, fill: Color, scale: float, radius_override: int = -1,
		tall: bool = false) -> Dictionary:
	var radius: int = radius_override if radius_override >= 0 else int(t["ctl_radius"])
	var boxes := {}
	for state: String in _BUTTON_STATES:
		var f := fill
		match state:
			"hover":
				f = fill.lightened(0.12) if fill.a > 0.05 else Color(t["ctl_fill"], 0.5)
			"pressed":
				f = fill.darkened(0.12) if fill.a > 0.05 else Color(t["ctl_fill"], 0.8)
			"disabled":
				f = Color(fill, fill.a * 0.5)
		var box: StyleBox
		if t.has("gel") and fill.a > 0.05:
			box = ModernStyle.new(_flat_button(t, f, radius, scale), ModernStyle.GEL, scale)
		elif t.has("bottom_edge") and fill.a > 0.05:
			box = ModernStyle.new(_flat_button(t, f, radius, scale), ModernStyle.BOTTOM_EDGE, scale, float(t["bottom_edge"]))
		else:
			box = _flat_button(t, f, radius, scale)
		_margins(box, roundi((8 if tall else 14) * scale), roundi((4 if tall else 7) * scale))
		boxes[state] = box
	boxes["focus"] = _focus_ring(t, radius, scale)
	return boxes


# The pad's focus ring: the accent between two thin edges that contrast with it, in each theme's own corner radius.
static func _focus_ring(t: Dictionary, radius: int, scale: float) -> StyleBox:
	return ModernStyle.ring(t.get("ring", t["text"]), t["focus_edge"], radius, scale)


static func _flat_button(t: Dictionary, fill: Color, radius: int, scale: float) -> StyleBoxFlat:
	var box := _flat(fill, roundi(radius * scale))
	if t.has("outline"):
		box.set_border_width_all(roundi(float(t["outline_w"]) * scale))
		box.border_color = t["outline"]
	elif t.has("ctl_border"):
		box.set_border_width_all(maxi(1, roundi(scale)))
		box.border_color = t["ctl_border"]
	var shadow: Color = t["ctl_shadow"]
	if shadow.a > 0.0:
		box.shadow_color = shadow
		box.shadow_size = roundi(5 * scale)
		box.shadow_offset = Vector2(0, 2 * scale)
	return box


# The panel type's items: its stylebox for themes the engine draws, the glass/ruled parameters for ModernPanel's
# fx layer otherwise. `ticker` selects the pill that shows the message.
static func _panel_items(theme: Theme, type_name: String, t: Dictionary, scale: float, ticker: bool) -> void:
	var margin := roundi((16 if not ticker else 10) * scale)
	var radius: int = int(t["panel_radius"])
	if ticker:
		radius = int(t.get("ticker_radius", 999))
	var glass := is_glass(t, ticker)
	var box: StyleBox
	if glass:
		box = StyleBoxEmpty.new()
	elif ticker:
		var fill: Color = t["ticker_fill"]
		var flat := _flat(fill, roundi(radius * scale))
		if t.has("ticker_border"):
			flat.set_border_width_all(roundi(float(t["outline_w"]) * scale))
			flat.border_color = t["ticker_border"]
		_shadow(flat, t, scale)
		box = ModernStyle.new(flat, ModernStyle.GEL, scale) if t.has("gel") else flat
	else:
		var flat := _flat(t["panel_fill"], roundi(radius * scale))
		if t.has("outline"):
			flat.set_border_width_all(roundi(float(t["outline_w"]) * scale))
			flat.border_color = t["outline"]
		if t.has("margin"):
			flat.border_width_left = roundi(float(t["margin_w"]) * scale)
			flat.border_color = t["margin"]
		_shadow(flat, t, scale)
		box = flat
	_margins(box, margin, margin)
	theme.set_stylebox("panel", type_name, box)
	if ticker:
		theme.set_stylebox("focus", type_name, _focus_ring(t, mini(radius, 40), scale))  # the pad's chord highlight


## Whether the panel (or the ticker pill) blurs what is behind it; Aero's ticker is a gel button instead.
static func is_glass(t: Dictionary, ticker: bool) -> bool:
	return t.has("glass") and not (ticker and t.has("gel"))


static func _flat(fill: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box


static func _shadow(box: StyleBoxFlat, t: Dictionary, scale: float) -> void:
	if not t.has("shadow"):
		return
	var off: Vector2 = t["shadow_off"]
	box.shadow_color = t["shadow"]
	box.shadow_size = 1  # a hard, solid drop shadow (Chunky and Notebook)
	box.shadow_offset = off * scale


static func _margins(box: StyleBox, horizontal: int, vertical: int) -> void:
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
