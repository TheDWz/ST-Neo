extends TestCase
## Integration test for the world sounds in WorldView (ST_IMPORT): placing a building, a Building List pick and a world
## click each play Select=, opening the full-screen interior starts LoopWindow= after 2 s and closing stops it, Create
## Havoc's hurricane plays, a student selected from the list or the world gets one voice per new selection, and a staff
## member picked up with the hand starts the dangle, which a cancel stops. The viewport's mouse handler is not driven: a
## world click reaches select_building_at() and select_person(), which are called directly.

const _WORLD_VIEW_SCENE_PATH := "res://scenes/world/world_view.tscn"
const _STEP := 1.0 / 60.0


class FallbackWorld extends "res://scenes/world/world_view.gd":
	func _load_world_screen(key: String, parent: Control = null) -> UiScreen:
		if key == "ingameui/buildingstats":
			return null
		return super(key, parent)


static func _count(log: Array, kind: String) -> int:
	var n := 0
	for entry: Array in log:
		if entry[0] == kind:
			n += 1
	return n


static func _place_building(view: Control, def_id: String, p: Vector3) -> int:
	if not bool(view.call("begin_placement", def_id)):
		return 0
	view.call("set_ghost_ground_point", p)
	return int(view.call("confirm_placement", false))


static func _student_type_with_folder(sim: SchoolSim) -> PersonType:
	for type: PersonType in sim.people.students():
		var model := type.mesh.replace("\\", "/").get_file().get_basename().to_lower()
		if WorldSounds._FOLDER_OF_MODEL.has(model):
			return type
	return null


func test_world_sounds_triggers_in_world_view() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var packed: PackedScene = load(_WORLD_VIEW_SCENE_PATH)
	check(packed != null, "world_view.tscn loads")
	if packed == null:
		return
	var view: Control = packed.instantiate()
	view.set_script(FallbackWorld)
	view.call("set_import_dir", imp_dir)
	check(bool(view.call("select_level", "Farmland")), "select Farmland")
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	var world: World = view.call("get_world")
	if session == null or sim == null or world == null:
		check(false, "BuildSession, SchoolSim and World exist after level load")
		view.free()
		return
	session.unlocks_enforced = false

	var sounds: WorldSounds = view.get("_world_sounds")
	check(sounds != null, "the world view owns a WorldSounds node")
	if sounds == null:
		view.free()
		return
	var log: Array = []
	sounds.played.connect(func(kind: String, path: String) -> void: log.append([kind, path]))

	# Placing DetentionCenter_small auto-selects it in the original, so its Select click plays.
	var mid := session.grid.corner_of(session.grid.size / 2)
	var mid_pt := Vector3(mid.x, world.start_point().y, mid.y)
	var burger := _place_building(view, "DetentionCenter_small", mid_pt)
	check(burger > 0, "placed DetentionCenter_small")
	var clicks := log.filter(func(entry: Array) -> bool: return entry[0] == "click")
	check_eq(clicks.size(), 1, "placing a building plays its Select= once")
	if clicks.size() == 1:
		check(String(clicks[0][1]).get_file().begins_with("detention_small_click"), "the DetentionCenter_small click file")
	# Building List pick, then a world click on it: Select= each time.
	view.call("_on_stats_item_selected", burger)
	check_eq(_count(log, "click"), 2, "a Building List pick plays Select=")
	check_eq(int(view.call("select_building_at", mid_pt)), burger, "a world click selects the building")
	check_eq(_count(log, "click"), 3, "a world click plays Select= too")

	# Full-screen interior: LoopWindow= starts after 2 s, and closing stops it.
	check(bool(view.call("open_interior", burger)), "open DetentionCenter_small's interior")
	_tick(sounds, 1.5)
	check_eq(_count(log, "loop"), 0, "no LoopWindow loop in the first 2 s inside")
	_tick(sounds, 1.0)
	check_eq(_count(log, "loop"), 1, "LoopWindow loops once inside, from 2 s")
	view.call("close_interior")
	check(bool(view.call("open_interior", burger)), "reopen DetentionCenter_small's interior")
	_tick(sounds, 1.0)
	view.call("close_interior")
	_tick(sounds, 3.0)
	check_eq(_count(log, "loop"), 1, "leaving before 2 s starts no second loop")

	# Create Havoc: the hurricane, 0.2 s after the click.
	check(bool(view.call("create_havoc", "hurricane")), "Create Havoc starts a hurricane")
	_tick(sounds, 0.3)
	check_eq(_count(log, "hurricane"), 1, "the hurricane plays once")

	# Student List pick: one voice per new pick, not again while the same student stays selected.
	var student_type := _student_type_with_folder(sim)
	check(student_type != null, "the import has a student model with a voice folder")
	if student_type != null:
		var student := Person.roll_student(student_type, sim.rng)
		student.id = 9001
		sim.students.append(student)
		sim.enrolled.emit(student)
		view.call("_on_stats_item_selected", student)
		_tick(sounds, 1.5)
		check_eq(_count(log, "select"), 1, "a new student pick plays one select voice")
		view.call("_on_stats_item_selected", student)
		_tick(sounds, 1.5)
		check_eq(_count(log, "select"), 1, "picking the same student again plays no voice")
		view.call("select_person", student)  # what a world click on them calls
		_tick(sounds, 1.5)
		check_eq(_count(log, "select"), 1, "a world click on the student already selected plays no voice")
		view.call("select_building", burger)
		view.call("select_person", student)
		_tick(sounds, 1.5)
		check_eq(_count(log, "select"), 2, "selecting something else and back speaks again")

	# Staff picked up with the hand: dangle while carried; cancelling the carry stops it.
	var teachers := sim.candidates("Teacher", 1)
	check(not teachers.is_empty(), "rolled a Teacher candidate")
	if not teachers.is_empty():
		var teacher: Person = teachers[0]
		check(sim.hire(teacher), "hired the Teacher")
		view.call("select_person", teacher)
		view.call("_on_stats_action", "pickUp")
		check_eq(_count(log, "dangle"), 1, "picking a staff member up starts the dangle")
		_tick(sounds, 6.0)
		check(_count(log, "dangle") >= 2, "the dangle repeats while carried")
		view.call("cancel_placement")
		var dangles := _count(log, "dangle")
		_tick(sounds, 6.0)
		check_eq(_count(log, "dangle"), dangles, "the dangle stops when the carry is cancelled")

	view.free()


func _tick(sounds: WorldSounds, seconds: float) -> void:
	var steps := roundi(seconds / _STEP)
	for _i in steps:
		sounds.tick(_STEP)
