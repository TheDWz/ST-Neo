extends TestCase
## Integration test for the M5.5 Events coupon menu, buy_event() and the offer banner in the WorldView.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"


func _staffer(kind: String) -> Person:
	var p := Person.new()
	p.type = PersonType.new()
	p.type.type = kind
	p.is_staff = true
	return p


func test_events_menu_and_purchase() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return

	var view: Control = packed.instantiate()
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")

	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	check(session != null and sim != null, "BuildSession and SchoolSim exist after level load")
	if session == null or sim == null:
		view.free()
		return

	var status_label := view.get_node("MarginContainer/VBoxContainer/TopBar/StatusLabel") as Label
	var money_label := view.get_node("MarginContainer/VBoxContainer/HudBar/MoneyLabel") as Label
	var events_button := view.get_node("MarginContainer/VBoxContainer/HudBar/EventsButton") as Button
	var events_menu := view.get_node("MarginContainer/VBoxContainer/HudBar/EventsMenu") as PopupMenu
	check(events_button != null and events_button.text == "Events", "HUD has an Events button")
	check(events_menu != null, "Events popup menu exists")
	if events_menu == null:
		view.free()
		return
	check_eq(events_menu.item_count, 4, "menu lists four coupons")
	for i in events_menu.item_count:
		check_eq(events_menu.get_item_text(i), "No Coupon Available.", "item %d empty at start" % i)
		check(events_menu.is_item_disabled(i), "item %d disabled when empty" % i)

	# Ten support staff make a Staff Meeting worth the farm's $1,000 a head.
	for i in 10:
		sim.staff.append(_staffer("Cook"))
	sim.offers.slots = [SchoolOffers.STAFF_MEETING, 0, 0, 0]
	# The button re-prices the menu as it opens; headless has no window to pop up, so refresh alone.
	view.call("_refresh_events_menu")
	var price := sim.offers.price(SchoolOffers.STAFF_MEETING)
	check_eq(price, 10000, "the farm's Staff Meeting price")
	check_eq(events_menu.get_item_text(0), "Staff Meeting = $10000", "item names the event and price")
	check(not events_menu.is_item_disabled(0), "an offered coupon is enabled")

	# Too little money: the coupon stays and the ticker explains the refusal.
	session.ledger.money = 0
	check(not bool(view.call("buy_event", 0)), "buy_event refused with no money")
	check_eq(sim.offers.slots[0], SchoolOffers.STAFF_MEETING, "a refused purchase keeps the coupon")
	check_eq(session.ledger.money, 0, "a refused purchase charges nothing")
	check_eq(status_label.text, "Not enough money.", "ticker says not enough money")

	session.ledger.earn(price + 500, "test")
	var before := session.ledger.money
	check(bool(view.call("buy_event", 0)), "buy_event buys the Staff Meeting")
	check_eq(session.ledger.money, before - price, "charged the coupon price")
	check_eq(session.ledger.entries.back()["kind"], "event", "charged under the event category")
	check_eq(money_label.text, "$500", "HUD money refreshed")
	check_eq(sim.offers.slots[0], 0, "a bought coupon empties its slot")
	check_eq(events_menu.get_item_text(0), "No Coupon Available.", "menu shows the slot empty")
	check(events_menu.is_item_disabled(0), "empty slot disabled again")
	check_eq(status_label.text, "Staff Meeting!", "ticker names the event bought")

	sim.offers.offered.emit(SchoolOffers.SCHOOL_DANCE)
	check_eq(view.call("get_ticker_text"), "School Dance Available.", "offer banner names the event")

	view.free()
