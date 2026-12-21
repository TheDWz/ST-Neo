class_name SchoolSim
extends RefCounted
## The running school: enrolment, hiring, the per-second stat model and the daily money, as measured
## in the original (docs/plans/m5-people.md, "Oracle findings"). Pure logic: step it with game time.

signal enrolled(student: Person)
signal left(student: Person)
signal hired(member: Person)
signal fired(member: Person)
signal bankruptcy_changed(days_left: int)
## The player sent `student` to the nurse or to detention (Person.goal_kind "nurse" / "detention").
signal visit_started(student: Person)

## Days the player gets to recover from a negative balance before losing the school.
const BANKRUPTCY_DAYS := 3

## Fitted per-second gains in class on top of the INI's per-point factors.
const ACADEMICS_CLASS_BASE := 0.40
const OBEDIENCE_CLASS_BASE := 0.086
const ATHLETICS_CLASS_GAIN := 0.023
## Happiness in class: a fit over 192 clean student-days and six teachers (Fun 0-6, Strictness 2-10; R2 0.90)
## gave gross +0.27 + 0.75 x fun + 2.86 x the classroom's condition a day; strictness had no effect.
const HAPPINESS_CLASS_BASE := 0.0039
const HAPPINESS_PER_FUN := 0.0107
const HAPPINESS_PER_CONDITION := 0.0408
## Extra happiness drain on days nothing is taught.
const HAPPINESS_IDLE_DRAIN := 0.137
## Gross gains per second in a gym with a coach, measured on full gym days (coach Fun 0, Strictness 7,
## Skill 4: athletics +30.5, obedience +15.4, academics -2.0, happiness -0.2 a day over 70 s of class).
## The skill and strictness parts come from TEACHER_INFLUENCE, as they do for teachers.
const ATHLETICS_GYM_BASE := 0.456
const OBEDIENCE_GYM_BASE := 0.116
const ACADEMICS_GYM_GAIN := 0.079
const HAPPINESS_GYM_GAIN := 0.069
## FITNESS_POINT (ActionPointType 20): gym and field spots. Seated ones are spectators and take no student.
const FITNESS_POINT := 20
## Seconds a maintenance worker takes per repair: one worker kept three buildings between 0.95 and 1.0.
const REPAIR_INTERVAL := 33.0
## Staff types that need a free slot in an office building (MaxStaff), by the office's unique name prefix
## (the game spells janitor offices "Jantitor").
const OFFICE_OF := {"Maintainance": "Maintenance", "Janitor": "Jantitor", "Landscaper": "Landscaping"}
## The constant in the day-end income's (0.25 + stars / PointsForOneStar), measured.
const INCOME_STAR_BASE := 0.25
## The star rating's student count enters as sqrt(n / STAR_STUDENTS_REF) (measured; no INI key known).
const STAR_STUDENTS_REF := 100.0
## Each building's and decoration's term is StarRatingBonus x (condition - STAR_CONDITION_FLOOR)
## (fitted, 0.145-0.155 fit).
const STAR_CONDITION_FLOOR := 0.15
## A need this high sends a student on an errand at break.
const NEED_THRESHOLD := 0.5
## Happiness for each need met: food and a restroom together raised the daily trend by about 2.5,
## and with one break a day a student meets one need a day.
const NEED_MET_HAPPINESS := 2.5
## Detention: in a 26-student school with a Portable Detention, about 1.3 students a day were sent,
## mostly low-obedience ones, and came back at obedience ~100 with no happiness cost.
## shortcut: a daily roll weighted by disobedience; the original's trigger (SendToDetentionChance on
## some misbehaviour) is not known.
const DETENTION_RATE := 0.1
## A player-sent trip to the nurse or detention, walk included: the student misses class and the cure or
## obedience comes when it ends. shortcut: the original's stay was not measured (saves show a sent student
## sitting in the Nurses Office and cured by the next day); a little under half a class here.
const VISIT_SECONDS := 30.0
## Entertainment: a controlled run (same 8 students, a Fun 4 teacher) went from -0.9 happiness a day to
## +4.2 once an Arcade (EntertainmentBonus 0.5) stood on the lot: +5 a day over the 30 s break.
## Only the Entertainment group counts: a Port-O-Potty's bonus of 4.0 gave nothing.
## shortcut: every student gains at break regardless of the building's capacity (HAVE_FUN points).
const HAPPINESS_PER_ENTERTAINMENT := 0.33

