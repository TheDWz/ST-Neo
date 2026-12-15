# gdlint: disable=max-file-lines
class_name Crowd
extends Node3D
## Manages all on-screen PersonView nodes under a World, driven by SchoolSim and NavGrid.
## Shares one loaded .glb template per person mesh path and one flipped emoticon texture.

## Thought-bubble icons by name, from <import_dir>/textures/emoticon/emoticon_<file>.png.
const _EMOTICONS := ["sad", "food", "restroom"]
const _WANDER_MIN_RADIUS := 3
const _WANDER_MAX_RADIUS := 14
const _STAFF_WANDER_MAX_RADIUS := 8
const _WANDER_ATTEMPTS := 24
const _IDLE_MIN := 1.5
const _IDLE_MAX := 4.0
const _ARRIVAL_STAGGER_MAX := 2.0
const _BREAK_STAGGER_MAX := 0.6
const _EXTERIOR_ERRAND_MIN := 3.5
const _EXTERIOR_ERRAND_MAX := 6.5
const _ENTRANCE_ERRAND_MIN := 3.5
const _ENTRANCE_ERRAND_MAX := 5.0
const _QUEUE_SPACING := 0.9
const _FOOD_ENTRANCE_CAPACITY := 4
## SodaMachine/GetFood.ini uses ActionPointType 19 (VENDING_EAT_POINT).
const _KIND_VENDING_EAT := 19
## GenericLandscaperPoint.ini uses ActionPointType 18 (LANDSCAPER_POINT).
const _KIND_LANDSCAPER := 18
const _GROUNDS_ACTION_MIN := 3.5

var _import_dir := ""
var _world: World = null
var _session: BuildSession = null
var _sim: SchoolSim = null
var _nav: NavGrid = null
var _rng := RandomNumberGenerator.new()
var _illness_rng := RandomNumberGenerator.new()

var _templates: Dictionary = {}  # glb path -> Node3D (cached, not in tree)
var _icons: Dictionary = {}  # emoticon name -> Texture2D
var _ap_defs: Dictionary = {}  # lower-case ini path -> ActionPointDef
var _building_ap_cache: Dictionary = {}  # mesh_exterior -> Array[Dictionary]
var _views: Dictionary = {}  # Person -> PersonView
var _leaving: Array[PersonView] = []
var _targets: Dictionary = {}  # target key -> Dictionary (active/waiting/en_route queue)
var _errands: Dictionary = {}  # PersonView -> Dictionary (current errand plan)
var _worker_fx: Dictionary = {}  # PersonView -> PsysEmitter (sweep dust / spray mist)
var _gate_cell := Vector2i(-1, -1)
var _last_phase := ""
var _has_next_hire_xz := false
var _next_hire_xz := Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_templates()


## Connects to `sim`, `session`, and `nav`, computes the gate cell, and spawns any existing people.
func setup(import_dir: String, world: World, session: BuildSession, sim: SchoolSim,
		nav: NavGrid, seed_value: int = 1) -> void:
	clear()
	_import_dir = import_dir
	_world = world
	_session = session
	_sim = sim
	_nav = nav
	_rng.seed = seed_value
	_illness_rng.seed = seed_value + 1
	_icons = _load_icons(_import_dir)
	var ap_root := _resolve_path(_import_dir).path_join("buildings").path_join("actionpoints")
	if not _import_dir.is_empty() and DirAccess.dir_exists_absolute(ap_root):
		_ap_defs = ActionPointDef.load_all(_import_dir)
	_gate_cell = _compute_gate_cell()
	_last_phase = _session.clock.phase()

	_sim.enrolled.connect(_on_enrolled)
	_sim.left.connect(_on_left)
	_sim.hired.connect(_on_hired)
	_sim.fired.connect(_on_fired)
	_sim.grounds.job_started.connect(_on_grounds_job_started)
	_sim.grounds.job_finished.connect(_on_grounds_job_finished)
	_session.placed.connect(_on_building_placed)
	_session.removed.connect(_on_building_removed)
	_session.relocated.connect(_on_building_relocated)
	_sim.banners.comments.outdoor_positions = _outdoor_positions

	for s in _sim.students:
		_on_enrolled(s)
	for m in _sim.staff:
		_on_hired(m)


# Where the students out on the lot are (not inside a building): Person -> Vector2, for the school's comments.
func _outdoor_positions() -> Dictionary:
	var out := {}
	for p: Person in _views:
		var view: PersonView = _views[p]
		if not p.is_staff and view.visible:
			out[p] = view.current_xz()
	return out


## Disconnects signals, removes all character nodes, and frees cached mesh templates.
func clear() -> void:
	if _sim != null:
		_sim.banners.comments.outdoor_positions = Callable()
		if _sim.enrolled.is_connected(_on_enrolled):
			_sim.enrolled.disconnect(_on_enrolled)
		if _sim.left.is_connected(_on_left):
			_sim.left.disconnect(_on_left)
		if _sim.hired.is_connected(_on_hired):
			_sim.hired.disconnect(_on_hired)
		if _sim.fired.is_connected(_on_fired):
			_sim.fired.disconnect(_on_fired)
		if _sim.grounds.job_started.is_connected(_on_grounds_job_started):
			_sim.grounds.job_started.disconnect(_on_grounds_job_started)
		if _sim.grounds.job_finished.is_connected(_on_grounds_job_finished):
			_sim.grounds.job_finished.disconnect(_on_grounds_job_finished)
	if _session != null:
		if _session.placed.is_connected(_on_building_placed):
			_session.placed.disconnect(_on_building_placed)
		if _session.removed.is_connected(_on_building_removed):
			_session.removed.disconnect(_on_building_removed)
		if _session.relocated.is_connected(_on_building_relocated):
			_session.relocated.disconnect(_on_building_relocated)

	for view: PersonView in _views.values():
		if is_instance_valid(view):
			if view.get_parent() != null:
				view.get_parent().remove_child(view)
			view.free()
	_views.clear()
	for view: PersonView in _leaving:
		if is_instance_valid(view):
			if view.get_parent() != null:
				view.get_parent().remove_child(view)
			view.free()
	_leaving.clear()
	for em: Variant in _worker_fx.values():  # untyped: freeing the views above may have freed their emitters
		if is_instance_valid(em):
			if em.get_parent() != null:
				em.get_parent().remove_child(em)
			em.free()
	_worker_fx.clear()
	_targets.clear()
	_errands.clear()
	_ap_defs.clear()
	_building_ap_cache.clear()
	_free_templates()
	_icons = {}
	_world = null
	_session = null
	_sim = null
	_nav = null
	_gate_cell = Vector2i(-1, -1)
	_last_phase = ""
	_has_next_hire_xz = false


