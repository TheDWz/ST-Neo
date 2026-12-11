extends TestCase
## Staff remarks (docs/staff_comments.md) from synthetic states on a bare sim, no game data needed.


func _sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	sim.events.fire_chance_per_day = 0.0
	return sim


func _member(role: String) -> Person:
	var p := Person.new()
	p.is_staff = true
	p.type = PersonType.new()
	p.type.type = role
	return p


func _students(n: int, obedience: float) -> Array[Person]:
	var out: Array[Person] = []
	for i in n:
		var s := Person.new()
		s.obedience = obedience
		out.append(s)
	return out


func _kinds(p: Person) -> Array:
	return p.history.map(func(e: Dictionary) -> String: return e["kind"])


# `n` recorded days, all with these values.
func _days(c: SchoolComments, n: int, maintenance: float, grounds: float, scores: float) -> void:
	c._days.clear()
	for i in n:
		c._days.append({"maintenance": maintenance, "grounds": grounds, "scores": [scores, scores, scores, scores]})


func test_teacher_kinds() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var t := _member("Teacher")
	c._teacher_remarks(t, false, _students(3, 10.0), 10)
	check_eq(_kinds(t), [SchoolComments.TEACH_ROWDY], "rowdy: mean obedience of the students <= 30")
	t.history.clear()
	c._teacher_remarks(t, false, _students(3, 31.0), 10)
	check_eq(_kinds(t), [], "obedience over 30 and seats free says nothing")
	c._teacher_remarks(t, false, _students(2, 80.0), 2)
	check_eq(_kinds(t), [SchoolComments.TEACH_TOO_BUSY], "every seat taken, the teacher counted: too busy")
	t.history.clear()
	c._teacher_remarks(t, false, _students(2, 5.0), 2)
	check_eq(_kinds(t), [SchoolComments.TEACH_ROWDY, SchoolComments.TEACH_TOO_BUSY], "a full unruly class says both")
	t.history.clear()
	c._teacher_remarks(t, false, _students(0, 0.0), 10)
	check_eq(_kinds(t), [SchoolComments.TEACH_NO_STUDENTS], "alone in the room: no students")
	t.history.clear()
	c._teacher_remarks(t, true, _students(3, 5.0), 2)
	check_eq(_kinds(t), [], "a teacher idling at break only tests for students")
	c._teacher_remarks(t, true, _students(0, 0.0), 2)
	check_eq(_kinds(t), [SchoolComments.TEACH_NO_STUDENTS], "idle in an empty room: no students")
	sim.session.free()


func test_no_room_is_no_work() -> void:
	var sim := _sim()
	var t := _member("Coach")
	sim.staff.append(t)
	sim.banners.comments.advance(31.0)
	check_eq(_kinds(t), [SchoolComments.TEACH_NO_WORK], "a coach with no gym has no work")
	sim.session.free()


func test_cooldown_30_then_60() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var t := _member("Teacher")
	sim.staff.append(t)
	c.advance(29.0)
	check_eq(t.history.size(), 0, "nothing in the first 30 s")
	c.advance(2.0)
	check_eq(t.history.size(), 1, "the first remark at 30 s")
	check_eq(t.remark_wait, 60.0, "the cooldown is 60 after a remark")
	c.advance(59.0)
	check_eq(t.history.size(), 1, "nothing for 60 s")
	c.advance(2.0)
	check_eq(t.history.size(), 2, "the next remark after 60 s")
	var wording: int = t.history[0]["wording"]
	check(wording >= 1 and wording <= 3, "wording is 1-3")
	check_eq(SchoolComments.entry_key(t.history[0]), "TeachNoWork%d" % wording, "key is kind + wording")
	sim.session.free()


