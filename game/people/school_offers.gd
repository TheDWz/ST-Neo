class_name SchoolOffers
extends RefCounted
## The five buyable school events, offered as coupons and bought on demand: event 1 "Staff Meeting",
## 2 "Teacher Conference", 3 "Pep Rally", 4 "Science Fair", 5 "School Dance".
## Coupons are checked at each day start and after every hire; SchoolSim owns this. Prices and effects
## are measured in the original (docs/plans/m55-interiors-events.md, "Oracle findings").

signal offered(event_id: int)
signal bought(event_id: int)

const STAFF_MEETING := 1
const TEACHER_CONFERENCE := 2
const PEP_RALLY := 3
const SCIENCE_FAIR := 4
const SCHOOL_DANCE := 5

## At least this many staff who are not Teachers or Coaches, the principal included.
const STAFF_MEETING_MIN_STAFF := 10
## At least this many Teachers and Coaches.
const TEACHER_CONFERENCE_MIN_TEACHERS := 10
## Days since the last Staff Meeting or Teacher Conference before another one is offered.
const EVENT_COOLDOWN_DAYS := 10
## Days since the last Pep Rally, Science Fair or School Dance before another is offered.
const STUDENT_EVENT_COOLDOWN_DAYS := 7
## The students' summed stat divided by the staff count must be below this.
## the original divides by staff, not students; measured: offered at sum/staff 9.5-21.5, not at 26.5-44
const STUDENT_EVENT_STAT_PER_STAFF := 25.0
## Points a Pep Rally, Science Fair or School Dance adds to each student's stat.
## measured medians +9.7 to +10.0 per student
const STUDENT_STAT_GAIN := 10.0
## Highest skill a Conference or Staff Meeting raises a staff member to.
const SKILL_CAP := 10
## The event's rate becomes int(rate x this) after each purchase of it.
## measured: $10,000 then $13,000 for the same head-count
const RATE_STEP := 1.3
## The original's behaviour (measured); its text says support staff only
const STAFF_MEETING_RAISES_EVERYONE := true

const _NEVER_BOUGHT := -99999

## Four coupons, each an event id, 0 when empty; a bought coupon leaves its slot empty.
var slots: Array[int] = [0, 0, 0, 0]
## Per-staff price of a Staff Meeting (1) and per-teacher price of a Teacher Conference (2), by id.
var rates: Array[int] = [0, 0, 0, 0, 0, 0]
## The day each event was last bought, by id; the cooldowns count from here.
var last_purchase: Array[int] = [_NEVER_BOUGHT, _NEVER_BOUGHT, _NEVER_BOUGHT, _NEVER_BOUGHT,
		_NEVER_BOUGHT, _NEVER_BOUGHT]

var _sim: SchoolSim


## Hooks into `sim`'s calendar and hiring.
func setup(sim: SchoolSim) -> void:
	_sim = sim
	rates[STAFF_MEETING] = sim.rules.event_cost_per_staff
	rates[TEACHER_CONFERENCE] = sim.rules.event_cost_per_teacher
	_sim.session.clock.day_ended.connect(_on_day_ended)
	_sim.hired.connect(_on_hired)


func to_dict() -> Dictionary:
	return {"slots": Array(slots), "rates": Array(rates), "last_purchase": Array(last_purchase)}


func from_dict(d: Dictionary) -> void:
	for pair: Array in [[slots, d["slots"]], [rates, d["rates"]], [last_purchase, d["last_purchase"]]]:
		(pair[0] as Array).clear()
		for v: Variant in pair[1]:
			(pair[0] as Array).append(int(v))


## What buying `event_id` costs now, in dollars. 0 for an unknown event.
func price(event_id: int) -> int:
	match event_id:
		STAFF_MEETING:
			return rates[STAFF_MEETING] * _support_count()
		TEACHER_CONFERENCE:
			return rates[TEACHER_CONFERENCE] * _teaching_count()
		PEP_RALLY, SCIENCE_FAIR, SCHOOL_DANCE:
			return _sim.rules.event_cost_per_student * _sim.students.size()
	return 0