## Student_Names_Text.eng in file order: 11 male first names, 10 female first names, then 10 surnames.
## Nothing in the file marks the groups, so the split is by these counts.
const MALE_FIRST_NAMES := 11
const FEMALE_FIRST_NAMES := 10
const SURNAMES := 10
var session: BuildSession
var people: PeopleCatalog
var rules: SimRules
var rng := RandomNumberGenerator.new()
## The import's student names (ui/student_names_text.json), in that order.
var student_names: Array = []
## People a loaded save had whose type no longer exists (its mod is gone).
var dropped := 0
var students: Array[Person] = []
var staff: Array[Person] = []
## Disasters under way (Create Havoc).
var events := SchoolEvents.new()
## Illnesses, rolled at each day end and break end.
var health := SchoolHealth.new()
var offers := SchoolOffers.new()
## Path and decoration upkeep (janitors and landscapers).
var grounds := GroundsKeeping.new()
## What the ticker says and when (docs/banners.md); stepped with game time.
var banners := SchoolBanners.new()
## The School Gazette's stories and issues (docs/newspaper.md).
var news := SchoolNews.new()
## A challenge's spawn multipliers, applied to every student created from now on (null in Instant Action).
var spawn_modifiers: ChallengeModifiers = null
## Detention chance scale; tests set it high to make the roll certain.
var detention_rate := DETENTION_RATE
## Days left in the bankruptcy countdown (-1 when solvent, 3..1 warning, 0 lost).
var bankruptcy_days_left := -1
## True once the bankruptcy countdown has reached 0 and the school is lost.
var bankrupt := false
var _next_id := 1
var _seats := {}  # def id -> student seats in its interior
var _subjects := {}  # subject name -> its gains (subject_gains)
var _kind_points := {}  # "def id:kind" -> points of that kind in its interior
var _ap_cache: Dictionary = {}  # action point path -> ActionPointDef
var _last_phase := ""
var _repaired_at: Dictionary = {}  # building id -> its age when last repaired
var _damage: Dictionary = {}  # building id -> condition lost to disasters since its last repair
var _repair_clock := 0.0


func setup(the_session: BuildSession, the_people: PeopleCatalog, seed_value: int = 0) -> void:
	session = the_session
	people = the_people
	rules = session.rules
	rng.seed = seed_value
	if not session.import_dir.is_empty():
		student_names = StringTable.load_from(session.import_dir, ["ui/student_names_text.json"]).keys()
	session.clock.day_ended.connect(_on_day_ended)
	session.ledger.changed.connect(_on_ledger_changed)
	events.setup(self)
	health.setup(self)
	offers.setup(self)
	grounds.setup(self)
	banners.setup(self)
	news.setup(self)


## The school as plain values: every person, the clocks and dice, and each part's own state.
func to_dict() -> Dictionary:
	var repaired := {}
	for id: int in _repaired_at:
		repaired[str(id)] = _repaired_at[id]
	var damaged := {}
	for id: int in _damage:
		damaged[str(id)] = _damage[id]
	var people_dicts := func(list: Array[Person]) -> Array:
		return list.map(func(p: Person) -> Dictionary: return p.to_dict())
	return {"students": people_dicts.call(students), "staff": people_dicts.call(staff), "next_id": _next_id,
			"last_phase": _last_phase, "repaired_at": repaired, "damage": damaged,
			"bankruptcy_days_left": bankruptcy_days_left, "bankrupt": bankrupt, "repair_clock": _repair_clock,
			"rng": SaveGame.rng_to_dict(rng), "events": events.to_dict(), "health": health.to_dict(),
			"offers": offers.to_dict(), "grounds": grounds.to_dict(), "banners": banners.to_dict(),
			"news": news.to_dict()}


## Loads what to_dict() saved into this freshly set-up sim (after its BuildSession). Emits no signals:
## the caller rebuilds the views (crowd, panels) from the restored people.
func from_dict(d: Dictionary) -> void:
	students.clear()
	staff.clear()
	var by_id := {}
	for pair: Array in [[students, d["students"]], [staff, d["staff"]]]:
		for saved: Dictionary in pair[1]:
			var p := Person.from_dict(saved, people)
			if p.type == null:  # a type from a mod that is gone (the player chose to load anyway)
				dropped += 1
				continue
			(pair[0] as Array).append(p)
			by_id[p.id] = p
	_next_id = int(d["next_id"])
	_last_phase = String(d["last_phase"])
	_repaired_at.clear()
	for key: String in d["repaired_at"]:
		_repaired_at[int(key)] = float(d["repaired_at"][key])
	_damage.clear()
	for key: String in d["damage"]:
		_damage[int(key)] = float(d["damage"][key])
	bankruptcy_days_left = int(d["bankruptcy_days_left"])
	bankrupt = bool(d["bankrupt"])
	_repair_clock = float(d["repair_clock"])
	SaveGame.rng_from_dict(rng, d["rng"])
	events.from_dict(d["events"])
	health.from_dict(d["health"])
	offers.from_dict(d["offers"])
	grounds.from_dict(d["grounds"], by_id)
	banners.from_dict(d["banners"])
	news.from_dict(d["news"])


