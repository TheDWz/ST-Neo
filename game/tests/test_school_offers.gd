extends TestCase
## SchoolOffers: the five buyable events, their thresholds, cooldowns, prices and effects (M5.5).


func _staffer(kind: String, skill := 0, salary := 0) -> Person:
	var p := Person.new()
	p.type = PersonType.new()
	p.type.type = kind
	p.is_staff = true
	p.skill = skill
	p.salary = salary
	return p


func _student(stat: float) -> Person:
	var s := Person.new()
	s.obedience = stat
	s.academics = stat
	s.athletics = stat
	s.happiness = stat
	return s


# A sim on a bare session: a clock, the default rules and no buildings or people catalog. Illness is
# off so a day end changes no student's stats behind the offer checks.
func _bare_sim(seed_value: int) -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, seed_value)
	sim.health.disable()
	return sim


func _fill(sim: SchoolSim, staff_kind: String, staff: int, students: int, stat: float) -> void:
	for i in staff:
		sim.staff.append(_staffer(staff_kind))
	for i in students:
		sim.students.append(_student(stat))


func test_staff_meeting_needs_ten_support_staff() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 9, 10, 50.0)  # students high enough that no student event is due
	var offered: Array[int] = []
	sim.offers.offered.connect(func(id: int) -> void: offered.append(id))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [0, 0, 0, 0], "9 support staff: no Staff Meeting")
	sim.staff.append(_staffer("Cook"))
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [SchoolOffers.STAFF_MEETING, 0, 0, 0], "10 support staff: offered")
	check_eq(offered, [SchoolOffers.STAFF_MEETING], "offered once")
	sim.session.free()


func test_principal_counts_but_teachers_do_not() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 9, 10, 50.0)
	sim.staff.append(_staffer("Principal"))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots[0], SchoolOffers.STAFF_MEETING, "9 cooks and the principal: offered")
	sim.session.free()

	# Nine cooks plus two teachers are eleven staff, but only nine of them count.
	sim = _bare_sim(1)
	_fill(sim, "Cook", 9, 10, 50.0)
	sim.staff.append(_staffer("Teacher"))
	sim.staff.append(_staffer("Teacher"))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [0, 0, 0, 0], "teachers are no support staff")
	sim.session.free()


func test_teacher_conference_offered_on_hire() -> void:
	var sim := _bare_sim(1)
	for i in 10:
		sim.students.append(_student(50.0))
	for i in 9:
		check(sim.hire(_staffer("Teacher")), "hire teacher %d" % (i + 1))
	check_eq(sim.offers.slots, [0, 0, 0, 0], "9 teachers: not yet")
	check(sim.hire(_staffer("Teacher")), "hire the tenth teacher")
	check_eq(sim.offers.slots, [SchoolOffers.TEACHER_CONFERENCE, 0, 0, 0],
			"offered right after the tenth hire, no day end needed")
	sim.session.free()


func test_student_events_need_low_stats_per_staff() -> void:
	# 10 staff: 9 support (no Staff Meeting) and 1 teacher (no Conference).
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 9, 0, 0.0)
	sim.staff.append(_staffer("Teacher"))
	for i in 10:
		sim.students.append(_student(24.0))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR,
			SchoolOffers.SCHOOL_DANCE, 0], "sum/staff 24: all three offered")
	sim.session.free()

	sim = _bare_sim(1)
	_fill(sim, "Cook", 9, 10, 26.0)
	sim.staff.append(_staffer("Teacher"))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [0, 0, 0, 0], "sum/staff 26: none offered")
	sim.session.free()


