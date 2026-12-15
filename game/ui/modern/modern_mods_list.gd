# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernModsList
extends VBoxContainer
## The mods (ModLoader): a row per mod with its on/off switch, load-order arrows and, for a mod with settings, a config
## wheel that opens its settings page (ModSettings); then Open mods folder, Install from file and Restart. Used by the
## modern Settings window's Mods tab and, over the original's screens, by the shell's Mods window. Choices are saved at
## once and apply at the next start (Godot cannot unmount a pack).

const WARNING := \
		"This mod runs its own code, with the same access to your files as the game. Only turn on mods you trust."

var _win: ModernWindow  # the window whose kit builds the rows (its scale and theme)
var _loader: ModLoader
var _box: VBoxContainer  # the list and its buttons; hidden while a mod's settings page shows
var _page: VBoxContainer  # the open settings page, or null
var _rows: VBoxContainer
var _note: Label
var _restart: Control
var _dialog: FileDialog


## `window` is the ModernWindow the list sits in; `loader` the mods (the `Mods` autoload unless a test gives one).
func _init(window: ModernWindow, loader: ModLoader = null) -> void:
	name = "ModsList"
	_win = window
	_loader = loader if loader != null else Mods
	add_theme_constant_override("separation", 0)  # the window's own boxes space the parts
	var box := _win.vbox(14)
	_box = box
	add_child(box)
	if not _loader.safe_start.is_empty():
		box.add_child(ModernWindow.Quote.new("The game didn't start last time, so these mods were turned off: %s."
				% ", ".join(_loader.safe_start)))
	if not _loader.code_changed.is_empty():
		box.add_child(ModernWindow.Quote.new(("The code in these mods is new or changed since you turned them on, so "
				+ "they're off until you turn them on again: %s.") % ", ".join(_loader.code_changed)))
	_rows = _win.vbox(10)
	box.add_child(_rows)
	var actions := _win.hbox(8)
	if OS.has_feature("pc"):
		var open := _win.button("Open mods folder")
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.pressed.connect(func() -> void: OS.shell_open(_loader.folder()))
		actions.add_child(open)
	var pick := _win.button("Install from file…")
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.pressed.connect(func() -> void: _dialog.popup_centered())
	actions.add_child(pick)
	box.add_child(actions)
	_note = _win.label(&"MutedLabel", "")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	box.add_child(_note)
	if ModLoader.can_restart():
		_restart = _win.primary("Restart now")
		(_restart as Button).pressed.connect(_loader.restart)
	else:
		_restart = _win.label(&"BoldLabel", "Reopen ST-Neo to apply")
	_restart.visible = false
	box.add_child(_restart)
	# The OS's own file picker where there is one (use_native_dialog), else Godot's.
	_dialog = FileDialog.new()
	_dialog.name = "ModZipDialog"
	_dialog.title = "Install a mod"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.zip ; ST-Neo mods"])
	_dialog.use_native_dialog = true
	_dialog.size = Vector2i(700, 480)
	add_child(_dialog)
	_dialog.file_selected.connect(install)
	_refresh()


## Installs the mod .zip at `path` (the file dialog's pick) and lists it.
func install(path: String) -> void:
	var err := _loader.install(path)
	if err.is_empty():
		_refresh()
		_changed()
	else:
		_note.text = "Could not install %s: %s." % [path.get_file(), err]
		_note.visible = true


## Shows the settings page of the mod with this id in place of the list (the config wheel).
func open_settings(id: String) -> void:
	var mod := _loader.get_mod(id)
	if mod.is_empty() or (mod.settings as Array).is_empty():
		return
	_box.visible = false
	_page = _win.vbox(14)
	_page.name = "ModSettings"
	var head := _win.hbox(8)
	var back := _win.button("< Back")
	back.name = "Back"
	back.pressed.connect(close_settings)
	head.add_child(back)
	var title := _win.label(&"BoldLabel", String(mod.name))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 10.0
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	_page.add_child(head)
	for def: Dictionary in mod.settings:
		_page.add_child(_setting_row(String(mod.id), def))
	add_child(_page)


## Back from a settings page to the list.
func close_settings() -> void:
	if _page != null:
		remove_child(_page)
		_page.queue_free()
		_page = null
	_box.visible = true
	_refresh()


## The open settings page, or null (tests).
func settings_page() -> Control:
	return _page


# One setting: its label and help, then its control (a toggle on the right; the others under the label). Each
# change is saved at once.
func _setting_row(id: String, def: Dictionary) -> Control:
	var row := _win.hbox(8)
	row.name = String(def.key)
	var text := _win.vbox(4)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label := _win.label(&"Label", String(def.label))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(label)
	if not String(def.help).is_empty():
		var help := _win.label(&"MutedLabel", String(def.help))
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(help)
	row.add_child(text)
	var now: Variant = ModSettings.value(id, def)
	var control: Control
	match String(def.type):
		"toggle":
			var t := _win.toggle()
			t.button_pressed = bool(now)
			t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			t.toggled.connect(func(on: bool) -> void: ModSettings.set_value(id, def, on))
			row.add_child(t)
			control = t
		"choice":
			var options := PackedStringArray(def.options)
			var tabs := _win.tabs(options, PackedStringArray(), "", true)
			tabs.select(options.find(String(now)), false)
			tabs.selected.connect(func(i: int) -> void: ModSettings.set_value(id, def, options[i]))
			text.add_child(tabs)
			control = tabs
		"number":
			var step := float(def.step)
			var slider := ModernWindow.SliderRow.new(float(def.min), float(def.max), step, float(now),
					func(v: float) -> String: return str(int(v)) if is_equal_approx(step, roundf(step)) else str(v))
			slider.slider.value_changed.connect(func(v: float) -> void: ModSettings.set_value(id, def, v))
			text.add_child(slider)
			control = slider
		"text":
			var edit := LineEdit.new()
			edit.text = String(now)
			edit.max_length = ModSettings.TEXT_MAX
			edit.text_changed.connect(func(v: String) -> void: ModSettings.set_value(id, def, v))
			text.add_child(edit)
			control = edit
	control.name = "Control"
	return row