## Advances the school by `dt` game seconds (call it alongside SchoolClock.advance).
func advance(dt: float) -> void:
	if dt <= 0.0:
		return
	banners.advance(dt)
	events.advance(dt)
	grounds.advance(dt)
	_repair(dt)
	if students.is_empty():
		return
	_step_visits(dt)
	var phase := session.clock.phase()
	if phase != _last_phase:
		if phase == "break":
			_send_on_errands()
		elif _last_phase == "break":
			_finish_errands()
		_last_phase = phase
	for s in students:
		s.hunger = minf(1.0, s.hunger + rules.base_need_to_eat_tick_factor * dt)
		s.bladder = minf(1.0, s.bladder + rules.base_need_to_wee_tick_factor * dt)
	var teacher_of := _teacher_of_seats()
	var room_of := _room_of_seats()
	var in_class := phase == "class"
	var fun := entertainment() * HAPPINESS_PER_ENTERTAINMENT * dt if phase == "break" else 0.0
	if fun > 0.0:
		for s in students:
			s.happiness = minf(100.0, s.happiness + fun)
	banners.comments.step_students(students, teacher_of, in_class, dt)
	for i in students.size():
		var taught: Person = teacher_of[i] if in_class and i < teacher_of.size() else null
		# Sick students and those away on a visit skip their stat gains in class (they still decay).
		if students[i].illness != 0 or students[i].visit_left > 0.0:
			taught = null
		step_student(students[i], taught,
				teacher_of.is_empty(), rules, dt, condition(room_of[i]) if i < room_of.size() else 1.0)
		if taught != null and i < room_of.size():
			_step_subject(students[i], room_of[i], dt)
	for s: Person in students.duplicate():
		if s.wants_to_leave():
			expel(s)


## A mod subject's extra gains for a taught student in room `room_id` (BuildingDef.subject; per second, from
## simulation.json [SUBJECTS] `Name=academics:0.02,happiness:0.01`; stats: academics, athletics, obedience, happiness).
func _step_subject(s: Person, room_id: int, dt: float) -> void:
	var def := session.def_of(room_id)
	if def == null or def.subject.is_empty():
		return
	for stat: String in subject_gains(def.subject):
		s.set(stat, clampf(float(s.get(stat)) + float(subject_gains(def.subject)[stat]) * dt, 0.0, 100.0))


## Subject `name`'s gains per second: {stat: points}, from the rules' [SUBJECTS] section ({} without one).
func subject_gains(name: String) -> Dictionary:
	if not _subjects.has(name):
		var gains := {}
		for part in rules.get_text("SUBJECTS", name).split(",", false):
			var kv := part.split(":")
			var stat := kv[0].strip_edges().to_lower()
			if kv.size() == 2 and stat in ["academics", "athletics", "obedience", "happiness"]:
				gains[stat] = BuildingDef.parse_float(kv[1])
		_subjects[name] = gains
	return _subjects[name]


## One student's stats over `dt` game seconds: the INI decay always; in class with `teacher`, the
## fitted gains; on days nothing is taught (`idle`), an extra happiness drain.
static func step_student(s: Person, teacher: Person, idle: bool, r: SimRules, dt: float,
		room_condition := 1.0) -> void:
	s.obedience -= r.base_obedience_degradation_factor * dt
	s.academics -= r.base_intelligence_degradation_factor * dt
	s.athletics -= r.base_athletics_degradation_factor * dt
	s.happiness -= r.base_happiness_degradation_factor * dt
	if idle:
		s.happiness -= HAPPINESS_IDLE_DRAIN * dt
	elif teacher != null and teacher.type != null and teacher.type.role == "Coach":
		s.athletics += (ATHLETICS_GYM_BASE + r.fitness_tick_per_skill_point * teacher.skill) * dt
		s.obedience += (OBEDIENCE_GYM_BASE + r.obedience_tick_per_skill_point * teacher.strictness) * dt
		s.academics += ACADEMICS_GYM_GAIN * dt
		s.happiness += (HAPPINESS_GYM_GAIN + HAPPINESS_PER_FUN * teacher.fun) * dt
	elif teacher != null:
		s.academics += (ACADEMICS_CLASS_BASE + r.academic_tick_per_skill_point * teacher.skill) * dt
		s.obedience += (OBEDIENCE_CLASS_BASE + r.obedience_tick_per_skill_point * teacher.strictness) * dt
		s.athletics += ATHLETICS_CLASS_GAIN * dt
		s.happiness += (HAPPINESS_CLASS_BASE + HAPPINESS_PER_FUN * teacher.fun
				+ HAPPINESS_PER_CONDITION * room_condition) * dt
	s.obedience = clampf(s.obedience, 0.0, 100.0)
	s.academics = clampf(s.academics, 0.0, 100.0)
	s.athletics = clampf(s.athletics, 0.0, 100.0)
	s.happiness = clampf(s.happiness, 0.0, 100.0)


