class_name Person
extends RefCounted
## One student or staff member in a running school. Pure data: SchoolSim changes it, the world view
## draws it.

## Trait slots in the order the original's saves store them (studenttraits.ini's order).
## Trait order as the saves store it (slot 4 Rowdy, slot 5 Clutz: Bullies always have 7-10 in slot 4).
const TRAITS: PackedStringArray = ["iq", "athletic", "friendly", "cute", "rowdy", "clutz"]

var id := 0
var type: PersonType
var name := ""
var is_staff := false
## Selected portrait appearance for a manually created student.
var appearance := 0
## Student traits, TRAITS order.
var traits := PackedInt32Array([0, 0, 0, 0, 0, 0])
## Student stats, 0-100.
var obedience := 0.0
var academics := 0.0
var athletics := 0.0
var happiness := 0.0
## Needs, 0 (none) to 1, rising every second (BaseNeedToEat/WeeTickFactor).
var hunger := 0.0
var bladder := 0.0
## Illness as the original's saves code it: 0 healthy, 1 injured, 2 flu, 3 lice, 4 food poisoning.
var illness := 0
## This break's errand: a building id to visit and why ("eat" or "wee"); 0 and "" when none. A player-sent
## visit ("nurse" or "detention") uses the same pair and lasts visit_left game seconds, across phases.
var goal_building := 0
var goal_kind := ""
var visit_left := 0.0
## Comment remarks (SchoolComments): category -> game time of the latest one. Only the latest counts.
var remarks: Dictionary = {}
## Game seconds until the next teacher rating and the next gym/entertainment remark (SchoolComments).
var staff_wait := 10.0
var need_wait := 10.0
## Staff remarks (SchoolComments, docs/staff_comments.md): {kind, wording 1-3, time}, newest last, never capped, cleared
## when the person leaves. The cooldown (game seconds) is shared by all kinds: 30 at creation, 60 after a remark.
var history: Array[Dictionary] = []
var remark_wait := SchoolComments.STAFF_FIRST_WAIT
## A janitor's running sum and count of the path-tile conditions he has worked on, for his lifetime average.
var path_sum := 0.0
var path_count := 0
## Staff attributes (0-10) and daily salary.
var fun := 0
var strictness := 0
var skill := 0
var salary := 0


## Every field as plain values. The type is saved by its section id.
## The name shown for this person: their name, or their job ("Staff" without one) for someone unnamed.
func display_name() -> String:
	if not name.is_empty():
		return name
	return type.type if type != null else "Staff"


func to_dict() -> Dictionary:
	var marks := {}
	for category: int in remarks:
		marks[str(category)] = remarks[category]
	return {"id": id, "type": type.id if type != null else "", "name": name, "is_staff": is_staff,
			"appearance": appearance, "traits": Array(traits), "obedience": obedience, "academics": academics,
			"athletics": athletics, "happiness": happiness, "hunger": hunger, "bladder": bladder,
			"illness": illness, "goal_building": goal_building, "goal_kind": goal_kind, "visit_left": visit_left,
			"remarks": marks,
			"staff_wait": staff_wait, "need_wait": need_wait, "history": history.duplicate(true),
			"remark_wait": remark_wait, "path_sum": path_sum, "path_count": path_count, "fun": fun,
			"strictness": strictness, "skill": skill, "salary": salary}