## Buys the coupon in `slot`: false for an empty slot or too little money, and then nothing changes.
## Charges the price, applies the event at once, starts its cooldown and empties the slot.
func buy(slot: int) -> bool:
	if slot < 0 or slot >= slots.size():
		return false
	var event_id := slots[slot]
	if event_id == 0:
		return false
	var cost := price(event_id)
	if not _sim.session.ledger.spend(cost, "event"):
		return false
	_apply(event_id)
	last_purchase[event_id] = _sim.session.clock.day
	if event_id == STAFF_MEETING or event_id == TEACHER_CONFERENCE:
		rates[event_id] = int(rates[event_id] * RATE_STEP)
	slots[slot] = 0
	bought.emit(event_id)
	return true


# Day start: morning's offers.
func _on_day_ended(_day: int) -> void:
	_check()


# Any hire may bring an event within reach.
func _on_hired(_member: Person) -> void:
	_check()


# Offers every qualifying event that isn't already a coupon, in id order, into the first free slots.
# An unbought coupon stays until bought, and nothing is offered once all slots are full.
func _check() -> void:
	var day := _sim.session.clock.day
	for event_id: int in [STAFF_MEETING, TEACHER_CONFERENCE, PEP_RALLY, SCIENCE_FAIR, SCHOOL_DANCE]:
		if slots.has(event_id) or not _qualifies(event_id, day):
			continue
		var slot := slots.find(0)
		if slot < 0:
			return
		slots[slot] = event_id
		offered.emit(event_id)


func _qualifies(event_id: int, day: int) -> bool:
	match event_id:
		STAFF_MEETING:
			return _support_count() >= STAFF_MEETING_MIN_STAFF \
					and day - last_purchase[event_id] >= EVENT_COOLDOWN_DAYS
		TEACHER_CONFERENCE:
			return _teaching_count() >= TEACHER_CONFERENCE_MIN_TEACHERS \
					and day - last_purchase[event_id] >= EVENT_COOLDOWN_DAYS
		PEP_RALLY:
			return _stat_per_staff("happiness") < STUDENT_EVENT_STAT_PER_STAFF \
					and day - last_purchase[event_id] > STUDENT_EVENT_COOLDOWN_DAYS
		SCIENCE_FAIR:
			return _stat_per_staff("academics") < STUDENT_EVENT_STAT_PER_STAFF \
					and day - last_purchase[event_id] > STUDENT_EVENT_COOLDOWN_DAYS
		SCHOOL_DANCE:
			return _stat_per_staff("athletics") < STUDENT_EVENT_STAT_PER_STAFF \
					and day - last_purchase[event_id] > STUDENT_EVENT_COOLDOWN_DAYS
	return false


func _apply(event_id: int) -> void:
	match event_id:
		STAFF_MEETING:
			for p: Person in _sim.staff:
				if STAFF_MEETING_RAISES_EVERYONE or not _is_teaching(p):
					p.skill = mini(p.skill + 1, SKILL_CAP)
		TEACHER_CONFERENCE:
			for p: Person in _sim.staff:
				if _is_teaching(p):
					p.skill = mini(p.skill + 1, SKILL_CAP)
		PEP_RALLY:
			_cheer_students("happiness")
		SCIENCE_FAIR:
			_cheer_students("academics")
		SCHOOL_DANCE:
			_cheer_students("athletics")


func _cheer_students(stat: String) -> void:
	for s: Person in _sim.students:
		s.set(stat, minf(100.0, float(s.get(stat)) + STUDENT_STAT_GAIN))


# The students' summed stat divided by every staff member, the principal included; INF with no staff.
func _stat_per_staff(stat: String) -> float:
	# No students, no student events: the original's long run showed no offers on its empty-school days.
	if _sim.staff.is_empty() or _sim.students.is_empty():
		return INF
	var total := 0.0
	for s: Person in _sim.students:
		total += float(s.get(stat))
	return total / _sim.staff.size()


func _support_count() -> int:
	var n := 0
	for p: Person in _sim.staff:
		if not _is_teaching(p):
			n += 1
	return n


func _teaching_count() -> int:
	var n := 0
	for p: Person in _sim.staff:
		if _is_teaching(p):
			n += 1
	return n


func _is_teaching(p: Person) -> bool:
	return p.type != null and p.type.role in ["Teacher", "Coach"]