## Hire candidates of a staff type ("Teacher", "Coach", ...), rolled like the original's dialog, from `dice` (the
## school's rng when null; a multiplayer player's own, so looking at candidates doesn't change the shared school).
func candidates(staff_type: String, count: int = 5, dice: RandomNumberGenerator = null) -> Array[Person]:
	var out: Array[Person] = []
	var types := people.staff_of_type(staff_type)
	var r := dice if dice != null else rng
	if types.is_empty():
		return out
	for i in count:
		out.append(Person.roll_staff(types[r.randi_range(0, types.size() - 1)], r))
	return out


## Hires a candidate. Costs nothing now; the salary is charged at each day end. Janitors, maintenance
## workers and landscapers need a free slot in their office buildings; false when there is none.
func hire(p: Person) -> bool:
	if p.type != null and OFFICE_OF.has(p.type.role) and office_slots(p.type.role) <= 0:
		banners.post(SchoolBanners.CANNOT_HIRE)
		return false
	p.id = _take_id()
	staff.append(p)
	hired.emit(p)
	return true


## Free office slots for a staff type: the offices' MaxStaff minus those already hired.
func office_slots(staff_type: String) -> int:
	var prefix := String(OFFICE_OF.get(staff_type, ""))
	if prefix.is_empty():
		return 0
	var n := 0
	for id: int in session.placed_ids():
		var def := session.def_of(id)
		if def.unique_name.begins_with(prefix):
			n += def.max_staff
	return n - _staff_of(staff_type).size()


func fire(p: Person) -> void:
	if staff.has(p):
		staff.erase(p)
		p.history.clear()
		fired.emit(p)


## Enrols a student configured in the Create Student screen.
func create_student(type: PersonType, student_name: String, traits: PackedInt32Array, appearance: int) -> void:
	var student := Person.roll_student(type, rng, traits)
	student.name = student_name
	student.appearance = appearance
	_enrol(student)


func _enrol(student: Person) -> void:
	if spawn_modifiers != null:  # capped at 100, as the original does
		student.academics = minf(student.academics * spawn_modifiers.spawn_knowledge, 100.0)
		student.athletics = minf(student.athletics * spawn_modifiers.spawn_fitness, 100.0)
		student.obedience = minf(student.obedience * spawn_modifiers.spawn_obedience, 100.0)
		student.happiness = minf(student.happiness * spawn_modifiers.spawn_happiness, 100.0)
	if student.name.is_empty() and student_names.size() == MALE_FIRST_NAMES + FEMALE_FIRST_NAMES + SURNAMES:
		var female := student.type != null and student.type.gender.to_lower() == "female"
		var first := rng.randi_range(0, FEMALE_FIRST_NAMES - 1) + MALE_FIRST_NAMES if female \
				else rng.randi_range(0, MALE_FIRST_NAMES - 1)
		var last := student_names.size() - SURNAMES + rng.randi_range(0, SURNAMES - 1)
		student.name = "%s %s" % [student_names[first], student_names[last]]
	student.id = _take_id()
	students.append(student)
	enrolled.emit(student)


## Removes student `s` from the school and reports it left, as a dropout does.
func expel(s: Person) -> void:
	if students.has(s):
		students.erase(s)
		s.history.clear()
		left.emit(s)


## Working classrooms (placed academic buildings that haven't worn out), in placing order.
func classrooms() -> Array[int]:
	var out: Array[int] = []
	for id: int in session.placed_ids():
		var def := session.def_of(id)
		if def.group == "academic" and seats(def) > 0 and condition(id) > Ledger.WORN_OUT:
			out.append(id)
	return out


