class_name SchoolHealth
extends RefCounted
## Student illness: catching, curing and leaving sick, fitted from the original's saves. Day ends roll
## illness and break ends roll food poisoning; SchoolSim owns this and steps it with game time.
## Person.illness holds the original's save codes: 0 healthy, 1 injured, 2 flu, 3 lice, 4 food poisoning.

signal food_poisoning(building_id: int)

const INJURED := 1
const FLU := 2
const LICE := 3
const FOOD_POISONING := 4

## Lice: 2 onsets in ~530 healthy student-days with nobody infested; 5 in 111 with about 2 infested.
const LICE_BASE := 0.004
const LICE_SPREAD := 0.02
## Flu: 11 onsets in 201 healthy student-days with 4-5 sick; a lone case now and then from nowhere.
const FLU_BASE := 0.002
const FLU_SPREAD := 0.012
## Injuries: ~5% a day in a gym school, 3 of 10 students after an earthquake; shortcut: one base rate,
## the cause (gym, clutz) not separated.
const INJURY_BASE := 0.01
const INJURY_QUAKE := 0.3
## 6 cures in 26 sick student-days with a Small Nurses Office; 1 in ~290 without one.
const NURSE_CURE := 0.3
## Measured daily leaving among sick students, gym run without a nurse.
const LEAVE_SICK := {INJURED: 0.025, FLU: 0.05, LICE: 0.03}
## One outbreak in ~45 cafeteria-days, the cafe at 0.37-0.42; 14 of 27 students, all gone the next day.
const FOOD_POISONING_CHANCE := 0.02
const WORN_FACTOR := 3.0
## Bad days: 26 of 218 clean student-days (12%) lost a flat ~10 happiness (9.9-11.5) beyond the model,
## unrelated to traits, stats, needs or the teacher. shortcut: the original's cause is unknown.
const BAD_DAY_CHANCE := 0.12
const BAD_DAY_HAPPINESS := 10.2

## The rates above, one var each so tests can force or disable them (disable()).
var lice_base := LICE_BASE
var lice_spread := LICE_SPREAD
var flu_base := FLU_BASE
var flu_spread := FLU_SPREAD
var injury_base := INJURY_BASE
var injury_quake := INJURY_QUAKE
var nurse_cure := NURSE_CURE
var leave_sick: Dictionary = LEAVE_SICK.duplicate()
var food_poisoning_chance := FOOD_POISONING_CHANCE
var bad_day_chance := BAD_DAY_CHANCE

var _sim: SchoolSim
# An earthquake ran today: this day's injuries carry the quake extra.
var _quake := false
var _poison_rolled: Dictionary = {}  # food building id -> the day its outbreak was last rolled


## Hooks into `sim`'s calendar and disasters.
func setup(sim: SchoolSim) -> void:
	_sim = sim
	_sim.session.clock.day_ended.connect(_on_day_ended)
	_sim.events.started.connect(_on_event_started)


func to_dict() -> Dictionary:
	var rolled := {}
	for id: int in _poison_rolled:
		rolled[str(id)] = _poison_rolled[id]
	return {"quake": _quake, "poison_rolled": rolled}


func from_dict(d: Dictionary) -> void:
	_quake = bool(d["quake"])
	_poison_rolled.clear()
	for key: String in d["poison_rolled"]:
		_poison_rolled[int(key)] = int(d["poison_rolled"][key])


## Switches every rate off, so a test about something else keeps its students as they are.
func disable() -> void:
	lice_base = 0.0
	lice_spread = 0.0
	flu_base = 0.0
	flu_spread = 0.0
	injury_base = 0.0
	injury_quake = 0.0
	nurse_cure = 0.0
	leave_sick.clear()
	food_poisoning_chance = 0.0
	bad_day_chance = 0.0


## Break end: each food building with an interior that students ate at may poison its eaters, once a day.
func after_meals() -> void:
	var day := _sim.session.clock.day
	for id: int in _sim.session.placed_ids():
		var def := _sim.session.def_of(id)
		if def.group != "food" or def.mesh_interior.is_empty():
			continue
		var eaters: Array[Person] = []
		for s: Person in _sim.students:
			if s.goal_kind == "eat" and s.goal_building == id:
				eaters.append(s)
		if eaters.is_empty() or int(_poison_rolled.get(id, -1)) == day:
			continue
		_poison_rolled[id] = day
		if _sim.rng.randf() >= food_poisoning_chance * (WORN_FACTOR if _sim.condition(id) < 0.5 else 1.0):
			continue
		for s in eaters:
			s.illness = FOOD_POISONING
		food_poisoning.emit(id)


# Day end: the last break's food poisoning takes its victims out, then every healthy student may catch
# one illness (injury, flu, lice in that order), then each sick one is cured by a nurse or leaves.
func _on_day_ended(_day: int) -> void:
	var quake := _quake
	_quake = false
	for s: Person in _sim.students:
		if _sim.rng.randf() < bad_day_chance:
			s.happiness = maxf(0.0, s.happiness - BAD_DAY_HAPPINESS)
	for s: Person in _sim.students.duplicate():
		if s.illness == FOOD_POISONING:
			_sim.expel(s)
	var lice := _sick(LICE)
	var flu := _sick(FLU)
	var nurse := _nurse()
	for s: Person in _sim.students.duplicate():
		if s.illness == 0:
			_catch(s, quake, lice, flu)
		elif nurse and _sim.rng.randf() < nurse_cure:
			s.illness = 0
		elif _sim.rng.randf() < float(leave_sick.get(s.illness, 0.0)):
			_sim.expel(s)


func _on_event_started(kind: String) -> void:
	if kind == "earthquake":
		_quake = true


# One healthy student's rolls: base chances scaled by HealthScalar, the spread terms by
# HealthSpreadScalar, and at most one illness a day.
func _catch(s: Person, quake: bool, lice: int, flu: int) -> void:
	var r := _sim.rules
	var injury := injury_base * r.health_scalar + (injury_quake if quake else 0.0)
	if _sim.rng.randf() < injury:
		s.illness = INJURED
	elif _sim.rng.randf() < flu_base * r.health_scalar + flu_spread * flu * r.health_spread_scalar:
		s.illness = FLU
	elif _sim.rng.randf() < lice_base * r.health_scalar + lice_spread * lice * r.health_spread_scalar:
		s.illness = LICE


func _sick(kind: int) -> int:
	var n := 0
	for s: Person in _sim.students:
		if s.illness == kind:
			n += 1
	return n


# True with a working nurse's office placed.
func can_treat(student: Person) -> bool:
	return student != null and _sim.students.has(student) and student.illness > 0 and _nurse()


# shortcut: takes effect at once; in the original the student walks to the building first. Add the walk
# with the errands.
func treat(student: Person) -> void:
	if can_treat(student):
		student.illness = 0
	elif student != null and _sim.students.has(student) and student.illness > 0:
		_sim.banners.post(SchoolBanners.NEED_NURSE, false)


## True while food poisoning's victims are still at school (they leave at the day end).
func outbreak() -> bool:
	return _sim.students.any(func(s: Person) -> bool: return s.illness == FOOD_POISONING)


## True with a working nurse's office placed.
func has_nurse() -> bool:
	return _nurse()


func _nurse() -> bool:
	for id: int in _sim.session.placed_ids():
		var def := _sim.session.def_of(id)
		if def.unique_name.begins_with("NursesOffice") and _sim.condition(id) > Ledger.WORN_OUT:
			return true
	return false
