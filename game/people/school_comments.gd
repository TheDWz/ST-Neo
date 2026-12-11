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

## Returns Person -> Vector2 (world x, z) of the students out on the lot, not inside a building. The world
## view sets it; without it nobody is near a decoration.
var outdoor_positions := Callable()
## Game-seconds since the school started; the remarks' time stamps.
var now := 0.0

var _sim: SchoolSim
var _posted_today: Dictionary = {}  # category -> true
var _decoration_wait := DECORATION_EVERY
var _rng := RandomNumberGenerator.new()


func setup(sim: SchoolSim) -> void:
	_sim = sim
	_rng.seed = 1


## Day change: every comment may be posted again.
func new_day() -> void:
	_posted_today.clear()


## Student `s` makes a remark of `category` now. A student counts once per category, so only the latest time is kept.
func remark(s: Person, category: int) -> void:
	s.remarks[category] = now


## Advances game time by `dt` and the decoration pass with it.
func advance(dt: float) -> void:
	now += dt
	_decoration_wait -= dt
	if _decoration_wait <= 0.0:
		_decoration_wait = DECORATION_EVERY + _rng.randf()
		_decorations()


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
