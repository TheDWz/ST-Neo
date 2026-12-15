class_name GroundsKeeping
extends RefCounted
## Path tile wear/litter and decorative object condition, plus janitor and landscaper upkeep.
## Owned and stepped by SchoolSim, modelled from the original's saves (docs/plans/m55-interiors-events.md).

signal paths_updated()
signal decoration_changed(id: int, condition: float)
signal job_started(worker: Person, job: Dictionary)
signal job_finished(worker: Person, job: Dictionary)
## A decoration that wears has just reached the 0.33 condition where the original asks for upkeep.
signal decoration_worn(id: int)

## Fitted from five no-janitor save series (saves 37, saves3 24, saves4 68, arcade 80, events 55):
## character steps per student per 100 s day, each deducting CharacterPathDamage (0.002).
const STEPS_PER_STUDENT_PER_DAY := 55.0
## Seconds a janitor takes per restoration: one janitor reset 264 tiles over 40 days in events/saves
## (6.6 tiles/day -> ~15 s per tile).
const JANITOR_RESTORE_INTERVAL := 15.0
## Seconds a landscaper takes per plant restoration.
## shortcut: no landscaper was ever hired in the oracle runs; modelled on the janitor's interval.
const LANDSCAPER_RESTORE_INTERVAL := 15.0
## Visual condition thresholds (clean >= 0.67, dirty 0.33..0.67, filthy < 0.33).
const DIRTY_THRESHOLD := 0.67
const FILTHY_THRESHOLD := 0.33
## Path condition below which trash decals (trash_03..trash_010) begin to appear.
const TRASH_START_CONDITION := 0.85
## Below this condition a tile or decoration counts as needing upkeep.
const WORN_EPS := 0.999
const _PLANT_GROUPS := ["decorative/trees", "decorative/bushes"]
## Never lose condition in the original, whatever Decay their files give (measured, docs/banners.md).
const _NEVER_WEARS := ["decorative/fences", "decorative/fountains"]

## Disable in tests that want path/decoration condition frozen.
var enabled := true
## Multiplier on path and decoration wear (0.0 freezes wear while keeping workers active).
var wear_rate := 1.0
## Active worker assignments: Person -> {"kind": "sweep"|"clean"|"spray", "cell"|"building_id", "time_left": float}.
var active_jobs: Dictionary = {}

var _sim: SchoolSim
var _path_cond: Dictionary = {}  # Vector2i -> float (0.0..1.0)
var _deco_cond: Dictionary = {}  # placed id (int) -> float (0.0..1.0)
var _step_accum := 0.0
## Path cells people stepped onto lately, the oldest overwritten: each wear step lands on one, so busy paths get
## filthy and quiet ones stay clean, as in the original (which wears the tile under each step; its saves show a few
## tiles at 0 and the median near 1). Empty without a crowd (headless sims, tests): then any path tile.
var _trail: Array[Vector2i] = []
var _trail_next := 0
const _TRAIL_SIZE := 4096


func setup(sim: SchoolSim) -> void:
	_sim = sim
	_sim.session.placed.connect(_on_placed)
	_sim.session.removed.connect(_on_removed)
	_sim.fired.connect(_on_fired)
	for id_var: Variant in _sim.session.placed_ids():
		_on_placed(int(id_var))


func to_dict() -> Dictionary:
	var paths := []
	for cell: Vector2i in _path_cond:
		paths.append([cell.x, cell.y, _path_cond[cell]])
	var decos := {}
	for id: int in _deco_cond:
		decos[str(id)] = _deco_cond[id]
	var jobs := []
	for worker: Person in active_jobs:
		var job: Dictionary = (active_jobs[worker] as Dictionary).duplicate()
		if job.has("cell"):
			job["cell"] = [job["cell"].x, job["cell"].y]
		job["worker"] = worker.id
		jobs.append(job)
	var trail := []
	for cell in _trail:
		trail.append([cell.x, cell.y])
	return {"paths": paths, "decorations": decos, "jobs": jobs, "step_accum": _step_accum, "trail": trail,
			"trail_next": _trail_next}