## A building's condition: 1 when new, wearing at its DecayRate down to Ledger.WORN_OUT, where it
## stops working.
# shortcut: repairs don't raise the sale price (Ledger still prices by age); check in the original.
## Disasters take condition below the wear floor, down to 0 (a hurricane left a classroom at 0.000).
func condition(id: int) -> float:
	var worn := session.age_of(id) - float(_repaired_at.get(id, 0.0))
	var c := clampf(1.0 - session.def_of(id).decay * worn, Ledger.WORN_OUT, 1.0)
	return maxf(0.0, c - float(_damage.get(id, 0.0)))


## Disaster damage to building `id`.
func damage(id: int, amount: float) -> void:
	_damage[id] = float(_damage.get(id, 0.0)) + amount


## Gyms and fields that take students (FITNESS spots), working ones in placing order.
func gyms() -> Array[int]:
	var out: Array[int] = []
	for id: int in session.placed_ids():
		var def := session.def_of(id)
		if def.group == "athletic" and seats(def) > 0 and condition(id) > Ledger.WORN_OUT:
			out.append(id)
	return out


## Coaches, one per working gym in order.
func coaches_of_gyms() -> Array[Person]:
	return _staff_of("Coach").slice(0, gyms().size())


## Student seats: LEARN points in a building's interior, or for gyms and fields, FITNESS points
## inside and out that aren't seated (the original filled a gym's 12 jumping-jack spots, not its 8
## bleacher seats: 22 students with a 10-seat classroom).
func seats(def: BuildingDef) -> int:
	if def.seats >= 0:
		return def.seats
	if not _seats.has(def.id):
		var n := 0
		var athletic := def.group == "athletic"
		for mesh in ([def.mesh_interior, def.mesh_exterior] if athletic else [def.mesh_interior]):
			if String(mesh).is_empty():
				continue
			var glb := BuildingCatalog.glb_path(session.import_dir, mesh)
			for p: Dictionary in ActionPointDef.points_in(glb.get_basename() + ".nodes.json"):
				var ap: ActionPointDef = action_points().get(String(p["def_path"]))
				if ap == null:
					continue
				if athletic and ap.kind == FITNESS_POINT and not ap.animations.is_empty() \
						and not String(ap.animations[0]["name"]).to_lower().begins_with("sit"):
					n += 1
				elif not athletic and ap.kind == ActionPointDef.Kind.LEARN:
					n += 1
		_seats[def.id] = n
	return _seats[def.id]


## Seats that have a teacher or coach: the students past them sit untaught.
func taught_seats() -> int:
	return _teacher_of_seats().size()


## Seats across working classrooms and coached gyms: the most students the school takes.
# shortcut: a gym without a coach adds no seats; not checked in the original.
func capacity() -> int:
	var n := 0
	for id in classrooms() + _coached_gyms():
		n += seats(session.def_of(id))
	return n


## Teachers, one per working classroom in order; classrooms past the last teacher go untaught.
func teachers_of_classes() -> Array[Person]:
	return _staff_of("Teacher").slice(0, classrooms().size())


## The students at their room `room` now: in a taught seat of it during class, on an errand to it otherwise.
func students_in(room: int) -> Array[Person]:
	var out: Array[Person] = []
	var in_class := session.clock.phase() == "class"
	var rooms: Array[int] = _room_of_seats() if in_class else ([] as Array[int])
	for i in students.size():
		var s := students[i]
		var at := s.goal_building if not in_class or s.visit_left > 0.0 else (rooms[i] if i < rooms.size() else 0)
		if at == room:
			out.append(s)
	return out


## How many action points of `kind` (ActionPointDef.Kind) the building's interior has.
func points_of_kind(def: BuildingDef, kind: int) -> int:
	var key := "%s:%d" % [def.id, kind]
	if not _kind_points.has(key):
		var n := 0
		if not String(def.mesh_interior).is_empty():
			var glb := BuildingCatalog.glb_path(session.import_dir, def.mesh_interior)
			for p: Dictionary in ActionPointDef.points_in(glb.get_basename() + ".nodes.json"):
				var ap: ActionPointDef = action_points().get(String(p["def_path"]))
				if ap != null and ap.kind == kind:
					n += 1
		_kind_points[key] = n
	return _kind_points[key]