## Sets the Godot XZ position where the next hired staff member will be dropped.
func set_next_hire_position(xz: Vector2) -> void:
	_has_next_hire_xz = true
	_next_hire_xz = xz


## Steps all characters by `game_dt` game seconds and handles class/break phase transitions.
func advance(game_dt: float) -> void:
	if _session == null or _sim == null or _nav == null:
		return
	var phase := _session.clock.phase()
	if phase != _last_phase:
		_last_phase = phase
		_on_phase_changed(phase)

	for view: PersonView in _views.values():
		if not is_instance_valid(view):
			continue
		if view.person != null and view.person.is_staff \
				and (view.state == PersonView.State.IDLE or view.state == PersonView.State.WANDERING):
			var job := _sim.grounds.job_of(view.person)
			if not job.is_empty():
				_start_grounds_job(view, job)
		if view.step(game_dt):
			_on_view_finished(view, phase)
		# Only the cells a walk enters count, not the one it starts on: a reloaded school then wears the same.
		if not view.is_moving():
			view.last_cell = PersonView.NO_CELL
		else:
			var cell := _session.grid.cell_at(view.current_xz())
			if view.last_cell != cell:
				if view.last_cell != PersonView.NO_CELL:
					_sim.grounds.stepped_on(cell)
				view.last_cell = cell
		if _worker_fx.has(view):
			var em := _worker_fx[view] as PsysEmitter
			if is_instance_valid(em) and game_dt > 0.0:
				em.step(game_dt)
		view.sync_illness(_import_dir, _illness_rng, game_dt)

	for i in range(_leaving.size() - 1, -1, -1):
		var view := _leaving[i]
		if not is_instance_valid(view):
			_leaving.remove_at(i)
			continue
		if view.step(game_dt):
			_leaving.remove_at(i)
			if view.get_parent() != null:
				view.get_parent().remove_child(view)
			view.free()


## Each person's place and doing, and the dice. Walking paths, queues and animations are not saved:
## from_dict() rebuilds them from the place and the school's state.
func to_dict() -> Dictionary:
	var people: Array = []
	for p: Person in _views:
		var view := _views[p] as PersonView
		var xz := view.current_xz()
		people.append({"id": p.id, "x": xz.x, "z": xz.y, "state": int(view.state),
				"room": view.target_room_id, "wait": view.wait_time})
	return {"rng": SaveGame.rng_to_dict(_rng), "illness_rng": SaveGame.rng_to_dict(_illness_rng), "people": people}


## Puts every student and staff member of the (already restored) sim on the lot where `d` had them.
func from_dict(d: Dictionary) -> void:
	SaveGame.rng_from_dict(_rng, d["rng"])
	SaveGame.rng_from_dict(_illness_rng, d["illness_rng"])
	var saved := {}
	for e: Dictionary in d["people"]:
		saved[int(e["id"])] = e
	var phase := _session.clock.phase()
	_last_phase = phase  # the clock was restored after setup(); don't mistake that for a phase change
	for p: Person in _sim.students + _sim.staff:
		if _views.has(p):
			continue
		var e: Dictionary = saved.get(p.id, {})
		var view := _spawn_view(p, Vector2(float(e["x"]), float(e["z"])) if not e.is_empty() else _spawn_xz())
		_restore_view(view, e, phase)


# What a person was doing, redone from where they stand: a grounds job, class, an errand, or idling.
func _restore_view(view: PersonView, e: Dictionary, phase: String) -> void:
	var p := view.person
	var state := int(e.get("state", PersonView.State.IDLE))
	var room := int(e.get("room", 0))
	var job := _sim.grounds.job_of(p) if p.is_staff else {}
	if not job.is_empty():
		_start_grounds_job(view, job)
	elif state == PersonView.State.IN_CLASS and phase == "class" and room > 0 and _sim.classroom_of(p) == room:
		view.state = PersonView.State.IN_CLASS
		view.target_room_id = room
		view.set_inside(true)
	elif state in [PersonView.State.WALKING_TO_ERRAND, PersonView.State.QUEUING_ERRAND,
			PersonView.State.USING_ERRAND, PersonView.State.IN_ERRAND] and phase == "break" \
			and p.goal_building > 0 and not p.goal_kind.is_empty() and _session.def_of(p.goal_building) != null:
		_start_errand(view, p.goal_building, p.goal_kind, 0.0)
	elif state == PersonView.State.IDLE and not e.is_empty():
		view.state = PersonView.State.IDLE
		view.wait_time = float(e["wait"])
	else:
		_resume_after_errand(view, phase)


## Returns the PersonView for `p`, or null if absent.
func view_of(p: Person) -> PersonView:
	return _views.get(p, null) as PersonView


## Drops a staff member on the lot and resumes their scheduled work from the drop point.
func relocate_staff(member: Person, cell: Vector2i) -> bool:
	var view := view_of(member)
	if view == null or not member.is_staff or not _session.walkable(cell):
		return false
	_release_errand(view, false)
	view.set_inside(false)
	view.place_at(_cell_centre(cell))
	_resume_after_errand(view, _session.clock.phase())
	var job := _sim.grounds.job_of(member)
	if not job.is_empty():
		_start_grounds_job(view, job)
	return true


## Returns all active student PersonView nodes.
func student_views() -> Array[PersonView]:
	var out: Array[PersonView] = []
	for p: Person in _views:
		if not p.is_staff:
			out.append(_views[p] as PersonView)
	return out


## Returns all active staff PersonView nodes.
func staff_views() -> Array[PersonView]:
	var out: Array[PersonView] = []
	for p: Person in _views:
		if p.is_staff:
			out.append(_views[p] as PersonView)
	return out


## Returns the loaded template Node3D for `type`, or null if missing. Shared across people of a type.
func duplicate_model_for(type: PersonType) -> Node3D:
	if type == null:
		return null
	var glb := PeopleCatalog.glb_path(_import_dir, type)
	if glb.is_empty():
		return null
	var tmpl := _template_for(glb)
	return tmpl.duplicate() as Node3D if tmpl != null else null


## Loads and caches a character model template in `cache` (glb path -> Node3D) and returns a
## duplicate for `type`, or null if missing. Shared by Crowd and InteriorOccupants.
static func duplicate_model_from_cache(import_dir: String, type: PersonType, cache: Dictionary) -> Node3D:
	if type == null or import_dir.is_empty():
		return null
	var glb := PeopleCatalog.glb_path(import_dir, type)
	if glb.is_empty():
		return null
	var tmpl: Node3D = null
	if cache.has(glb):
		tmpl = cache[glb] as Node3D
	elif FileAccess.file_exists(glb):
		tmpl = MeshBuilder.load_glb(glb)
		cache[glb] = tmpl
	else:
		cache[glb] = null
	return tmpl.duplicate() as Node3D if tmpl != null else null


