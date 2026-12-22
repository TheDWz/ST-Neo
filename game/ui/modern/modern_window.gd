# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernWindow
extends ModernPanel
## The modern UI's window (docs/modern_ui.md, "Windows"): a themed panel with a kicker and title over a close
## button, then a body. This class is also the kit: the pieces a window is made of (stat bars, trait sliders,
## value rows, tabs, a quote box, buttons, a toggle, a slider) are built by its methods or nested classes, all
## themed by ModernTheme and scaled with the UI scale. The host (ModernHud.open_window) places it: modal, or
## at the side where the build card is. Windows show what they are told and report what was pressed.
##
## Interface sounds: a button, tab or toggle may be given the (screen key, widget name) of its counterpart in the
## original; it then plays that widget's hover and click sounds (UiSounds). Without a counterpart it is silent.

signal closed
## A button of a window with actions was pressed: its id (what the ids are is the window's own business).
signal action_requested(id: String)

## The window's width at 1280x720 (px); the host multiplies it by the UI scale.
var width_px := 440.0
## Root of the player's import, where the interface sounds are; set by the host.
var import_dir := ""
var body: VBoxContainer
## Between the title and the scrolling body and always visible: a window whose body is a list puts its
## tabs here (`pin_top`).
var header: VBoxContainer
## Under the scrolling body and always visible: a window's main action buttons (and totals) go here via `pin`.
var footer: VBoxContainer

var _kicker: Label
var _column: VBoxContainer
var _title: Label
var _sized: Dictionary = {}  # Control -> its minimum size at scale 1
var _separations: Dictionary = {}  # BoxContainer -> its separation at scale 1
var _grids: Dictionary = {}  # GridContainer -> its (horizontal, vertical) separation at scale 1
var _icons: Dictionary = {}  # Button -> [icon name, px at scale 1]


## One stat: its name in a 96 px column, a bar, its value on the right (academics, skills, ratings).
class StatRow extends HBoxContainer:
	var _label := Label.new()
	var _bar := ProgressBar.new()
	var _value := Label.new()

	func _init(caption: String) -> void:
		_label.text = caption
		_label.theme_type_variation = &"MutedLabel"
		_bar.theme_type_variation = &"StatBar"
		_bar.show_percentage = false
		_bar.max_value = 1.0
		_bar.step = 0.0
		_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_value.theme_type_variation = &"BoldLabel"
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for control: Control in [_label, _bar, _value]:
			add_child(control)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			var s := ModernWindow.scale_of(self)
			_label.custom_minimum_size.x = 96.0 * s
			_bar.custom_minimum_size.y = 12.0 * s
			_value.custom_minimum_size.x = 38.0 * s
			ModernWindow.separate(self, roundi(10.0 * s))

	## `fraction` 0-1 fills the bar; `text` is the value shown.
	func set_value(fraction: float, text: String) -> void:
		_bar.value = clampf(fraction, 0.0, 1.0)
		_value.text = text

	func fraction() -> float:
		return _bar.value

	func caption() -> String:
		return _label.text


## A read-only trait slider: the two ends named above an 8 px track with a 14 px dot at `value` (0-1).
class TraitRow extends VBoxContainer:
	var value := 0.5:
		set(v):
			value = clampf(v, 0.0, 1.0)
			_track.queue_redraw()
	var _low := Label.new()
	var _high := Label.new()
	var _track := Control.new()

	func _init(low_end: String, high_end: String) -> void:
		_low.text = low_end
		_high.text = high_end
		_high.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var ends := HBoxContainer.new()
		for label: Label in [_low, _high]:
			label.theme_type_variation = &"MutedLabel"
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ends.add_child(label)
		add_child(ends)
		_track.draw.connect(_draw_track)
		add_child(_track)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			_track.custom_minimum_size.y = 16.0 * ModernWindow.scale_of(self)
			ModernWindow.separate(self, roundi(2.0 * ModernWindow.scale_of(self)))

	func ends() -> PackedStringArray:
		return PackedStringArray([_low.text, _high.text])

	func _draw_track() -> void:
		var s := ModernWindow.scale_of(self)
		var h := 8.0 * s
		var r := 7.0 * s
		var y := _track.size.y * 0.5
		var cell: Color = get_theme_stylebox("background", "StatBar").bg_color
		var accent := get_theme_color("font_color", "AccentLabel")
		_track.draw_rect(Rect2(r, y - h * 0.5, _track.size.x - 2.0 * r, h), cell)
		_track.draw_circle(Vector2(r + (_track.size.x - 2.0 * r) * value, y), r, accent)


