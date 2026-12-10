class_name SchoolEvents
extends RefCounted
## Disasters, as the original's Create Havoc menu starts them: an earthquake or hurricane damages every
## building for a while; a tornado crosses the lot and wrecks what it passes. Advanced by SchoolSim.

signal started(kind: String)
signal ended(kind: String)

const KINDS := ["tornado", "earthquake", "hurricane"]
## Seconds an earthquake or hurricane lasts. Measured: one earthquake took 0.44 off a classroom, which
## is EarthquakeDamage 0.022 per second for 20 s. The hurricane is assumed to match.
const DURATION := 20.0
## Happiness each student loses over an earthquake (measured: -16 against a quiet day). The hurricane's
## effect couldn't be separated from its wrecked classroom's, so it has none here.
const EARTHQUAKE_HAPPINESS := -16.0
## shortcut: the tornado's path, speed, reach and life are read off one sighting (gone within 30 s,
## crossing beyond the lot); measure one that hits buildings before trusting them.
const TORNADO_SPEED := 8.0
const TORNADO_RADIUS := 6.0
const TORNADO_LIFE := 30.0

var kind := ""  ## the disaster under way, "" when none
var time_left := 0.0
var tornado_xz := Vector2.ZERO
var tornado_dir := Vector2.ZERO

var _sim: SchoolSim


func setup(sim: SchoolSim) -> void:
	_sim = sim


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


# From a random point on the lot's edge, toward a random point near the middle, so it may hit buildings.
func _aim_tornado() -> void:
	var grid := _sim.session.grid
	var lo := grid.corner_of(Vector2i.ZERO)
	var hi := grid.corner_of(grid.size)
	var rng := _sim.rng
	var t := rng.randf()
	var edges := [Vector2(lerpf(lo.x, hi.x, t), lo.y), Vector2(lerpf(lo.x, hi.x, t), hi.y),
			Vector2(lo.x, lerpf(lo.y, hi.y, t)), Vector2(hi.x, lerpf(lo.y, hi.y, t))]
	tornado_xz = edges[rng.randi_range(0, 3)]
	var target := (lo + hi) / 2.0 + Vector2(rng.randf_range(-0.2, 0.2) * (hi.x - lo.x), rng.randf_range(-0.2, 0.2) * (hi.y - lo.y))
	tornado_dir = (target - tornado_xz).normalized()


# Lot space, the same as LotGrid.corner_of (placed nodes sit under a parent at the origin).
func _xz_of(id: int) -> Vector2:
	var node := _sim.session.node_of(id)
	return Vector2(node.position.x, node.position.z) if node != null else Vector2.INF
