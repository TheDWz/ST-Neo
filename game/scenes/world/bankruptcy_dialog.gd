# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Drives the imported Bankruptcy Notice dialog (3..1 days left warning and 0 days lost state).

signal continued
signal quit_requested

const _WARNING_KEY := ("until you lose your school!.  You will need to cut costs by firing staff or selling buildings "
		+ "in order to get your income back up.")
const _LOST_KEY := "Sorry, you lost the game.  Press Quit to return to the main menu and play again!"
# Cream body box inside the 296x232 panel at (252, 184): canvas y=322..372.
# Layout's measured `message` rect starts at y=222; shift down into the cream box.
const _BODY_Y_OFFSET := 100.0
const _BODY_HEIGHT := 48.0

var _screen: UiScreen
var _strings: StringTable
var _days_left := -1


func setup(screen: UiScreen, import_dir: String) -> void:
	_screen = screen
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.z_index = 30
	_strings = StringTable.load_from(import_dir, ["ui/random_dialog_pupup_text.json"])
	var label := _screen.text_label("message")
	if label != null:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.size.y = _BODY_HEIGHT
		label.add_theme_font_size_override("font_size", 12)
		_screen.offset_text("message", Vector2(0.0, _BODY_Y_OFFSET))
	_screen.widget_pressed.connect(_on_pressed)
	set_open(false)


func show_warning(days_left: int) -> void:
	_days_left = clampi(days_left, 0, 3)
	for i in 4:
		var bg := _screen.widget("Background%d" % i)
		if bg != null:
			bg.visible = i == _days_left
	var cont := _screen.widget("Continue")
	if cont != null:
		cont.visible = _days_left > 0
		cont.disabled = _days_left <= 0
	var quit_btn := _screen.widget("Quit")
	if quit_btn != null:
		quit_btn.visible = true
	var text := message(_days_left, _strings)
	_screen.set_text("message", text)
	_screen.visible = true


## The notice's text for `days_left` (0 = the game is lost), from the import's random dialog texts.
static func message(days_left: int, strings: StringTable) -> String:
	return strings.lookup(_WARNING_KEY) if days_left > 0 else strings.lookup(_LOST_KEY)


func set_open(open: bool) -> void:
	if not open:
		_days_left = -1
		_screen.visible = false


func is_open() -> bool:
	return _screen != null and _screen.visible


func _on_pressed(wname: String, _instance: int) -> void:
	if not _screen.visible:
		return
	match wname:
		"Continue":
			if _days_left > 0:
				set_open(false)
				continued.emit()
		"Quit":
			set_open(false)
			quit_requested.emit()