## Building id of `p`'s assigned classroom, or 0 if none (same placing order as teaching/seats).
func classroom_of(p: Person) -> int:
	if p == null:
		return 0
	var rooms := classrooms() + _coached_gyms()
	if rooms.is_empty():
		return 0
	if p.is_staff:
		var idx := teachers_of_classes().find(p)
		if idx >= 0:
			return rooms[idx]
		idx = coaches_of_gyms().find(p)
		return gyms()[idx] if idx >= 0 else 0
	var s_idx := students.find(p)
	if s_idx < 0:
		return 0
	var seat_end := 0
	for room_id in rooms:
		seat_end += seats(session.def_of(room_id))
		if s_idx < seat_end:
			return room_id
	return 0


## The star rating, per docs/star_rating.md: (students + teachers + buildings) points over PointsForOneStar.
## Uncapped above 5 (the tooltip and challenges use the raw value).
## Ratings of converted .sts schools: fences, walls and signs are held at condition 1 (StsReader), and a
## fresh placement also starts at 1, so they add +0.85 x bonus where the original (condition 0 in fresh
## challenge schools) subtracts 0.15 x bonus.
func star_rating() -> float:
	var p := star_parts()
	return (p["students"] + p["teachers"] + p["buildings"]) / rules.points_for_one_star


## The three points that make up star_rating(), each clamped to [0, its limit] (a limit of 0 gives 0).
func star_parts() -> Dictionary:
	var r := rules
	var students_pts := 0.0
	if not students.is_empty():
		var sum := 0.0
		for pair: Array in [["academics", r.student_academics], ["athletics", r.student_athletics],
				["obedience", r.student_obedience], ["happiness", r.student_happiness]]:
			sum += float(pair[1]) * stat_percent(pair[0]) / 100.0
		students_pts = r.student_stats_scaler * sqrt(students.size() / STAR_STUDENTS_REF) * sum
	var teach := 0.0
	for p in staff:  # everyone but the principal; the divisor counts all staff
		if p.type != null and p.type.role != "Principal":
			teach += (p.strictness * r.teacher_strictness + p.fun * r.teacher_fun + p.skill * r.teacher_ability) / 10.0
	var teachers_pts := 0.0 if staff.is_empty() else r.teacher_stats_scaler * teach / staff.size()
	var bldg := 0.0
	for id: int in session.placed_ids():
		var def := session.def_of(id)
		var cond := grounds.decoration_condition(id) if def.is_decoration else condition(id)
		bldg += float(def.bonuses.get("star_rating", 0.0)) * (cond - STAR_CONDITION_FLOOR)
	return {"students": _clamp_part(students_pts, r.student_stats_limit),
			"teachers": _clamp_part(teachers_pts, r.teacher_stats_limit),
			"buildings": _clamp_part(r.building_stats_scaler * bldg, r.building_stats_limit)}


static func _clamp_part(v: float, limit: float) -> float:
	return clampf(v, 0.0, limit)


## Report card percentages as the HUD shows them: 100 x sqrt(class average / 100), truncated (docs/challenges.md).
func report_card() -> Dictionary:
	var card := {}
	for stat: String in ["academics", "athletics", "obedience", "happiness"]:
		card[stat] = int(stat_percent(stat))
	card["facilities"] = facilities()
	return card


## One report card row before truncating: 100 x sqrt(mean of `stat` / 100), 0 with no students.
func stat_percent(stat: String) -> float:
	return 0.0 if students.is_empty() else 100.0 * sqrt(_average(stat) / 100.0)


# Break starts: each student with a pressing need picks a building that meets it.
# shortcut: no queues or capacity at food and restrooms, and the nearest building isn't preferred.
func _send_on_errands() -> void:
	var food: Array[int] = []
	var restrooms: Array[int] = []
	for id: int in session.placed_ids():
		match session.def_of(id).group:
			"food": food.append(id)
			"restrooms": restrooms.append(id)
	var nurse := health.has_nurse()
	for s in students:
		if s.visit_left > 0.0:
			continue
		s.goal_building = 0
		s.goal_kind = ""
		# A need with no building to meet it makes the student remark on it (docs/comments.md).
		# shortcut: the original also cuts happiness by 10 and may send the student away; not modelled.
		if s.bladder >= NEED_THRESHOLD and restrooms.is_empty():
			banners.comments.remark(s, SchoolComments.BATHROOMS)
		if s.hunger >= NEED_THRESHOLD and food.is_empty():
			banners.comments.remark(s, SchoolComments.LUNCH)
		if s.illness != 0 and not nurse:
			banners.comments.remark(s, SchoolComments.UNHEALTHY)
			banners.post(SchoolBanners.NEED_NURSE, false)
		if s.bladder >= NEED_THRESHOLD and s.bladder >= s.hunger and not restrooms.is_empty():
			s.goal_building = restrooms[rng.randi_range(0, restrooms.size() - 1)]
			s.goal_kind = "wee"
		elif s.hunger >= NEED_THRESHOLD and not food.is_empty():
			s.goal_building = food[rng.randi_range(0, food.size() - 1)]
			s.goal_kind = "eat"


