class_name SchoolEvents
extends RefCounted
## Disasters, as the original's Create Havoc menu starts them: an earthquake or hurricane damages every
## building for a while; a tornado crosses the lot and wrecks what it passes. Advanced by SchoolSim.

signal started(kind: String)
signal ended(kind: String)
signal fire_started(id: int)

const KINDS := ["tornado", "earthquake", "hurricane"]
## Fires per building per day. Measured over a 100-day run: worn-out buildings (at the 0.33 floor)
## burned about 4% a day (16 in ~380 building-days); above the floor, 2 fires in ~300 building-days.
const FIRE_CHANCE_PER_DAY := 0.007
const WORN_FIRE_FACTOR := 6.0
## Seconds an earthquake or hurricane lasts. Measured: one earthquake took 0.44 off a classroom, which
## is EarthquakeDamage 0.022 per second for 20 s. The hurricane is assumed to match.
const DURATION := 20.0
## Happiness each student loses over an earthquake (measured: -16 against a quiet day). The hurricane's
## effect couldn't be separated from its wrecked classroom's, so it has none here.
const EARTHQUAKE_HAPPINESS := -16.0
## The tornado: four sightings in the original spawned around the lot's edge (by the road, the barn,
## the fields), were gone within about 16 s and hit nothing; morale dipped 1-5 points.
## shortcut: speed and reach are guesses (no hit was ever seen); TornadoDamage applies per second in reach.
const TORNADO_SPEED := 8.0
const TORNADO_RADIUS := 6.0
const TORNADO_LIFE := 16.0

var kind := ""  ## the disaster under way, "" when none
var time_left := 0.0
var tornado_xz := Vector2.ZERO
var tornado_dir := Vector2.ZERO
## Buildings on fire, id -> true, until the next day end removes them. For the view.
var burning: Dictionary = {}
## Fires per building per day. A test-only path sets it to 1.0 to make every building burn.
var fire_chance_per_day := FIRE_CHANCE_PER_DAY

var _sim: SchoolSim


func setup(sim: SchoolSim) -> void:
	_sim = sim
	_sim.session.clock.day_ended.connect(_on_day_ended)


func to_dict() -> Dictionary:
	return {"kind": kind, "time_left": time_left, "tornado_xz": [tornado_xz.x, tornado_xz.y],
			"tornado_dir": [tornado_dir.x, tornado_dir.y], "burning": burning.keys()}


func from_dict(d: Dictionary) -> void:
	kind = String(d["kind"])
	time_left = float(d["time_left"])
	tornado_xz = Vector2(float(d["tornado_xz"][0]), float(d["tornado_xz"][1]))
	tornado_dir = Vector2(float(d["tornado_dir"][0]), float(d["tornado_dir"][1]))
	burning.clear()
	for id: Variant in d["burning"]:
		burning[int(id)] = true


## Starts a fire in building `id` now. False for an unknown id or one already burning.
func start_fire(id: int) -> bool:
	if _sim.session.def_of(id) == null or burning.has(id):
		return false
	burning[id] = true
	_sim.damage(id, 1.0)
	fire_started.emit(id)
	return true


# Day end: burnt-out buildings are gone (no sale), then each survivor may catch fire. Kept apart from
# the Create Havoc disasters: a fire needs no kind.
func _on_day_ended(_day: int) -> void:
	for id: int in burning.keys():
		_sim.session.remove(id, false)
	burning.clear()
	for id: int in _sim.session.placed_ids():
		if _sim.rng.randf() < fire_chance(id):
			start_fire(id)


## Today's chance that building `id` catches fire: much higher once it is worn out.
func fire_chance(id: int) -> float:
	var worn := _sim.condition(id) <= Ledger.WORN_OUT + 0.001
	return minf(1.0, fire_chance_per_day * (WORN_FIRE_FACTOR if worn else 1.0))


## Starts a disaster now. False for an unknown kind or while another is under way.
func start(what: String) -> bool:
	if not what in KINDS or not kind.is_empty():
		return false
	kind = what
	if what == "tornado":
		time_left = TORNADO_LIFE
		_aim_tornado()
	else:
		time_left = DURATION
	started.emit(kind)
	return true


func advance(dt: float) -> void:
	if kind.is_empty() or dt <= 0.0:
		return
	var step := minf(dt, time_left)
	var r := _sim.rules
	match kind:
		"earthquake":
			_damage_all(r.earthquake_damage * step)
			for s in _sim.students:
				s.happiness = clampf(s.happiness + EARTHQUAKE_HAPPINESS * step / DURATION, 0.0, 100.0)
		"hurricane":
			_damage_all(r.hurricane_damage * step)
		"tornado":
			tornado_xz += tornado_dir * TORNADO_SPEED * step
			for id: int in _sim.session.placed_ids():
				if _xz_of(id).distance_to(tornado_xz) <= TORNADO_RADIUS:
					_sim.damage(id, r.tornado_damage * step)
	time_left -= step
	if time_left <= 0.0:
		var done := kind
		kind = ""
		ended.emit(done)


func _damage_all(amount: float) -> void:
	for id: int in _sim.session.placed_ids():
		_sim.damage(id, amount)


# From a random point on the lot's edge, in a random direction: it may cross the lot or wander off it.
func _aim_tornado() -> void:
	var grid := _sim.session.grid
	var lo := grid.corner_of(Vector2i.ZERO)
	var hi := grid.corner_of(grid.size)
	var rng := _sim.rng
	var t := rng.randf()
	var edges := [Vector2(lerpf(lo.x, hi.x, t), lo.y), Vector2(lerpf(lo.x, hi.x, t), hi.y),
			Vector2(lo.x, lerpf(lo.y, hi.y, t)), Vector2(hi.x, lerpf(lo.y, hi.y, t))]
	tornado_xz = edges[rng.randi_range(0, 3)]
	# A point in a circle, not an angle: sin and cos round differently between systems (multiplayer guests drift).
	var x := 0.0
	var y := 0.0
	var length_sq := 0.0
	while length_sq < 0.01 or length_sq > 1.0:
		x = rng.randf_range(-1.0, 1.0)
		y = rng.randf_range(-1.0, 1.0)
		length_sq = x * x + y * y
	tornado_dir = Vector2(x / sqrt(length_sq), y / sqrt(length_sq))


# Lot space, the same as LotGrid.corner_of (placed nodes sit under a parent at the origin).
func _xz_of(id: int) -> Vector2:
	var node := _sim.session.node_of(id)
	return Vector2(node.position.x, node.position.z) if node != null else Vector2.INF
