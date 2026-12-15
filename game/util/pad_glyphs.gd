# SPDX-License-Identifier: GPL-3.0-or-later
class_name PadGlyphs
extends RefCounted
## Which controller's button icons to show, and the icons themselves (Xelu's CC0 prompts, assets/pad_prompts).
## Steam Input hands the game an Xbox-style pad on a Steam Deck too, so the buttons are the same everywhere and only
## the pictures differ.

const XBOX := "xbox"
const DECK := "deck"
const AUTO := "auto"
## The setting's choices, in the order the settings pages show them.
const CHOICES: PackedStringArray = [AUTO, XBOX, DECK]
const NAMES := {AUTO: "Auto", XBOX: "Xbox", DECK: "Steam Deck"}
## Every icon each set has (the file names under assets/pad_prompts/<set>/).
const BUTTONS: PackedStringArray = ["a", "b", "x", "y", "lb", "rb", "lt", "rt", "left_stick", "right_stick",
		"left_stick_click", "right_stick_click", "dpad", "dpad_up", "dpad_down", "dpad_left", "dpad_right", "menu",
		"view"]
const _DIR := "res://assets/pad_prompts"
## Godot's joypad buttons and their icons.
const _OF_BUTTON := {
	JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_LEFT_STICK: "left_stick_click", JOY_BUTTON_RIGHT_STICK: "right_stick_click",
	JOY_BUTTON_DPAD_UP: "dpad_up", JOY_BUTTON_DPAD_DOWN: "dpad_down", JOY_BUTTON_DPAD_LEFT: "dpad_left",
	JOY_BUTTON_DPAD_RIGHT: "dpad_right", JOY_BUTTON_START: "menu", JOY_BUTTON_BACK: "view",
}

static var _cache := {}


## The set to show: the player's choice, or under Auto the one detect() picks for this machine and pad.
static func family() -> String:
	var choice := UserSettings.pad_prompts()
	if choice != AUTO:
		return choice
	var names := []
	for id in Input.get_connected_joypads():
		names.append(Input.get_joy_name(id))
	return detect(OS.get_environment("SteamDeck"), names)


## Steam Deck icons on a Deck (Steam sets SteamDeck=1 there) or for a pad that calls itself one; Xbox otherwise,
## PlayStation and Switch pads included.
static func detect(steam_deck_env: String, pad_names: Array) -> String:
	if steam_deck_env == "1":
		return DECK
	for n: Variant in pad_names:
		if String(n).to_lower().contains("steam deck"):
			return DECK
	return XBOX


## The icon of `button` (one of BUTTONS) in `set_name` (the current family() when empty), or null for an unknown one.
static func texture(button: String, set_name := "") -> Texture2D:
	var path := "%s/%s/%s.png" % [_DIR, family() if set_name.is_empty() else set_name, button]
	if not _cache.has(path):
		_cache[path] = load(path) if button in BUTTONS and ResourceLoader.exists(path) else null
	return _cache[path]


## The icon name of a Godot joypad button (JOY_BUTTON_*), or "" if it has none.
static func of_button(index: int) -> String:
	return _OF_BUTTON.get(index, "")


## True while the player is using a pad (from its first input until the mouse moves).
static func active() -> bool:
	return PadCursor.active