# Break ends: errands are done.
func _finish_errands() -> void:
	health.after_meals()
	for s in students:
		if s.visit_left > 0.0:
			continue
		if s.goal_kind == "wee":
			s.bladder = 0.0
		elif s.goal_kind == "eat":
			s.hunger = 0.0
		if not s.goal_kind.is_empty():
			s.happiness = minf(100.0, s.happiness + NEED_MET_HAPPINESS)
		s.goal_building = 0
		s.goal_kind = ""


## The Facilities value: 100 x sqrt(mean condition), truncated, 0 with nothing counted. The mean pools every
## placed building with every decoration that wears (docs/challenges.md, "Condition"). Measured in the
## original: a lone Portable Math read 99 -> 88 over 4 days as its condition fell 5% a day, so the square
## root, not the condition itself, is what the report card shows.
## shortcut: "wears" is GroundsKeeping.wears (decay > 0, not fences/fountains); bushes and other objects are
## untested in the original, so they count here.
func facilities() -> int:
	var total := 0.0
	var count := 0
	for id: int in session.placed_ids():
		if session.def_of(id).is_decoration:
			continue
		total += condition(id)
		count += 1
	for id: int in grounds.decoration_ids():
		if not GroundsKeeping.wears(session.def_of(id)):
			continue
		total += minf(grounds.decoration_condition(id), 1.0)
		count += 1
	if count == 0:
		return 0
	return int(100.0 * sqrt(total / count))


# Day end: income (docs/star_rating.md "Daily income": BaseDailyIncome + n x DailyIncomePerStudent x
# (0.25 + stars / PointsForOneStar), n the students before the new arrivals; none at all with no students),
# salaries, the class/gym swap, then the next morning's enrolment.
func _on_day_ended(day: int) -> void:
	if day == 1 and session.quiet_day0_end:
		return  # no money and no intake: Cheapskate's Day 1 -> 2 then matches an 11-student day (docs/challenges.md)
	if not students.is_empty():
		session.ledger.earn(roundi(rules.base_daily_income + students.size() * rules.daily_income_per_student
				* (INCOME_STAR_BASE + star_rating() / rules.points_for_one_star)), "income")
	for p in staff:
		if p.salary > 0:
			session.ledger.charge(p.salary, "salary", p.name)
	_check_bankruptcy()
	send_to_detention()
	# Students swap between classroom and gym day by day.
	# shortcut: a whole-day rotation; the original also switched some students mid-day.
	var gym_seats := 0
	for id in _coached_gyms():
		gym_seats += seats(session.def_of(id))
	if gym_seats > 0 and not students.is_empty():
		var k := gym_seats % students.size()
		students = students.slice(k) + students.slice(0, k)
	if not teachers_of_classes().is_empty():
		var types := people.students()
		while students.size() < capacity() and not types.is_empty():
			_enrol(Person.roll_student(types[rng.randi_range(0, types.size() - 1)], rng))
	banners.intake_done(students.size(), capacity())


func _check_bankruptcy() -> void:
	if bankrupt:
		return
	if session.ledger.money < 0:
		bankruptcy_days_left = BANKRUPTCY_DAYS if bankruptcy_days_left < 0 else maxi(0, bankruptcy_days_left - 1)
		if bankruptcy_days_left == 0:
			bankrupt = true
		bankruptcy_changed.emit(bankruptcy_days_left)
	elif bankruptcy_days_left > 0:
		bankruptcy_days_left = -1


func _on_ledger_changed(money: int) -> void:
	if money >= 0 and bankruptcy_days_left > 0 and not bankrupt:
		bankruptcy_days_left = -1


## The summed EntertainmentBonus of working Entertainment buildings (arcade, rides, half-pipes).
func entertainment() -> float:
	var total := 0.0
	for id: int in session.placed_ids():
		var def := session.def_of(id)
		if def.group == "entertainment" and condition(id) > Ledger.WORN_OUT:
			total += float(def.bonuses["entertainment"])
	return total


## Whether a working detention center can take students.
func has_detention() -> bool:
	return working_building("DetentionCenter") > 0


