extends TestCase
## The school's comment lines (docs/comments.md): remarks, the 75% rule, the daily limit and the posting.
## Everything runs on a bare sim, no game data needed.


func _sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	sim.events.fire_chance_per_day = 0.0
	return sim


# `n` students, the first `with` of them having made a remark of `category` now.
func _school(sim: SchoolSim, n: int, with: int, category: int) -> void:
	for i in n:
		var s := Person.new()
		sim.students.append(s)
		if i < with:
			sim.banners.comments.remark(s, category)


func _teacher(skill: int, fun: int, strictness: int) -> Person:
	var t := Person.new()
	t.is_staff = true
	t.skill = skill
	t.fun = fun
	t.strictness = strictness
	return t


func test_more_than_three_quarters_posts() -> void:
	var sim := _sim()
	_school(sim, 8, 6, SchoolComments.GOOD_TEACHERS)
	check_eq(sim.banners.comments.check(), -1, "6 of 8 is exactly 75%, which is not enough")
	sim.banners.comments.remark(sim.students[6], SchoolComments.GOOD_TEACHERS)
	check_eq(sim.banners.comments.check(), SchoolComments.GOOD_TEACHERS, "7 of 8 is over 75%")
	sim.session.free()


func test_no_students_posts_nothing() -> void:
	var sim := _sim()
	check_eq(sim.banners.comments.check(), -1, "N = 0 posts nothing")
	sim.banners.advance(30.0)
	for key in SchoolComments.KEYS:
		check(not sim.banners.ticker.history.has(key), "and the timer's checks post no comment")
	sim.session.free()


func test_priority_and_once_per_day() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	_school(sim, 4, 4, SchoolComments.BORING_TEACHERS)
	for s: Person in sim.students:
		c.remark(s, SchoolComments.GOOD_TEACHERS)
		c.remark(s, SchoolComments.GYM)
	check_eq(c.check(), SchoolComments.GOOD_TEACHERS, "the lowest category wins")
	check_eq(c.check(), SchoolComments.BORING_TEACHERS, "it is used up for the day, the next one follows")
	check_eq(c.check(), SchoolComments.GYM, "then the next")
	check_eq(c.check(), -1, "and then nothing")
	c.new_day()
	check_eq(c.check(), SchoolComments.GOOD_TEACHERS, "a new day lets the first one come again")
	sim.session.free()


func test_remarks_count_for_100_seconds() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	_school(sim, 2, 2, SchoolComments.LUNCH)
	c.advance(100.0)
	check_eq(c.check(), SchoolComments.LUNCH, "a remark 100 s old still counts")
	c.new_day()
	c.advance(0.5)
	check_eq(c.check(), -1, "older than 100 s it does not")
	sim.session.free()


func test_check_posts_a_forced_banner_every_ten_seconds() -> void:
	var sim := _sim()
	_school(sim, 4, 4, SchoolComments.UNHEALTHY)
	sim.banners.ticker.show("something else")
	sim.banners.advance(9.0)
	check_eq(sim.banners.ticker.current, "something else", "no check before 10 s")
	sim.banners.advance(1.0)
	check_eq(sim.banners.ticker.current, SchoolComments.KEYS[SchoolComments.UNHEALTHY], "the comment replaced the banner")
	sim.banners.advance(10.0)
	check_eq(sim.banners.ticker.history.size(), 2, "the same comment doesn't come twice in a day")
	sim.session.free()


func test_teacher_ratings() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var s := Person.new()
	c.rate_staff(s, _teacher(4, 4, 6))
	check_eq(s.remarks.keys(), [SchoolComments.STUPID_TEACHERS, SchoolComments.BORING_TEACHERS,
			SchoolComments.STRICT_TEACHERS], "Skill and Fun under 5, Strictness over 5")
	var t := Person.new()
	c.rate_staff(t, _teacher(5, 5, 5))
	check_eq(t.remarks.keys(), [SchoolComments.GOOD_TEACHERS], "5, 5, 5 is all good")
	sim.session.free()