## Frees all cached template Node3D instances stored in `cache` and clears the dictionary.
static func free_template_cache(cache: Dictionary) -> void:
	for key in cache:
		var tmpl: Variant = cache[key]
		if tmpl is Node and is_instance_valid(tmpl):
			(tmpl as Node).free()
	cache.clear()


## Returns the loaded ActionPointDef map (lower-case ini path -> ActionPointDef).
func get_action_point_defs() -> Dictionary:
	return _ap_defs


func _on_enrolled(student: Person) -> void:
	if _views.has(student) or _world == null or _session == null:
		return
	var view := _spawn_view(student, _spawn_xz())
	var stagger := _rng.randf_range(0.0, _ARRIVAL_STAGGER_MAX)
	var phase := _session.clock.phase()
	var room_id := _sim.classroom_of(student)
	if phase == "class" and room_id > 0:
		_send_from_gate_to_class(view, room_id, stagger)
	else:
		_send_from_gate_to_wander(view, stagger)


func _on_left(student: Person) -> void:
	if not _views.has(student):
		return
	var view := _views[student] as PersonView
	_views.erase(student)
	if not is_instance_valid(view):
		return
	view.clear_illness_emitter()
	_release_errand(view, true)
	if view.state == PersonView.State.IN_CLASS:
		view.set_inside(false)
		var door := _nav.entrance_cell(view.target_room_id)
		if door.x >= 0:
			view.place_at(_cell_centre(door))
	view.state = PersonView.State.LEAVING
	view.target_room_id = 0
	view.wait_time = 0.0
	var pts := _route_from_current(view, _gate_cell)
	pts.append(_spawn_xz())
	view.set_path(pts)
	_leaving.append(view)


func _on_hired(member: Person) -> void:
	if _views.has(member) or _world == null or _session == null:
		return
	var drop_xz := _next_hire_xz if _has_next_hire_xz else _cell_centre(_gate_cell)
	_has_next_hire_xz = false
	var view := _spawn_view(member, drop_xz)
	var phase := _session.clock.phase()
	var room_id := _sim.classroom_of(member)
	var job := _sim.grounds.job_of(member)
	if not job.is_empty():
		_start_grounds_job(view, job)
	elif phase == "class" and room_id > 0:
		_send_to_class(view, room_id, 0.0)
	else:
		_start_wander(view, _rng.randf_range(0.2, 1.0))


func _on_fired(member: Person) -> void:
	if not _views.has(member):
		return
	var view := _views[member] as PersonView
	_views.erase(member)
	_clear_worker_fx(view)
	_errands.erase(view)
	if is_instance_valid(view):
		if view.get_parent() != null:
			view.get_parent().remove_child(view)
		view.free()


func _on_building_placed(_id: int) -> void:
	if _session == null or _sim == null:
		return
	if _session.clock.phase() == "class":
		for p: Person in _views:
			var view := _views[p] as PersonView
			if view.state == PersonView.State.IN_CLASS or view.state == PersonView.State.WALKING_TO_CLASS:
				continue
			var room_id := _sim.classroom_of(p)
			if room_id > 0:
				_send_to_class(view, room_id, 0.0)


func _on_building_removed(id: int, _refund: int) -> void:
	if _session == null or _sim == null:
		return
	for p: Person in _views:
		var view := _views[p] as PersonView
		if view.target_room_id == id:
			view.target_room_id = 0
			if view.state == PersonView.State.IN_CLASS:
				view.set_inside(false)
				var safe := _nav.nearest_walkable(_session.grid.cell_at(view.current_xz()))
				if safe.x >= 0:
					view.place_at(_cell_centre(safe))
			_start_wander(view, 0.0)
		elif view.errand_building_id == id:
			var was_inside := view.state == PersonView.State.IN_ERRAND
			_clear_worker_fx(view)
			_errands.erase(view)
			view.errand_building_id = 0
			view.errand_kind = ""
			view.queue_facing = Vector2.ZERO
			view.clear_action()
			if was_inside:
				view.set_inside(false)
				var safe := _nav.nearest_walkable(_session.grid.cell_at(view.current_xz()))
				if safe.x >= 0:
					view.place_at(_cell_centre(safe))
			_start_wander(view, 0.0)
	for key: Variant in _targets.keys():
		var target := _targets[key] as Dictionary
		if int(target.get("building_id", 0)) == id:
			_targets.erase(key)


func _on_building_relocated(id: int) -> void:
	# The old entrances and queued action points are invalid after a move.
	_on_building_removed(id, 0)
	_on_building_placed(id)
	for member: Person in _sim.staff:
		var job := _sim.grounds.job_of(member)
		var view := view_of(member)
		if view != null and int(job.get("building_id", 0)) == id:
			_start_grounds_job(view, job)


func _on_phase_changed(phase: String) -> void:
	if phase == "class":
		for p: Person in _views:
			var view := _views[p] as PersonView
			if _is_grounds_errand(view):
				continue
			var had_errand := _errands.has(view) or view.errand_building_id > 0 \
					or view.state == PersonView.State.WALKING_TO_ERRAND \
					or view.state == PersonView.State.QUEUING_ERRAND \
					or view.state == PersonView.State.USING_ERRAND \
					or view.state == PersonView.State.IN_ERRAND
			if had_errand:
				_release_errand(view, true, false)
			var room_id := _sim.classroom_of(p)
			if room_id > 0 and view.state != PersonView.State.IN_CLASS:
				_send_to_class(view, room_id, 0.0)
			elif had_errand:
				_start_wander(view, 0.0)
		_targets.clear()
		_erase_non_grounds_errands()
	else:
		_targets.clear()
		_erase_non_grounds_errands()
		for p: Person in _views:
			var view := _views[p] as PersonView
			if _is_grounds_errand(view):
				continue
			var stagger := _rng.randf_range(0.0, _BREAK_STAGGER_MAX)
			var exited_class := false
			if _is_teacher(p) and view.target_room_id > 0:
				continue  # the original's teachers spend the break at their room's TEACHER_IDLE point
			if view.state == PersonView.State.IN_CLASS or view.state == PersonView.State.WALKING_TO_CLASS:
				var exit_room := view.target_room_id
				if view.state == PersonView.State.IN_CLASS:
					view.set_inside(false)
					var door := _nav.entrance_cell(exit_room)
					if door.x >= 0:
						view.place_at(_cell_centre(door))
				view.target_room_id = 0
				exited_class = true
			if not p.is_staff and p.goal_building > 0 and not p.goal_kind.is_empty() \
					and _session.def_of(p.goal_building) != null:
				_start_errand(view, p.goal_building, p.goal_kind, stagger)
			elif exited_class:
				_start_wander(view, stagger)