func test_staff_meeting_cooldown() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 10, 10, 50.0)
	sim.session.ledger.earn(50000, "test")
	sim.offers.slots = [SchoolOffers.STAFF_MEETING, 0, 0, 0]
	check(sim.offers.buy(0), "bought on day 0")
	sim.session.clock.start()
	sim.session.clock.advance(900.0)
	check_eq(sim.session.clock.day, 9, "nine days later")
	check(not sim.offers.slots.has(SchoolOffers.STAFF_MEETING), "9 days: too soon")
	sim.session.clock.advance(100.0)
	check_eq(sim.session.clock.day, 10, "ten days later")
	check(sim.offers.slots.has(SchoolOffers.STAFF_MEETING), "10 days: offered again")
	sim.session.free()


func test_student_event_cooldown() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 9, 0, 0.0)
	sim.staff.append(_staffer("Teacher"))
	for i in 10:
		sim.students.append(_student(24.0))
	sim.session.ledger.earn(50000, "test")
	sim.offers.slots = [SchoolOffers.PEP_RALLY, 0, 0, 0]
	check(sim.offers.buy(0), "bought on day 0")
	for s: Person in sim.students:  # undo the rally's cheer so the ratio stays below 25
		s.happiness = 24.0
	sim.session.clock.start()
	sim.session.clock.advance(700.0)
	check_eq(sim.session.clock.day, 7, "seven days later")
	check(not sim.offers.slots.has(SchoolOffers.PEP_RALLY), "7 days: too soon")
	sim.session.clock.advance(100.0)
	check_eq(sim.session.clock.day, 8, "eight days later")
	check(sim.offers.slots.has(SchoolOffers.PEP_RALLY), "8 days: offered again")
	sim.session.free()


func test_slot_order_and_four_slot_limit() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 10, 10, 24.0)
	for i in 10:
		sim.staff.append(_staffer("Teacher"))
	var offered: Array[int] = []
	sim.offers.offered.connect(func(id: int) -> void: offered.append(id))
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [SchoolOffers.STAFF_MEETING, SchoolOffers.TEACHER_CONFERENCE,
			SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR], "first four in id order")
	check_eq(offered, [SchoolOffers.STAFF_MEETING, SchoolOffers.TEACHER_CONFERENCE,
			SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR], "four offered, the fifth left out")
	sim.session.clock.advance(100.0)
	check_eq(offered.size(), 4, "no duplicate offers while the slots are full")

	# Buying one frees its slot; the coupon that missed out takes it, and stays forever un-bought.
	sim.session.ledger.earn(50000, "test")
	check(sim.offers.buy(0), "buy the Staff Meeting")
	check_eq(sim.offers.slots[0], 0, "slot emptied")
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [SchoolOffers.SCHOOL_DANCE, SchoolOffers.TEACHER_CONFERENCE,
			SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR], "the fifth offer takes the free slot")
	for i in 1000:
		sim.session.clock.advance(1.0)
	check_eq(sim.offers.slots, [SchoolOffers.SCHOOL_DANCE, SchoolOffers.TEACHER_CONFERENCE,
			SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR], "un-bought coupons stay forever")
	sim.session.free()


func test_prices_and_rate_escalation() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 10, 5, 50.0)
	for i in 2:
		sim.staff.append(_staffer("Teacher"))
	check_eq(sim.offers.price(SchoolOffers.STAFF_MEETING), 10000, "EventCostPerStaff x 10 support staff")
	check_eq(sim.offers.price(SchoolOffers.TEACHER_CONFERENCE), 2000, "EventCostPerTeacher x 2 teachers")
	check_eq(sim.offers.price(SchoolOffers.PEP_RALLY), 600, "EventCostPerStudent x 5 students")
	sim.students.append(_student(50.0))
	check_eq(sim.offers.price(SchoolOffers.SCIENCE_FAIR), 720, "student price follows the count live")
	check_eq(sim.offers.price(SchoolOffers.SCHOOL_DANCE), 720, "dance priced the same")
	check_eq(sim.offers.price(0), 0, "no price for an empty slot")

	sim.session.ledger.earn(50000, "test")
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots[0], SchoolOffers.STAFF_MEETING, "offered on day 1")
	var before := sim.session.ledger.money
	check(sim.offers.buy(0), "buy at $10,000")
	check_eq(sim.session.ledger.money, before - 10000, "charged $10,000")
	check_eq(sim.offers.price(SchoolOffers.STAFF_MEETING), 13000, "same head-count now $13,000")
	sim.session.clock.advance(1000.0)
	check_eq(sim.session.clock.day, 11, "day 11")
	check_eq(sim.offers.slots[0], SchoolOffers.STAFF_MEETING, "offered again after the cooldown")
	before = sim.session.ledger.money
	check(sim.offers.buy(0), "buy at $13,000")
	check_eq(sim.session.ledger.money, before - 13000, "charged $13,000")
	check_eq(sim.offers.price(SchoolOffers.STAFF_MEETING), 16900, "next rate is int(13000 x 1.3)")
	check_eq(sim.session.ledger.entries.back()["kind"], "event", "charged under the event category")
	sim.session.free()


