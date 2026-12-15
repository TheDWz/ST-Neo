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
## The text files (under the import's ui/) the paper's words come from.
const TEXT_FILES: Array[String] = ["ui/random_dialog_pupup_text.json", "ui/events_text.json"]
const STORY_FILES: Array[String] = ["ui/newspaper_text.json"]
## Event id -> [events_text key naming it, events_text key describing it].
const _EVENT_TEXT := {
	SchoolOffers.STAFF_MEETING: ["Staff Meeting = ", "Staff_Event_Desc"],
	SchoolOffers.TEACHER_CONFERENCE: ["Teacher Conference = ", "Teach_Event_Desc"],
	SchoolOffers.PEP_RALLY: ["Pep Rally = ", "Pep_Event_Desc"],
	SchoolOffers.SCIENCE_FAIR: ["Science Fair = ", "Acad_Event_Desc"],
	SchoolOffers.SCHOOL_DANCE: ["School Dance = ", "Ath_Event_Desc"],
}
## Story slot -> [headline field, article field]: the lead in the middle column, then the left column's
## two stories and the right column's two (docs/newspaper.md).
const _SLOT_FIELDS := [
	["headline_col2", "article_col2"], ["headline_col1", "article_col1"], ["headline_col1b", "article_col1b"],
	["headline_col3", "article_col3"], ["headline_col3b", "article_col3b"],
]

var _paper: UiScreen = null
var _description: UiScreen = null
var _texts: StringTable = null
var _stories: StringTable = null  # newspaper_text.json alone: stories are looked up by position
var _offers: SchoolOffers = null
var _news: SchoolNews = null
var _shown := -1  # index in the news archive of the issue on the page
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
	_texts = StringTable.load_from(root, TEXT_FILES)
	_stories = StringTable.load_from(root, STORY_FILES)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The paper is modal: clicks outside it must not reach the HUD behind it.
	_paper.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_paper)
	_paper.widget_pressed.connect(_on_paper_pressed)
	for slot: Array in _SLOT_FIELDS:
		var article := _paper.text_label(slot[1])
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


## Shows the newest issue of `news`, listing `offers`' coupons. Hides any open description.
func open(news: SchoolNews, offers: SchoolOffers) -> void:
	if _news != null and _news.issued.is_connected(_on_issued):
		_news.issued.disconnect(_on_issued)
	_news = news
	if _news != null:
		_news.issued.connect(_on_issued)
	_offers = offers
	_slot = -1
	_description.visible = false
	show_issue(_news.issues.size() - 1 if _news != null else -1)
	refresh()
	visible = true
	_open = true


## Shows archive issue `index`, clamped to the archive; an empty archive shows a blank page.
func show_issue(index: int) -> void:
	var count := _news.issues.size() if _news != null else 0
	_shown = clampi(index, 0, count - 1) if count > 0 else -1
	var issue: Dictionary = _news.issues[_shown] if _shown >= 0 else {}
	var types: Array = issue.get("types", [])
	_paper.set_text("school_day", str(issue["day"]) if _shown >= 0 else "")
	var stories := stories_of(_stories, issue)
	for i in _SLOT_FIELDS.size():
		_paper.set_text(_SLOT_FIELDS[i][0], stories[i]["headline"])
		_paper.set_text(_SLOT_FIELDS[i][1], stories[i]["article"])
	var images := _paper.widget("Images")
	if images != null and not types.is_empty():
		images.frame = types[0]


## The stories of `issue` (an entry of SchoolNews.issues; {} for a blank page) as {headline, article}, in the
## paper's slot order: the lead first, then the left column's two and the right column's two. "" where the
## issue has no story. `stories` is the table of STORY_FILES.
static func stories_of(stories: StringTable, issue: Dictionary) -> Array[Dictionary]:
	var keys := stories.keys()
	var types: Array = issue.get("types", [])
	var out: Array[Dictionary] = []
	var texts: Array = issue.get("texts", [])  # mod stories after the game's (SchoolNews.add_text)
	for i in _SLOT_FIELDS.size():
		if i >= types.size() and i - types.size() < texts.size():
			var t: Dictionary = texts[i - types.size()]
			out.append({"headline": String(t["headline"]), "article": String(t["article"])})
			continue
		var at := SchoolNews.text_index(types[i]) if i < types.size() else -1
		out.append({"headline": _story_at(stories, keys, at), "article": _story_at(stories, keys, at + 1 if at >= 0 else -1)})
	return out


# The story string at `index` in file order ("" when there is none).
static func _story_at(stories: StringTable, keys: Array, index: int) -> String:
	return stories.lookup(String(keys[index])) if index >= 0 and index < keys.size() else ""


## The paper's coupons, one per slot: {event_id (0: none), label (the coupon button's text), description (the
## event's text), price, cost (the description's cost line)}. `texts` is the table of TEXT_FILES.
static func coupons(texts: StringTable, offers: SchoolOffers) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in SLOT_COUNT:
		var event_id := offers.slots[slot] if offers != null and slot < offers.slots.size() else 0
		var known := event_id != 0 and _EVENT_TEXT.has(event_id)
		var price := offers.price(event_id) if known else 0
		out.append({
			"event_id": event_id, "price": price,
			"label": "%s%s" % [texts.lookup(String(_EVENT_TEXT[event_id][0])), Ledger.format_money(price)] if known
					else texts.lookup("No Coupon Available."),
			"description": texts.lookup(String(_EVENT_TEXT[event_id][1])) if known else texts.lookup("No_Event_Desc"),
			"cost": "%s %s" % [texts.lookup("DIALOG_COST"), Ledger.format_money(price)],
		})
	return out


## The index of the issue on the page, -1 when there is none.
func shown_index() -> int:
	return _shown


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
	var offered := coupons(_texts, _offers)
	for i in SLOT_COUNT:
		_paper.set_text("event_button_%d" % (i + 1), offered[i]["label"])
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


# A new issue while the paper is open puts it on the page.
func _on_issued(_issue: Dictionary) -> void:
	if _open:
		show_issue(_news.issues.size() - 1)


func _refresh_description() -> void:
	var coupon := coupons(_texts, _offers)[clampi(_slot, 0, SLOT_COUNT - 1)]
	_description.set_text("description", coupon["description"])
	_description.set_text("cost", coupon["cost"])


func _on_paper_pressed(widget_name: String, instance: int) -> void:
	match widget_name:
		"EventButton":
			if _offers != null and instance < _offers.slots.size() and _offers.slots[instance] != 0:
				_slot = instance
				_refresh_description()
				_description.visible = true
		"Close":
			closed.emit()
		"Prev":
			show_issue(_shown - 1)
		"Next":
			show_issue(_shown + 1)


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