func _on_view_finished(view: PersonView, phase: String) -> void:
	match view.state:
		PersonView.State.WALKING_TO_CLASS:
			var room_id := _sim.classroom_of(view.person)
			if (phase == "class" or _is_teacher(view.person)) and room_id > 0 and room_id == view.target_room_id:
				view.state = PersonView.State.IN_CLASS
				view.set_inside(true)
			else:
				view.target_room_id = 0
				_start_wander(view, 0.0)
		PersonView.State.WALKING_TO_ERRAND:
			_on_errand_arrived(view, phase)
		PersonView.State.USING_ERRAND, PersonView.State.IN_ERRAND:
			_on_errand_used(view, phase)
		PersonView.State.WANDERING:
			if phase == "class":
				var room_id := _sim.classroom_of(view.person)
				if room_id > 0:
					_send_to_class(view, room_id, 0.0)
					return
			if _is_teacher(view.person):
				_start_wander(view, 0.0)  # a teacher with nowhere to be keeps walking (oracle); no stops
				return
			view.state = PersonView.State.IDLE
			view.wait_time = _rng.randf_range(_IDLE_MIN, _IDLE_MAX)
			view.clear_path()
		PersonView.State.IDLE:
			if phase == "class":
				var room_id := _sim.classroom_of(view.person)
				if room_id > 0:
					_send_to_class(view, room_id, 0.0)
					return
			_start_wander(view, 0.0)


func _spawn_view(p: Person, xz: Vector2) -> PersonView:
	var view := PersonView.new()
	var model := duplicate_model_for(p.type)
	view.setup(p, model, _world.ground_height(), _icons)
	if model != null and not _import_dir.is_empty():
		view.attach_sounds(SoundTriggers.for_mesh(_import_dir, p.type.mesh), _import_dir)
	view.place_at(xz)
	add_child(view)
	_views[p] = view
	return view


func _send_from_gate_to_class(view: PersonView, room_id: int, delay: float) -> void:
	var door := _nav.entrance_cell(room_id)
	if door.x < 0:
		_send_from_gate_to_wander(view, delay)
		return
	view.state = PersonView.State.WALKING_TO_CLASS
	view.target_room_id = room_id
	view.wait_time = delay
	view.set_path(_route_from_gate(door))


func _send_from_gate_to_wander(view: PersonView, delay: float) -> void:
	var dest := _pick_wander_cell(_gate_cell)
	view.state = PersonView.State.WANDERING
	view.target_room_id = 0
	view.wait_time = delay
	view.set_path(_route_from_gate(dest))


func _send_to_class(view: PersonView, room_id: int, delay: float) -> void:
	var door := _nav.entrance_cell(room_id)
	if door.x < 0:
		_start_wander(view, delay)
		return
	view.state = PersonView.State.WALKING_TO_CLASS
	view.target_room_id = room_id
	view.wait_time = delay
	view.set_path(_route_from_current(view, door))


func _start_wander(view: PersonView, delay: float) -> void:
	var cur_cell := _session.grid.cell_at(view.current_xz())
	var max_r := _STAFF_WANDER_MAX_RADIUS if _is_non_teacher_staff(view.person) else _WANDER_MAX_RADIUS
	var dest := _pick_wander_cell(cur_cell, max_r)
	view.state = PersonView.State.WANDERING
	view.target_room_id = 0
	view.errand_building_id = 0
	view.errand_kind = ""
	view.queue_facing = Vector2.ZERO
	view.wait_time = delay
	view.set_path(_route_from_current(view, dest))


func _is_non_teacher_staff(p: Person) -> bool:
	if p == null or not p.is_staff:
		return false
	return p.type == null or p.type.role.to_lower() != "teacher"


func _is_teacher(p: Person) -> bool:
	return p != null and p.is_staff and p.type != null and p.type.role.to_lower() == "teacher"


func _start_errand(view: PersonView, building_id: int, kind: String, delay: float) -> void:
	_release_errand(view, false)
	var def := _session.def_of(building_id)
	if def == null:
		_start_wander(view, delay)
		return
	var target: Dictionary = {}
	var has_eat_followup := false
	if kind == "wee":
		var outdoor_piss := _matching_points(def, [ActionPointDef.Kind.PISS], true)
		var all_piss := _matching_points(def, [ActionPointDef.Kind.PISS], false)
		if not outdoor_piss.is_empty():
			target = _pick_point_target(building_id, outdoor_piss)
		else:
			target = _get_or_create_entrance_target(building_id, maxi(1, all_piss.size()))
	elif kind == "eat":
		var buy_pts := _matching_points(def, [ActionPointDef.Kind.BUY_FOOD, _KIND_VENDING_EAT], false)
		var eat_pts := _matching_points(def, [ActionPointDef.Kind.EAT], false)
		if not buy_pts.is_empty():
			target = _pick_point_target(building_id, buy_pts)
			has_eat_followup = not eat_pts.is_empty()
		elif not eat_pts.is_empty():
			target = _pick_point_target(building_id, eat_pts)
		else:
			target = _get_or_create_entrance_target(building_id, _FOOD_ENTRANCE_CAPACITY)
	if target.is_empty():
		_start_wander(view, delay)
		return
	_dispatch_to_target(view, building_id, kind, 0, has_eat_followup, target, delay)


func _dispatch_to_target(view: PersonView, building_id: int, kind: String, stage: int,
		has_eat_followup: bool, target: Dictionary, delay: float) -> void:
	var en_route: Array = target["en_route"]
	if not en_route.has(view):
		en_route.append(view)
	_errands[view] = {
		"building_id": building_id,
		"kind": kind,
		"stage": stage,
		"target_key": String(target["key"]),
		"has_eat_followup": has_eat_followup,
	}
	view.state = PersonView.State.WALKING_TO_ERRAND
	view.target_room_id = 0
	view.errand_building_id = building_id
	view.errand_kind = kind
	view.queue_facing = target["facing"] as Vector2
	view.wait_time = delay
	var active: Array = target["active"]
	var waiting: Array = target["waiting"]
	var cap := int(target["capacity"])
	var ahead := active.size() + waiting.size() + (en_route.size() - 1)
	if ahead < cap:
		view.set_path(_route_to_point(view, target["approach_cell"] as Vector2i, target["pos"] as Vector2))
	else:
		var slot_xz := _queue_slot_xz(target, ahead - cap + 1)
		view.set_path(_route_to_queue_slot(view, slot_xz))