func test_effects_with_caps() -> void:
	var sim := _bare_sim(1)
	sim.students.append(_student(95.0))
	sim.students.append(_student(50.0))
	var teacher := _staffer("Teacher", 8, 700)
	var coach := _staffer("Coach", 9, 600)
	var cook := _staffer("Cook", 3, 300)
	var principal := _staffer("Principal", 6, 0)
	for p: Person in [teacher, coach, cook, principal]:
		sim.staff.append(p)
	sim.session.ledger.earn(50000, "test")
	var bought: Array[int] = []
	sim.offers.bought.connect(func(id: int) -> void: bought.append(id))

	sim.offers.slots = [SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR, SchoolOffers.SCHOOL_DANCE, 0]
	check(sim.offers.buy(0), "Pep Rally")
	check_eq(sim.students[0].happiness, 100.0, "happiness capped at 100")
	check_eq(sim.students[1].happiness, 60.0, "happiness +10")
	check(sim.offers.buy(1), "Science Fair")
	check_eq(sim.students[0].academics, 100.0, "academics capped at 100")
	check_eq(sim.students[1].academics, 60.0, "academics +10")
	check(sim.offers.buy(2), "School Dance")
	check_eq(sim.students[0].athletics, 100.0, "athletics capped at 100")
	check_eq(sim.students[1].athletics, 60.0, "athletics +10")
	check_eq(sim.students[1].obedience, 50.0, "obedience untouched")

	sim.offers.slots = [SchoolOffers.TEACHER_CONFERENCE, 0, 0, 0]
	check(sim.offers.buy(0), "Teacher Conference")
	check_eq(teacher.skill, 9, "teacher skill +1")
	check_eq(coach.skill, 10, "coach skill capped at 10")
	check_eq(cook.skill, 3, "the cook is not a teacher")
	check_eq(principal.skill, 6, "the principal is not a teacher")
	check_eq(teacher.salary, 700, "salary unchanged")

	sim.offers.slots = [SchoolOffers.STAFF_MEETING, 0, 0, 0]
	check(sim.offers.buy(0), "Staff Meeting")
	check_eq(teacher.skill, 10, "the teacher rises too, as measured")
	check_eq(coach.skill, 10, "still capped at 10")
	check_eq(cook.skill, 4, "the cook rises")
	check_eq(principal.skill, 7, "the principal rises")
	check_eq(cook.salary, 300, "salary unchanged")
	check_eq(bought, [SchoolOffers.PEP_RALLY, SchoolOffers.SCIENCE_FAIR, SchoolOffers.SCHOOL_DANCE,
			SchoolOffers.TEACHER_CONFERENCE, SchoolOffers.STAFF_MEETING], "bought in order")
	sim.session.free()


