class_name Crowd
extends Node3D
## Manages all on-screen PersonView nodes under a World, driven by SchoolSim and NavGrid.
## Shares one loaded .glb template per person mesh path and one flipped emoticon texture.

const _SAD_EMOTICON_REL := "textures/emoticon/emoticon_sad.png"
const _WANDER_MIN_RADIUS := 3
const _WANDER_MAX_RADIUS := 14
const _WANDER_ATTEMPTS := 24
const _IDLE_MIN := 1.5
const _IDLE_MAX := 4.0
const _ARRIVAL_STAGGER_MAX := 2.0
const _BREAK_STAGGER_MAX := 0.6

var _import_dir := ""
var _world: World = null
var _session: BuildSession = null
var _sim: SchoolSim = null
var _nav: NavGrid = null
var _rng := RandomNumberGenerator.new()

var _templates: Dictionary = {}  # glb path -> Node3D (cached, not in tree)
var _sad_icon: Texture2D = null
var _views: Dictionary = {}  # Person -> PersonView
var _leaving: Array[PersonView] = []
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
	_sad_icon = _load_sad_icon(_import_dir)
	_gate_cell = _compute_gate_cell()
	_last_phase = _session.clock.phase()

	_sim.enrolled.connect(_on_enrolled)
	_sim.left.connect(_on_left)
	_sim.hired.connect(_on_hired)
	_sim.fired.connect(_on_fired)
	_session.placed.connect(_on_building_placed)
	_session.removed.connect(_on_building_removed)

	for s in _sim.students:
		_on_enrolled(s)
	for m in _sim.staff:
		_on_hired(m)


## Disconnects signals, removes all character nodes, and frees cached mesh templates.
func clear() -> void:
	if _sim != null:
		if _sim.enrolled.is_connected(_on_enrolled):
			_sim.enrolled.disconnect(_on_enrolled)
		if _sim.left.is_connected(_on_left):
			_sim.left.disconnect(_on_left)
		if _sim.hired.is_connected(_on_hired):
			_sim.hired.disconnect(_on_hired)
		if _sim.fired.is_connected(_on_fired):
			_sim.fired.disconnect(_on_fired)
	if _session != null:
		if _session.placed.is_connected(_on_building_placed):
			_session.placed.disconnect(_on_building_placed)
		if _session.removed.is_connected(_on_building_removed):
			_session.removed.disconnect(_on_building_removed)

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
	_free_templates()
	_sad_icon = null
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
		if view.step(game_dt):
			_on_view_finished(view, phase)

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


## Returns the PersonView for `p`, or null if absent.
func view_of(p: Person) -> PersonView:
	return _views.get(p, null) as PersonView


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
	if phase == "class" and room_id > 0:
		_send_to_class(view, room_id, 0.0)
	else:
		_start_wander(view, _rng.randf_range(0.2, 1.0))


func _on_fired(member: Person) -> void:
	if not _views.has(member):
		return
	var view := _views[member] as PersonView
	_views.erase(member)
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
		if view.target_room_id != id:
			continue
		view.target_room_id = 0
		if view.state == PersonView.State.IN_CLASS:
			view.set_inside(false)
			var safe := _nav.nearest_walkable(_session.grid.cell_at(view.current_xz()))
			if safe.x >= 0:
				view.place_at(_cell_centre(safe))
		_start_wander(view, 0.0)


func _on_phase_changed(phase: String) -> void:
	if phase == "class":
		for p: Person in _views:
			var view := _views[p] as PersonView
			var room_id := _sim.classroom_of(p)
			if room_id > 0 and view.state != PersonView.State.IN_CLASS:
				_send_to_class(view, room_id, 0.0)
	else:
		for p: Person in _views:
			var view := _views[p] as PersonView
			if view.state == PersonView.State.IN_CLASS or view.state == PersonView.State.WALKING_TO_CLASS:
				var exit_room := view.target_room_id
				if view.state == PersonView.State.IN_CLASS:
					view.set_inside(false)
					var door := _nav.entrance_cell(exit_room)
					if door.x >= 0:
						view.place_at(_cell_centre(door))
				view.target_room_id = 0
				_start_wander(view, _rng.randf_range(0.0, _BREAK_STAGGER_MAX))


func _on_view_finished(view: PersonView, phase: String) -> void:
	match view.state:
		PersonView.State.WALKING_TO_CLASS:
			var room_id := _sim.classroom_of(view.person)
			if phase == "class" and room_id > 0 and room_id == view.target_room_id:
				view.state = PersonView.State.IN_CLASS
				view.set_inside(true)
			else:
				view.target_room_id = 0
				_start_wander(view, 0.0)
		PersonView.State.WANDERING:
			if phase == "class":
				var room_id := _sim.classroom_of(view.person)
				if room_id > 0:
					_send_to_class(view, room_id, 0.0)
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
	view.setup(p, model, _world.start_point().y, _sad_icon)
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
	var dest := _pick_wander_cell(cur_cell)
	view.state = PersonView.State.WANDERING
	view.target_room_id = 0
	view.wait_time = delay
	view.set_path(_route_from_current(view, dest))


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


func _pick_wander_cell(from_cell: Vector2i) -> Vector2i:
	var anchors: Array[Vector2i] = []
	for id: int in _session.placed_ids():
		var door := _nav.entrance_cell(id)
		if door.x >= 0:
			anchors.append(door)
	if anchors.is_empty():
		anchors.append(_gate_cell if _gate_cell.x >= 0 else _session.grid.size / 2)

	var anchor := anchors[_rng.randi_range(0, anchors.size() - 1)]
	var grid := _session.grid
	var start_cell := from_cell if grid.state(from_cell) == LotGrid.FREE else _gate_cell
	for _i in _WANDER_ATTEMPTS:
		var dx := _rng.randi_range(-_WANDER_MAX_RADIUS, _WANDER_MAX_RADIUS)
		var dy := _rng.randi_range(-_WANDER_MAX_RADIUS, _WANDER_MAX_RADIUS)
		if dx * dx + dy * dy < _WANDER_MIN_RADIUS * _WANDER_MIN_RADIUS:
			continue
		var cand := anchor + Vector2i(dx, dy)
		if cand == from_cell or grid.state(cand) != LotGrid.FREE:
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
			if grid.state(Vector2i(nx, ny)) != LotGrid.FREE:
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
	for key in _templates:
		var tmpl: Variant = _templates[key]
		if tmpl is Node and is_instance_valid(tmpl):
			(tmpl as Node).free()
	_templates.clear()


## Loads the original game's sad emoticon from <import_dir>/textures/emoticon/emoticon_sad.png.
## Decoded .tex PNGs are stored bottom-up, so flip_y() turns the face right-side up for Sprite3D.
static func _load_sad_icon(import_dir: String) -> Texture2D:
	if import_dir.is_empty():
		return null
	var full := import_dir.path_join(_SAD_EMOTICON_REL)
	if not FileAccess.file_exists(full):
		return null
	var img := Image.load_from_file(full)
	if img == null:
		return null
	img.flip_y()
	return ImageTexture.create_from_image(img)
