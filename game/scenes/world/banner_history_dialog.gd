# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Message History dialog: newest-first ticker messages with scroll controls.

signal closed

const _ROW_HEIGHT := 14

var _screen: UiScreen
var _messages := PackedStringArray()
var _scroll := 0
var _visible_rows := 25


func setup(screen: UiScreen) -> void:
	_screen = screen
	var dup_button := _screen.widget("HistoryButton")
	if dup_button != null:
		dup_button.hide()
	var label := _screen.text_label("messages")
	if label != null:
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.clip_text = true
		var font_height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
		label.add_theme_constant_override("line_spacing", _ROW_HEIGHT - roundi(font_height))
		_visible_rows = maxi(1, int(label.size.y) / _ROW_HEIGHT)
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func set_messages(messages: PackedStringArray) -> void:
	_messages = messages
	refresh()


func set_open(open: bool) -> void:
	_screen.visible = open
	if open:
		_scroll = 0
		refresh()


func is_open() -> bool:
	return _screen != null and _screen.visible


func refresh() -> void:
	if _screen == null:
		return
	var max_scroll := maxi(0, _messages.size() - _visible_rows)
	_scroll = clampi(_scroll, 0, max_scroll)
	var shown := _messages.slice(_scroll, mini(_messages.size(), _scroll + _visible_rows))
	_screen.set_text("messages", "\n".join(shown))
	var up := _screen.widget("scrollUp")
	if up != null:
		up.disabled = _scroll <= 0
	var down := _screen.widget("scrollDown")
	if down != null:
		down.disabled = _scroll >= max_scroll
	var nub := _screen.widget("nub")
	var track_widget := _screen.widget("scrollBknd")
	if nub != null and track_widget != null:
		var travel := maxf(0.0, track_widget.size.y - nub.size.y)
		var y := travel * float(_scroll) / float(max_scroll) if max_scroll > 0 else 0.0
		_screen.offset_widget("nub", Vector2(0.0, y))


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	match wname:
		"close":
			set_open(false)
			closed.emit()
		"scrollUp":
			var up := _screen.widget("scrollUp")
			if up != null and not up.disabled:
				_scroll -= 1
				refresh()
		"scrollDown":
			var down := _screen.widget("scrollDown")
			if down != null and not down.disabled:
				_scroll += 1
				refresh()