func _on_errand_arrived(view: PersonView, phase: String) -> void:
	if _is_grounds_errand(view):
		_begin_grounds_action(view)
		return
	if not _errands.has(view) or phase != "break":
		_release_errand(view, false)
		_resume_after_errand(view, phase)
		return
	var errand := _errands[view] as Dictionary
	var target_key := String(errand["target_key"])
	if not _targets.has(target_key):
		_release_errand(view, false)
		_resume_after_errand(view, phase)
		return
	var target := _targets[target_key] as Dictionary
	var en_route: Array = target["en_route"]
	en_route.erase(view)
	var active: Array = target["active"]
	var waiting: Array = target["waiting"]
	var cap := int(target["capacity"])
	if active.has(view):
		_begin_using_target(view, target)
		return
	if active.size() < cap:
		active.append(view)
		var dest := target["pos"] as Vector2
		if view.current_xz().distance_to(dest) > 0.35:
			view.state = PersonView.State.WALKING_TO_ERRAND
			view.set_path(_route_to_point(view, target["approach_cell"] as Vector2i, dest))
		else:
			_begin_using_target(view, target)
		return
	if not waiting.has(view):
		waiting.append(view)
	var slot := waiting.find(view) + 1
	var slot_xz := _queue_slot_xz(target, slot)
	view.state = PersonView.State.QUEUING_ERRAND
	view.queue_facing = target["facing"] as Vector2
	if view.current_xz().distance_to(slot_xz) > 0.15:
		view.set_path(_route_to_queue_slot(view, slot_xz))
	else:
		view.clear_path()
		view.face_direction(target["facing"] as Vector2)


func _begin_using_target(view: PersonView, target: Dictionary) -> void:
	if bool(target["is_entrance"]):
		view.state = PersonView.State.IN_ERRAND
		view.set_inside(true)
		view.wait_time = _rng.randf_range(_ENTRANCE_ERRAND_MIN, _ENTRANCE_ERRAND_MAX)
	else:
		view.place_at(target["pos"] as Vector2)
		view.state = PersonView.State.USING_ERRAND
		var ap := target["def"] as ActionPointDef
		var clip := _pick_weighted_animation(ap)
		var clip_len := view.clip_duration(clip)
		var dur := clampf(clip_len, _EXTERIOR_ERRAND_MIN, _EXTERIOR_ERRAND_MAX) if clip_len > 0.0 \
				else _rng.randf_range(_EXTERIOR_ERRAND_MIN, _EXTERIOR_ERRAND_MAX)
		view.start_action(clip, dur, target["facing"] as Vector2)


func _on_errand_used(view: PersonView, phase: String) -> void:
	if _is_grounds_errand(view):
		_clear_worker_fx(view)
		_errands.erase(view)
		view.errand_building_id = 0
		view.errand_kind = ""
		view.queue_facing = Vector2.ZERO
		view.clear_action()
		var next_job := _sim.grounds.job_of(view.person)
		if not next_job.is_empty():
			_start_grounds_job(view, next_job)
		else:
			_start_wander(view, 0.0)
		return
	var errand: Dictionary = _errands.get(view, {})
	var target_key := String(errand.get("target_key", ""))
	var target: Dictionary = _targets.get(target_key, {})
	if view.state == PersonView.State.IN_ERRAND:
		view.set_inside(false)
		if not target.is_empty():
			view.place_at(target["pos"] as Vector2)
	if not target.is_empty():
		(target["active"] as Array).erase(view)
		_advance_queue(target)
	if not errand.is_empty() and int(errand.get("stage", 0)) == 0 \
			and bool(errand.get("has_eat_followup", false)) and phase == "break":
		var building_id := int(errand["building_id"])
		var def := _session.def_of(building_id)
		if def != null:
			var eat_pts := _matching_points(def, [ActionPointDef.Kind.EAT], false)
			if not eat_pts.is_empty():
				var eat_target := _pick_point_target(building_id, eat_pts)
				if not eat_target.is_empty():
					_dispatch_to_target(view, building_id, String(errand["kind"]), 1, false, eat_target, 0.0)
					return
	_errands.erase(view)
	view.errand_building_id = 0
	view.errand_kind = ""
	view.queue_facing = Vector2.ZERO
	view.clear_action()
	_resume_after_errand(view, phase)


func _resume_after_errand(view: PersonView, phase: String) -> void:
	if phase == "class":
		var room_id := _sim.classroom_of(view.person)
		if room_id > 0:
			_send_to_class(view, room_id, 0.0)
			return
	_start_wander(view, 0.0)


func _release_errand(view: PersonView, reveal_if_inside: bool, advance_waiting: bool = true) -> void:
	_clear_worker_fx(view)
	var was_inside := view.state == PersonView.State.IN_ERRAND
	var errand: Dictionary = _errands.get(view, {})
	var target_key := String(errand.get("target_key", ""))
	var target: Dictionary = _targets.get(target_key, {})
	_errands.erase(view)
	view.errand_building_id = 0
	view.errand_kind = ""
	view.queue_facing = Vector2.ZERO
	view.clear_action()
	if was_inside and reveal_if_inside:
		view.set_inside(false)
		if not target.is_empty():
			view.place_at(target["pos"] as Vector2)
		else:
			var safe := _nav.nearest_walkable(_session.grid.cell_at(view.current_xz()))
			if safe.x >= 0:
				view.place_at(_cell_centre(safe))
	if not target.is_empty():
		(target["en_route"] as Array).erase(view)
		var was_active := (target["active"] as Array).has(view)
		var was_waiting := (target["waiting"] as Array).has(view)
		(target["active"] as Array).erase(view)
		(target["waiting"] as Array).erase(view)
		if advance_waiting and (was_active or was_waiting):
			_advance_queue(target)


func _advance_queue(target: Dictionary) -> void:
	var active: Array = target["active"]
	var waiting: Array = target["waiting"]
	var cap := int(target["capacity"])
	while active.size() < cap and not waiting.is_empty():
		var next_view := waiting.pop_front() as PersonView
		if not is_instance_valid(next_view):
			continue
		active.append(next_view)
		next_view.state = PersonView.State.WALKING_TO_ERRAND
		next_view.set_path(_route_to_point(next_view, target["approach_cell"] as Vector2i, target["pos"] as Vector2))
	for i in waiting.size():
		var wv := waiting[i] as PersonView
		if not is_instance_valid(wv):
			continue
		var slot_xz := _queue_slot_xz(target, i + 1)
		wv.queue_facing = target["facing"] as Vector2
		if wv.current_xz().distance_to(slot_xz) > 0.15:
			wv.set_path(_route_to_queue_slot(wv, slot_xz))
		else:
			wv.face_direction(target["facing"] as Vector2)


