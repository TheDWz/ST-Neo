# SPDX-License-Identifier: GPL-3.0-or-later
class_name SchoolNews
extends RefCounted
## The School Gazette's story queue and issue archive (docs/newspaper.md, measured against the original).
## Stories queue as things happen; an issue takes the five most important and empties the queue.
## SchoolSim owns this; the newspaper view only reads `issues`.

## An issue was made (appended to `issues`).
signal issued(issue: Dictionary)

const BANKRUPTCY := 0
const TORNADO := 1
const HURRICANE := 2
const EARTHQUAKE := 3
const FIRE := 4
const FLU := 6
const LICE := 7
const POISONING := 8
const INJURED := 9
const STUDENTS_LEAVE := 10
const STAFF_LAYOFFS := 11
const ACADEMICS_DROP := 12
const NEW_SCHOOL := 17
const MILLIONAIRE_STORY := 18
const ANNIVERSARY_1_YEAR := 19
const UPCOMING_FIRST := 23  # + event id - 1 (SchoolOffers.STAFF_MEETING .. SCHOOL_DANCE)
const STARS_FIRST := 29  # 5 stars; 4 and 3 follow
const POPULATION_400 := 32  # 300, 200 and 100 follow
const ACADEMICS_RISE := 36
const FILLER_FIRST := 40
const BOOK_SALE := 40
const BIRTHDAY := 41
const FILLER_LAST := 45

const SLOTS := 5
const NEWSPAPER_EVERY := 3
## Daily graph change over three days that makes a rise or drop story.
const SWING := 10
const MILLIONAIRE_MONEY := 1000000
## Day -> anniversary story type: 1 year, 9, 6 and 3 months.
const ANNIVERSARIES := {365: 19, 273: 20, 182: 21, 90: 22}
const POPULATIONS := {400: 32, 300: 33, 200: 34, 100: 35}
## Illness code (SchoolHealth) -> story type.
const ILLNESS_STORIES := {SchoolHealth.INJURED: INJURED, SchoolHealth.LICE: LICE, SchoolHealth.FLU: FLU,
		SchoolHealth.FOOD_POISONING: POISONING}
const DISASTER_STORIES := {"tornado": TORNADO, "hurricane": HURRICANE, "earthquake": EARTHQUAKE}
## The report card keys behind the four graphs, in story order (academics, athletics, morale, condition).
const GRAPH_KEYS: PackedStringArray = ["academics", "athletics", "happiness", "facilities"]

## ui/newspaper_text.json lists a headline and an article per story, in file order. Type 16 has no pair, so
## the pairs after it sit one place earlier; the anniversaries, stars and populations run the other way round.
const NO_TEXT_TYPE := 16


## The index of `type`'s headline in newspaper_text.json's strings (its article follows); -1 for types with no text.
static func text_index(type: int) -> int:
	var pair := type
	if type == NO_TEXT_TYPE or type < 0 or type > 46:
		return -1
	elif type > NO_TEXT_TYPE:
		pair = type - 1
		if type >= 19 and type <= 22:  # 1 year .. 3 months: the file starts at 3 months
			pair = 40 - type
		elif type >= 29 and type <= 31:  # 5 .. 3 stars: the file starts at 3
			pair = 59 - type
		elif type >= 32 and type <= 35:  # 400 .. 100: the file starts at 100
			pair = 66 - type
	return pair * 2


## Pending story types, in the order they were added.
var queue: Array[int] = []
## Every issue made this session, oldest first: {day: int, types: Array[int]} with the lead story first.
var issues: Array[Dictionary] = []
## Students who left and staff fired since the last newspaper day.
## Mod storylines' stories ({headline, article}) for the next issue; they take filler slots (ModStories).
var texts: Array[Dictionary] = []
var students_left := 0
var staff_fired := 0

var _sim: SchoolSim
var _graph: Array[Array] = []  # the last four daily samples of GRAPH_KEYS


func setup(sim: SchoolSim) -> void:
	_sim = sim
	sim.events.started.connect(func(kind: String) -> void: add(int(DISASTER_STORIES.get(kind, -1))))
	sim.events.fire_started.connect(func(_id: int) -> void: add(FIRE))
	sim.offers.offered.connect(func(event_id: int) -> void: add(UPCOMING_FIRST + event_id - 1))
	sim.enrolled.connect(func(_s: Person) -> void: add(int(POPULATIONS.get(_sim.students.size(), -1))))
	sim.left.connect(func(_s: Person) -> void: students_left += 1)
	sim.fired.connect(func(_m: Person) -> void: staff_fired += 1)
	# Connected last, so the day's income, offers and illnesses are in before the issue is made.
	sim.session.clock.day_ended.connect(_on_day_ended)


