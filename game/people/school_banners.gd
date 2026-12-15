class_name SchoolBanners
extends RefCounted
## When the school posts each banner (docs/banners.md, measured against the original), and the ticker that
## shows it. SchoolSim owns this and advances it with game time; the view only shows `ticker`.
## The keys below are the lookup keys of the import's banner text table (ui/banner_messages_text.json);
## the wording itself comes from there at run time.

## A line from POPUP_LINES went up on the ticker: play `sound` (a UiSounds name).
signal popup(sound: String)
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
## The alert lines and the sound their appearance plays (docs/audio.md 3.5, measured): `popup`, except "Fire!!",
## which sounds the fire alarm. Every other line is silent. (Whether "Unlocked New Building" pops up is unchecked.)
const POPUP_LINES := {
	NEED_DETENTION: "popup", FOOD_POISONING: "popup", DISASTERS["tornado"]: "popup",
	DISASTERS["earthquake"]: "popup", FIRE: "general/fire_alarm",
}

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
## The remarks behind the comment lines.
var comments := SchoolComments.new()
## The import's banner and building-name strings; null shows the keys themselves.
var texts: StringTable = null

var _sim: SchoolSim
var _classroom_wait := CLASSROOM_EVERY
var _staff_wait := STAFF_CHECK_EVERY
var _comment_wait := SchoolComments.CHECK_EVERY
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
	session.placed.connect(func(_id: int) -> void: _refresh_unlocks())
	session.removed.connect(_on_removed)
	sim.events.started.connect(func(kind: String) -> void: post(String(DISASTERS.get(kind, ""))))
	sim.events.fire_started.connect(func(_id: int) -> void: post(FIRE))
	sim.health.food_poisoning.connect(func(id: int) -> void: post(FOOD_POISONING, true, "", id))
	sim.offers.offered.connect(func(event_id: int) -> void: post(String(EVENT_OFFERS.get(event_id, ""))))
	sim.fired.connect(func(_member: Person) -> void: post(EMPLOYEE_FIRED))
	sim.left.connect(_on_student_left)
	sim.grounds.decoration_worn.connect(_on_decoration_worn)
	comments.setup(sim)


func to_dict() -> Dictionary:
	return {"ticker": ticker.to_dict(), "comments": comments.to_dict(), "classroom_wait": _classroom_wait,
			"staff_wait": _staff_wait, "comment_wait": _comment_wait, "full_wait": _full_wait,
			"full_capacity": _full_capacity, "broken": _broken.keys(), "unlocked": _unlocked.keys(),
			"rng": SaveGame.rng_to_dict(_rng)}


func from_dict(d: Dictionary) -> void:
	comments.from_dict(d["comments"])
	_classroom_wait = float(d["classroom_wait"])
	_staff_wait = float(d["staff_wait"])
	_comment_wait = float(d["comment_wait"])
	_full_wait = float(d["full_wait"])
	_full_capacity = int(d["full_capacity"])
	_broken.clear()
	for id: Variant in d["broken"]:
		_broken[int(id)] = true
	_unlocked.clear()
	for id: Variant in d["unlocked"]:
		_unlocked[String(id)] = true
	SaveGame.rng_from_dict(_rng, d["rng"])
	ticker.from_dict(d["ticker"])


## Every new game and load: the welcome, then the newspaper. Call once the level is up and `texts` is set.
func begin() -> void:
	_refresh_unlocks()  # what the school's preset buildings already unlock, before the welcome
	post(WELCOME)
	post(NEWSPAPER)


## The banner for `key` through the text table, forced unless `forced` is false. `suffix` is appended
## as is (the name in "Unlocked New Building: "); `at` is the building it points at (0: none). Returns
## whether it was shown.
func post(key: String, forced := true, suffix := "", at := 0) -> bool:
	if key.is_empty():
		return false
	var shown := ticker.show(_text(key) + suffix, forced, at)
	if shown and POPUP_LINES.has(key):
		popup.emit(POPUP_LINES[key])
	return shown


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
		var step := minf(left, minf(_classroom_wait, minf(_staff_wait, _comment_wait)))
		if _full_wait >= 0.0:
			step = minf(step, _full_wait)
		left -= step
		ticker.advance(step)
		comments.advance(step)
		_classroom_wait -= step
		_comment_wait -= step
		_staff_wait -= step
		if _classroom_wait <= 0.0:
			_classroom_wait += CLASSROOM_EVERY
			if not _has_building():
				post(BUILD_CLASSROOM, false)
		if _staff_wait <= 0.0:
			_staff_wait += STAFF_CHECK_EVERY
			_check_staff()
		if _comment_wait <= 0.0:
			_comment_wait += SchoolComments.CHECK_EVERY
			var category := comments.check()
			if category >= 0:
				post(SchoolComments.KEYS[category])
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
	# Staff fill rooms in order, so the first room past the staff count is the one without.
	var classes := _sim.classrooms()
	var teachers := _sim.teachers_of_classes().size()
	if teachers < classes.size() and _sim.students.size() > _sim.taught_seats() \
			and post(NEED_TEACHER, false, "", classes[teachers]):
		return
	var gyms := _sim.gyms()
	var coaches := _sim.coaches_of_gyms().size()
	if coaches < gyms.size() and post(NEED_COACH, false, "", gyms[coaches]):
		return
	var cooks := 0
	for p: Person in _sim.staff:
		if p.type != null and p.type.role == "Food":
			cooks += 1
	var food := _food_buildings()
	for s: Person in _sim.students:
		if s.goal_kind == "eat" and cooks < food.size():
			post(NEED_COOK, false, "", food[cooks])
			return


# Only food buildings with a kitchen (an interior) take a cook: soda and candy machines never do.
func _food_buildings() -> Array[int]:
	var out: Array[int] = []
	for id: int in _sim.session.placed_ids():
		var def := _sim.session.def_of(id)
		if def.group == "food" and not def.mesh_interior.is_empty():
			out.append(id)
	return out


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
	_refresh_unlocks()


func _on_student_left(student: Person) -> void:
	var reason := Person.leave_reason(student) if student.illness == 0 else ""
	if student.illness != 0 and student.illness != SchoolHealth.FOOD_POISONING and not _sim.health.has_nurse():
		reason = "Too sick"
	if not reason.is_empty():
		post(STUDENT_LEAVES % reason)


# Day change: the newspaper every third day from day 4, then the money messages and a failed
# detention trip.
func _on_day_ended(day: int) -> void:
	comments.new_day()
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


# A building type is announced when it unlocks; selling a prerequisite re-locks it silently, so it
# is announced again if it unlocks later.
func _refresh_unlocks() -> void:
	var session := _sim.session
	if session.catalog == null:
		return
	for def: BuildingDef in session.catalog.all():
		if not def.locked or def.lock_type.to_lower() != "prereq":
			continue
		var open := session.missing_prerequisites(def).is_empty()
		if open and not _unlocked.has(def.id):
			_unlocked[def.id] = true
			post(UNLOCKED, true, texts.lookup(def.friendly_name, def.id) if texts != null else def.id)
		elif not open:
			_unlocked.erase(def.id)
