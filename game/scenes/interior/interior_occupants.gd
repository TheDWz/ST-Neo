class_name InteriorOccupants
extends RefCounted
## Keeps an open InteriorView populated with live character models from SchoolSim.
## Places students and staff at the room's action points (resolved through UsePosition seat nodes),
## plays weighted point clips, animates staff wandering during breaks, and updates incrementally as
## people enrol, leave, switch rooms, or change phase.

const _DEFAULT_WALK_SPEED := 1.6
const _STAFF_IDLE_MIN := 2.5
const _STAFF_IDLE_MAX := 5.0
const _ARRIVE_EPS := 0.08
const _ILLNESS_HEAD_CLEARANCE := 0.2

var _import_dir := ""
var _sim: SchoolSim = null
var _crowd: Crowd = null
var _building_id := 0
var _def: BuildingDef = null
var _root: Node3D = null
var _rng := RandomNumberGenerator.new()
var _illness_rng := RandomNumberGenerator.new()

var _ap_defs: Dictionary = {}  # lower-case ini path -> ActionPointDef
var _local_templates: Dictionary = {}  # glb path -> Node3D (used only when Crowd is null)
var _points: Array[Dictionary] = []  # enriched room action points
var _learn_points: Array[Dictionary] = []
var _fitness_standing_points: Array[Dictionary] = []
var _fitness_seated_points: Array[Dictionary] = []
var _teacher_teach_points: Array[Dictionary] = []
var _teacher_idle_points: Array[Dictionary] = []
var _coach_train_points: Array[Dictionary] = []
var _coach_idle_points: Array[Dictionary] = []
var _cafeteria_worker_points: Array[Dictionary] = []
var _one_shot_teach_points: Array[Dictionary] = []
var _eat_points: Array[Dictionary] = []
var _buy_food_points: Array[Dictionary] = []
var _piss_points: Array[Dictionary] = []

var _occupants: Dictionary = {}  # Person -> Dictionary (live state)
var _ordered_people: Array[Person] = []
var _illness_emitters: Dictionary = {}  # Person -> PsysEmitter above the head


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Crowd.free_template_cache(_local_templates)


## Binds this controller to a loaded room's OccupantsRoot, action points, and SchoolSim.
func setup(import_dir: String, sim: SchoolSim, building_id: int, def: BuildingDef,
		root: Node3D, raw_points: Array[Dictionary], named_points: Dictionary,
		crowd: Crowd = null, seed_value: int = 1) -> void:
	clear_occupants()
	_import_dir = import_dir
	_sim = sim
	_crowd = crowd
	_building_id = building_id
	_def = def
	_root = root
	_rng.seed = seed_value if seed_value != 0 else (building_id * 1103 + 17)
	_illness_rng.seed = _rng.seed + 1
	_load_ap_defs()
	_index_points(raw_points, named_points)


## Removes all spawned occupant nodes without dropping cached templates.
func clear_occupants() -> void:
	for person: Person in _occupants:
		var state := _occupants[person] as Dictionary
		var node := state.get("node") as Node3D
		if node != null and is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_illness_emitters.clear()  # freed with their occupant nodes
	_occupants.clear()
	_ordered_people.clear()


## Unbinds SchoolSim, removes all occupants, and frees any locally cached character templates.
func clear() -> void:
	clear_occupants()
	Crowd.free_template_cache(_local_templates)
	_ap_defs.clear()
	_points.clear()
	_learn_points.clear()
	_fitness_standing_points.clear()
	_fitness_seated_points.clear()
	_teacher_teach_points.clear()
	_teacher_idle_points.clear()
	_coach_train_points.clear()
	_coach_idle_points.clear()
	_cafeteria_worker_points.clear()
	_one_shot_teach_points.clear()
	_eat_points.clear()
	_buy_food_points.clear()
	_piss_points.clear()
	_sim = null
	_crowd = null
	_building_id = 0
	_def = null
	_root = null
	_import_dir = ""


