# SPDX-License-Identifier: GPL-3.0-or-later
class_name NewspaperView
extends Control
## The original's School Gazette, built from the imported newspapermenu and eventdescription
## layouts (UiScreen). The paper's four event buttons are the SchoolOffers coupons; pressing one
## opens its event description, whose PURCHASE button asks the WorldView to buy that slot. Pausing,
## buying and the game state stay with the WorldView.

## The paper's Close button was pressed.
signal closed
## The open description's PURCHASE button was pressed for `slot`.
signal purchase_requested(slot: int)

const SCREEN := "ingameui/newspapermenu"
const DESCRIPTION_SCREEN := "ingameui/eventdescription"
## Coupons the paper lists; one EventButton instance and one text field each.
const SLOT_COUNT := 4
## Event id -> [events_text key naming it, events_text key describing it].
const _EVENT_TEXT := {
	SchoolOffers.STAFF_MEETING: ["Staff Meeting = ", "Staff_Event_Desc"],
	SchoolOffers.TEACHER_CONFERENCE: ["Teacher Conference = ", "Teach_Event_Desc"],
	SchoolOffers.PEP_RALLY: ["Pep Rally = ", "Pep_Event_Desc"],
	SchoolOffers.SCIENCE_FAIR: ["Science Fair = ", "Acad_Event_Desc"],
	SchoolOffers.SCHOOL_DANCE: ["School Dance = ", "Ath_Event_Desc"],
}
## The Images widget's frames: the new-school picture, and an empty frame for issues without one.
const _IMAGE_NEW_SCHOOL := 17
const _IMAGE_NONE := 5

var _paper: UiScreen = null
var _description: UiScreen = null
var _texts: StringTable = null
var _offers: SchoolOffers = null
var _slot := -1
var _open := false


## Loads both layouts and the imported event/newspaper text into `import_root`. False (after
## UiScreen's push_error) when a layout is missing.
func setup(import_root: String) -> bool:
	var root := _resolve_path(import_root)
	_paper = UiScreen.load_screen(root, SCREEN)
	if _paper == null:
		return false
	_description = UiScreen.load_screen(root, DESCRIPTION_SCREEN)
	if _description == null:
		return false
	_texts = StringTable.load_from(root, ["ui/random_dialog_pupup_text.json", "ui/events_text.json",
			"ui/newspaper_text.json"])
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The paper is modal: clicks outside it must not reach the HUD behind it.
	_paper.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_paper)
	_paper.widget_pressed.connect(_on_paper_pressed)
	for field in ["article_col1", "article_col2", "article_col3"]:
		var article := _paper.text_label(field)
		if article != null:
			article.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			article.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_description.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_description.mouse_filter = Control.MOUSE_FILTER_STOP
	_description.visible = false
	add_child(_description)
	_description.widget_pressed.connect(_on_description_pressed)
	var body := _description.text_label("description")
	if body != null:
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		# The measured field is three lines tall; longer event text is cut there, above the cost line.
		body.max_lines_visible = 3
	return true


## Shows the issue for `day`, listing `offers`' coupons. Hides any open description.
func open(day: int, offers: SchoolOffers) -> void:
	_offers = offers
	_slot = -1
	_description.visible = false
	_paper.set_text("school_day", str(day))
	_set_issue_story(day)
	refresh()
	visible = true
	_open = true


## Hides the paper and its description. Does not resume the game (the WorldView owns the clock).
func close() -> void:
	_open = false
	_slot = -1
	_description.visible = false
	visible = false


func is_open() -> bool:
	return _open


## Re-reads the offers: coupon art text, prices, and the open description.
func refresh() -> void:
	if _paper == null:
		return
	for i in SLOT_COUNT:
		var event_id := _offers.slots[i] if _offers != null and i < _offers.slots.size() else 0
		var label := _texts.lookup("No Coupon Available.")
		if event_id != 0 and _EVENT_TEXT.has(event_id):
			label = "%s%s" % [_texts.lookup(String(_EVENT_TEXT[event_id][0])), Ledger.format_money(_offers.price(event_id))]
		_paper.set_text("event_button_%d" % (i + 1), label)
	if _slot >= 0:
		_refresh_description()


## Hides the event description and forgets which coupon it was showing.
func close_description() -> void:
	_slot = -1
	_description.visible = false


## The newspaper screen, for callers that drive its widgets (tests, tooling).
func paper_screen() -> UiScreen:
	return _paper


## The event description screen, for callers that drive its widgets.
func description_screen() -> UiScreen:
	return _description


# The first day's front page is the only story the simulation can tell so far: the game keeps no
# newspaper history yet, so later issues carry only the coupons.
func _set_issue_story(day: int) -> void:
	var headline := ""
	var body := ""
	var image := _IMAGE_NONE
	if day == 0:
		headline = _texts.lookup("New School starts!")
		body = _texts.lookup("You rule the school!  This new school will be the starting point of many "
				+ "students education.  It promises to be one of the best schools in the state!")
		image = _IMAGE_NEW_SCHOOL
	_paper.set_text("headline_col1", headline)
	_paper.set_text("article_col1", body)
	for field in ["headline_col2", "headline_col3", "article_col2", "article_col3"]:
		_paper.set_text(field, "")
	var images := _paper.widget("Images")
	if images != null:
		images.frame = image


func _refresh_description() -> void:
	var event_id := 0
	if _offers != null and _slot >= 0 and _slot < _offers.slots.size():
		event_id = _offers.slots[_slot]
	var text := _texts.lookup("No_Event_Desc")
	var price := 0
	if event_id != 0 and _EVENT_TEXT.has(event_id):
		text = _texts.lookup(String(_EVENT_TEXT[event_id][1]))
		price = _offers.price(event_id)
	_description.set_text("description", text)
	_description.set_text("cost", "%s %s" % [_texts.lookup("DIALOG_COST"), Ledger.format_money(price)])


func _on_paper_pressed(widget_name: String, instance: int) -> void:
	match widget_name:
		"EventButton":
			if _offers != null and instance < _offers.slots.size() and _offers.slots[instance] != 0:
				_slot = instance
				_refresh_description()
				_description.visible = true
		"Close":
			closed.emit()
		"Prev", "Next":
			pass  # No issue archive yet, so the paper only ever shows the current day.


func _on_description_pressed(widget_name: String, _instance: int) -> void:
	match widget_name:
		"Purchase":
			purchase_requested.emit(_slot)
		"Cancel":
			close_description()




static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
