# SPDX-License-Identifier: GPL-3.0-or-later
class_name SteamKeyboard
extends RefCounted
## The on-screen keyboard for typing a save name with a pad: Steam's on a Steam launch (the Deck), Android's own on
## a phone. Both type ordinary key events, so the save dialogs need nothing more. With no pad in use, or on neither
## platform, nothing opens.

const URL := "steam://open/keyboard"

## What opens the URL; tests replace it to capture the call.
static var opener := Callable(OS, "shell_open")
## Android's keyboard: show(current name) and hide(). Tests replace them.
static var android_show := Callable(DisplayServer, "virtual_keyboard_show")
static var android_hide := Callable(DisplayServer, "virtual_keyboard_hide")
## Running on Android; tests set it.
static var android_platform := OS.has_feature("android")


## Steam sets one of these for a game it launches (non-Steam shortcuts and the Deck's Game Mode included).
static func steam_present(app_id: String, game_id: String, deck: String) -> bool:
	return not (app_id.is_empty() and game_id.is_empty() and deck.is_empty())


## Which keyboard to open: "android", "steam" or "none". Android wins over any Steam variable.
static func kind(android: bool, app_id: String, game_id: String, deck: String, pad_active: bool) -> String:
	if not pad_active:
		return "none"
	if android:
		return "android"
	return "steam" if steam_present(app_id, game_id, deck) else "none"


## Opens the keyboard `kind()` picks, starting on `current` (Android only); true if it did.
static func open(pad_active: bool, app_id: String, game_id: String, deck: String, android := false,
		current := "") -> bool:
	match kind(android, app_id, game_id, deck, pad_active):
		"android":
			android_show.call(current)
		"steam":
			opener.call(URL)
		_:
			return false
	return true


## open() for this process: the pad state and the environment as they are now. `native_field`: the caller is a
## focused LineEdit, which Android opens its keyboard for itself, so only Steam's is opened here.
static func open_for_pad(current := "", native_field := false) -> bool:
	if android_platform and native_field:
		return false
	return open(PadGlyphs.active(), OS.get_environment("SteamAppId"), OS.get_environment("SteamGameId"),
			OS.get_environment("SteamDeck"), android_platform, current)


## Hides Android's keyboard when a save dialog closes. Steam's closes itself.
static func close(android := android_platform) -> void:
	if android:
		android_hide.call()
