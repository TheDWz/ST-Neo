class_name SchoolBanners
extends RefCounted
## When the school posts each banner (docs/banners.md, measured against the original), and the ticker that
## shows it. SchoolSim owns this and advances it with game time; the view only shows `ticker`.
## The keys below are the lookup keys of the import's banner text table (ui/banner_messages_text.json);
## the wording itself comes from there at run time.

const WELCOME := "Welcome to School Tycoon . . . you rule the school!"
const NEWSPAPER := "A new newspaper has been released."
const BUILD_CLASSROOM := "Build a classroom to attract students."
const NEED_TEACHER := "A new teacher is required."
const NEED_COACH := "A new coach is required."
const NEED_COOK := "A new cook is required."
const NEED_NURSE := "A nurses office needs to be built."
const NEED_DETENTION := "A detention center needs to be built."
const CANNOT_HIRE := "Cannot hire staff without its corresponding building."
const NEED_MAINTENANCE := "You need to hire maintenance to fix your buildings."
const NEED_JANITOR := "You need to hire a janitor to fix your decorations."
const NEED_LANDSCAPER := "You need to hire a landscaper to fix your decorations."
const SCHOOL_FULL := "The school is full, build more classrooms."
const UNLOCKED := "Unlocked New Building: "
const BANKRUPT := "You have gone bankrupt!!"
const MILLIONAIRE := "You're a millionaire!!"
const FIRE := "Fire!!"
const FOOD_POISONING := "Food poisoning in the cafeteria!"
const EMPLOYEE_FIRED := "Employee leaves school:  Fired."
const STUDENT_LEAVES := "Student leaves school:  %s."
const DISASTERS := {"tornado": "TORNADO!!!", "earthquake": "EARTHQUAKE!!!", "hurricane": "HURRICANE!!!"}
const EVENT_OFFERS := {
	SchoolOffers.STAFF_MEETING: "Staff Meeting Available.",
	SchoolOffers.TEACHER_CONFERENCE: "Teacher's Conference Available.",
	SchoolOffers.PEP_RALLY: "Pep Rally Available.",
	SchoolOffers.SCIENCE_FAIR: "Science Fair Available.",
	SchoolOffers.SCHOOL_DANCE: "School Dance Available.",
}

const CLASSROOM_EVERY := 10.0
## Students check for missing staff on a 12 s cycle.
const STAFF_CHECK_EVERY := 12.0
const FULL_DELAY := 10.0
const MILLIONAIRE_MONEY := 1000000
## A building counts as broken at its 0.33 condition floor, give or take float error.
const _BROKEN_AT := Ledger.WORN_OUT + 1e-6

var ticker := BannerTicker.new()
## The import's banner and building-name strings; null shows the keys themselves.
var texts: StringTable = null

var _sim: SchoolSim
var _classroom_wait := CLASSROOM_EVERY
var _staff_wait := STAFF_CHECK_EVERY
var _full_wait := -1.0  # game seconds until "school full" is attempted, -1 when none is due
var _full_capacity := -1  # the capacity that last filled the school
var _broken: Dictionary = {}  # building id -> true while its maintenance message is used up
var _unlocked: Dictionary = {}  # building def id -> true once announced
# Rolls whether a student without a detention center would have been sent, apart from the sim's own dice.
var _rng := RandomNumberGenerator.new()


func setup(sim: SchoolSim) -> void:
	_sim = sim
	_rng.seed = 1
	var session := sim.session
	session.clock.day_ended.connect(_on_day_ended)
	session.placed.connect(_on_placed)
	session.removed.connect(_on_removed)
	sim.events.started.connect(func(kind: String) -> void: post(String(DISASTERS.get(kind, ""))))
	sim.events.fire_started.connect(func(_id: int) -> void: post(FIRE))
	sim.health.food_poisoning.connect(func(_id: int) -> void: post(FOOD_POISONING))
	sim.offers.offered.connect(func(event_id: int) -> void: post(String(EVENT_OFFERS.get(event_id, ""))))
	sim.fired.connect(func(_member: Person) -> void: post(EMPLOYEE_FIRED))
	sim.left.connect(_on_student_left)
	sim.grounds.decoration_worn.connect(_on_decoration_worn)
	sim.grounds.advice_triggered.connect(comment)


## Every new game and load: the welcome, then the newspaper. Call once the level is up and `texts` is set.
func begin() -> void:
	post(WELCOME)
	post(NEWSPAPER)


## The banner for `key` through the text table, forced unless `forced` is false. `suffix` is appended
## as is (the name in "Unlocked New Building: "). Returns whether it was shown.
func post(key: String, forced := true, suffix := "") -> bool:
	if key.is_empty():
		return false
	return ticker.show(_text(key) + suffix, forced)


## Hook for the comment lines ("You have good teachers.", ...): forced, about every 10 game-seconds in
## the original. How a comment is chosen isn't known yet, so nothing calls this on a schedule; only the
## older grounds advice does, with its own wording.
func comment(text: String) -> bool:
	return ticker.show(text, true)


