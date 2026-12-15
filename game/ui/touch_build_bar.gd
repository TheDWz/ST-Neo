# SPDX-License-Identifier: GPL-3.0-or-later
class_name TouchBuildBar
extends ModernPanel
## The buttons a finger needs while placing a building: Rotate (the right click), Place (the left click),
## Cancel, and "Keep placing" (what shift-click is). Under a modern theme it takes that theme's panel and
## buttons; under the original's it is plain flat buttons.

signal rotate_pressed
signal place_pressed
signal cancel_pressed

var keep_placing := false

var _keep: Button
var _flat: Theme
var _flat_scale := 0.0


func _init() -> void:
	super()
	name = "TouchBuildBar"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	row.add_child(_button("Rotate", rotate_pressed))
	var place := _button("Place", place_pressed)
	place.theme_type_variation = &"AccentButton"
	row.add_child(place)
	row.add_child(_button("Cancel", cancel_pressed))
	_keep = Button.new()
	_keep.text = "Keep placing"
	_keep.toggle_mode = true
	_keep.toggled.connect(func(on: bool) -> void:
		keep_placing = on
		_keep.theme_type_variation = &"SelectedButton" if on else &"")
	row.add_child(_keep)
	hide()


## Takes the modern HUD's theme, or null for the original's flat look. `ui_scale` is the HUD's, which sizes the modern
## theme's buttons; the buttons are at least TOUCH_BUTTON_MM high either way.
func set_modern_theme(modern: Theme, ui_scale: float = 1.0) -> void:
	var tall := maxf(44.0 * ui_scale, UiMetrics.mm_to_px(UiMetrics.TOUCH_BUTTON_MM))
	for b in (get_child(0) as Control).get_children():
		(b as Control).custom_minimum_size = Vector2(0, tall)
	if modern != null:
		remove_theme_stylebox_override("panel")
		theme = modern
		return
	theme = _flat_theme(ui_scale)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.1, 0.1, 0.12, 0.85)
	fill.set_content_margin_all(roundi(6 * ui_scale))
	add_theme_stylebox_override("panel", fill)


func _button(label: String, pressed_signal: Signal) -> Button:
	var b := Button.new()
	b.text = label
	b.pressed.connect(func() -> void: pressed_signal.emit())
	return b


func _flat_theme(ui_scale: float) -> Theme:
	if _flat == null or _flat_scale != ui_scale:
		_flat_scale = ui_scale
		_flat = Theme.new()
		_flat.set_font_size("font_size", "Button", roundi(16 * ui_scale))
		for state in ["normal", "hover", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = \
					{"normal": Color(0.3, 0.3, 0.34), "hover": Color(0.4, 0.4, 0.45), "pressed": Color(0.2, 0.5, 0.3)}[state]
			box.set_content_margin_all(roundi(8 * ui_scale))
			_flat.set_stylebox(state, "Button", box)
	return _flat
