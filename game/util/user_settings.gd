# SPDX-License-Identifier: GPL-3.0-or-later
class_name UserSettings
## The player's own settings, kept in a ConfigFile. Every getter falls back to its default for a missing or
## bad value; `apply()` puts them into effect (at startup, and after the settings screens change one).

enum WindowMode { WINDOWED, FULLSCREEN, BORDERLESS }

## The original's three "Screen Size" radios, as windowed sizes. Any other size works too: resize the window,
## or set `[display] width` and `height` in the file.
const RESOLUTIONS: Array[Vector2i] = [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960)]

## What the original's "Detail" radios (Low, Medium, High) control in ST-Neo: the sun's shadow map size.
const SHADOW_MAP_SIZES: Array[int] = [1024, 2048, 4096]
const VOLUME_CHANNELS: Array[String] = ["sound_effects", "music", "ambient"]
const _MIN_WINDOW := Vector2i(320, 240)
## The original's default volumes (docs/audio.md: settings.dat holds 1.0, 0.5, 0.7).
const VOLUME_DEFAULTS := {"sound_effects": 1.0, "music": 0.5, "ambient": 0.7}


## The audio bus each of VOLUME_CHANNELS drives (default_bus_layout.tres).
const VOLUME_BUSES := {"sound_effects": "SFX", "music": "Music", "ambient": "Ambient"}


## Tests point this at a scratch file.
static var path := "user://settings.cfg"


static func _read(section: String, key: String, default: Variant) -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing file keeps the defaults
	return cfg.get_value(section, key, default)


static func _write(section: String, key: String, value: Variant) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep the file's other settings
	cfg.set_value(section, key, value)
	return cfg.save(path)


static func _flag(section: String, key: String, default := false) -> bool:
	var v: Variant = _read(section, key, default)
	return v if v is bool else default


## Whether the shell plays the original game's intro (its logos, then the intro cartoon) from the player's
## import before the main menu. Off by default.
static func original_intro() -> bool:
	return _flag("intro", "play_original")


static func set_original_intro(on: bool) -> Error:
	return _write("intro", "play_original", on)


## The name other players see in multiplayer (docs/multiplayer.md).
static func player_name() -> String:
	var v: Variant = _read("multiplayer", "name", "")
	return v if v is String and not (v as String).is_empty() else "Player"


static func set_player_name(value: String) -> Error:
	return _write("multiplayer", "name", value)


## The address last joined, offered again.
static func last_host() -> String:
	var v: Variant = _read("multiplayer", "last_host", "")
	return v if v is String else ""


static func set_last_host(value: String) -> Error:
	return _write("multiplayer", "last_host", value)


static func window_mode() -> WindowMode:
	var v: Variant = _read("display", "mode", WindowMode.WINDOWED)
	return v as WindowMode if v is int and v >= 0 and v <= WindowMode.BORDERLESS else WindowMode.WINDOWED


static func set_window_mode(mode: WindowMode) -> Error:
	return _write("display", "mode", int(mode))


## The windowed size, or (0, 0) when the player never chose one (the window keeps whatever size it has).
static func window_size() -> Vector2i:
	var w: Variant = _read("display", "width", 0)
	var h: Variant = _read("display", "height", 0)
	if not (w is int and h is int) or w < _MIN_WINDOW.x or h < _MIN_WINDOW.y:
		return Vector2i.ZERO
	return Vector2i(w, h)


static func set_window_size(size: Vector2i) -> Error:
	var err := _write("display", "width", size.x)
	return err if err != OK else _write("display", "height", size.y)


## 0 Low, 1 Medium, 2 High (the default).
static func detail() -> int:
	var v: Variant = _read("display", "detail", 2)
	return v if v is int and v >= 0 and v < SHADOW_MAP_SIZES.size() else 2


static func set_detail(level: int) -> Error:
	return _write("display", "detail", clampi(level, 0, SHADOW_MAP_SIZES.size() - 1))


## Sun shadows on ("Shadow Maps", the default) or off ("Vertex Lighting").
static func shadows() -> bool:
	return _flag("display", "shadows", true)


static func set_shadows(on: bool) -> Error:
	return _write("display", "shadows", on)


## Volume 0..1 of one of VOLUME_CHANNELS.
static func volume(channel: String) -> float:
	var fallback: float = VOLUME_DEFAULTS.get(channel, 1.0)
	var v: Variant = _read("volume", channel, fallback)
	return clampf(float(v), 0.0, 1.0) if v is float or v is int else fallback


static func set_volume(channel: String, value: float) -> Error:
	return _write("volume", channel, clampf(value, 0.0, 1.0))


## The bus volume in dB for a slider value 0..1: 40·log10(v), so amplitude is v² (docs/audio.md 2.5).
## Zero is silent.
static func volume_db(value: float) -> float:
	return -80.0 if value <= 0.0 else maxf(-80.0, 40.0 * log(value) / log(10.0))