## A label left, its value right in bold, a 1 px divider under the pair; `total` makes the pair a bold total row.
class ValueRow extends VBoxContainer:
	var _label := Label.new()
	var _value := Label.new()

	func _init(caption: String, total := false) -> void:
		_label.text = caption
		_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label.theme_type_variation = &"BoldLabel" if total else &"MutedLabel"
		_value.theme_type_variation = &"BoldLabel"
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var line := HBoxContainer.new()
		line.add_child(_label)
		line.add_child(_value)
		add_child(line)
		add_child(HSeparator.new())

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			ModernWindow.separate(self, 0)

	func set_caption(text: String) -> void:
		_label.text = text

	## `good` colours the value as a gain.
	func set_value(text: String, good := false) -> void:
		_value.text = text
		_value.theme_type_variation = &"GoodLabel" if good else &"BoldLabel"

	func text() -> String:
		return _value.text

	func caption() -> String:
		return _label.text


## Segmented tabs: one rounded track holding the tabs, the selected one filled. With `wrap` each tab is as wide as
## its text and a row that does not fit flows onto a second line. `sounds` (optional) names the
## original's widget of each tab on `screen_key`.
class Tabs extends PanelContainer:
	signal selected(index: int)
	var index := 0
	var _buttons: Array[Button] = []

	func _init(labels: PackedStringArray, sounds := PackedStringArray(), screen_key := "", root := Callable(),
			wrap := false) -> void:
		theme_type_variation = &"TabTrack"
		var row: Container = HFlowContainer.new() if wrap else HBoxContainer.new()
		row.add_theme_constant_override("h_separation" if wrap else "separation", 2)
		if wrap:
			row.add_theme_constant_override("v_separation", 2)
		add_child(row)
		for i in labels.size():
			var btn := Button.new()
			btn.text = labels[i]
			btn.focus_mode = Control.FOCUS_NONE
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.clip_text = not wrap  # a wrapping row sizes each tab to its text instead
			if i < sounds.size():
				ModernWindow.hook_sound(btn, root, screen_key, sounds[i])
			btn.pressed.connect(select.bind(i))
			row.add_child(btn)
			_buttons.append(btn)
		select(0, false)

	func select(i: int, announce := true) -> void:
		index = i
		for k in _buttons.size():
			_buttons[k].theme_type_variation = &"SelectedButton" if k == i else &"TabButton"
		if announce:
			selected.emit(i)


## A quote or event box: a cell-coloured, rounded box around wrapped text (a student's thought).
class Quote extends PanelContainer:
	var _label := Label.new()

	func _init(text := "") -> void:
		theme_type_variation = &"QuoteBox"
		_label.theme_type_variation = &"BodyLabel"
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.text = text
		add_child(_label)

	func set_text(text: String) -> void:
		_label.text = text

	func text() -> String:
		return _label.text