## The first placed building whose unique name starts with `prefix` and isn't worn out, or 0.
func working_building(prefix: String) -> int:
	for id: int in session.placed_ids():
		if session.def_of(id).unique_name.begins_with(prefix) and condition(id) > Ledger.WORN_OUT:
			return id
	return 0


## Sends `student` to detention: obedience 100 when the visit ends.
func detain(student: Person) -> void:
	if not students.has(student):
		return
	var id := working_building("DetentionCenter")
	if id > 0:
		start_visit(student, id, "detention")
	else:
		banners.post(SchoolBanners.NEED_DETENTION, false)


## Sends `student` to building `id` for VISIT_SECONDS ("nurse" or "detention"), replacing any errand.
func start_visit(student: Person, id: int, kind: String) -> void:
	student.goal_building = id
	student.goal_kind = kind
	student.visit_left = VISIT_SECONDS
	visit_started.emit(student)


# Counts down visits; one ends with its effect if its building is still there.
func _step_visits(dt: float) -> void:
	for s in students:
		if s.visit_left <= 0.0:
			continue
		s.visit_left -= dt
		if s.visit_left > 0.0 and session.def_of(s.goal_building) != null:
			continue
		if session.def_of(s.goal_building) != null:
			if s.goal_kind == "nurse":
				s.illness = 0
			elif s.goal_kind == "detention":
				s.obedience = 100.0
		s.visit_left = 0.0
		s.goal_building = 0
		s.goal_kind = ""


## With a working detention building, each student may be sent, more likely the less obedient they
## are; detention sets obedience to 100. Returns how many went.
func send_to_detention() -> int:
	if not has_detention():
		return 0
	var sent := 0
	for st in students:
		if rng.randf() < detention_rate * (1.0 - st.obedience / 100.0):
			st.obedience = 100.0
			sent += 1
	return sent


# The building of each taught seat, in the same order as _teacher_of_seats().
func _room_of_seats() -> Array[int]:
	var out: Array[int] = []
	var rooms := classrooms()
	var teachers := teachers_of_classes()
	for c in teachers.size():
		for k in seats(session.def_of(rooms[c])):
			out.append(rooms[c])
	if teachers.size() == rooms.size():
		var gym_list := gyms()
		for c in coaches_of_gyms().size():
			for k in seats(session.def_of(gym_list[c])):
				out.append(gym_list[c])
	return out


# The teacher of each taught seat, in seat order: classrooms fill in placing order, one teacher each.
# Coached gyms follow the classrooms, only when every classroom has its teacher (as in classroom_of).
func _teacher_of_seats() -> Array[Person]:
	var out: Array[Person] = []
	var rooms := classrooms()
	var teachers := teachers_of_classes()
	for c in teachers.size():
		for k in seats(session.def_of(rooms[c])):
			out.append(teachers[c])
	if teachers.size() == rooms.size():
		var gym_list := gyms()
		var coaches := coaches_of_gyms()
		for c in coaches.size():
			for k in seats(session.def_of(gym_list[c])):
				out.append(coaches[c])
	return out


func _coached_gyms() -> Array[int]:
	return gyms().slice(0, coaches_of_gyms().size())


func _staff_of(staff_type: String) -> Array[Person]:
	var out: Array[Person] = []
	for p in staff:
		if p.type != null and p.type.role == staff_type:
			out.append(p)
	return out


# Each maintenance worker repairs the worst-worn building every REPAIR_INTERVAL seconds.
# shortcut: no walking to the building; the repair lands instantly.
func _repair(dt: float) -> void:
	var workers := _staff_of("Maintainance").size()
	if workers == 0:
		return
	_repair_clock += dt * workers
	while _repair_clock >= REPAIR_INTERVAL:
		_repair_clock -= REPAIR_INTERVAL
		var worst := 0
		for id: int in session.placed_ids():
			if worst == 0 or condition(id) < condition(worst):
				worst = id
		if worst != 0:
			_repaired_at[worst] = session.age_of(worst)
			_damage.erase(worst)


func _average(stat: String) -> float:
	var total := 0.0
	for s in students:
		total += float(s.get(stat))
	return total / students.size()


## Every action point the import defines, by lower-case ini path; loaded once and shared with Crowd.
func action_points() -> Dictionary:
	if _ap_cache.is_empty():
		_ap_cache = ActionPointDef.load_all(session.import_dir)
	return _ap_cache


func _take_id() -> int:
	_next_id += 1
	return _next_id - 1