## `by_id` maps person ids to the restored staff, for the workers of the saved jobs.
func from_dict(d: Dictionary, by_id: Dictionary) -> void:
	_path_cond.clear()
	for c: Array in d["paths"]:
		_path_cond[Vector2i(int(c[0]), int(c[1]))] = float(c[2])
	_deco_cond.clear()
	for key: String in d["decorations"]:
		_deco_cond[int(key)] = float(d["decorations"][key])
	active_jobs.clear()
	for saved: Dictionary in d["jobs"]:
		var worker: Person = by_id.get(int(saved["worker"]))
		if worker == null:
			continue
		var job := {"kind": String(saved["kind"]), "time_left": float(saved["time_left"])}
		if saved.has("cell"):
			job["cell"] = Vector2i(int(saved["cell"][0]), int(saved["cell"][1]))
		else:
			job["building_id"] = int(saved["building_id"])
		active_jobs[worker] = job
	_step_accum = float(d["step_accum"])
	_trail.clear()
	for c: Array in d.get("trail", []):  # saves before 1.2.2 have none
		_trail.append(Vector2i(int(c[0]), int(c[1])))
	_trail_next = int(d.get("trail_next", 0))


## Disables wear and restoration (for deterministic tests).
func disable() -> void:
	enabled = false


## True if `def` is a plant decoration tended by a Landscaper (bucket 18 LANDSCAPER_POINT).
static func is_plant(def: BuildingDef) -> bool:
	return def != null and def.is_decoration and _PLANT_GROUPS.has(def.group)


## True if `def` is a non-plant decoration tended by a Janitor (bucket 17 CLEAN_POINT).
static func is_janitor_deco(def: BuildingDef) -> bool:
	return def != null and def.is_decoration and not _PLANT_GROUPS.has(def.group)


## Whether `def` loses condition over time (statues, trees, bushes and objects; fences and fountains never do).
static func wears(def: BuildingDef) -> bool:
	return def != null and def.decay > 0.0 and not _NEVER_WEARS.has(def.group)


## Condition tier for visuals: "clean", "dirty", or "filthy".
static func tier_for(cond: float) -> String:
	if cond < FILTHY_THRESHOLD:
		return "filthy"
	if cond < DIRTY_THRESHOLD:
		return "dirty"
	return "clean"


## Trash decal level (0 = none, 3..10 = trash_03..trash_010) for a path tile's condition.
static func trash_level_for(cond: float) -> int:
	if cond >= TRASH_START_CONDITION:
		return 0
	var frac := clampf((TRASH_START_CONDITION - cond) / TRASH_START_CONDITION, 0.0, 1.0)
	return clampi(3 + int(floor(frac * 8.0)), 3, 10)


## Current condition (0.0..1.0) of painted path tile `cell`, or 1.0 if clean/untracked.
func path_condition(cell: Vector2i) -> float:
	return float(_path_cond.get(cell, 1.0))


## Sets path tile `cell`'s condition (0.0..1.0) if `cell` is currently a painted path tile.
func set_path_condition(cell: Vector2i, value: float) -> void:
	if _sim == null or _sim.session.ground == null:
		return
	var tile := _sim.session.ground.tile_at(cell)
	if tile.is_empty() or String(tile.get("kind", "")) != GroundTiles.PATH:
		return
	var clamped := clampf(value, 0.0, 1.0)
	_path_cond[cell] = clamped
	paths_updated.emit()


## Copy of all tracked path tile conditions (Vector2i -> float).
func path_conditions() -> Dictionary:
	return _path_cond.duplicate()


## Mean condition across all painted path tiles, or 1.0 when none are painted.
func mean_path_condition() -> float:
	_sync_paths()
	if _path_cond.is_empty():
		return 1.0
	var total := 0.0
	for c: float in _path_cond.values():
		total += c
	return total / float(_path_cond.size())


## Painted path cells whose condition is strictly below `below`.
func worn_paths(below: float = WORN_EPS) -> Array[Vector2i]:
	_sync_paths()
	var out: Array[Vector2i] = []
	for cell: Vector2i in _path_cond:
		if float(_path_cond[cell]) < below:
			out.append(cell)
	return out


## Current condition (0.0..1.0) of placed decoration `id`, or 1.0 if untracked.
func decoration_condition(id: int) -> float:
	return float(_deco_cond.get(id, 1.0))


## Sets placed decoration `id`'s condition (0.0..1.0) if tracked.
func set_decoration_condition(id: int, value: float) -> void:
	if not _deco_cond.has(id):
		return
	var clamped := clampf(value, 0.0, 1.0)
	_deco_cond[id] = clamped
	decoration_changed.emit(id, clamped)


