extends TestCase
## Money, calendar and building, checked against numbers recorded from the original (Farmland,
## Instant Action, 0 students): docs/plans/m4-building.md, "Oracle findings".


func test_sale_value_matches_the_original() -> void:
	# An $800 soda machine (DecayRate 0.0005) read $390 at 1-45 s, $380 at 60-90 s, $370 at 120 s.
	for t in [1.0, 10.0, 45.0]:
		check_eq(Ledger.sale_value(800, 0.0005, t), 390, "value at %d s" % t)
	for t in [60.0, 90.0]:
		check_eq(Ledger.sale_value(800, 0.0005, t), 380, "value at %d s" % t)
	check_eq(Ledger.sale_value(800, 0.0005, 120.0), 370, "value at 120 s")
	check_eq(Ledger.sale_value(800, 0.0005, 1e9), 130, "worn out: a third of the full $400")


func test_ledger() -> void:
	var l := Ledger.new()
	check_eq(l.money, 8000, "Instant Action starts at $8,000")
	check(not l.spend(9000, "build"), "can't buy what you can't afford")
	check_eq(l.money, 8000, "refused purchase changes nothing")
	check(l.spend(800, "build"), "spend")
	l.charge(8000, "operating")
	check_eq(l.money, -800, "running costs can go negative")
	l.earn(300, "sell")
	check_eq(l.entries.size(), 3, "every change is logged")


func test_clock() -> void:
	var c := SchoolClock.new()
	var days: Array[int] = []
	c.day_ended.connect(func(d: int) -> void: days.append(d))
	c.advance(500.0)
	check_eq(c.day, 0, "Day 0 holds until the first build")
	c.start()
	c.advance(69.0)
	check_eq(c.phase(), "class", "class first")
	c.advance(2.0)
	check_eq(c.phase(), "break", "then break")
	c.speed = 4
	c.advance(25.0)  # 100 game seconds
	check_eq(days, [1], "one day ended")
	c.speed = 0
	c.advance(1000.0)
	check_eq(c.day, 1, "paused")


func test_oracle_sequence() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var s := BuildSession.new()
	s.setup(import_dir, world)
	var soda := s.catalog.get_def("SodaMachineA")
	var cell := s.grid.size / 2
	var id := s.place(soda, cell, 0)
	check(id > 0, "place a soda machine mid-lot")
	check_eq(s.ledger.money, 7200, "$8,000 - $800")
	check(s.check(soda, cell, 0) == "blocked", "the same cells are now taken")
	s.clock.advance(60.0)
	check_eq(s.remove(id), 380, "sold after ~a minute for $380")
	check_eq(s.ledger.money, 7580, "as in the original")
	check(s.place(soda, cell, 1) > 0, "the cells are free again")
	check_eq(s.ledger.money, 6780, "second soda machine")
	s.clock.advance(400.0 - 60.0)  # the original charged one machine's $10 at each of 4 day ends
	check_eq(s.ledger.money, 6740, "four days of operating cost")
	check(s.check(s.catalog.get_def("Art_Large"), Vector2i(10, 120), 0) == "money", "Art_Large ($16,000) is unaffordable")
	s.free()
	world.free()


func test_wear_stops_at_worn_out() -> void:
	# The original's Portable Math ($1,500): $740 on Day 1, $30-40 less a day, then $240 from Day 14 on.
	check_eq(Ledger.sale_value(1500, 0.0005, 20.0), 740, "a fresh classroom")
	check_eq(Ledger.sale_value(1500, 0.0005, 1320.0), 250, "Day 13")
	check_eq(Ledger.sale_value(1500, 0.0005, 4500.0), 240, "worn out: the value stops falling")
