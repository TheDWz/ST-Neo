# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernHistoryWindow
extends ModernWindow
## The modern counterpart of the original's Message History dialog: the ticker's past messages, newest first, in
## a scrolling list. State: {messages: PackedStringArray} (the ticker's history, newest first). No actions.

const _SCREEN := "ingameui/bannerhistorymenu"

var _scroll: ScrollContainer
var _list: VBoxContainer
var _messages := PackedStringArray()


func _init() -> void:
	super._init("Messages", "Message history", 560.0)
	name = "HistoryWindow"
	set_close_sound(_SCREEN, "close")
	_scroll = ScrollContainer.new()
	_scroll.name = "MessageScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sized(_scroll, Vector2(0, 360))
	_list = vbox(10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	body.add_child(_scroll)
	set_state({})


func set_state(state: Dictionary) -> void:
	var messages := PackedStringArray(state.get("messages", PackedStringArray()))
	if messages == _messages and _list.get_child_count() > 0:
		return  # refreshed many times a second: rebuild only when the list changed
	_messages = messages
	clear(_list)
	if messages.is_empty():
		_list.add_child(label(&"MutedLabel", "No messages yet"))
	for text in messages:
		var line := label(&"BodyLabel", text)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 10.0
		_list.add_child(line)


## The messages shown, newest first.
func messages() -> PackedStringArray:
	return _messages


func scroll() -> ScrollContainer:
	return _scroll