## Placed ids of all tracked decorations.
func decoration_ids() -> Array[int]:
	var out: Array[int] = []
	for id_var: Variant in _deco_cond.keys():
		out.append(int(id_var))
	return out


## Worn decoration ids for landscapers (plants) or janitors (other decorations).
func worn_decorations(for_landscaper: bool, below: float = WORN_EPS) -> Array[int]:
	var out: Array[int] = []
	for id_var: Variant in _deco_cond.keys():
		var id := int(id_var)
		if float(_deco_cond[id]) >= below:
			continue
		var def := _sim.session.def_of(id)
		if for_landscaper and is_plant(def):
			out.append(id)
		elif not for_landscaper and is_janitor_deco(def):
			out.append(id)
	return out


## Current active job for `worker`, or {} if idle.
func job_of(worker: Person) -> Dictionary:
	return (active_jobs[worker] as Dictionary).duplicate() if active_jobs.has(worker) else {}


## Advances path wear, decoration decay, and janitor/landscaper upkeep by `dt` game seconds.
func advance(dt: float) -> void:
	if not enabled or dt <= 0.0 or _sim == null:
		return
	var paths_dirty := _sync_paths()
	if wear_rate > 0.0:
		if _wear_paths(dt):
			paths_dirty = true
		_wear_decorations(dt)
	if _step_workers(dt):
		paths_dirty = true
	if paths_dirty:
		paths_updated.emit()


func _sync_paths() -> bool:
	if _sim == null or _sim.session.ground == null:
		return false
	var cells := _sim.session.ground.path_cells()
	var changed := false
	var present := {}
	for cell in cells:
		present[cell] = true
		if not _path_cond.has(cell):
			_path_cond[cell] = 1.0
			changed = true
	for cell: Vector2i in _path_cond.keys():
		if not present.has(cell):
			_path_cond.erase(cell)
			changed = true
	return changed


## A walker just stepped onto `cell` (the crowd calls this): path wear goes where people walk.
func stepped_on(cell: Vector2i) -> void:
	if not _path_cond.has(cell):
		return
	if _trail.size() < _TRAIL_SIZE:
		_trail.append(cell)
	else:
		_trail[_trail_next] = cell
		_trail_next = (_trail_next + 1) % _TRAIL_SIZE


func _wear_paths(dt: float) -> bool:
	if _path_cond.is_empty() or _sim.students.is_empty():
		return false
	var day_len := maxf(1.0, _sim.rules.day_length)
	var dmg := _sim.rules.character_path_damage
	if dmg <= 0.0:
		return false
	_step_accum += float(_sim.students.size()) * STEPS_PER_STUDENT_PER_DAY * wear_rate * (dt / day_len)
	var steps := int(floor(_step_accum))
	if steps <= 0:
		return false
	_step_accum -= float(steps)
	var cells: Array = _path_cond.keys()
	var count := cells.size()
	var changed := false
	for _i in steps:
		var cell: Vector2i = _trail[_sim.rng.randi_range(0, _trail.size() - 1)] if not _trail.is_empty() \
				else cells[_sim.rng.randi_range(0, count - 1)]
		var prev := float(_path_cond.get(cell, 0.0))  # 0: a trail cell no longer painted, skipped
		if prev > 0.0:
			_path_cond[cell] = maxf(0.0, prev - dmg)
			changed = true
	return changed


func _wear_decorations(dt: float) -> void:
	for id_var: Variant in _deco_cond.keys():
		var id := int(id_var)
		var def := _sim.session.def_of(id)
		if not wears(def):
			continue
		var prev := float(_deco_cond[id])
		if prev <= 0.0:
			continue
		var next := maxf(0.0, prev - def.decay * wear_rate * dt)
		if not is_equal_approx(next, prev):
			_deco_cond[id] = next
			decoration_changed.emit(id, next)
			if prev > FILTHY_THRESHOLD + 1e-6 and next <= FILTHY_THRESHOLD + 1e-6:
				decoration_worn.emit(id)


