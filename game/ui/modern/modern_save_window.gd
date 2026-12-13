# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernSaveWindow
extends ModernWindow
## The modern Save Game window (the original's Save Game screen): a name field, the saved games with their dates,
## and the info of the picked one. Save reports `save_requested(name)` and the host saves; picking a save fills the
## name, as the original does, so saving under it overwrites it. The original's in-game screen has no Load or Delete,
## so there are none here.

signal save_requested(save_name: String)

const _SCREEN_KEY := "ingameui/savedialog"

var _saves: Array[Dictionary] = []
var _heading := "Saved Game Info:"
var _picked := -1
var _name_edit := LineEdit.new()
var _list: VBoxContainer
var _info: Quote
var _save: Button


## `default_name` is what the name field starts as (the original's "NewSave").
func _init(default_name := "NewSave") -> void:
	super._init("Game", "Save game", 440.0)
	name = "SaveWindow"
	set_close_sound(_SCREEN_KEY, "back")
	_name_edit.placeholder_text = default_name
	_name_edit.text = SaveGame.free_name(default_name) if PadGlyphs.active() else default_name
	# Android opens its own keyboard for a focused LineEdit; Steam's is opened here.
	_name_edit.focus_entered.connect(func() -> void: SteamKeyboard.open_for_pad(_name_edit.text, true))
	_name_edit.text_changed.connect(func(_text: String) -> void: _update_save())
	body.add_child(_name_edit)
	body.add_child(label(&"MutedLabel", "SAVED GAMES"))
	_list = vbox(4)
	body.add_child(_list)
	_info = Quote.new()
	body.add_child(_info)
	var row := hbox(8)
	pin(row)
	var back := button("Back", &"Button", PackedStringArray([_SCREEN_KEY, "back"]))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(closed.emit)
	row.add_child(back)
	_save = primary("Save", PackedStringArray([_SCREEN_KEY, "save"]))
	_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save.pressed.connect(func() -> void: save_requested.emit(_name_edit.text.strip_edges()))
	row.add_child(_save)
	_rebuild()


## `state`: "saves" (the SaveGame.list() infos) and "heading" (the info box's heading, from the import).
func set_state(state: Dictionary) -> void:
	_saves.assign(state.get("saves", []))
	_heading = String(state.get("heading", _heading))
	_picked = -1
	_rebuild()


## Puts the cursor in the name field, which brings up the platform's keyboard (a pad can't click it).
func focus_name() -> void:
	_name_edit.grab_focus()


func _exit_tree() -> void:
	SteamKeyboard.close()


func name_text() -> String:
	return _name_edit.text


## Types `text` into the name field, as the player does (a test or a host can set it).
func set_name_text(text: String) -> void:
	_name_edit.text = text
	_update_save()


## Picks save `index` of the list: its name fills the field and its info shows.
func pick(index: int) -> void:
	if index < 0 or index >= _saves.size():
		return
	_picked = index
	_name_edit.text = String(_saves[index]["name"])
	_rebuild()


func _rebuild() -> void:
	clear(_list)
	if _saves.is_empty():
		_list.add_child(label(&"MutedLabel", "No saved games yet."))
	for i in _saves.size():
		var row := hbox(8)
		var entry := _saves[i]
		var pick_btn := button(String(entry["name"]), &"SelectedButton" if i == _picked else &"TabButton")
		pick_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick_btn.clip_text = true
		pick_btn.pressed.connect(pick.bind(i))
		row.add_child(pick_btn)
		row.add_child(label(&"MutedLabel", SaveGame.format_time(int(entry["saved_at"]))))
		_list.add_child(row)
	_info.visible = _picked >= 0
	if _picked >= 0:
		_info.set_text(SaveGame.info_text(_heading, _saves[_picked]))
	_update_save()


func _update_save() -> void:
	_save.disabled = _name_edit.text.strip_edges().is_empty()