## The pending stories and counters. The issue archive is not saved: it restarts at each load (docs/newspaper.md).
func to_dict() -> Dictionary:
	return {"queue": Array(queue), "students_left": students_left, "staff_fired": staff_fired,
			"graph": _graph.duplicate(true), "texts": texts.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	queue.clear()
	for type: Variant in d["queue"]:
		queue.append(int(type))
	students_left = int(d["students_left"])
	staff_fired = int(d["staff_fired"])
	texts.clear()
	for t: Dictionary in d.get("texts", []):
		texts.append({"headline": String(t.get("headline", "")), "article": String(t.get("article", ""))})
	_graph.clear()
	for sample: Array in d["graph"]:
		var ints: Array = []
		for v: Variant in sample:
			ints.append(int(v))
		_graph.append(ints)


## A school starts or loads: its first issue leads with the new school.
func begin() -> void:
	add(NEW_SCHOOL)
	make_issue()


## Puts a mod's own story (its text, not one of the game's types) in the next issue.
func add_text(headline: String, article: String) -> void:
	texts.append({"headline": headline, "article": article})


## Queues a story of `type` unless one of that type is already pending (or `type` is not a story).
func add(type: int) -> void:
	if type >= 0 and not queue.has(type):
		queue.append(type)


## The priority key: lower is more important.
static func sort_key(type: int) -> int:
	return type if type <= 16 else type - 16


## Fills the queue to five with fillers, takes the five most important stories as a new issue and
## empties the queue. Returns the issue.
func make_issue() -> Dictionary:
	var own := texts.slice(0, SLOTS - 1)  # the lead stays one of the game's stories (it picks the photo)
	for i in own.size():
		texts.pop_front()
	while queue.size() < SLOTS - own.size():
		var filler := _sim.rng.randi_range(FILLER_FIRST, FILLER_LAST)
		if filler != BIRTHDAY or not _sim.staff.is_empty():
			add(filler)
	var order: Array = []
	for i in queue.size():
		order.append([sort_key(queue[i]), i])
	order.sort()
	var types: Array[int] = []
	for pair: Array in order.slice(0, SLOTS - own.size()):
		types.append(queue[pair[1]])
	var issue := {"day": maxi(_sim.session.clock.day, 1), "types": types}
	if not own.is_empty():
		issue["texts"] = own
	issues.append(issue)
	queue.clear()
	issued.emit(issue)
	return issue


# Day change: the day's graph sample, the money and anniversary stories, and on a newspaper day the
# state tests and the issue.
func _on_day_ended(day: int) -> void:
	var card := _sim.report_card()
	var sample: Array = []
	for key in GRAPH_KEYS:
		sample.append(int(card[key]))
	_graph.append(sample)
	if _graph.size() > 4:
		_graph.pop_front()
	var money := _sim.session.ledger.money
	if money >= MILLIONAIRE_MONEY:
		add(MILLIONAIRE_STORY)
	if money < 0:
		add(BANKRUPTCY)
	add(int(ANNIVERSARIES.get(day, -1)))
	if day > 1 and day % NEWSPAPER_EVERY == 1:
		_add_state_stories()
		make_issue()
		students_left = 0
		staff_fired = 0


func _add_state_stories() -> void:
	var stars := floori(_sim.star_rating())
	if stars >= 3:
		add(STARS_FIRST + 5 - mini(stars, 5))
	var students := _sim.students.size()
	if staff_fired > 0 and staff_fired >= _tenth(_sim.staff.size() + staff_fired):
		add(STAFF_LAYOFFS)
	if students_left > 0 and students_left >= _tenth(students + students_left):
		add(STUDENTS_LEAVE)
	var sick := {}
	for s: Person in _sim.students:
		sick[s.illness] = int(sick.get(s.illness, 0)) + 1
	for illness: int in [SchoolHealth.INJURED, SchoolHealth.LICE, SchoolHealth.FLU, SchoolHealth.FOOD_POISONING]:
		var n := int(sick.get(illness, 0))
		if n > 0 and n >= _tenth(students):
			add(ILLNESS_STORIES[illness])
	if _graph.size() < 4:
		return
	for rising in [true, false]:
		for g in GRAPH_KEYS.size():
			var change: int = _graph[3][g] - _graph[0][g]
			if (change >= SWING) if rising else (change <= -SWING):
				add((ACADEMICS_RISE if rising else ACADEMICS_DROP) + g)


@warning_ignore("integer_division")
static func _tenth(n: int) -> int:
	return n / 10