func _exterior_points_for(def: BuildingDef) -> Array[Dictionary]:
	if def == null or def.mesh_exterior.is_empty():
		return []
	if _building_ap_cache.has(def.mesh_exterior):
		return _building_ap_cache[def.mesh_exterior] as Array[Dictionary]
	var out: Array[Dictionary] = []
	var glb := BuildingCatalog.glb_path(_session.import_dir, def.mesh_exterior)
	if not glb.is_empty():
		var nodes_path := glb.get_basename() + ".nodes.json"
		if FileAccess.file_exists(nodes_path):
			var unwalkable := Footprint.load_nodes(nodes_path, "unwalkable").rects
			var idx := 0
			for entry: Dictionary in ActionPointDef.points_in(nodes_path):
				var ap: ActionPointDef = _ap_defs.get(String(entry["def_path"])) as ActionPointDef
				if ap == null:
					continue
				var local_xf := entry["transform"] as Transform3D
				var local_xz := Vector2(local_xf.origin.x, local_xf.origin.z)
				var inside := false
				for r: Rect2 in unwalkable:
					if r.has_point(local_xz):
						inside = true
						break
				out.append({
					"index": idx,
					"kind": int(ap.kind),
					"def": ap,
					"local_xf": local_xf,
					"inside_unwalkable": inside,
				})
				idx += 1
	_building_ap_cache[def.mesh_exterior] = out
	return out