func _step_workers(dt: float) -> bool:
	var paths_dirty := false
	var workers := _workers_of("Janitor") + _workers_of("Landscaper")
	for w in workers:
		var remaining := dt
		while remaining > 0.0:
			if not active_jobs.has(w):
				var next_job := _assign_job(w)
				if next_job.is_empty():
					break
				active_jobs[w] = next_job
				job_started.emit(w, next_job.duplicate())
			var job: Dictionary = active_jobs[w]
			if not _job_target_valid(job):
				active_jobs.erase(w)
				continue
			var time_left := float(job["time_left"])
			if remaining < time_left:
				job["time_left"] = time_left - remaining
				remaining = 0.0
			else:
				remaining -= time_left
				var done := job.duplicate()
				active_jobs.erase(w)
				if _complete_job(done):
					paths_dirty = true
				job_finished.emit(w, done)
	return paths_dirty


func _assign_job(worker: Person) -> Dictionary:
	var stype := worker.type.role if worker.type != null else ""
	if stype == "Janitor":
		return _pick_janitor_job()
	if stype == "Landscaper":
		return _pick_landscaper_job()
	return {}


func _pick_janitor_job() -> Dictionary:
	var claimed_cells := {}
	var claimed_decos := {}
	for job: Dictionary in active_jobs.values():
		if String(job.get("kind", "")) == "sweep":
			claimed_cells[job["cell"]] = true
		elif String(job.get("kind", "")) == "clean":
			claimed_decos[int(job["building_id"])] = true

	var best_kind := ""
	var best_cond := WORN_EPS
	var best_cell := Vector2i.ZERO
	var best_id := 0

	for cell: Vector2i in _path_cond:
		if claimed_cells.has(cell):
			continue
		var c := float(_path_cond[cell])
		if c < best_cond:
			best_cond = c
			best_kind = "sweep"
			best_cell = cell

	for id: int in worn_decorations(false, WORN_EPS):
		if claimed_decos.has(id):
			continue
		var c := float(_deco_cond[id])
		if c < best_cond:
			best_cond = c
			best_kind = "clean"
			best_id = id

	if best_kind == "sweep":
		return {"kind": "sweep", "cell": best_cell, "time_left": JANITOR_RESTORE_INTERVAL}
	if best_kind == "clean":
		return {"kind": "clean", "building_id": best_id, "time_left": JANITOR_RESTORE_INTERVAL}
	return {}


func _pick_landscaper_job() -> Dictionary:
	var claimed := {}
	for job: Dictionary in active_jobs.values():
		if String(job.get("kind", "")) == "spray":
			claimed[int(job["building_id"])] = true

	var best_id := 0
	var best_cond := WORN_EPS
	for id: int in worn_decorations(true, WORN_EPS):
		if claimed.has(id):
			continue
		var c := float(_deco_cond[id])
		if c < best_cond:
			best_cond = c
			best_id = id
	if best_id == 0:
		return {}
	return {"kind": "spray", "building_id": best_id, "time_left": LANDSCAPER_RESTORE_INTERVAL}


func _job_target_valid(job: Dictionary) -> bool:
	var kind := String(job.get("kind", ""))
	if kind == "sweep":
		return _path_cond.has(job["cell"])
	var id := int(job.get("building_id", 0))
	return _deco_cond.has(id) and _sim.session.def_of(id) != null


func _complete_job(job: Dictionary) -> bool:
	var kind := String(job.get("kind", ""))
	if kind == "sweep":
		var cell: Vector2i = job["cell"]
		if _path_cond.has(cell):
			_path_cond[cell] = 1.0
			return true
		return false
	var id := int(job.get("building_id", 0))
	if _deco_cond.has(id):
		_deco_cond[id] = 1.0
		decoration_changed.emit(id, 1.0)
	return false


func _workers_of(staff_type: String) -> Array[Person]:
	var out: Array[Person] = []
	for p in _sim.staff:
		if p.type != null and p.type.role == staff_type:
			out.append(p)
	return out


func _on_placed(id: int) -> void:
	var def := _sim.session.def_of(id)
	if def != null and def.is_decoration:
		_deco_cond[id] = 1.0


func _on_removed(id: int, _refund: int) -> void:
	_deco_cond.erase(id)
	for w: Person in active_jobs.keys():
		var job: Dictionary = active_jobs[w]
		if int(job.get("building_id", 0)) == id:
			active_jobs.erase(w)


func _on_fired(member: Person) -> void:
	active_jobs.erase(member)