func test_buy_refuses() -> void:
	var sim := _bare_sim(1)
	sim.students.append(_student(50.0))
	var bought: Array[int] = []
	sim.offers.bought.connect(func(id: int) -> void: bought.append(id))
	check(not sim.offers.buy(0), "empty slot refused")
	sim.offers.slots = [SchoolOffers.PEP_RALLY, 0, 0, 0]
	check(not sim.offers.buy(-1), "negative slot refused")
	check(not sim.offers.buy(4), "past the four slots refused")
	sim.session.ledger.money = 0
	check(not sim.offers.buy(0), "no money, no Pep Rally")
	check_eq(sim.offers.slots, [SchoolOffers.PEP_RALLY, 0, 0, 0], "coupon kept")
	check_eq(sim.session.ledger.money, 0, "nothing charged")
	check(sim.session.ledger.entries.is_empty(), "no ledger entry")
	check(bought.is_empty(), "nothing bought")
	sim.session.ledger.earn(120, "test")
	check(sim.offers.buy(0), "buy once the money is there")
	check_eq(sim.session.ledger.money, 0, "charged the whole $120")
	check_eq(sim.offers.last_purchase[SchoolOffers.PEP_RALLY], 0, "recorded today")
	check_eq(bought, [SchoolOffers.PEP_RALLY], "bought signal once")
	sim.session.free()


func test_offers_do_not_spend_money() -> void:
	var sim := _bare_sim(1)
	_fill(sim, "Cook", 10, 0, 0.0)  # no students: no daily income either
	sim.session.clock.start()
	sim.session.clock.advance(100.0)
	check_eq(sim.offers.slots, [SchoolOffers.STAFF_MEETING, 0, 0, 0],
			"the staff meeting is offered; no student events without students")
	check_eq(sim.session.ledger.money, Ledger.INSTANT_ACTION_CASH, "offers cost nothing")
	check(sim.session.ledger.entries.is_empty(), "no ledger entries")
	sim.session.free()


func test_purchase_on_farmland() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT not set")
		return
	var world := World.new()
	check(world.load_scenario(import_dir, "Farmland"), "load Farmland")
	var session := BuildSession.new()
	session.setup(import_dir, world)
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.load_from(import_dir), 1)
	sim.events.fire_chance_per_day = 0.0
	sim.health.disable()
	check(session.place(session.catalog.by_unique_name("MathSmall"), session.grid.size / 2, 0) > 0,
			"classroom placed")
	var teacher := Person.new()
	teacher.type = sim.people.staff_of_type("Teacher")[0]
	teacher.skill = 5
	teacher.salary = 500
	check(sim.hire(teacher), "teacher hired")
	for i in 10:
		var p := Person.new()
		p.type = sim.people.staff_of_type("Maintainance")[0]
		p.is_staff = true
		sim.staff.append(p)
	session.clock.advance(100.0)
	check_eq(session.clock.day, 1, "one day")
	check(sim.offers.slots.has(SchoolOffers.STAFF_MEETING), "ten support staff: offered")
	var slot := sim.offers.slots.find(SchoolOffers.STAFF_MEETING)
	check_eq(sim.offers.price(SchoolOffers.STAFF_MEETING), 10000, "the farm's Staff Meeting price")
	var skills: Array[int] = []
	for p: Person in sim.staff:
		skills.append(p.skill)
	var bought: Array[int] = []
	sim.offers.bought.connect(func(id: int) -> void: bought.append(id))
	session.ledger.earn(10000, "test")
	var before := session.ledger.money
	check(sim.offers.buy(slot), "bought on the farm")
	check_eq(session.ledger.money, before - 10000, "ledger charged")
	check_eq(sim.offers.last_purchase[SchoolOffers.STAFF_MEETING], 1, "recorded today")
	check_eq(sim.offers.slots[slot], 0, "slot emptied")
	check_eq(bought, [SchoolOffers.STAFF_MEETING], "bought signal")
	for i in sim.staff.size():
		check_eq(sim.staff[i].skill, mini(skills[i] + 1, SchoolOffers.SKILL_CAP),
				"staff %d skill +1" % i)
	session.free()
	world.free()