## Returns true while bound to a live SchoolSim and building id.
func is_bound() -> bool:
	return _sim != null and _building_id > 0 and _root != null and is_instance_valid(_root)


## Synchronises occupants with SchoolSim and advances animations and break wandering by `game_dt`.
func sync(game_dt: float = 0.0) -> void:
	if not is_bound():
		return
	var desired := _compute_plan()
	var desired_map: Dictionary = {}  # Person -> Dictionary
	var new_order: Array[Person] = []
	for item in desired:
		var p := item["person"] as Person
		if p == null or desired_map.has(p):
			continue
		desired_map[p] = item
		new_order.append(p)

	# Remove anyone no longer occupying this building.
	for existing: Person in _occupants.keys():
		if not desired_map.has(existing):
			_remove_person(existing)

	# Spawn new occupants or update those whose point or mode changed.
	for p in new_order:
		var item := desired_map[p] as Dictionary
		var pt := item["point"] as Dictionary
		var mode := String(item["mode"])
		var pt_index := int(pt["index"])
		var waypoints: Array[Dictionary] = []
		if item.has("waypoints"):
			waypoints = item["waypoints"] as Array[Dictionary]
		if not _occupants.has(p):
			_spawn_person(p, pt, mode, waypoints)
		else:
			var state := _occupants[p] as Dictionary
			var prev_mode := String(state["mode"])
			var prev_idx := int(state["anchor_index"])
			if prev_mode != mode or (mode != "staff_break" and prev_idx != pt_index):
				_assign_person(state, pt, mode, waypoints, false)
			elif mode == "staff_break":
				state["waypoints"] = waypoints

	_ordered_people = new_order
	_sync_illness_emitters(game_dt)

	if game_dt > 0.0:
		for p in _ordered_people:
			if _occupants.has(p):
				_step_occupant(_occupants[p] as Dictionary, game_dt)


## Returns metadata dictionaries for every live occupant in display order.
func get_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in _ordered_people:
		if not _occupants.has(p):
			continue
		var state := _occupants[p] as Dictionary
		var pt := state["point"] as Dictionary
		out.append({
			"person": p,
			"node": state["node"] as Node3D,
			"point_index": int(pt["index"]),
			"point": pt,
			"kind": int(pt["kind"]),
			"clip": String(state["clip"]),
			"is_staff": p.is_staff,
		})
	return out


## Returns the number of live occupants currently in the room.
func get_count() -> int:
	return _ordered_people.size()


# Keeps one illness particle above each sick occupant's head, in step with Person.illness (which
# changes at day and break ends without a per-student signal), and advances the emitters.
func _sync_illness_emitters(game_dt: float) -> void:
	for person: Person in _illness_emitters.keys():
		if not _occupants.has(person):
			_remove_illness_emitter(person)
	if _import_dir.is_empty():
		return
	for p in _ordered_people:
		if not _occupants.has(p):
			continue
		var stem := PersonView.illness_stem(p.illness) if not p.is_staff else ""
		var em := _illness_emitters.get(p) as PsysEmitter
		if stem.is_empty():
			if em != null:
				_remove_illness_emitter(p)
			continue
		if em == null or not is_instance_valid(em) or em.name != stem:
			_remove_illness_emitter(p)
			_add_illness_emitter(p, stem)
			em = _illness_emitters.get(p) as PsysEmitter
		if em != null and is_instance_valid(em) and game_dt > 0.0:
			em.step(game_dt)


func _add_illness_emitter(person: Person, stem: String) -> void:
	var state: Dictionary = _occupants.get(person, {})
	var node := state.get("node") as Node3D
	if node == null or not is_instance_valid(node):
		return
	var em := Psys.create_emitter(_import_dir, stem, {}, false, _illness_rng)
	if em == null:
		return
	# Same head clearance as the stat icons InteriorView puts above students.
	em.position = Vector3(0.0, InteriorView._occupant_height(node) + _ILLNESS_HEAD_CLEARANCE, 0.0)
	node.add_child(em)
	_illness_emitters[person] = em