## Puts one channel's volume on its bus. A missing bus (the layout not loaded) is skipped.
static func apply_volume(channel: String, value: float) -> void:
	var bus := AudioServer.get_bus_index(VOLUME_BUSES[channel])
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, volume_db(value))


## The Detail radio as the sound picker sees it: 0 Low (plain files), 1 Medium and 2 High (`_hi` files when
## the import has them). Same stored value as detail(), which the same radio sets.
static func audio_detail() -> int:
	return detail()


## UI scale "Original size": the original UI is never enlarged. Off = "Scale up" (fit the window).
static func ui_original_size() -> bool:
	return _flag("ui", "original_size")


static func set_ui_original_size(on: bool) -> Error:
	return _write("ui", "original_size", on)


## With "Scale up": only whole-number scales, drawn with sharp (nearest) filtering.
static func ui_sharp_scaling() -> bool:
	return _flag("ui", "sharp_scaling")


static func set_ui_sharp_scaling(on: bool) -> Error:
	return _write("ui", "sharp_scaling", on)


## The interface: "original" or one of the modern themes (ModernTheme.ids). ModernTheme.setting() reads it.
static func ui_theme() -> String:
	return ModernTheme.setting()


static func set_ui_theme(id: String) -> Error:
	return _write("ui", "theme", ModernTheme.normalize(id))


## Which controller's button icons to show: PadGlyphs.AUTO (picked by machine and pad), XBOX or DECK.
static func pad_prompts() -> String:
	var v := String(_read("input", "prompts", PadGlyphs.AUTO))
	return v if v in PadGlyphs.CHOICES else PadGlyphs.AUTO


static func set_pad_prompts(choice: String) -> Error:
	return _write("input", "prompts", choice if choice in PadGlyphs.CHOICES else PadGlyphs.AUTO)


## Puts the settings into effect: the display ones, the volumes, then the window.
## The ids of the mods turned on in Settings, and every known mod's id in load order (ModLoader).
static func mods_enabled() -> PackedStringArray:
	return PackedStringArray(_read("mods", "enabled", PackedStringArray()))


static func set_mods_enabled(ids: PackedStringArray) -> Error:
	return _write("mods", "enabled", ids)


static func mods_order() -> PackedStringArray:
	return PackedStringArray(_read("mods", "order", PackedStringArray()))


static func set_mods_order(ids: PackedStringArray) -> Error:
	return _write("mods", "order", ids)


## The code mods the player has already been warned about (the warning shows once per mod).
static func mods_trusted() -> PackedStringArray:
	return PackedStringArray(_read("mods", "trusted", PackedStringArray()))


static func set_mods_trusted(ids: PackedStringArray) -> Error:
	return _write("mods", "trusted", ids)


## The day (since 1970) the main menu last asked GitHub for an update (UpdateCheck), 0 for never.
static func update_last_check() -> int:
	return int(_read("updates", "last_check", 0))


static func set_update_last_check(day: int) -> Error:
	return _write("updates", "last_check", day)


## The release tag the player chose to skip ("Skip this version"): the main menu doesn't offer it again.
static func update_skipped() -> String:
	return String(_read("updates", "skipped", ""))


static func set_update_skipped(tag: String) -> Error:
	return _write("updates", "skipped", tag)


## A mod's settings as the player set them (ModSettings): key -> value.
static func mod_settings(id: String) -> Dictionary:
	var d: Variant = _read("mod_settings", id, {})
	return (d as Dictionary).duplicate() if d is Dictionary else {}


static func set_mod_settings(id: String, values: Dictionary) -> Error:
	return _write("mod_settings", id, values)


static func apply(window: Window) -> void:
	apply_display()
	for channel in VOLUME_CHANNELS:
		apply_volume(channel, volume(channel))
	apply_window(window)


## UI scale and shadow detail. Screens already on screen are relaid out.
static func apply_display() -> void:
	UiScreen.original_size = ui_original_size()
	UiScreen.whole_numbers = ui_sharp_scaling()
	UiScreen.relayout_all()
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_MAP_SIZES[detail()], true)


## Fullscreen is the exclusive kind; "borderless" is a window covering the desktop, which Godot calls MODE_FULLSCREEN.
static func apply_window(window: Window) -> void:
	if OS.has_feature("android"):
		window.mode = Window.MODE_FULLSCREEN  # Android's immersive mode: hides the status and navigation bars
		return
	match window_mode():
		WindowMode.FULLSCREEN:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		WindowMode.BORDERLESS:
			window.mode = Window.MODE_FULLSCREEN
		_:
			window.mode = Window.MODE_WINDOWED
			var size := window_size()
			if size != Vector2i.ZERO and window.size != size:
				window.size = size
