# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernNewspaperWindow
extends ModernWindow
## The modern counterpart of the original's newspaper: a masthead line (day, school, stars), the lead story, four
## more stories in two columns, and an event box listing the day's coupons, each with a Purchase button. It shows
## the state it is given (`set_state`) and reports the buttons as `action_requested(id)`: "prev" and "next" (the
## older and newer issue) and "buy0".."buy3" (the coupon in that slot; the host calls the same buy function as
## the original's PURCHASE). State: {day (-1 for a blank page), school, stars, stories: [{headline, article}] x 5
## in NewspaperView.stories_of's order, can_prev, can_next, coupons: [{event_id, label, description}] x 4}.

const _SCREEN := "ingameui/newspapermenu"

var _masthead: Label
var _stories: Array[Array] = []  # per story [headline Label, article Label]
var _events: PanelContainer
var _coupons: Array[Dictionary] = []  # per slot {row, name, description, button}
var _prev: Button
var _next: Button


func _init() -> void:
	super._init("Newspaper", "School news", 700.0)
	name = "NewspaperWindow"
	set_close_sound(_SCREEN, "Close")
	_masthead = label(&"MutedLabel", "")
	body.add_child(_masthead)
	_add_story(body, &"HeadingLabel")  # the lead
	var columns := grid(2, 28, 14)
	body.add_child(columns)
	for column in 2:
		var box := vbox(14)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in 2:
			_add_story(box, &"BoldLabel")
		columns.add_child(box)
	# Story slots are the lead, the left column's two, the right column's two: the order they were added in.
	_events = PanelContainer.new()
	_events.theme_type_variation = &"QuoteBox"
	var event_box := vbox(10)
	event_box.add_child(label(&"KickerLabel", "SCHOOL EVENTS"))
	for slot in NewspaperView.SLOT_COUNT:
		var row := hbox(12)
		var text := vbox(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := label(&"BoldLabel", "")
		var description := label(&"BodyLabel", "")
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size.x = 10.0
		text.add_child(title)
		text.add_child(description)
		var buy := button("Purchase", &"AccentButton")
		hook_sound(buy, func() -> String: return import_dir, _SCREEN, "EventButton", "", slot)
		buy.pressed.connect(func() -> void: action_requested.emit("buy%d" % slot))
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(text)
		row.add_child(buy)
		event_box.add_child(row)
		_coupons.append({"row": row, "name": title, "description": description, "button": buy})
	_events.add_child(event_box)
	body.add_child(_events)
	var footer := hbox(8)
	_prev = button("Earlier issue", &"Button", PackedStringArray([_SCREEN, "Prev"]))
	_next = button("Later issue", &"Button", PackedStringArray([_SCREEN, "Next"]))
	for pair: Array in [[_prev, "prev"], [_next, "next"]]:
		(pair[0] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(pair[0] as Button).pressed.connect(func() -> void: action_requested.emit(pair[1]))
		footer.add_child(pair[0])
	body.add_child(footer)


func set_state(state: Dictionary) -> void:
	var day := int(state.get("day", -1))
	_masthead.text = \
			"" if day < 0 else "Day %d  ·  %s  ·  %.2f stars" % [day, state.get("school", ""), float(state.get("stars", 0.0))]
	var stories: Array = state.get("stories", [])
	for i in _stories.size():
		var story: Dictionary = stories[i] if i < stories.size() else {"headline": "", "article": ""}
		(_stories[i][0] as Label).text = story["headline"]
		(_stories[i][0] as Label).visible = not String(story["headline"]).is_empty()
		(_stories[i][1] as Label).text = story["article"]
		(_stories[i][1] as Label).visible = not String(story["article"]).is_empty()
	var coupons: Array = state.get("coupons", [])
	var any := false
	for slot in _coupons.size():
		var coupon: Dictionary = coupons[slot] if slot < coupons.size() else {"event_id": 0}
		var offered := int(coupon["event_id"]) != 0
		any = any or offered
		(_coupons[slot]["row"] as Control).visible = offered
		if offered:
			(_coupons[slot]["name"] as Label).text = coupon["label"]
			(_coupons[slot]["description"] as Label).text = coupon["description"]
	_events.visible = any
	_prev.disabled = not bool(state.get("can_prev", false))
	_next.disabled = not bool(state.get("can_next", false))


func masthead() -> String:
	return _masthead.text


## The headline and article of story `i` (0 the lead) as shown ("" when hidden).
func story(i: int) -> PackedStringArray:
	var pair: Array = _stories[i]
	return PackedStringArray([(pair[0] as Label).text if (pair[0] as Label).visible else "",
			(pair[1] as Label).text if (pair[1] as Label).visible else ""])


## Whether the event box shows, and the coupon of `slot` as shown ("" when its row is hidden).
func events_visible() -> bool:
	return _events.visible


func coupon_text(slot: int) -> String:
	return (_coupons[slot]["name"] as Label).text if (_coupons[slot]["row"] as Control).visible else ""


func coupon_button(slot: int) -> Button:
	return _coupons[slot]["button"]


func nav_button(id: String) -> Button:
	return _prev if id == "prev" else _next


func _add_story(parent: Container, headline_style: StringName) -> void:
	var headline := label(headline_style, "")
	var article := label(&"BodyLabel", "")
	for l: Label in [headline, article]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 10.0  # lets the text wrap instead of widening the window
	var box := vbox(4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(headline)
	box.add_child(article)
	parent.add_child(box)
	_stories.append([headline, article])
