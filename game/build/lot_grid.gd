class_name LotGrid
extends RefCounted
## The school lot as a grid of 1 m cells on the Godot XZ plane. A cell is free, blocked (the
## map's own buildings and obstacles) or held by a placed object. Pure bookkeeping, no nodes.

const BLOCKED := -1
const FREE := 0

var origin := Vector2.ZERO  # Godot (x, z) of cell (0, 0)'s min corner
var size := Vector2i.ZERO
var _cells := PackedInt32Array()
var _next_id := 1
var _held := {}  # id -> PackedInt32Array of cell indices


## A grid covering `bounds` (an XZ rect, e.g. World.camera_bounds() flattened), whole cells only.
static func create(bounds: Rect2) -> LotGrid:
	var g := LotGrid.new()
	g.origin = bounds.position.round()
	g.size = Vector2i(floori(bounds.end.x - g.origin.x), floori(bounds.end.y - g.origin.y)).max(Vector2i.ZERO)
	g._cells.resize(g.size.x * g.size.y)
	g._cells.fill(FREE)
	return g


## Grid for a loaded World: its camera bounds, with the map's own footprints and unwalkable areas
## (the pre-built school, trees, fences) blocked.
static func for_world(world: World) -> LotGrid:
	var cb := world.camera_bounds()
	var g := create(Rect2(cb.position.x, cb.position.z, cb.size.x, cb.size.z))
	for path in world.get_settings().get("terrain_meshes", PackedStringArray()):
		var nodes_path := String(path).get_basename() + ".nodes.json"
		for area in ["footprint", "unwalkable"]:
			for r in Footprint.load_nodes(nodes_path, area).rects:
				g.block_rect(r)
	return g


## The held cells by object id. The map's own blocked cells come from the scenario, not from here.
func to_dict() -> Dictionary:
	var held := {}
	for id: int in _held:
		held[str(id)] = Array(_held[id] as PackedInt32Array)
	return {"size": [size.x, size.y], "next_id": _next_id, "held": held}


## Loads what to_dict() saved into a grid of the same size, replacing whatever objects it held.
## False (and nothing changed) if the size differs or a cell index is off the grid.
func from_dict(d: Dictionary) -> bool:
	if Vector2i(int(d["size"][0]), int(d["size"][1])) != size:
		return false
	for cells: Array in (d["held"] as Dictionary).values():
		for i: Variant in cells:
			if int(i) < 0 or int(i) >= _cells.size():
				return false
	for id: int in _held.keys():
		release(id)
	_next_id = int(d["next_id"])
	for key: String in d["held"]:
		var idx := PackedInt32Array()
		for i: Variant in d["held"][key]:
			idx.append(int(i))
			_cells[int(i)] = int(key)
		_held[int(key)] = idx
	return true


func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x - origin.x), floori(p.y - origin.y))


## Godot XZ position of a cell's min corner.
func corner_of(cell: Vector2i) -> Vector2:
	return origin + Vector2(cell)


## Godot XZ position of a cell's centre.
func centre_of(cell: Vector2i) -> Vector2:
	return corner_of(cell) + Vector2(0.5, 0.5)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


## Value of a cell: BLOCKED, FREE, or the id of what holds it. Off-grid cells read as BLOCKED.
func state(cell: Vector2i) -> int:
	return _cells[cell.y * size.x + cell.x] if in_bounds(cell) else BLOCKED


## Cells whose centres lie inside any of `rects` (so a 17.9 m box covers 18 cells).
func cells_under(rects: Array[Rect2]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for r in rects:
		var a := cell_at(r.position + Vector2(0.5, 0.5) - Vector2(0.001, 0.001)).max(Vector2i(-1, -1))
		var b := cell_at(r.end - Vector2(0.5, 0.5))
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var c := Vector2i(x, y)
				var centre := centre_of(c)
				if r.has_point(centre) and not seen.has(c):
					seen[c] = true
					out.append(c)
	return out


## Cells that any of `rects` overlaps by more than a millimetre.
func cells_touching(rects: Array[Rect2]) -> Array[Vector2i]:
	var grown: Array[Rect2] = []
	for r in rects:
		grown.append(r.grow(0.499))
	return cells_under(grown)


func block_rect(r: Rect2) -> void:
	for c in cells_under([r]):
		if in_bounds(c):
			_cells[c.y * size.x + c.x] = BLOCKED


## True if every cell is free or already held by the object being moved.
func can_take(cells: Array[Vector2i], moving_id := 0) -> bool:
	if cells.is_empty():
		return false
	for c in cells:
		var occupant := state(c)
		if occupant != FREE and occupant != moving_id:
			return false
	return true


## Takes the cells for a new object and returns its id, or 0 if any is not free.
func take(cells: Array[Vector2i]) -> int:
	if not can_take(cells):
		return 0
	var id := _next_id
	_next_id += 1
	_hold(id, cells)
	return id


## Moves a footprint atomically, keeping its id. The old cells stay held if the move is blocked.
func relocate(id: int, cells: Array[Vector2i]) -> bool:
	if not _held.has(id) or not can_take(cells, id):
		return false
	release(id)
	_hold(id, cells)
	return true


func _hold(id: int, cells: Array[Vector2i]) -> void:
	var idx := PackedInt32Array()
	for c in cells:
		var i := c.y * size.x + c.x
		_cells[i] = id
		idx.append(i)
	_held[id] = idx


## Frees the cells `id` holds that are not in `cells` (it never takes new ones).
func keep_only(id: int, cells: Array[Vector2i]) -> void:
	if not _held.has(id):
		return
	var keep := {}
	for c in cells:
		keep[c.y * size.x + c.x] = true
	var idx := PackedInt32Array()
	for i in _held[id] as PackedInt32Array:
		if keep.has(i):
			idx.append(i)
		else:
			_cells[i] = FREE
	_held[id] = idx


## Frees an object's cells. Returns false if the id is unknown.
func release(id: int) -> bool:
	if not _held.has(id):
		return false
	for i in _held[id] as PackedInt32Array:
		_cells[i] = FREE
	_held.erase(id)
	return true
