class_name StNeoMod
extends Node
## The base of a code mod's res://mods/<id>/main.gd. The loader adds it under the `Mods` autoload at start and
## calls the hooks below; override the ones you need. Wiki: Scripting-API.

## This mod's id and its folder in user://mods (absolute), set before _mod_loaded.
var mod_id := ""
var mod_dir := ""


## Once, at game start, after the pack is mounted (before the main menu).
func _mod_loaded() -> void:
	pass


## A school was opened (a new game, a loaded save or a challenge); `game` reaches the running game.
func _level_loaded(_game: ModGame) -> void:
	pass


## The school day ended.
func _day_ended(_game: ModGame) -> void:
	pass


## What this mod keeps in a save (JSON types: whole numbers come back as floats); given back to _load_state
## when that save is loaded.
func _save_state() -> Dictionary:
	return {}


func _load_state(_state: Dictionary) -> void:
	pass