## The daily intake finished with `count` students against `capacity` seats: a full school that hasn't
## said so at this capacity says so 10 game-seconds later.
func intake_done(count: int, capacity: int) -> void:
	if capacity > 0 and count >= capacity and capacity != _full_capacity:
		_full_capacity = capacity
		_full_wait = FULL_DELAY


## Advances by `dt` game seconds. Triggers fire at their exact moment inside the step, so a banner still
## up at that moment drops them however long the step is.
func advance(dt: float) -> void:
	var left := dt
	while left > 0.0:
		var step := minf(left, minf(_classroom_wait, _staff_wait))
		if _full_wait >= 0.0:
			step = minf(step, _full_wait)
		left -= step
		ticker.advance(step)
		_classroom_wait -= step
		_staff_wait -= step
		if _classroom_wait <= 0.0:
			_classroom_wait += CLASSROOM_EVERY
			if not _has_building():
				post(BUILD_CLASSROOM, false)
		if _staff_wait <= 0.0:
			_staff_wait += STAFF_CHECK_EVERY
			_check_staff()
		if _full_wait >= 0.0:
			_full_wait -= step
			if _full_wait <= 0.0:
				_full_wait = -1.0
				post(SCHOOL_FULL, false)
	_check_broken()


func _text(key: String) -> String:
	return texts.lookup(key) if texts != null else key


func _has_building() -> bool:
	for id: int in _sim.session.placed_ids():
		if not _sim.session.def_of(id).is_decoration:
			return true
	return false


# Students sit in rooms whose staff place is empty: attempt the matching message for the first such one.
func _check_staff() -> void:
	if _sim.students.is_empty():
		return
	if _sim.teachers_of_classes().size() < _sim.classrooms().size() \
			and _sim.students.size() > _taught_seats() and post(NEED_TEACHER, false):
		return
	if _sim.coaches_of_gyms().size() < _sim.gyms().size() and post(NEED_COACH, false):
		return
	var cooks := 0
	for p: Person in _sim.staff:
		if p.type != null and p.type.type == "Food":
			cooks += 1
	for s: Person in _sim.students:
		if s.goal_kind == "eat" and cooks < _food_buildings():
			post(NEED_COOK, false)
			return


# Seats in the classrooms that have a teacher.
func _taught_seats() -> int:
	var n := 0
	var rooms := _sim.classrooms()
	for i in _sim.teachers_of_classes().size():
		n += _sim.seats(_sim.session.def_of(rooms[i]))
	return n


func _food_buildings() -> int:
	var n := 0
	for id: int in _sim.session.placed_ids():
		if _sim.session.def_of(id).group == "food":
			n += 1
	return n


# A building breaks at its 0.33 condition; the message is attempted once per break.
func _check_broken() -> void:
	for id: int in _sim.session.placed_ids():
		if _sim.session.def_of(id).is_decoration:
			continue
		var broken := _sim.condition(id) <= _BROKEN_AT
		if broken and not _broken.has(id):
			_broken[id] = true
			post(NEED_MAINTENANCE, false)
		elif not broken:
			_broken.erase(id)


func _on_decoration_worn(id: int) -> void:
	post(NEED_LANDSCAPER if GroundsKeeping.is_plant(_sim.session.def_of(id)) else NEED_JANITOR, false)


func _on_removed(id: int, _refund: int) -> void:
	_broken.erase(id)


func _on_student_left(student: Person) -> void:
	var reason := Person.leave_reason(student) if student.illness == 0 else ""
	if student.illness != 0 and student.illness != SchoolHealth.FOOD_POISONING and not _sim.health.has_nurse():
		reason = "Too sick"
	if not reason.is_empty():
		post(STUDENT_LEAVES % reason)


# Day change: the newspaper every third day from day 4, then the money messages and a failed
# detention trip.
func _on_day_ended(day: int) -> void:
	if day > 1 and day % 3 == 1:
		post(NEWSPAPER)
	var money := _sim.session.ledger.money
	if money < 0:
		post(BANKRUPT, false)
	elif money >= MILLIONAIRE_MONEY:
		post(MILLIONAIRE)
	if not _sim.has_detention():
		for s: Person in _sim.students:
			if _rng.randf() < _sim.detention_rate * (1.0 - s.obedience / 100.0):
				post(NEED_DETENTION, false)
				break


# A building type is announced once, the moment every building its LockValue names is standing.
func _on_placed(_id: int) -> void:
	var catalog := _sim.session.catalog
	if catalog == null:
		return
	var built := {}
	for id: int in _sim.session.placed_ids():
		built[_sim.session.def_of(id).unique_name.to_lower()] = true
	for def: BuildingDef in catalog.all():
		if _unlocked.has(def.id) or not def.locked or def.lock_type.to_lower() != "prereq" \
				or def.lock_values.is_empty():
			continue
		var met := true
		for key in def.lock_values:
			met = met and built.has(key.to_lower())
		if met:
			_unlocked[def.id] = true
			post(UNLOCKED, true, texts.lookup(def.friendly_name, def.id) if texts != null else def.id)
