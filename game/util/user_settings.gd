# SPDX-License-Identifier: GPL-3.0-or-later
class_name UserSettings
## The player's own settings, kept in a ConfigFile (nothing else in ST-Neo persists settings yet).

## Tests point this at a scratch file.
static var path := "user://settings.cfg"


## Whether the shell plays the original game's intro (its logos, then the intro cartoon) from the player's
## import before the main menu. Off by default; set `[intro] play_original=true` in the file.
static func original_intro() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing file keeps the defaults
	return cfg.get_value("intro", "play_original", false) == true


static func set_original_intro(on: bool) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep the file's other settings
	cfg.set_value("intro", "play_original", on)
	return cfg.save(path)