## The row of the mod with this id, or null (tests).
func row_of(id: String) -> Control:
	return _rows.get_node_or_null(id) as Control


func row_count() -> int:
	return _rows.get_child_count()


func _refresh() -> void:
	ModernWindow.clear(_rows)
	if _loader.mods.is_empty():
		_rows.add_child(_win.label(&"MutedLabel", "No mods yet. Put a mod's folder or .zip in the mods folder, "
				+ "or install one from a file."))
		(_rows.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in _loader.mods.size():
		_rows.add_child(_row(i))


# Name and version, a Runs code tag, the author, and the status (or the description); then up, down and the switch.
func _row(i: int) -> Control:
	var mod := _loader.mods[i]
	var row := _win.hbox(8)
	row.name = mod.id
	var text := _win.vbox(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _win.hbox(8)
	var title := _win.label(&"BoldLabel", String(mod.name))
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.custom_minimum_size.x = 10.0  # a long name shrinks instead of widening the window
	if not String(mod.version).is_empty():
		title.text += "  " + String(mod.version)
	head.add_child(title)
	if mod.code:
		head.add_child(_win.label(&"AccentLabel", "Runs code"))
	text.add_child(head)
	var status := String(mod.status)
	var lines := PackedStringArray()
	if not String(mod.author).is_empty():
		lines.append("by " + String(mod.author))
	if status.is_empty() and not String(mod.description).is_empty():
		lines.append(String(mod.description))
	if not lines.is_empty():
		var detail := _win.label(&"MutedLabel", " · ".join(lines))
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(detail)
	if not (mod.warnings as PackedStringArray).is_empty():
		var skipped := _win.label(&"MutedLabel", "Skipped: " + "; ".join(mod.warnings))
		skipped.name = "Warnings"
		skipped.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(skipped)
	if not status.is_empty():
		var why := _win.label(&"NegativeLabel", "Not loaded: " + status)
		why.name = "Status"
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(why)
	row.add_child(text)
	for step: int in [-1, 1]:
		var arrow := _win.button("", &"RoundButton")
		_win.icon(arrow, "up" if step < 0 else "down", 18)
		arrow.name = "Up" if step < 0 else "Down"
		arrow.tooltip_text = "Load earlier" if step < 0 else "Load later"
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_win.sized(arrow, Vector2(44, 44))
		arrow.disabled = i + step < 0 or i + step >= _loader.mods.size()
		arrow.pressed.connect(_move.bind(i, step))
		row.add_child(arrow)
	if not (mod.settings as Array).is_empty():
		var wheel := _win.button("", &"RoundButton")
		_win.icon(wheel, "gear", 18)
		wheel.name = "Settings"
		wheel.tooltip_text = "Settings"
		wheel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_win.sized(wheel, Vector2(44, 44))
		wheel.pressed.connect(open_settings.bind(String(mod.id)))
		row.add_child(wheel)
	var on := _win.toggle()
	on.name = "Toggle"
	on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	on.button_pressed = mod.enabled
	on.toggled.connect(_on_toggled.bind(mod, on))
	row.add_child(on)
	return row


func _move(i: int, step: int) -> void:
	var mod := _loader.mods[i]
	_loader.mods.remove_at(i)
	_loader.mods.insert(i + step, mod)
	_loader.save_choices()
	_refresh()
	_changed()


func _on_toggled(on: bool, mod: Dictionary, toggle: BaseButton) -> void:
	if on and mod.code and not ModLoader.is_trusted(mod):
		toggle.set_pressed_no_signal(false)  # stays off unless the player says yes
		_warn(mod, toggle)
		return
	_set_enabled(mod, on)


func _set_enabled(mod: Dictionary, on: bool) -> void:
	mod.enabled = on
	_loader.save_choices()
	_changed()


# The code warning, over everything: the HUD has one dialog slot (the Settings window), so this covers
# the screen itself.
func _warn(mod: Dictionary, toggle: BaseButton) -> void:
	var dim := ColorRect.new()
	dim.name = "CodeWarning"
	dim.top_level = true  # not laid out by the window it belongs to
	dim.color = Color(0, 0, 0, 0.28)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.position = Vector2.ZERO
	dim.size = get_viewport_rect().size
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(centre)
	var popup := ModernPopupWindow.new("Runs code", String(mod.name))
	popup.import_dir = _win.import_dir
	popup.set_content(WARNING, [{"id": "cancel", "label": "Cancel"}, {"id": "on", "label": "Turn on", "primary": true}])
	popup.closed.connect(dim.queue_free)
	popup.action_requested.connect(func(id: String) -> void:
		dim.queue_free()
		if id == "on":
			ModLoader.trust(mod)
			toggle.set_pressed_no_signal(true)
			toggle.queue_redraw()
			_set_enabled(mod, true))
	centre.add_child(popup)
	add_child(dim)


func _changed() -> void:
	_note.text = "Changes apply after a restart."
	_note.visible = true
	_restart.visible = true