func test_students_rate_their_teacher_on_a_timer() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var s := Person.new()
	var t := _teacher(1, 9, 5)
	var seats: Array[Person] = [t]
	c.step_students([s], seats, true, 9.0)
	check(s.remarks.is_empty(), "nothing in the first 10 s")
	c.step_students([s], seats, true, 1.0)
	check(s.remarks.has(SchoolComments.STUPID_TEACHERS) and s.remarks.has(SchoolComments.GOOD_TEACHERS), "rated at 10 s")
	check_eq(s.staff_wait, SchoolComments.AFTER_WAIT, "and again 30 s later")
	var u := Person.new()
	c.step_students([u], seats, false, 20.0)
	check(u.remarks.is_empty(), "no teacher rated outside class")
	sim.session.free()


func test_low_athletics_and_happiness_ask_for_gym_and_fun() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var sad := Person.new()
	sad.athletics = 90.0
	sad.happiness = 10.0
	var weak := Person.new()
	weak.athletics = 10.0
	weak.happiness = 90.0
	var fine := Person.new()
	fine.athletics = 90.0
	fine.happiness = 90.0
	var seats: Array[Person] = [_teacher(9, 9, 1), _teacher(9, 9, 1), _teacher(9, 9, 1)]
	for _i in 100:
		c.step_students([sad, weak, fine], seats, true, 5.0)
	check(sad.remarks.has(SchoolComments.ENTERTAINMENT) and not sad.remarks.has(SchoolComments.GYM),
			"happiness under 30: entertainment")
	check(weak.remarks.has(SchoolComments.GYM) and not weak.remarks.has(SchoolComments.ENTERTAINMENT),
			"athletics under 30: gym")
	check(not fine.remarks.has(SchoolComments.GYM) and not fine.remarks.has(SchoolComments.ENTERTAINMENT),
			"fine students don't")
	sim.session.free()


func test_missing_buildings_make_remarks() -> void:
	var sim := _sim()
	var s := Person.new()
	s.hunger = 1.0
	s.bladder = 1.0
	s.illness = SchoolHealth.FLU
	sim.students.append(s)
	sim._send_on_errands()
	for category in [SchoolComments.LUNCH, SchoolComments.BATHROOMS, SchoolComments.UNHEALTHY]:
		check(s.remarks.has(category), "remark %d" % category)
	check_eq(sim.banners.ticker.current, SchoolBanners.NEED_NURSE, "and the sick student asks for a nurse's office")
	sim.session.free()


func test_students_remark_on_decorations_in_range() -> void:
	var sim := _sim()
	var deco := BuildingDef.new()
	deco.id = "Tree"
	deco.is_decoration = true
	deco.group = "decorative/trees"
	deco.decay = 0.0007
	deco.range_of_influence = 10.0
	var node := Node3D.new()
	sim.session._placed[5] = {"def": deco, "node": node, "built_at": 0.0, "rot": 0}
	sim.session.placed.emit(5)
	var near := Person.new()
	var far := Person.new()
	sim.students.append(near)
	sim.students.append(far)
	sim.banners.comments.outdoor_positions = func() -> Dictionary: return {near: Vector2(3, 4), far: Vector2(30, 40)}
	for _t in 300:
		sim.banners.advance(1.0)
	check(near.remarks.has(SchoolComments.DECORATIONS), "a student within the range admires it")
	check(far.remarks.is_empty(), "one out of range doesn't")
	node.free()
	sim.session.free()


func test_count_is_students_within_the_window() -> void:
	var sim := _sim()
	_school(sim, 5, 3, SchoolComments.LUNCH)
	check_eq(sim.banners.comments.count(SchoolComments.LUNCH), 3, "three made the remark")
	check_eq(sim.banners.comments.count(SchoolComments.GYM), 0, "nobody made another")
	sim.banners.comments.now += SchoolComments.WINDOW + 1.0
	check_eq(sim.banners.comments.count(SchoolComments.LUNCH), 0, "old remarks drop out after 100 s")
	sim.session.free()