func _remove_illness_emitter(person: Person) -> void:
	var em_var: Variant = _illness_emitters.get(person)
	_illness_emitters.erase(person)
	if not em_var is PsysEmitter or not is_instance_valid(em_var):
		return
	var em := em_var as PsysEmitter
	if em.get_parent() != null:
		em.get_parent().remove_child(em)
	em.free()


## Reads all named point nodes (non-actionpoint entries such as Seat1_sit) from a .nodes.json.
static func read_named_points(nodes_json_path: String) -> Dictionary:
	var out: Dictionary = {}
	if nodes_json_path.is_empty() or not FileAccess.file_exists(nodes_json_path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_json_path))
	if not parsed is Array:
		return out
	for entry_var: Variant in parsed as Array:
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		if String(entry.get("kind", "")) != "point":
			continue
		var text := String(entry.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		var first_line := ""
		for line_var: String in text.split("\n"):
			var trimmed := line_var.strip_edges()
			if not trimmed.is_empty():
				first_line = trimmed.to_lower()
				break
		if first_line.is_empty() or first_line.begins_with("actionpoint") \
				or first_line.begins_with("gridentrance"):
			continue
		var raw: Variant = entry.get("world")
		if not raw is Array or (raw as Array).size() != 12:
			continue
		var xf := MeshBuilder.local_to_transform(PackedFloat32Array(raw as Array))
		out[first_line] = xf
	return out


func _load_ap_defs() -> void:
	_ap_defs.clear()
	if _crowd != null and is_instance_valid(_crowd):
		var shared := _crowd.get_action_point_defs()
		if not shared.is_empty():
			_ap_defs = shared
			return
	if _import_dir.is_empty():
		return
	var root_path := _resolve_path(_import_dir)
	var ap_root := root_path.path_join("buildings").path_join("actionpoints")
	if DirAccess.dir_exists_absolute(ap_root):
		_ap_defs = ActionPointDef.load_all(_import_dir)


func _index_points(raw_points: Array[Dictionary], named_points: Dictionary) -> void:
	_points.clear()
	_learn_points.clear()
	_fitness_standing_points.clear()
	_fitness_seated_points.clear()
	_teacher_teach_points.clear()
	_teacher_idle_points.clear()
	_coach_train_points.clear()
	_coach_idle_points.clear()
	_cafeteria_worker_points.clear()
	_one_shot_teach_points.clear()
	_eat_points.clear()
	_buy_food_points.clear()
	_piss_points.clear()

	var eat_seated: Array[Dictionary] = []
	var eat_standing: Array[Dictionary] = []

	for i in raw_points.size():
		var raw := raw_points[i]
		var def_path := String(raw.get("def_path", ""))
		var ap: ActionPointDef = _ap_defs.get(def_path) as ActionPointDef
		var kind := int(ap.kind) if ap != null else -1
		var use_pos := String(raw.get("use_position", "")).strip_edges().to_lower()
		var base_xf := raw.get("transform", Transform3D.IDENTITY) as Transform3D
		var has_use := not use_pos.is_empty() and named_points.has(use_pos)
		var use_xf := named_points[use_pos] as Transform3D if has_use else base_xf
		var first_anim := String(ap.animations[0].get("name", "")).to_lower() \
				if ap != null and not ap.animations.is_empty() else ""
		var is_seat := not use_pos.is_empty() or first_anim.begins_with("sit")
		var pt := {
			"index": i,
			"def_path": def_path,
			"use_position": use_pos,
			"transform": base_xf,
			"use_transform": use_xf,
			"has_use_transform": has_use,
			"ap": ap,
			"kind": kind,
			"is_seat": is_seat,
		}
		_points.append(pt)

		match kind:
			ActionPointDef.Kind.LEARN:
				_learn_points.append(pt)
			SchoolSim.FITNESS_POINT:
				if ap != null and not ap.animations.is_empty() and not first_anim.begins_with("sit"):
					_fitness_standing_points.append(pt)
				else:
					_fitness_seated_points.append(pt)
			ActionPointDef.Kind.TEACHER_TEACH:
				_teacher_teach_points.append(pt)
			ActionPointDef.Kind.TEACHER_IDLE:
				_teacher_idle_points.append(pt)
			ActionPointDef.Kind.COACH_TRAIN:
				_coach_train_points.append(pt)
			ActionPointDef.Kind.COACH_IDLE:
				_coach_idle_points.append(pt)
			ActionPointDef.Kind.CAFETERIA_WORKER:
				_cafeteria_worker_points.append(pt)
			ActionPointDef.Kind.ONE_SHOT_TEACH:
				_one_shot_teach_points.append(pt)
			ActionPointDef.Kind.EAT:
				if is_seat:
					eat_seated.append(pt)
				else:
					eat_standing.append(pt)
			ActionPointDef.Kind.BUY_FOOD:
				_buy_food_points.append(pt)
			ActionPointDef.Kind.PISS:
				_piss_points.append(pt)

	_eat_points.append_array(eat_seated)
	_eat_points.append_array(eat_standing)


func _compute_plan() -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if _sim == null or _sim.session == null or _building_id <= 0:
		return plan
	var def := _sim.session.def_of(_building_id)
	if def == null:
		def = _def
	var is_athletic := def != null and def.group == "athletic"
	var phase := _sim.session.clock.phase()

	if phase == "class":
		var student_pool: Array[Dictionary] = []
		if is_athletic:
			student_pool.append_array(_fitness_standing_points)
			student_pool.append_array(_fitness_seated_points)
		else:
			student_pool.append_array(_learn_points)

		var s_slot := 0
		for s in _sim.students:
			if _sim.classroom_of(s) != _building_id:
				continue
			if s_slot >= student_pool.size():
				break
			plan.append({"person": s, "point": student_pool[s_slot], "mode": "action"})
			s_slot += 1

		var used_staff_pts: Dictionary = {}
		for m in _sim.staff:
			if _sim.classroom_of(m) != _building_id:
				continue
			var is_coach := is_athletic or (m.type != null and m.type.type == "Coach")
			var pool: Array[Dictionary] = []
			if is_coach:
				pool.append_array(_coach_train_points)
				pool.append_array(_one_shot_teach_points)
				pool.append_array(_coach_idle_points)
			else:
				pool.append_array(_teacher_teach_points)
				pool.append_array(_one_shot_teach_points)
				pool.append_array(_teacher_idle_points)
			var chosen := _first_unused(pool, used_staff_pts)
			if not chosen.is_empty():
				used_staff_pts[int(chosen["index"])] = true
				plan.append({"person": m, "point": chosen, "mode": "action"})
	else:
		# Break: students whose errand targets this building use EAT / BUY_FOOD / PISS points.
		var eat_pool: Array[Dictionary] = []
		eat_pool.append_array(_buy_food_points)
		eat_pool.append_array(_eat_points)
		var eat_slot := 0
		var piss_slot := 0
		for s in _sim.students:
			if s.goal_building != _building_id or s.goal_kind.is_empty():
				continue
			if s.goal_kind == "wee":
				if piss_slot < _piss_points.size():
					plan.append({"person": s, "point": _piss_points[piss_slot], "mode": "action"})
					piss_slot += 1
			else:
				if eat_slot < eat_pool.size():
					plan.append({"person": s, "point": eat_pool[eat_slot], "mode": "action"})
					eat_slot += 1

		# Staff assigned to this room idle at TEACHER_IDLE / COACH_IDLE or wander between room spots.
		var used_break_pts: Dictionary = {}
		for m in _sim.staff:
			if _sim.classroom_of(m) != _building_id:
				continue
			var is_coach := is_athletic or (m.type != null and m.type.type == "Coach")
			var waypoints: Array[Dictionary] = []
			if is_coach:
				waypoints.append_array(_coach_idle_points)
				waypoints.append_array(_one_shot_teach_points)
				waypoints.append_array(_coach_train_points)
			else:
				waypoints.append_array(_teacher_idle_points)
				waypoints.append_array(_one_shot_teach_points)
				waypoints.append_array(_teacher_teach_points)
			var chosen := _first_unused(waypoints, used_break_pts)
			if not chosen.is_empty():
				used_break_pts[int(chosen["index"])] = true
				plan.append({
					"person": m,
					"point": chosen,
					"mode": "staff_break",
					"waypoints": waypoints,
				})

	# Food staff (LunchLady) in placed food buildings with CAFETERIA_WORKER points.
	if def != null and def.group == "food" and not _cafeteria_worker_points.is_empty():
		var worker := _food_worker_for(_building_id)
		if worker != null:
			plan.append({"person": worker, "point": _cafeteria_worker_points[0], "mode": "action"})

	return plan


func _food_worker_for(building_id: int) -> Person:
	var food_buildings: Array[int] = []
	for id: int in _sim.session.placed_ids():
		var d := _sim.session.def_of(id)
		if d != null and d.group == "food" and not d.mesh_interior.is_empty():
			food_buildings.append(id)
	var b_idx := food_buildings.find(building_id)
	if b_idx < 0:
		return null
	var workers: Array[Person] = []
	for m in _sim.staff:
		if m.type != null and m.type.type == "Food":
			workers.append(m)
	return workers[b_idx] if b_idx < workers.size() else null


func _spawn_person(person: Person, pt: Dictionary, mode: String, waypoints: Array[Dictionary]) -> void:
	var node := _create_character_node(person)
	node.name = "%s_%d" % ["Staff" if person.is_staff else "Student", person.id]
	_root.add_child(node)
	var anim := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var state := {
		"person": person,
		"node": node,
		"anim": anim,
		"point": pt,
		"anchor_index": int(pt["index"]),
		"mode": mode,
		"clip": "",
		"waypoints": waypoints,
		"walking": false,
		"target_point": pt,
		"wander_wait": 0.0,
	}
	_occupants[person] = state
	_assign_person(state, pt, mode, waypoints, true)


func _assign_person(state: Dictionary, pt: Dictionary, mode: String,
		waypoints: Array[Dictionary], stagger_phase: bool) -> void:
	var person := state["person"] as Person
	var node := state["node"] as Node3D
	var anim := state["anim"] as AnimationPlayer
	state["point"] = pt
	state["anchor_index"] = int(pt["index"])
	state["mode"] = mode
	state["waypoints"] = waypoints
	state["walking"] = false
	state["target_point"] = pt

	var clip := _pick_clip(pt, anim, person.is_staff)
	var use_seat := _should_use_seat_transform(pt, anim, clip)
	var raw_xf := (pt["use_transform"] as Transform3D) if use_seat else (pt["transform"] as Transform3D)
	node.transform = _upright_transform(raw_xf)
	_play_clip(state, clip, stagger_phase)

	if mode == "staff_break":
		state["wander_wait"] = _rng.randf_range(_STAFF_IDLE_MIN, _STAFF_IDLE_MAX)
	else:
		state["wander_wait"] = 0.0


func _step_occupant(state: Dictionary, game_dt: float) -> void:
	var anim := state["anim"] as AnimationPlayer
	if String(state["mode"]) == "staff_break":
		_step_staff_break(state, game_dt)
		return
	if anim != null and not String(state["clip"]).is_empty():
		if not anim.is_playing():
			anim.play(String(state["clip"]))
		anim.advance(game_dt)


func _step_staff_break(state: Dictionary, game_dt: float) -> void:
	var node := state["node"] as Node3D
	var anim := state["anim"] as AnimationPlayer
	var person := state["person"] as Person
	var waypoints := state["waypoints"] as Array[Dictionary]

	if bool(state["walking"]):
		var target_pt := state["target_point"] as Dictionary
		var target_xf := _upright_transform(target_pt["transform"] as Transform3D)
		var delta := target_xf.origin - node.position
		var flat := Vector3(delta.x, 0.0, delta.z)
		var dist := flat.length()
		var speed := person.type.walk_speed if person.type != null and person.type.walk_speed > 0.0 \
				else _DEFAULT_WALK_SPEED
		var step_dist := speed * game_dt
		if dist <= _ARRIVE_EPS or step_dist >= dist:
			node.transform = target_xf
			state["point"] = target_pt
			state["walking"] = false
			state["wander_wait"] = _rng.randf_range(_STAFF_IDLE_MIN, _STAFF_IDLE_MAX)
			var idle_clip := _pick_clip(target_pt, anim, true, true)
			_play_clip(state, idle_clip, false)
		else:
			var dir := flat / dist
			node.position += Vector3(dir.x * step_dist, delta.y * (step_dist / dist), dir.z * step_dist)
			node.rotation = Vector3(0.0, atan2(-dir.z, dir.x), 0.0)
			if anim != null and not String(state["clip"]).is_empty():
				if not anim.is_playing():
					anim.play(String(state["clip"]))
				anim.advance(game_dt * clampf(speed / _DEFAULT_WALK_SPEED, 0.5, 2.0))
		return

	if anim != null and not String(state["clip"]).is_empty():
		if not anim.is_playing():
			anim.play(String(state["clip"]))
		anim.advance(game_dt)

	if waypoints.size() < 2:
		return
	var wait_left := float(state["wander_wait"]) - game_dt
	if wait_left > 0.0:
		state["wander_wait"] = wait_left
		return

	var cur_pt := state["point"] as Dictionary
	var cur_idx := int(cur_pt["index"])
	var candidates: Array[Dictionary] = []
	for wp in waypoints:
		if int(wp["index"]) != cur_idx:
			candidates.append(wp)
	if candidates.is_empty():
		state["wander_wait"] = _rng.randf_range(_STAFF_IDLE_MIN, _STAFF_IDLE_MAX)
		return
	var next_pt := candidates[_rng.randi_range(0, candidates.size() - 1)]
	var next_origin := (next_pt["transform"] as Transform3D).origin
	var to_next := next_origin - node.position
	if Vector2(to_next.x, to_next.z).length() <= _ARRIVE_EPS:
		state["wander_wait"] = _rng.randf_range(_STAFF_IDLE_MIN, _STAFF_IDLE_MAX)
		return

	state["target_point"] = next_pt
	state["walking"] = true
	node.rotation = Vector3(0.0, atan2(-to_next.z, to_next.x), 0.0)
	var walk_clip := _find_clip_ci(anim, "walk")
	if not walk_clip.is_empty():
		_play_clip(state, walk_clip, false)


func _remove_person(person: Person) -> void:
	if not _occupants.has(person):
		return
	var state := _occupants[person] as Dictionary
	_occupants.erase(person)
	_illness_emitters.erase(person)  # freed with the occupant node
	var node := state.get("node") as Node3D
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()


func _create_character_node(person: Person) -> Node3D:
	var model: Node3D = null
	if person != null and person.type != null:
		if _crowd != null and is_instance_valid(_crowd):
			model = _crowd.duplicate_model_for(person.type)
		else:
			model = Crowd.duplicate_model_from_cache(_import_dir, person.type, _local_templates)
	if model == null:
		return Node3D.new()
	InteriorView.apply_default_visibility(model)
	return model


func _play_clip(state: Dictionary, clip: String, stagger_phase: bool) -> void:
	state["clip"] = clip
	var anim := state["anim"] as AnimationPlayer
	if anim == null or clip.is_empty() or not anim.has_animation(clip):
		return
	var resource := anim.get_animation(clip)
	if resource != null and resource.loop_mode == Animation.LOOP_NONE:
		resource.loop_mode = Animation.LOOP_LINEAR
	anim.play(clip)
	var offset := 0.0
	if stagger_phase and resource != null and resource.length > 0.05:
		offset = _rng.randf_range(0.0, resource.length - 0.01)
	anim.seek(offset, true)


func _pick_clip(pt: Dictionary, anim: AnimationPlayer, is_staff: bool,
		prefer_idle: bool = false) -> String:
	if anim == null:
		return ""
	var list := anim.get_animation_list()
	if list.is_empty():
		return ""

	var by_lower: Dictionary = {}
	for cname in list:
		var s := String(cname)
		var l := s.to_lower()
		if not by_lower.has(l):
			by_lower[l] = s

	if prefer_idle:
		var idle_clip := _find_idle_clip(by_lower, list)
		if not idle_clip.is_empty():
			return idle_clip

	var ap := pt.get("ap") as ActionPointDef
	if ap != null and not ap.animations.is_empty():
		var matched := _match_point_animations(ap.animations, by_lower)
		if not matched.is_empty():
			return _pick_weighted_match(matched)

	var is_seat := bool(pt.get("is_seat", false))
	if is_seat and not is_staff:
		for pref in ["sit_learn", "sit_idle", "sit_clap"]:
			if by_lower.has(pref):
				return String(by_lower[pref])
		for cname in list:
			if String(cname).to_lower().begins_with("sit"):
				return String(cname)

	var fallback := _find_idle_clip(by_lower, list)
	if not fallback.is_empty():
		return fallback
	for cname in list:
		if String(cname).to_lower() != "walk":
			return String(cname)
	return String(list[0])


func _match_point_animations(entries: Array[Dictionary], by_lower: Dictionary) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	for entry in entries:
		var raw_name := String(entry.get("name", "")).strip_edges()
		if raw_name.is_empty():
			continue
		var lower := raw_name.to_lower()
		var resolved := ""
		if by_lower.has(lower):
			resolved = String(by_lower[lower])
		elif lower == "dentention" and by_lower.has("detention"):
			resolved = String(by_lower["detention"])
		else:
			for key: String in by_lower:
				if key.begins_with(lower) and key != "walk":
					resolved = String(by_lower[key])
					break
		if not resolved.is_empty():
			matched.append({
				"clip": resolved,
				"weight": maxi(0, int(entry.get("weight", 1))),
			})
	return matched


func _pick_weighted_match(matched: Array[Dictionary]) -> String:
	var total := 0
	for item in matched:
		var w := int(item["weight"])
		if w > 0:
			total += w
	if total <= 0:
		return String(matched[0]["clip"])
	var roll := _rng.randi_range(0, total - 1)
	var acc := 0
	for item in matched:
		var w := int(item["weight"])
		if w <= 0:
			continue
		acc += w
		if roll < acc:
			return String(item["clip"])
	return String(matched[0]["clip"])


static func _should_use_seat_transform(pt: Dictionary, anim: AnimationPlayer, clip: String) -> bool:
	if not bool(pt.get("has_use_transform", false)):
		return false
	var kind := int(pt.get("kind", -1))
	if kind == ActionPointDef.Kind.TEACHER_IDLE or kind == ActionPointDef.Kind.COACH_IDLE:
		if anim == null or not clip.to_lower().begins_with("sit"):
			return false
	return true


static func _upright_transform(xf: Transform3D) -> Transform3D:
	var fwd := Vector2(xf.basis.x.x, xf.basis.x.z)
	if fwd.length_squared() < 1e-6:
		return Transform3D(Basis.IDENTITY, xf.origin)
	var yaw := atan2(-fwd.y, fwd.x)
	return Transform3D(Basis(Vector3.UP, yaw), xf.origin)


static func _find_clip_ci(anim: AnimationPlayer, target_lower: String) -> String:
	if anim == null:
		return ""
	for cname in anim.get_animation_list():
		if String(cname).to_lower() == target_lower:
			return String(cname)
	return ""


static func _find_idle_clip(by_lower: Dictionary, list: PackedStringArray) -> String:
	for pref in ["idle", "idle1", "idle2"]:
		if by_lower.has(pref):
			return String(by_lower[pref])
	for cname in list:
		if String(cname).to_lower().begins_with("idle"):
			return String(cname)
	return ""


static func _first_unused(pool: Array[Dictionary], used: Dictionary) -> Dictionary:
	for pt in pool:
		if not used.has(int(pt["index"])):
			return pt
	return {}


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
