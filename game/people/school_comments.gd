class_name SchoolComments
extends RefCounted
## The school's comment lines (docs/comments.md, measured against the original): students make remarks,
## and every 10 game-seconds the school posts the first category that more than 75% of them made in the
## last 100 s, once per category per day. SchoolBanners owns this, times the check and posts the result.
## The remark categories are the order of the 14 comments in the import's general comments table.

## The comment texts, which are also their lookup keys in ui/general_comments_text.json.
const KEYS: PackedStringArray = [
	"Your decorations look cool.", "Your classrooms are nice.", "Your lawns are well maintained.",
	"Your school needs maintenance.", "Your school needs a landscaper.", "You have good teachers.",
	"You have boring teachers.", "You have stupid teachers.", "Your teachers are too strict.",
	"There is not enough entertainment.", "There are not enough gym classes.",
	"There are not enough places to get lunch.", "There are not enough bathrooms.",
	"Your students are unhealthy.",
]
const DECORATIONS := 0
const LAWNS := 2
const MAINTENANCE := 3
const LANDSCAPER := 4
const GOOD_TEACHERS := 5
const BORING_TEACHERS := 6
const STUPID_TEACHERS := 7
const STRICT_TEACHERS := 8
const ENTERTAINMENT := 9
const GYM := 10
const LUNCH := 11
const BATHROOMS := 12
const UNHEALTHY := 13

const CHECK_EVERY := 10.0
## A remark counts towards a comment for this many game-seconds (the day's length).
const WINDOW := 100.0
## More than this share of the students must have made the remark.
const SHARE := 0.75
## Per student: a teacher rating comes 10 s into the cycle and then every 30 s.
const FIRST_WAIT := 10.0
const AFTER_WAIT := 30.0
## A rating that finds no building to use is retried this late into the cycle (the original looks for 2 s).
const CYCLE_END := -2.0
## Skill and Fun under this are stupid and boring; Strictness over it is too strict (staff.ini, 1-10).
const STAFF_LIMIT := 5
## Stats (0-100) under this make a student ask for gym classes or entertainment.
const STAT_LIMIT := 30.0
## A decoration is looked at every 2-3 s; each student near it is affected with this chance.
const DECORATION_EVERY := 2.0
const DECORATION_CHANCE := 0.1
const GOOD_CONDITION := 0.66
const BAD_CONDITION := 0.33

## Staff remarks (docs/staff_comments.md). The kind is the original's text id; the wording 1-3 is appended to it.
const TEACH_ROWDY := "TeachRowdyStudents"
const TEACH_TOO_BUSY := "TeachTooBusy"
const TEACH_NO_STUDENTS := "TeachNoStudents"
const TEACH_NO_WORK := "TeachNoWork"
const SERVICE_NO_WORK := "ServiceNoWork"
const SERVICE_TOO_BUSY := "ServiceTooBusy"
const PRINC_NICE := "PrincNiceSchool"
const PRINC_BAD := "PrincBadSchool"
## Game seconds a person waits after being created, and after each remark.
const STAFF_FIRST_WAIT := 30.0
const STAFF_REMARK_WAIT := 60.0
## Students whose mean obedience is at most this are rowdy.
const ROWDY_OBEDIENCE := 30.0
## Maintenance and grounds: the live value against the mean of the last 4 days (0..1).
const TREND_LIMIT := 0.05
## A janitor's lifetime path average: at least this says NoWork, at most the second says TooBusy.
const JANITOR_TIDY := 0.95
const JANITOR_MESSY := 0.70
## The principal's score trend (scores are 0-100 sums).
const PRINCIPAL_LIMIT := 5.0

## Returns Person -> Vector2 (world x, z) of the students out on the lot, not inside a building. The world
## view sets it; without it nobody is near a decoration.
var outdoor_positions := Callable()
## Game-seconds since the school started; the remarks' time stamps.
var now := 0.0

var _sim: SchoolSim
var _posted_today: Dictionary = {}  # category -> true
var _decoration_wait := DECORATION_EVERY
var _rng := RandomNumberGenerator.new()
# One entry per day change: maintenance and grounds as 0-100, then the report card's four stats (0-100).
var _days: Array[Dictionary] = []


func setup(sim: SchoolSim) -> void:
	_sim = sim
	_rng.seed = 1


