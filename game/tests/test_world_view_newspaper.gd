# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Integration tests for the original's newspaper screen (coupons from SchoolOffers, event
## description, purchase, pause) and for the two HUD fixes in the world view.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


func _staffer(kind: String) -> Person:
	var p := Person.new()
	p.type = PersonType.new()
	p.type.type = kind
	p.is_staff = true
	return p


func _view(imp_dir: String) -> Control:
	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	if packed == null:
		return null
	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	view.call("select_level", "Farmland")
	return view


func test_newspaper_opens_pauses_and_purchases() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _view(imp_dir)
	var paper: NewspaperView = view.call("get_newspaper") if view != null else null
	var session: BuildSession = view.call("get_build_session") if view != null else null
	var sim: SchoolSim = view.call("get_school_sim") if view != null else null
	check(paper != null, "the import supplies the newspaper layouts")
	check(session != null and sim != null, "Farmland loads")
	if paper == null or session == null or sim == null:
		view.free()
		return

	var hud := view.find_child("ingameui_hud", true, false) as UiScreen
	check(hud != null, "the imported HUD loads")
	if hud == null:
		view.free()
		return
	session.clock.start()
	var menu := view.get_node("MarginContainer/VBoxContainer/HudBar/EventsMenu") as PopupMenu
	check(not paper.is_open(), "the paper starts closed")
	check_eq(session.clock.speed, 1, "the game starts at 1x")
	hud.widget("radial", 2).pressed.emit()
	check_eq(session.clock.speed, 4, "4x selected before opening the paper")

	# The HUD's newspaper button opens the original's newspaper and pauses the game.
	hud.widget("newspaper").pressed.emit()
	check(paper.is_open(), "the HUD newspaper button opens the paper")
	check(not menu.visible, "the placeholder coupon menu is not used")
	check_eq(session.clock.speed, 0, "the game pauses while the paper is open")
	check(not hud.widget("pause_overlay").visible, "the paper replaces the pause overlay")
	var before := session.clock.total_seconds
	view.call("step", 5.0)
	check_eq(session.clock.total_seconds, before, "the clock stands still while the paper is open")

	# One coupon for a Staff Meeting (ten support staff at $1,000 each); the other slots are empty.
	for i in 10:
		sim.staff.append(_staffer("Cook"))
	sim.offers.slots = [SchoolOffers.STAFF_MEETING, 0, 0, 0]
	paper.refresh()
	var screen := paper.paper_screen()
	var description := paper.description_screen()
	check(screen != null and description != null, "both newspaper layouts load")
	if screen == null or description == null:
		view.free()
		return
	var price := sim.offers.price(SchoolOffers.STAFF_MEETING)
	check_eq(price, 10000, "the farm's Staff Meeting price")
	check_eq(screen.text_label("school_day").text, "1", "the start issue names day 1 (day 0 is stored as 1)")
	check_eq(screen.text_label("headline_col2").text, "New School starts!",
			"the lead headline comes from newspaper_text.json")
	check_eq(screen.text_label("event_button_1").text, "Staff Meeting = $10,000",
			"an offered coupon names the event and its price")
	check_eq(screen.text_label("event_button_2").text, "No Coupon Available.",
			"an empty coupon shows the original's empty state")

	# A coupon opens the event description with its imported text and price.
	check(not description.visible, "the event description starts hidden")
	screen.widget("EventButton", 0).pressed.emit()
	check(description.visible, "a coupon opens the event description")
	check(description.text_label("description").text.begins_with("By purchasing a staff meeting"),
			"the description comes from events_text.json")
	check_eq(description.text_label("cost").text, "Cost: $10,000", "the description shows the price")

	# Too little money: the description and coupon stay, and the ticker refuses as before.
	description.widget("Purchase").pressed.emit()
	check_eq(sim.offers.slots[0], SchoolOffers.STAFF_MEETING, "a refused purchase keeps the coupon")
	check(description.visible, "a refused purchase keeps the description open")
	var status_label := view.get_node("MarginContainer/VBoxContainer/TopBar/StatusLabel") as Label
	check_eq(status_label.text, "Not enough money.", "the ticker keeps its refusal")

	# PURCHASE spends the price, empties the slot and closes the description.
	session.ledger.earn(price + 500, "test")
	var money := session.ledger.money
	description.widget("Purchase").pressed.emit()
	check_eq(session.ledger.money, money - price, "PURCHASE spends the coupon price")
	check_eq(sim.offers.slots[0], 0, "the bought coupon leaves its slot")
	check_eq(screen.text_label("event_button_1").text, "No Coupon Available.",
			"the paper shows the bought coupon empty")
	check(not description.visible, "buying closes the description")

	# Close returns to the game at the speed it was running.
	screen.widget("Close").pressed.emit()
	check(not paper.is_open(), "Close closes the paper")
	check_eq(session.clock.speed, 4, "Close resumes the previous speed")
	view.call("step", 1.0)
	check(session.clock.total_seconds > before, "the clock runs again after Close")
	view.free()


func test_hud_hides_debug_strip_and_fills_facilities() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var view := _view(imp_dir)
	var hud: UiScreen = view.find_child("ingameui_hud", true, false) if view != null else null
	check(hud != null, "the imported HUD loads")
	if hud == null:
		view.free()
		return

	# The debug level picker's strip is placeholder-only.
	var top_bar := view.get_node("MarginContainer/VBoxContainer/TopBar") as Control
	check(not top_bar.visible, "the debug level strip is hidden behind the original HUD")
	var placeholder := view.get_node("MarginContainer/VBoxContainer/HudBar") as Control
	check(not placeholder.visible, "the placeholder HUD bar is hidden too")

	# Both report card columns have all five rows on screen, Facilities included.
	var percents := hud.text_label("reportcard_percents")
	var grades := hud.text_label("reportcard_grades")
	check(percents != null and grades != null, "the report card text fields exist")
	if percents == null or grades == null:
		view.free()
		return
	check_eq(percents.text.split("\n").size(), 5, "five percent rows")
	check_eq(grades.text.split("\n").size(), 5, "five grade rows")
	var font_height := roundi(grades.get_theme_font("font").get_height(grades.get_theme_font_size("font_size")))
	var line_height := font_height + grades.get_theme_constant("line_spacing")
	check_eq(line_height, 18, "the report card rows have the card art's 18 px pitch")
	check_eq(grades.size.y, 90, "the grade label is tall enough for all five rows")
	check_eq(percents.size.y, 90, "the percent label is tall enough for all five rows")
	var last_percent := int(percents.text.split("\n")[4])
	check_eq(grades.text.split("\n")[4], ReportCardPanel.grade_for(last_percent),
			"the Facilities row has the grade of its percent")
	view.free()