## A line chart (finances): the first series is the accent as a 3 px line over an 18 % accent fill, the optional
## second a 2 px line in the theme's negative colour; faint grid lines, `top` and `bottom` labels at the left and
## the day labels `days` (three) under the plot. Values are drawn against 0..`top`.
class Chart extends Control:
	var series: Array = []  # of Arrays of float (the days' values), oldest first
	var top := 1.0
	var top_label := ""
	var bottom_label := ""
	var days := PackedStringArray()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Sets what the chart draws and redraws it.
	func set_data(new_series: Array, new_top: float, new_top_label: String, new_bottom_label: String,
			new_days: PackedStringArray) -> void:
		series = new_series
		top = maxf(new_top, 0.000001)
		top_label = new_top_label
		bottom_label = new_bottom_label
		days = new_days
		queue_redraw()

	## The plot's rectangle (inside the labels), for a size of `s`.
	func plot_rect() -> Rect2:
		var s := ModernWindow.scale_of(self)
		var font := get_theme_font("font", "MutedLabel")
		var fs := get_theme_font_size("font_size", "MutedLabel")
		var left := maxf(font.get_string_size(top_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
				font.get_string_size(bottom_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 10.0 * s
		var below := font.get_height(fs) + 8.0 * s
		return Rect2(left, 4.0 * s, maxf(1.0, size.x - left), maxf(1.0, size.y - below - 4.0 * s))

	## The points of series `index` in the plot's coordinates.
	func points(index: int) -> PackedVector2Array:
		var plot := plot_rect()
		var out := PackedVector2Array()
		var values: Array = series[index]
		for i in values.size():
			var x := plot.position.x + plot.size.x * i / maxf(1.0, values.size() - 1.0)
			var y := plot.end.y - plot.size.y * clampf(float(values[i]) / top, 0.0, 1.0)
			out.append(Vector2(x, y))
		return out

	func _draw() -> void:
		var s := ModernWindow.scale_of(self)
		var plot := plot_rect()
		var font := get_theme_font("font", "MutedLabel")
		var fs := get_theme_font_size("font_size", "MutedLabel")
		var muted := get_theme_color("font_color", "MutedLabel")
		var accent := get_theme_color("font_color", "AccentLabel")
		var negative: Color = \
				ModernTheme.tokens(String(ModernTheme.info_of(self).get("id", "glass"))).get("negative", Color.RED)
		for i in 4:
			var y := plot.end.y - plot.size.y * i / 3.0
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(muted, 0.25), maxf(1.0, s))
		var ascent := font.get_ascent(fs)
		draw_string(font, Vector2(0.0, plot.position.y + ascent), top_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, muted)
		draw_string(font, Vector2(0.0, plot.end.y), bottom_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, muted)
		var base := plot.end.y + 8.0 * s + ascent
		for i in days.size():
			var w := plot.size.x
			var x := plot.position.x + (0.0 if i == 0 else (w * 0.5 if i == 1 and days.size() == 3 else w))
			var align := HORIZONTAL_ALIGNMENT_LEFT if i == 0 \
					else (HORIZONTAL_ALIGNMENT_CENTER if i == 1 and days.size() == 3 else HORIZONTAL_ALIGNMENT_RIGHT)
			var from := \
					x if align == HORIZONTAL_ALIGNMENT_LEFT else (x - w if align == HORIZONTAL_ALIGNMENT_RIGHT else x - w * 0.5)
			draw_string(font, Vector2(from, base), days[i], align, w, fs, muted)
		for k in series.size():
			var pts := points(k)
			if pts.size() == 1:
				draw_circle(pts[0], 3.0 * s, accent if k == 0 else negative)
			elif pts.size() >= 2:
				if k == 0:  # a quad per segment: a flat or zero series would fail a polygon's triangulation
					var tint := Color(accent, 0.18)
					for i in pts.size() - 1:
						draw_primitive(PackedVector2Array([pts[i], pts[i + 1], Vector2(pts[i + 1].x, plot.end.y),
								Vector2(pts[i].x, plot.end.y)]), PackedColorArray([tint, tint, tint, tint]), PackedVector2Array())
				draw_polyline(pts, accent if k == 0 else negative, (3.0 if k == 0 else 2.0) * s, true)


## A 52x30 px switch, the accent when on.
class Toggle extends BaseButton:
	func _init() -> void:
		toggle_mode = true
		focus_mode = Control.FOCUS_NONE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			custom_minimum_size = Vector2(52.0, 30.0) * ModernWindow.scale_of(self)
		elif what == NOTIFICATION_DRAW:
			var off: Color = get_theme_stylebox("panel", "StatCell").bg_color
			var fill := get_theme_color("font_color", "AccentLabel") if button_pressed else off
			var r := size.y * 0.5
			draw_circle(Vector2(r, r), r, fill)
			draw_circle(Vector2(size.x - r, r), r, fill)
			draw_rect(Rect2(r, 0.0, size.x - 2.0 * r, size.y), fill)
			var knob_x := size.x - r if button_pressed else r
			draw_circle(Vector2(knob_x, r), r - 4.0 * ModernWindow.scale_of(self), Color.WHITE)
			if has_focus():  # the pad's ring
				draw_style_box(get_theme_stylebox("focus", "Button"), Rect2(Vector2.ZERO, size))
		elif what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
			queue_redraw()

	func _toggled(_pressed: bool) -> void:
		queue_redraw()


## A slider (8 px track, accent fill, 20 px knob) with its value on the right; `format` turns the value into text.
class SliderRow extends HBoxContainer:
	var slider := HSlider.new()
	var _value := Label.new()
	var _format: Callable

	func _init(low: float, high: float, step: float, initial: float, format := Callable()) -> void:
		_format = format
		slider.min_value = low
		slider.max_value = high
		slider.step = step
		slider.value = initial
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(_v: float) -> void: _show())
		_value.theme_type_variation = &"BoldLabel"
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(slider)
		add_child(_value)
		_show()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
			var s := ModernWindow.scale_of(self)
			slider.custom_minimum_size.y = 20.0 * s
			_value.custom_minimum_size.x = 48.0 * s
			ModernWindow.separate(self, roundi(12.0 * s))

	func _show() -> void:
		_value.text = String(_format.call(slider.value)) if _format.is_valid() else str(slider.value)

	func value_text() -> String:
		return _value.text


func _init(kicker_text := "", title_text := "", width := 440.0) -> void:
	super._init()  # not implicit when this constructor has arguments
	name = "ModernWindow"
	width_px = width
	set_padding(22.0, 20.0, 22.0)
	var column := vbox(14)
	_column = column
	add_child(column)
	var head := hbox(10)
	var titles := vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kicker = label("KickerLabel", kicker_text.to_upper())
	_title = label("HeadingLabel", title_text)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.custom_minimum_size.x = 10.0  # lets a long title shrink instead of widening the window
	titles.add_child(_kicker)
	titles.add_child(_title)
	head.add_child(titles)
	var close := button("", "RoundButton", PackedStringArray())
	close.name = "Close"
	icon(close, "close", 16)
	close.tooltip_text = "Close"
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sized(close, Vector2(34, 34))
	close.pressed.connect(closed.emit)
	head.add_child(close)
	column.add_child(head)
	header = vbox(14)
	header.visible = false  # an empty header would add a gap
	column.add_child(header)
	body = vbox(14)
	column.add_child(scroll_content(body))  # a body taller than the host allows (max_height) scrolls
	footer = vbox(0)
	footer.visible = false  # an empty footer would add a gap
	column.add_child(footer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_rescale()


## A short screen (a phone in landscape): drops the kicker and tightens the padding so the body gets the height.
## The host (ModernHud._layout) sets it.
func set_compact(on: bool) -> void:
	if _kicker.visible != on:
		return
	_kicker.visible = not on
	if on:
		set_padding(18.0, 12.0, 8.0)
	else:
		set_padding(22.0, 20.0, 22.0)
	for box: BoxContainer in [_column, header, body]:
		_separations[box] = 8 if on else 14
	_rescale()


func is_compact() -> bool:
	return not _kicker.visible


## Puts `control` in the footer, outside the scrolling body.
func pin(control: Control) -> void:
	footer.add_child(control)
	footer.visible = true


## Puts `control` in the header, outside the scrolling body.
func pin_top(control: Control) -> void:
	header.add_child(control)
	header.visible = true


## Empties the body, the header and the footer.
func clear_body() -> void:
	clear(body)
	clear(header)
	header.visible = false
	clear(footer)
	footer.visible = false


## Shows the state a host gives the window; windows with data override it.
func set_state(_state: Dictionary) -> void:
	pass


func set_title(kicker_text: String, title_text: String) -> void:
	_kicker.text = kicker_text.to_upper()
	_title.text = title_text


func title() -> String:
	return _title.text


func kicker() -> String:
	return _kicker.text


## The close button's sounds: a window names its original counterpart's screen key and close widget.
func set_close_sound(screen_key: String, wname := "close") -> void:
	var close: Button = find_child("Close", true, false)
	hook_sound(close, func() -> String: return import_dir, screen_key, wname)


## Sets `box`'s separation to `px`. Setting an override sends a theme notification, so a box that does this
## from its own notification must not set it again when it is unchanged.
static func separate(box: BoxContainer, px: int) -> void:
	if not box.has_theme_constant_override("separation") or box.get_theme_constant("separation") != px:
		box.add_theme_constant_override("separation", px)


## The UI scale of the modern theme `node` is under (1.0 outside one).
static func scale_of(node: Control) -> float:
	return float(ModernTheme.info_of(node).get("scale", 1.0))


## Makes `control` play the hover and click sounds of the original's widget `wname` on screen `screen_key`
## (UiSounds): hover on mouse_entered, click on pressed. `root` returns the import root, `instance` and
## `selected` (a Callable returning the widget's state before the click) are for widgets whose click depends on them.
static func hook_sound(control: Control, root: Callable, screen_key: String, wname: String, container := "",
		instance := 0, selected := Callable()) -> void:
	control.mouse_entered.connect(func() -> void:
		UiSounds.play(String(root.call()), UiSounds.hover(screen_key, wname, container)))
	if control is BaseButton:
		(control as BaseButton).pressed.connect(func() -> void:
			var was: bool = selected.call() if selected.is_valid() else false
			UiSounds.play(String(root.call()), UiSounds.click(screen_key, wname, container, instance, was)))


func label(variation: StringName, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	return l


## A 44 px button; `variation` is Button (secondary, the default), AccentButton (the window's one primary action)
## or RoundButton. `sound` is [screen key, widget name] of its counterpart in the original, or empty (silent).
func button(text: String, variation: StringName = &"Button", sound := PackedStringArray()) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if sound.size() == 2:
		hook_sound(b, func() -> String: return import_dir, sound[0], sound[1])
	if variation != &"RoundButton":
		sized(b, Vector2(0, 44))
	return b


func primary(text: String, sound := PackedStringArray()) -> Button:
	return button(text, &"AccentButton", sound)


func tabs(labels: PackedStringArray, sounds := PackedStringArray(), screen_key := "", wrap := false) -> Tabs:
	return Tabs.new(labels, sounds, screen_key, func() -> String: return import_dir, wrap)


func toggle(sound := PackedStringArray()) -> Toggle:
	var t := Toggle.new()
	if sound.size() == 2:
		hook_sound(t, func() -> String: return import_dir, sound[0], sound[1])
	return t


## Gives `control` the minimum size `px` (at scale 1), scaled with the UI.
func sized(control: Control, px: Vector2) -> void:
	_sized[control] = px
	control.custom_minimum_size = px * scale_of(self)


func hbox(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	_separations[box] = separation
	box.add_theme_constant_override("separation", roundi(separation * scale_of(self)))
	return box


func vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	_separations[box] = separation
	box.add_theme_constant_override("separation", roundi(separation * scale_of(self)))
	return box


func grid(columns: int, h: int, v: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	_grids[g] = Vector2(h, v)
	g.add_theme_constant_override("h_separation", roundi(h * scale_of(self)))
	g.add_theme_constant_override("v_separation", roundi(v * scale_of(self)))
	return g


## Puts the stroke icon `icon_name` (ModernIcons) at `px` (at scale 1) on `btn`.
func icon(btn: Button, icon_name: String, px: int) -> void:
	_icons[btn] = [icon_name, px]
	btn.icon = ModernIcons.texture(icon_name, roundi(px * scale_of(self)))


## Takes every child out of `box` now and frees it (one of them may be the button being pressed).
static func clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _rescale() -> void:
	var s := scale_of(self)
	custom_minimum_size.x = width_px * s
	# Rebuilt rows leave freed controls behind as keys. A typed loop over those hangs or crashes a release build.
	for sizes: Dictionary in [_sized, _separations, _grids, _icons]:
		for control: Variant in sizes.keys():
			if not is_instance_valid(control):
				sizes.erase(control)
	for control: Control in _sized:
		control.custom_minimum_size = (_sized[control] as Vector2) * s
	for box: BoxContainer in _separations:
		separate(box, roundi(float(_separations[box]) * s))
	for g: GridContainer in _grids:
		g.add_theme_constant_override("h_separation", roundi((_grids[g] as Vector2).x * s))
		g.add_theme_constant_override("v_separation", roundi((_grids[g] as Vector2).y * s))
	for btn: Button in _icons:
		btn.icon = ModernIcons.texture(_icons[btn][0], roundi(float(_icons[btn][1]) * s))
