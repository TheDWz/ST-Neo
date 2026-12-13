# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPadControlsWindow
extends ModernWindow
## The pad's controls (PadControlsPanel.ROWS), shown by a modern theme while the game is paused with a controller
## connected. Done, or B, hides it until the next pause.

const _ICON_PX := 34.0


func _init() -> void:
	super._init("Paused", PadControlsPanel.TITLE, 400.0)
	name = "PadControlsWindow"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 2)
	body.add_child(grid)
	for row: Array in PadControlsPanel.ROWS:
		var icons := hbox(3)
		icons.custom_minimum_size.x = 2.0 * _ICON_PX + 18.0  # the widest group: a d-pad chord
		for button: String in row[0]:
			if button == "+":
				icons.add_child(label(&"MutedLabel", "+"))
				continue
			var rect := TextureRect.new()
			rect.texture = PadGlyphs.texture(button)
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.custom_minimum_size = Vector2(_ICON_PX, _ICON_PX)
			icons.add_child(rect)
		grid.add_child(icons)
		grid.add_child(label(&"BodyLabel", String(row[1])))
	var done := primary("Done")
	done.pressed.connect(closed.emit)
	pin(done)