func to_dict() -> Dictionary:
	return {"now": now, "posted_today": _posted_today.keys(), "decoration_wait": _decoration_wait,
			"rng": SaveGame.rng_to_dict(_rng), "days": _days.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	now = float(d["now"])
	_posted_today.clear()
	for category: Variant in d["posted_today"]:
		_posted_today[int(category)] = true
	_decoration_wait = float(d["decoration_wait"])
	SaveGame.rng_from_dict(_rng, d["rng"])
	_days.clear()
	for day: Dictionary in d["days"]:
		var scores: Array = []
		for v: Variant in day["scores"]:
			scores.append(float(v))
		_days.append({"maintenance": float(day["maintenance"]), "grounds": float(day["grounds"]), "scores": scores})


## Day change: every comment may be posted again.
func new_day() -> void:
	_posted_today.clear()
	var card := _sim.report_card()
	_days.append({"maintenance": 100.0 * _maintenance(), "grounds": 100.0 * _grounds(),
			"scores": [float(card["academics"]), float(card["athletics"]), float(card["happiness"]), float(card["obedience"])]})


## Student `s` makes a remark of `category` now. A student counts once per category, so only the latest time is kept.
func remark(s: Person, category: int) -> void:
	s.remarks[category] = now


## Advances game time by `dt` and the decoration pass with it.
func advance(dt: float) -> void:
	now += dt
	_step_staff(dt)
	_decoration_wait -= dt
	if _decoration_wait <= 0.0:
		_decoration_wait = DECORATION_EVERY + _rng.randf()
		_decorations()


## The category of student `s`'s latest remark within the window, or -1.
func latest_remark(s: Person) -> int:
	var best := -1
	for category: int in s.remarks:
		if now - float(s.remarks[category]) <= WINDOW and (best < 0 or s.remarks[category] > s.remarks[best]):
			best = category
	return best


## How many students made a remark of `category` within the window.
func count(category: int) -> int:
	var n := 0
	for s: Person in _sim.students:
		if s.remarks.has(category) and now - float(s.remarks[category]) <= WINDOW:
			n += 1
	return n


## The category of the comment the school posts now, or -1. Marks it posted today.
func check() -> int:
	var n := _sim.students.size()
	if n == 0:
		return -1
	for category in KEYS.size():
		if _posted_today.has(category):
			continue
		if float(count(category)) / n > SHARE:
			_posted_today[category] = true
			return category
	return -1


## One step of every student's remark timers. `teacher_of[i]` is the staff member of student i's seat
## (none past the last taught seat); students using a building are those in a taught seat during class
## and those on a break errand.
func step_students(students: Array[Person], teacher_of: Array[Person], in_class: bool, dt: float) -> void:
	for i in students.size():
		var s := students[i]
		var teacher: Person = teacher_of[i] if in_class and i < teacher_of.size() else null
		var using := teacher != null or s.goal_building != 0
		s.staff_wait -= dt
		if s.staff_wait <= 0.0:
			if teacher != null:
				rate_staff(s, teacher)
				s.staff_wait = AFTER_WAIT
			elif s.staff_wait <= CYCLE_END:
				s.staff_wait = FIRST_WAIT
		s.need_wait -= dt
		if s.need_wait <= 0.0:
			if using and _complain(s):
				s.need_wait = AFTER_WAIT
			elif s.need_wait <= CYCLE_END:
				s.need_wait = FIRST_WAIT


## Student `s` rates `teacher`'s three stats: each one gives a good remark or the matching bad one.
func rate_staff(s: Person, teacher: Person) -> void:
	remark(s, STUPID_TEACHERS if teacher.skill < STAFF_LIMIT else GOOD_TEACHERS)
	remark(s, BORING_TEACHERS if teacher.fun < STAFF_LIMIT else GOOD_TEACHERS)
	remark(s, STRICT_TEACHERS if teacher.strictness > STAFF_LIMIT else GOOD_TEACHERS)


# Up to two random picks of gym or entertainment; the first whose stat is low makes the remark.
func _complain(s: Person) -> bool:
	for _i in 2:
		if _rng.randi() % 2 == 0:
			if s.athletics < STAT_LIMIT:
				remark(s, GYM)
				return true
		elif s.happiness < STAT_LIMIT:
			remark(s, ENTERTAINMENT)
			return true
	return false


# Decorations with a range affect the students near them outdoors: a decoration in good condition
# (or one that never wears) draws praise, a badly worn one a complaint. Their happiness effect isn't modelled.
# TODO: the lawns (2) and landscaper (4) remarks follow the condition of the ground under a walking
# student; the original's ground groups (which terrain is grass, which is path) are not mapped yet.
func _decorations() -> void:
	if not outdoor_positions.is_valid() or _sim.students.is_empty():
		return
	var at: Dictionary = outdoor_positions.call()
	if at.is_empty():
		return
	for id: int in _sim.grounds.decoration_ids():
		var def := _sim.session.def_of(id)
		var node := _sim.session.node_of(id)
		if def == null or node == null or def.range_of_influence <= 0.0:
			continue
		var centre := Vector2(node.position.x, node.position.z)
		var condition := _sim.grounds.decoration_condition(id)
		var wears := GroundsKeeping.wears(def)
		for s: Person in at:
			if centre.distance_to(at[s]) > def.range_of_influence or _rng.randf() >= DECORATION_CHANCE:
				continue
			if condition > GOOD_CONDITION or wears:
				remark(s, DECORATIONS)
			elif condition < BAD_CONDITION:
				remark(s, MAINTENANCE)


# --- Staff remarks (docs/staff_comments.md) ---

## Appends a remark of `kind` to `p`'s history with a random wording, and restarts their cooldown.
## The wording roll uses this class's own seeded generator so it doesn't shift the sim's dice.
func remark_staff(p: Person, kind: String) -> void:
	p.history.append({"kind": kind, "wording": _rng.randi() % 3 + 1, "time": now})
	p.remark_wait = STAFF_REMARK_WAIT


## The string-table key of a history entry, e.g. "TeachNoStudents2".
static func entry_key(entry: Dictionary) -> String:
	return "%s%d" % [entry["kind"], entry["wording"]]


func _step_staff(dt: float) -> void:
	for p in _sim.staff:
		if p.type == null:
			continue
		p.remark_wait -= dt
		match p.type.role:
			"Teacher", "Coach", "Food", "Nurse":
				if p.remark_wait <= 0.0:
					_teacher_check(p)
			"Maintainance":
				if p.remark_wait <= 0.0:
					_trend_check(p, _maintenance() - _past(_series("maintenance"), 5) / 100.0)
			"Landscaper":
				if p.remark_wait <= 0.0:
					_trend_check(p, _grounds() - _past(_series("grounds"), 5) / 100.0)
			"Janitor":
				if _sample_path(p) and p.remark_wait <= 0.0:
					var average := p.path_sum / p.path_count
					if average >= JANITOR_TIDY:
						remark_staff(p, SERVICE_NO_WORK)
					elif average <= JANITOR_MESSY:
						remark_staff(p, SERVICE_TOO_BUSY)
			"Principal":
				if p.remark_wait <= 0.0:
					_principal_check(p)


# The sim has no walking staff, so the action point is inferred from the class/break phase: a teacher teaches in
# class and idles at break, a coach trains in class and has no point at break (nothing said), cooks and nurses
# stay at their post. No classroom, gym, food building or nurse's office means no point at all (NoWork).
func _teacher_check(p: Person) -> void:
	var room := _room_of(p)
	if room == 0:
		remark_staff(p, TEACH_NO_WORK)
		return
	var teaching := _sim.session.clock.phase() == "class"
	var role := p.type.role
	if role == "Coach" and not teaching:
		return
	_teacher_remarks(p, role == "Teacher" and not teaching, _sim.students_in(room), _seats_of(role, room))


# The tests at a room with `students` in it and `seats` places; `idle` (a teacher at break) runs NoStudents only.
func _teacher_remarks(p: Person, idle: bool, students: Array[Person], seats: int) -> void:
	var present := students.size() + 1  # the staff member counts
	var full := false
	if not idle:
		if present > 1:
			var total := 0.0
			for s in students:
				total += s.obedience
			if total / (present - 1) <= ROWDY_OBEDIENCE:
				remark_staff(p, TEACH_ROWDY)
		if seats > 0 and present >= seats + 1:
			remark_staff(p, TEACH_TOO_BUSY)
			full = true
	if not full and present <= 1:
		remark_staff(p, TEACH_NO_STUDENTS)


# The building a Teacher/Coach/Food/Nurse works in: the n-th working room of their kind, as the sim assigns teachers.
func _room_of(p: Person) -> int:
	match p.type.role:
		"Teacher", "Coach":
			return _sim.classroom_of(p)
		"Food":
			return _nth_building(p, "food", "")
		"Nurse":
			return _nth_building(p, "", "NursesOffice")
	return 0


func _nth_building(p: Person, group: String, prefix: String) -> int:
	var rooms: Array[int] = []
	for id: int in _sim.session.placed_ids():
		var def := _sim.session.def_of(id)
		# A cook works in a kitchen (a food building with an interior), never at a vending machine.
		if (def.group == group and (group != "food" or not def.mesh_interior.is_empty()) if prefix.is_empty() \
				else def.unique_name.begins_with(prefix)) and _sim.condition(id) > Ledger.WORN_OUT:
			rooms.append(id)
	var same: Array[Person] = []
	for m in _sim.staff:
		if m.type != null and m.type.role == p.type.role:
			same.append(m)
	var i := same.find(p)
	return rooms[i] if i >= 0 and i < rooms.size() else 0


func _seats_of(role: String, room: int) -> int:
	var def := _sim.session.def_of(room)
	match role:
		"Food":
			return _sim.points_of_kind(def, ActionPointDef.Kind.EAT)
		"Nurse":
			return _sim.points_of_kind(def, ActionPointDef.Kind.HEAL)
	return _sim.seats(def)


func _trend_check(p: Person, trend: float) -> void:
	if trend > TREND_LIMIT:
		remark_staff(p, SERVICE_NO_WORK)
	elif trend < -TREND_LIMIT:
		remark_staff(p, SERVICE_TOO_BUSY)


# Samples the tile condition under the janitor into his lifetime average; false when there is none.
# shortcut: the sim doesn't know where staff stand (only Crowd does), so a sweeping janitor samples the tile he is
# sweeping and an idle one the mean of all path tiles; the original samples the tile under his feet.
func _sample_path(p: Person) -> bool:
	var job := _sim.grounds.job_of(p)
	var condition := _sim.grounds.mean_path_condition()
	if job.get("kind", "") == "sweep":
		condition = _sim.grounds.path_condition(job["cell"])
	elif _sim.grounds.path_conditions().is_empty():
		return false
	p.path_sum += condition
	p.path_count += 1
	return true


# The principal compares the latest day's score with the days before it. The latest weighs 0.25 and the past 0.2
# (the original's quirk, kept): flat stats read as "nice" and the maintenance term (0-1) is all but ignored.
func _principal_check(p: Person) -> void:
	if _days.is_empty():
		return
	var past: Array = []
	for day in _days.slice(0, _days.size() - 1):
		past.append(0.2 * _day_total(day))
	var trend := 0.25 * _day_total(_days[-1]) - _past(past, 4)
	if trend > PRINCIPAL_LIMIT:
		remark_staff(p, PRINC_NICE)
	elif trend < -PRINCIPAL_LIMIT:
		remark_staff(p, PRINC_BAD)


static func _day_total(day: Dictionary) -> float:
	var total: float = day["maintenance"] / 100.0
	for v: float in day["scores"]:
		total += v
	return total


func _series(key: String) -> Array:
	var out: Array = []
	for day in _days:
		out.append(day[key])
	return out


# The "last 4 days" mean as the original computes it: with fewer than `full` values it adds up all of them but
# divides by one fewer (so a one-value past is 0 and a short past reads too high).
# shortcut: kept as measured; a plain mean would be saner, but TooBusy in the first days is the original's.
static func _past(values: Array, full: int) -> float:
	if values.size() >= full:
		var total := 0.0
		for v: float in values.slice(-4):
			total += v
		return total / 4.0
	if values.size() <= 1:
		return 0.0
	var total := 0.0
	for v: float in values:
		total += v
	return total / (values.size() - 1)


# Square root of the mean condition of the buildings (0..1); 1 with none.
func _maintenance() -> float:
	var total := 0.0
	var n := 0
	for id: int in _sim.session.placed_ids():
		if not _sim.session.def_of(id).is_decoration:
			total += minf(_sim.condition(id), 1.0)
			n += 1
	return 1.0 if n == 0 else sqrt(total / n)


# Mean condition of the decorations that wear (0..1); 1 with none.
func _grounds() -> float:
	var total := 0.0
	var n := 0
	for id: int in _sim.grounds.decoration_ids():
		if GroundsKeeping.wears(_sim.session.def_of(id)):
			total += _sim.grounds.decoration_condition(id)
			n += 1
	return 1.0 if n == 0 else total / n
