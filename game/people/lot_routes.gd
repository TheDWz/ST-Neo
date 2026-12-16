# SPDX-License-Identifier: GPL-3.0-or-later
class_name LotRoutes
extends RefCounted
## Walking routes over the lot for Crowd, as lists of XZ points: from the gate, from where someone stands, to an
## errand point or a queue spot, and a random cell to wander to. When NavGrid finds no way, a route falls back to a
## straight line so nobody is left stuck.

const WANDER_MAX_RADIUS := 14
const STAFF_WANDER_MAX_RADIUS := 8
const _WANDER_MIN_RADIUS := 3
const _WANDER_ATTEMPTS := 24

## The walkable cell people enter and leave by, next to World.start_point(); (-1, -1) before setup().
var gate_cell := Vector2i(-1, -1)
var _session: BuildSession = null
var _nav: NavGrid = null
var _world: World = null
var _rng: RandomNumberGenerator = null  # Crowd's, so wandering draws from the generator it saves


func setup(session: BuildSession, nav: NavGrid, world: World, rng: RandomNumberGenerator) -> void:
	_session = session
	_nav = nav
	_world = world
	_rng = rng
	gate_cell = _compute_gate_cell()


func clear() -> void:
	_session = null
	_nav = null
	_world = null
	_rng = null
	gate_cell = Vector2i(-1, -1)


## Where people appear and leave: the level's start point.
func spawn_xz() -> Vector2:
	var sp := _world.start_point()
	return Vector2(sp.x, sp.z)


func from_gate(dest_cell: Vector2i) -> PackedVector2Array:
	var pts := PackedVector2Array([spawn_xz()])
	if gate_cell.x >= 0 and dest_cell.x >= 0:
		var leg := _nav.route(gate_cell, dest_cell)
		if not leg.is_empty():
			pts.append_array(leg)
			return pts
	if dest_cell.x >= 0:
		pts.append(_session.grid.centre_of(dest_cell))
	return pts


func from_xz(cur_xz: Vector2, dest_cell: Vector2i) -> PackedVector2Array:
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
	if gate_cell.x >= 0:
		pts = _nav.route(gate_cell, dest_cell)
		if not pts.is_empty():
			var out := PackedVector2Array([cur_xz])
			out.append_array(pts)
			return out
	return PackedVector2Array([cur_xz, _session.grid.centre_of(dest_cell)])


func to_point(cur: Vector2, approach_cell: Vector2i, dest_xz: Vector2) -> PackedVector2Array:
	if cur.distance_to(dest_xz) <= 1.8:
		return PackedVector2Array([dest_xz])
	var pts := from_xz(cur, approach_cell)
	if pts.is_empty() or pts[pts.size() - 1].distance_to(dest_xz) > 0.05:
		pts.append(dest_xz)
	return pts


func to_queue_slot(cur: Vector2, slot_xz: Vector2) -> PackedVector2Array:
	if cur.distance_to(slot_xz) <= 1.8:
		return PackedVector2Array([slot_xz])
	var slot_cell := _session.grid.cell_at(slot_xz)
	var dest_cell := slot_cell if _session.walkable(slot_cell) \
			else _nav.nearest_walkable(slot_cell)
	var pts := from_xz(cur, dest_cell)
	if pts.is_empty() or pts[pts.size() - 1].distance_to(slot_xz) > 0.05:
		pts.append(slot_xz)
	return pts


func wander_cell(from_cell: Vector2i, max_radius: int = WANDER_MAX_RADIUS) -> Vector2i:
	var anchors: Array[Vector2i] = []
	for id: int in _session.placed_ids():
		var door := _nav.entrance_cell(id)
		if door.x >= 0:
			anchors.append(door)
	if anchors.is_empty():
		anchors.append(gate_cell if gate_cell.x >= 0 else _session.grid.size / 2)

	var anchor := anchors[_rng.randi_range(0, anchors.size() - 1)]
	var grid := _session.grid
	var start_cell := from_cell if _session.walkable(from_cell) else gate_cell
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
	return fallback if fallback.x >= 0 else gate_cell


func _compute_gate_cell() -> Vector2i:
	if _session == null or _nav == null or _world == null:
		return Vector2i(-1, -1)
	var grid := _session.grid
	if grid.size.x <= 0 or grid.size.y <= 0:
		return Vector2i(-1, -1)
	var spawn_cell := grid.cell_at(spawn_xz())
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