func test_maintenance_and_landscaper_trend() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var m := _member("Maintainance")
	var l := _member("Landscaper")
	sim.staff.append_array([m, l])
	m.remark_wait = 0.0
	l.remark_wait = 0.0
	_days(c, 0, 0.0, 0.0, 0.0)
	c.advance(0.1)
	check_eq(_kinds(m), [SchoolComments.SERVICE_NO_WORK], "no history: the past is 0, things are better")
	check_eq(_kinds(l), [SchoolComments.SERVICE_NO_WORK], "same for the landscaper")
	_days(c, 5, 100.0, 100.0, 0.0)
	m.remark_wait = 0.0
	l.remark_wait = 0.0
	m.history.clear()
	l.history.clear()
	c.advance(0.1)
	check_eq(_kinds(m) + _kinds(l), [], "live equals the 4-day mean: nothing")
	_days(c, 5, 120.0, 120.0, 0.0)
	m.remark_wait = 0.0
	l.remark_wait = 0.0
	c.advance(0.1)
	check_eq(_kinds(m), [SchoolComments.SERVICE_TOO_BUSY], "worse than the 4-day mean: too busy")
	check_eq(_kinds(l), [SchoolComments.SERVICE_TOO_BUSY], "same for the landscaper")
	sim.session.free()


func test_janitor_lifetime_average() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var j := _member("Janitor")
	sim.staff.append(j)
	j.remark_wait = 0.0
	c.advance(0.1)
	check_eq(j.history.size(), 0, "no path tile to stand on: no check")
	sim.grounds._path_cond[Vector2i(0, 0)] = 1.0
	c.advance(0.1)
	check_eq(_kinds(j), [SchoolComments.SERVICE_NO_WORK], "average 1.0 >= 0.95")
	j.history.clear()
	j.path_sum = 0.0
	j.path_count = 0
	j.remark_wait = 0.0
	sim.grounds._path_cond[Vector2i(0, 0)] = 0.5
	c.advance(0.1)
	check_eq(_kinds(j), [SchoolComments.SERVICE_TOO_BUSY], "average 0.5 <= 0.70")
	j.history.clear()
	j.path_sum = 0.8 * 10
	j.path_count = 10
	j.remark_wait = 0.0
	sim.grounds._path_cond[Vector2i(0, 0)] = 0.8
	c.advance(0.1)
	check_eq(_kinds(j), [], "between the limits: nothing")
	sim.session.free()


func test_principal_trend() -> void:
	var sim := _sim()
	var c := sim.banners.comments
	var p := _member("Principal")
	sim.staff.append(p)
	p.remark_wait = 0.0
	_days(c, 5, 100.0, 100.0, 50.0)
	c.advance(0.1)
	check_eq(_kinds(p), [SchoolComments.PRINC_NICE], "flat stats read nice (0.25 against 0.2)")
	p.history.clear()
	p.remark_wait = 0.0
	c._days[-1]["scores"] = [0.0, 0.0, 0.0, 0.0]
	c.advance(0.1)
	check_eq(_kinds(p), [SchoolComments.PRINC_BAD], "a collapsed latest day reads bad")
	p.history.clear()
	p.remark_wait = 0.0
	_days(c, 5, 100.0, 100.0, 20.0)
	c.advance(0.1)
	check_eq(_kinds(p), [], "within +-5: nothing")
	sim.session.free()


func test_history_keeps_everything_and_clears_on_leaving() -> void:
	var sim := _sim()
	var t := _member("Teacher")
	sim.staff.append(t)
	for i in 8:
		sim.banners.comments.remark_staff(t, SchoolComments.TEACH_NO_STUDENTS)
	check_eq(t.history.size(), 8, "uncapped, repeats kept")
	sim.fire(t)
	check_eq(t.history.size(), 0, "cleared when fired")
	var s := _students(1, 50.0)[0]
	sim.students.append(s)
	s.history.append({"kind": "x", "wording": 1, "time": 0.0})
	sim.expel(s)
	check_eq(s.history.size(), 0, "cleared when a student leaves")
	sim.session.free()