func _matching_points(def: BuildingDef, kinds: Array[int], outdoor_only: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pt: Dictionary in _exterior_points_for(def):
		if not kinds.has(int(pt["kind"])):
			continue
		if outdoor_only and bool(pt["inside_unwalkable"]):
			continue
		out.append(pt)
	return out


func _pick_point_target(building_id: int, points: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var best_load := 1 << 30
	for pt: Dictionary in points:
		var target := _get_or_create_point_target(building_id, pt)
		if target.is_empty():
			continue
		var load_count := (target["active"] as Array).size() \
				+ (target["waiting"] as Array).size() \
				+ (target["en_route"] as Array).size()
		if load_count < best_load:
			best_load = load_count
			best = target
	return best


func _get_or_create_point_target(building_id: int, pt: Dictionary) -> Dictionary:
	var key := "%d:pt:%d" % [building_id, int(pt["index"])]
	if _targets.has(key):
		return _targets[key] as Dictionary
	var node := _session.node_of(building_id)
	if node == null:
		return {}
	var bxf := _global_transform_of(node)
	var world_xf := bxf * (pt["local_xf"] as Transform3D)
	var pos := Vector2(world_xf.origin.x, world_xf.origin.z)
	var facing := Vector2(world_xf.basis.x.x, world_xf.basis.x.z)
	if facing.length_squared() < 1e-6:
		facing = _inward_direction(building_id, pos)
	else:
		facing = facing.normalized()
	var pt_cell := _session.grid.cell_at(pos)
	var door := _nav.entrance_cell(building_id)
	var approach := Vector2i(-1, -1)
	if _session.grid.in_bounds(pt_cell) and (_session.walkable(pt_cell) or pt_cell == door):
		approach = pt_cell
	elif door.x >= 0 and _cell_centre(door).distance_to(pos) <= 2.5:
		approach = door
	else:
		approach = _nav.nearest_walkable(pt_cell)
	if approach.x < 0:
		return {}
	var target := {
		"key": key,
		"building_id": building_id,
		"is_entrance": false,
		"pos": pos,
		"facing": facing,
		"approach_cell": approach,
		"def": pt["def"] as ActionPointDef,
		"capacity": 1,
		"active": [] as Array[PersonView],
		"waiting": [] as Array[PersonView],
		"en_route": [] as Array[PersonView],
	}
	_targets[key] = target
	return target


func _get_or_create_entrance_target(building_id: int, capacity: int) -> Dictionary:
	var key := "%d:door" % building_id
	if _targets.has(key):
		return _targets[key] as Dictionary
	var door := _nav.entrance_cell(building_id)
	if door.x < 0:
		return {}
	var door_xz := _cell_centre(door)
	var facing := _inward_direction(building_id, door_xz)
	var target := {
		"key": key,
		"building_id": building_id,
		"is_entrance": true,
		"pos": door_xz,
		"facing": facing,
		"approach_cell": door,
		"def": null,
		"capacity": maxi(1, capacity),
		"active": [] as Array[PersonView],
		"waiting": [] as Array[PersonView],
		"en_route": [] as Array[PersonView],
	}
	_targets[key] = target
	return target


func _is_grounds_errand(view: PersonView) -> bool:
	return _errands.has(view) and bool((_errands[view] as Dictionary).get("grounds", false))


func _erase_non_grounds_errands() -> void:
	for v: PersonView in _errands.keys():
		if not bool((_errands[v] as Dictionary).get("grounds", false)):
			_errands.erase(v)


func _on_grounds_job_started(worker: Person, job: Dictionary) -> void:
	if not _views.has(worker):
		return
	var view := _views[worker] as PersonView
	if is_instance_valid(view):
		_start_grounds_job(view, job)


func _on_grounds_job_finished(worker: Person, _job: Dictionary) -> void:
	if not _views.has(worker):
		return
	var view := _views[worker] as PersonView
	if not is_instance_valid(view) or not _is_grounds_errand(view):
		return
	# Keep playing briefly if still walking or let the next job take over; if no next job, wander.
	var next_job := _sim.grounds.job_of(worker)
	if not next_job.is_empty():
		_start_grounds_job(view, next_job)
	elif view.state == PersonView.State.WALKING_TO_ERRAND:
		_release_errand(view, false)
		_start_wander(view, 0.0)


func _start_grounds_job(view: PersonView, job: Dictionary) -> void:
	_release_errand(view, false)
	var kind := String(job.get("kind", ""))
	var pos := view.current_xz()
	var facing := Vector2(1.0, 0.0)
	var approach := Vector2i(-1, -1)
	var clip := "Sweep"
	var building_id := 0

	if kind == "sweep":
		var cell: Vector2i = job["cell"]
		pos = _cell_centre(cell)
		approach = cell if _session.walkable(cell) else _nav.nearest_walkable(cell)
		var delta := pos - view.current_xz()
		if delta.length_squared() > 1e-4:
			facing = delta.normalized()
		clip = "Sweep"
	elif kind == "clean" or kind == "spray":
		building_id = int(job.get("building_id", 0))
		var def := _session.def_of(building_id)
		var node := _session.node_of(building_id)
		if def == null or node == null:
			_start_wander(view, 0.0)
			return
		var ap_kind := ActionPointDef.Kind.CLEAN if kind == "clean" else _KIND_LANDSCAPER
		var pts := _matching_points(def, [ap_kind], false)
		if not pts.is_empty():
			var pt := pts[0]
			var world_xf := _global_transform_of(node) * (pt["local_xf"] as Transform3D)
			pos = Vector2(world_xf.origin.x, world_xf.origin.z)
			var f := Vector2(world_xf.basis.x.x, world_xf.basis.x.z)
			facing = f.normalized() if f.length_squared() > 1e-6 else _inward_direction(building_id, pos)
			var pt_cell := _session.grid.cell_at(pos)
			approach = pt_cell if _session.walkable(pt_cell) else _nav.nearest_walkable(pt_cell)
			var ap_clip := _pick_weighted_animation(pt["def"] as ActionPointDef)
			if not ap_clip.is_empty():
				clip = ap_clip
			else:
				clip = "Clean" if kind == "clean" else "Spray_High"
		else:
			var center_xz := Vector2(node.position.x, node.position.z)
			approach = _nav.nearest_walkable(_session.grid.cell_at(center_xz))
			if approach.x < 0:
				_start_wander(view, 0.0)
				return
			pos = _cell_centre(approach)
			facing = _inward_direction(building_id, pos)
			if kind == "clean":
				clip = "Clean" if not view.find_clip("Clean").is_empty() else "Sweep"
			else:
				clip = "Spray_Low" if def.group == "decorative/bushes" else "Spray_High"
	else:
		return

	if approach.x < 0:
		_start_wander(view, 0.0)
		return

	_errands[view] = {
		"grounds": true,
		"kind": kind,
		"building_id": building_id,
		"pos": pos,
		"facing": facing,
		"clip": clip,
	}
	view.state = PersonView.State.WALKING_TO_ERRAND
	view.target_room_id = 0
	view.errand_building_id = building_id
	view.errand_kind = kind
	view.queue_facing = facing
	view.wait_time = 0.0
	if view.current_xz().distance_to(pos) <= 0.45:
		_begin_grounds_action(view)
	else:
		view.set_path(_route_to_point(view, approach, pos))


func _begin_grounds_action(view: PersonView) -> void:
	if not _is_grounds_errand(view):
		return
	var errand := _errands[view] as Dictionary
	var kind := String(errand["kind"])
	var pos := errand["pos"] as Vector2
	var facing := errand["facing"] as Vector2
	var clip := String(errand["clip"])
	view.place_at(pos)
	view.state = PersonView.State.USING_ERRAND
	var job := _sim.grounds.job_of(view.person)
	var dur := maxf(_GROUNDS_ACTION_MIN, float(job.get("time_left", _GROUNDS_ACTION_MIN)))
	view.start_action(clip, dur, facing)
	_spawn_worker_fx(view, kind)


func _spawn_worker_fx(view: PersonView, kind: String) -> void:
	_clear_worker_fx(view)
	if _import_dir.is_empty():
		return
	var stem := ""
	var local_pos := Vector3.ZERO
	if kind == "sweep":
		stem = "janitordust"
		local_pos = Vector3(0.55, 0.15, 0.0)
	elif kind == "spray":
		stem = "chemicalspray"
		local_pos = Vector3(0.55, 1.35, 0.0)
	if stem.is_empty():
		return
	var em := Psys.create_emitter(_import_dir, stem, {"range": 0.0}, true, _rng)
	if em == null:
		return
	em.position = local_pos
	view.add_child(em)
	_worker_fx[view] = em


func _clear_worker_fx(view: PersonView) -> void:
	if not _worker_fx.has(view):
		return
	var em := _worker_fx[view] as PsysEmitter
	_worker_fx.erase(view)
	if is_instance_valid(em):
		if em.get_parent() != null:
			em.get_parent().remove_child(em)
		em.free()


func _inward_direction(building_id: int, from_xz: Vector2) -> Vector2:
	var def := _session.def_of(building_id)
	var node := _session.node_of(building_id)
	if def != null and node != null:
		var fp := _session.footprint(def)
		if not fp.is_empty():
			var c := fp.bounds().get_center()
			var cw := _global_transform_of(node) * Vector3(c.x, 0.0, c.y)
			var d := Vector2(cw.x, cw.z) - from_xz
			if d.length_squared() > 1e-6:
				return d.normalized()
	return Vector2(0.0, -1.0)


func _queue_slot_xz(target: Dictionary, slot: int) -> Vector2:
	var base := target["pos"] as Vector2
	var facing := target["facing"] as Vector2
	var back := -facing if facing.length_squared() >= 1e-6 else Vector2(0.0, 1.0)
	var side := Vector2(-back.y, back.x)
	var door := _nav.entrance_cell(int(target["building_id"]))
	var ideal := base + back * (float(slot) * _QUEUE_SPACING)
	var candidates: Array[Vector2] = [
		ideal,
		ideal + side * _QUEUE_SPACING,
		ideal - side * _QUEUE_SPACING,
		ideal + side * (_QUEUE_SPACING * 2.0),
		ideal - side * (_QUEUE_SPACING * 2.0),
	]
	for cand in candidates:
		var cell := _session.grid.cell_at(cand)
		if _session.grid.in_bounds(cell) and (_session.walkable(cell) or cell == door):
			return cand
	var fallback := _nav.nearest_walkable(_session.grid.cell_at(ideal))
	return _cell_centre(fallback) if fallback.x >= 0 else base


func _route_to_point(view: PersonView, approach_cell: Vector2i, dest_xz: Vector2) -> PackedVector2Array:
	var cur := view.current_xz()
	if cur.distance_to(dest_xz) <= 1.8:
		return PackedVector2Array([dest_xz])
	var pts := _route_from_current(view, approach_cell)
	if pts.is_empty() or pts[pts.size() - 1].distance_to(dest_xz) > 0.05:
		pts.append(dest_xz)
	return pts


func _route_to_queue_slot(view: PersonView, slot_xz: Vector2) -> PackedVector2Array:
	var cur := view.current_xz()
	if cur.distance_to(slot_xz) <= 1.8:
		return PackedVector2Array([slot_xz])
	var slot_cell := _session.grid.cell_at(slot_xz)
	var dest_cell := slot_cell if _session.walkable(slot_cell) \
			else _nav.nearest_walkable(slot_cell)
	var pts := _route_from_current(view, dest_cell)
	if pts.is_empty() or pts[pts.size() - 1].distance_to(slot_xz) > 0.05:
		pts.append(slot_xz)
	return pts


func _pick_weighted_animation(ap: ActionPointDef) -> String:
	if ap == null or ap.animations.is_empty():
		return ""
	var total := 0
	for entry: Dictionary in ap.animations:
		var n := String(entry.get("name", ""))
		var w := maxi(0, int(entry.get("weight", 0)))
		if not n.is_empty() and w > 0:
			total += w
	if total <= 0:
		for entry: Dictionary in ap.animations:
			var n := String(entry.get("name", ""))
			if not n.is_empty():
				return n
		return ""
	var roll := _rng.randi_range(0, total - 1)
	var acc := 0
	for entry: Dictionary in ap.animations:
		var n := String(entry.get("name", ""))
		var w := maxi(0, int(entry.get("weight", 0)))
		if n.is_empty() or w <= 0:
			continue
		acc += w
		if roll < acc:
			return n
	return String(ap.animations[0].get("name", ""))


static func _global_transform_of(node: Node3D) -> Transform3D:
	var xf := node.transform
	var parent := node.get_parent()
	while parent is Node3D:
		xf = (parent as Node3D).transform * xf
		parent = parent.get_parent()
	return xf


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p


func _route_from_gate(dest_cell: Vector2i) -> PackedVector2Array:
	var pts := PackedVector2Array([_spawn_xz()])
	if _gate_cell.x >= 0 and dest_cell.x >= 0:
		var leg := _nav.route(_gate_cell, dest_cell)
		if not leg.is_empty():
			pts.append_array(leg)
			return pts
	if dest_cell.x >= 0:
		pts.append(_cell_centre(dest_cell))
	return pts


func _route_from_current(view: PersonView, dest_cell: Vector2i) -> PackedVector2Array:
	var cur_xz := view.current_xz()
	if dest_cell.x < 0:
		return PackedVector2Array([cur_xz])
	var cur_cell := _session.grid.cell_at(cur_xz)
	var pts := _nav.route(cur_cell, dest_cell)
	if not pts.is_empty():
		return pts
	var near := _nav.nearest_walkable(cur_cell)
	if near.x >= 0:
		pts = _nav.route(near, dest_cell)
		if not pts.is_empty():
			var out := PackedVector2Array([cur_xz])
			out.append_array(pts)
			return out
	if _gate_cell.x >= 0:
		pts = _nav.route(_gate_cell, dest_cell)
		if not pts.is_empty():
			var out := PackedVector2Array([cur_xz])
			out.append_array(pts)
			return out
	return PackedVector2Array([cur_xz, _cell_centre(dest_cell)])


func _pick_wander_cell(from_cell: Vector2i, max_radius: int = _WANDER_MAX_RADIUS) -> Vector2i:
	var anchors: Array[Vector2i] = []
	for id: int in _session.placed_ids():
		var door := _nav.entrance_cell(id)
		if door.x >= 0:
			anchors.append(door)
	if anchors.is_empty():
		anchors.append(_gate_cell if _gate_cell.x >= 0 else _session.grid.size / 2)

	var anchor := anchors[_rng.randi_range(0, anchors.size() - 1)]
	var grid := _session.grid
	var start_cell := from_cell if _session.walkable(from_cell) else _gate_cell
	for _i in _WANDER_ATTEMPTS:
		var dx := _rng.randi_range(-max_radius, max_radius)
		var dy := _rng.randi_range(-max_radius, max_radius)
		if dx * dx + dy * dy < _WANDER_MIN_RADIUS * _WANDER_MIN_RADIUS:
			continue
		var cand := anchor + Vector2i(dx, dy)
		if cand == from_cell or not _session.walkable(cand):
			continue
		if start_cell.x < 0 or not _nav.route(start_cell, cand).is_empty():
			return cand
	var fallback := _nav.nearest_walkable(anchor + Vector2i(2, 2))
	return fallback if fallback.x >= 0 else _gate_cell


func _spawn_xz() -> Vector2:
	var sp := _world.start_point()
	return Vector2(sp.x, sp.z)


func _cell_centre(cell: Vector2i) -> Vector2:
	return _session.grid.corner_of(cell) + Vector2(0.5, 0.5)


func _compute_gate_cell() -> Vector2i:
	if _session == null or _nav == null or _world == null:
		return Vector2i(-1, -1)
	var grid := _session.grid
	if grid.size.x <= 0 or grid.size.y <= 0:
		return Vector2i(-1, -1)
	var spawn_cell := grid.cell_at(_spawn_xz())
	var lot_anchor := _nav.nearest_walkable(grid.size / 2)
	if lot_anchor.x < 0:
		return _nav.nearest_walkable(spawn_cell)
	var direct := _nav.nearest_walkable(spawn_cell)
	if direct.x >= 0 and (direct == lot_anchor or not _nav.route(direct, lot_anchor).is_empty()):
		return direct
	# Fallback when nearest_walkable(spawn_cell) lands in a disconnected edge pocket (e.g.
	# Farmland's strip outside the pre-built entrance): BFS from lot_anchor over free cells
	# to pick the closest lot-connected walkable cell to the spawn gate.
	var w := grid.size.x
	var h := grid.size.y
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue := PackedInt32Array()
	queue.resize(w * h)
	var start_idx := lot_anchor.y * w + lot_anchor.x
	visited[start_idx] = 1
	queue[0] = start_idx
	var head := 0
	var tail := 1
	var best := lot_anchor
	var best_d2 := Vector2(lot_anchor).distance_squared_to(Vector2(spawn_cell))
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < tail:
		var idx := queue[head]
		head += 1
		var cx := idx % w
		var cy := idx / w
		var dx := float(cx - spawn_cell.x)
		var dy := float(cy - spawn_cell.y)
		var d2 := dx * dx + dy * dy
		if d2 < best_d2:
			best_d2 = d2
			best = Vector2i(cx, cy)
		for offset: Vector2i in dirs:
			var nx := cx + offset.x
			var ny := cy + offset.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var nidx := ny * w + nx
			if visited[nidx] != 0:
				continue
			if not _session.walkable(Vector2i(nx, ny)):
				continue
			visited[nidx] = 1
			queue[tail] = nidx
			tail += 1
	return best


func _template_for(glb_path: String) -> Node3D:
	if _templates.has(glb_path):
		return _templates[glb_path] as Node3D
	if not FileAccess.file_exists(glb_path):
		_templates[glb_path] = null
		return null
	var tmpl := MeshBuilder.load_glb(glb_path)
	if tmpl != null and _world != null:
		_world.add_shadow_pass(tmpl)
	_templates[glb_path] = tmpl
	return tmpl


func _free_templates() -> void:
	free_template_cache(_templates)


## Loads the original's thought-bubble icons (those the import has). Decoded .tex PNGs are stored
## bottom-up, so flip_y() turns each face right-side up for Sprite3D.
static func _load_icons(import_dir: String) -> Dictionary:
	var icons := {}
	if import_dir.is_empty():
		return icons
	for key in _EMOTICONS:
		var full := import_dir.path_join("textures/emoticon/emoticon_%s.png" % key)
		var img := Image.load_from_file(full) if FileAccess.file_exists(full) else null
		if img != null:
			img.flip_y()
			icons[key] = ImageTexture.create_from_image(img)
	return icons
