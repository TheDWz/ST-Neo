# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPaintBar
extends ModernPanel
## The bar at the bottom while painting paths or lawns or clearing them: what the stroke did ("Path: 12 tiles, $60",
## or why it was refused) and a Done button. The ModernHud shows it for a finger or a mouse alike.

signal done_pressed

var text_label: Label
var done: Button


func _init() -> void:
	super()
	name = "PaintBar"
	set_padding(16, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	text_label = Label.new()
	text_label.theme_type_variation = &"BoldLabel"
	text_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_label)
	done = Button.new()
	done.text = "Done"
	done.theme_type_variation = &"AccentButton"
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(done_pressed.emit)
	row.add_child(done)
	hide()