## The person `d` describes; `catalog` (may be null) turns the saved type id back into its PersonType.
static func from_dict(d: Dictionary, catalog: PeopleCatalog) -> Person:
	var p := Person.new()
	p.id = int(d["id"])
	p.type = catalog.get_type(String(d["type"])) if catalog != null else null
	p.name = String(d["name"])
	p.is_staff = bool(d["is_staff"])
	p.appearance = int(d["appearance"])
	for i in TRAITS.size():
		p.traits[i] = int(d["traits"][i])
	for stat: String in ["obedience", "academics", "athletics", "happiness", "hunger", "bladder", "staff_wait",
			"need_wait", "remark_wait", "path_sum"]:
		p.set(stat, float(d[stat]))
	for stat: String in ["illness", "goal_building", "path_count", "fun", "strictness", "skill", "salary"]:
		p.set(stat, int(d[stat]))
	p.goal_kind = String(d["goal_kind"])
	p.visit_left = float(d.get("visit_left", 0.0))  # saves from before visits have none
	for key: String in d["remarks"]:
		p.remarks[int(key)] = float(d["remarks"][key])
	for h: Dictionary in d["history"]:
		p.history.append({"kind": String(h["kind"]), "wording": int(h["wording"]), "time": float(h["time"])})
	return p


## A new student of `student_type`, with traits rolled in its ranges and stats as the original's
## arrivals have them (fitted from 30 arrivals in saves: see docs/plans/m5-people.md).
static func roll_student(student_type: PersonType, rng: RandomNumberGenerator,
		chosen_traits := PackedInt32Array()) -> Person:
	var p := Person.new()
	p.type = student_type
	if chosen_traits.size() == TRAITS.size():
		p.traits = chosen_traits.duplicate()
	else:
		for i in TRAITS.size():
			var r: Vector2i = student_type.traits.get(TRAITS[i], Vector2i(1, 10))
			p.traits[i] = rng.randi_range(r.x, r.y)
	p.academics = clampf(7.8 * p.traits[0] - 6.7 + _normal(rng, 5.0), 1.0, 100.0)
	p.athletics = clampf(11.1 * p.traits[1] - 2.5 + _normal(rng, 3.0), 1.0, 100.0)
	# Fitted on the saves: arrival obedience rises with Rowdy (slot 4), surprising as that is.
	p.obedience = clampf(9.1 * p.traits[4] + 2.0 + _normal(rng, 4.0), 1.0, 100.0)
	p.happiness = 55.0
	return p


# A bell-shaped roll around 0 (twelve even rolls added up). Not randfn(): it uses the system's log and cos, which
# round differently on Windows, Linux and phones, so a multiplayer guest's students came out different.
static func _normal(rng: RandomNumberGenerator, deviation: float) -> float:
	var sum := -6.0
	for i in 12:
		sum += rng.randf()
	return sum * deviation


## A hire candidate of `staff_type`: attributes rolled 0-10, salary from the least-squares fit of
## five measured candidates.
# shortcut: the original's salary has a random part no formula fitted; this is the trend line.
static func roll_staff(staff_type: PersonType, rng: RandomNumberGenerator) -> Person:
	var p := Person.new()
	p.type = staff_type
	p.is_staff = true
	if staff_type.role != "Teacher" and staff_type.role != "Coach":
		# The original shows no stats for these; they keep the INI's.
		# shortcut: one sample (maintenance $295, INI 200) fixes neither the spread nor its shape.
		p.fun = staff_type.fun
		p.strictness = staff_type.strictness
		p.skill = staff_type.skill
		p.salary = roundi(staff_type.salary * rng.randf_range(1.0, 1.5))
		return p
	p.fun = rng.randi_range(0, 10)
	p.strictness = rng.randi_range(0, 10)
	p.skill = rng.randi_range(0, 10)
	p.salary = maxi(100, roundi(76.0 * (p.fun + p.strictness + p.skill) - 419.0))
	return p


## True once any stat has fallen to 0: the student drops out.
func wants_to_leave() -> bool:
	return not is_staff and minf(minf(obedience, academics), minf(athletics, happiness)) <= 0.0


## The ticker's reason for this student leaving, or "" when no stat has hit 0.
# shortcut: the original expels after 3 detentions, which is not modelled.
static func leave_reason(student: Person) -> String:
	if student.obedience <= 0.0:
		return "Expelled"
	if student.academics <= 0.0:
		return "Low academics"
	if student.athletics <= 0.0:
		return "Low athletics"
	if student.happiness <= 0.0:
		return "Unhappy"
	return ""
