class_name NavGrid
extends RefCounted
## Where people can walk on the school lot: an AStarGrid2D over BuildSession's LotGrid.
##
## A cell is solid when LotGrid holds anything but FREE (the map's own buildings, placed
## buildings), except the entrance cell of every placed building: that one is the door and stays
## walkable. Painted path tiles cost half, so routes prefer them. Solid cells are updated from
## BuildSession's placed/removed signals; painting emits nothing, so callers use refresh_cell().

## Weight scale of a painted path tile. Every other walkable cell weighs 1.0.
const PATH_WEIGHT_SCALE := 0.5

const _NO_CELL := Vector2i(-1, -1)

var _session: BuildSession
var _grid: LotGrid
var _astar := AStarGrid2D.new()
var _entrance_cells := {}  # Vector2i -> true, the walkable door cells
var _def_entrances := {}  # mesh_exterior String -> Transform3D or null


## Builds the grid for a set-up session and starts following its placed/removed signals.
func setup(session: BuildSession) -> void:
	_session = session
	_grid = session.grid
	_def_entrances.clear()
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(Vector2i.ZERO, _grid.size)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_astar.update()  # set_point_solid() and friends refuse to work before the first update
	if session.placed.is_connected(_on_placed):
		session.placed.disconnect(_on_placed)
	if session.removed.is_connected(_on_removed):
		session.removed.disconnect(_on_removed)
	session.placed.connect(_on_placed)
	session.removed.connect(_on_removed)
	if not session.relocated.is_connected(_on_placed):
		session.relocated.connect(_on_placed)
	refresh()


## Rebuilds every cell's solidity and weight, e.g. after painting without a per-cell call, or
## when several things changed at once.
func refresh() -> void:
	if _session == null or _grid == null or _grid.size.x <= 0 or _grid.size.y <= 0:
		return
	_entrance_cells.clear()
	for id: int in _session.placed_ids():
		var door := entrance_cell(id)
		if _grid.in_bounds(door):
			_entrance_cells[door] = true
	for y in _grid.size.y:
		for x in _grid.size.x:
			var cell := Vector2i(x, y)
			var walkable := _walkable(cell)
			_astar.set_point_solid(cell, not walkable)
			if walkable:
				_astar.set_point_weight_scale(cell, _weight_of(cell))
	_astar.update()


## Re-applies one cell after its ground tile changed (painting emits no signal).
func refresh_cell(cell: Vector2i) -> void:
	if _session == null or _grid == null or not _grid.in_bounds(cell):
		return
	var walkable := _walkable(cell)
	_astar.set_point_solid(cell, not walkable)
	if walkable:
		_astar.set_point_weight_scale(cell, _weight_of(cell))
	_astar.update()


## The cell of a placed building's door: its "gridentrance" point in the mesh's own space, through
## the placed node's transform. Without that point the middle of the footprint's -Z edge is used.
## Returns (-1, -1) for an unknown building, a busted mesh or an entrance off the lot.
func entrance_cell(id: int) -> Vector2i:
	if _session == null or _grid == null:
		return _NO_CELL
	var def := _session.def_of(id)
	if def == null:
		return _NO_CELL
	var node := _session.node_of(id)
	if node == null:
		return _NO_CELL
	var xf: Variant = _entrance_transform(def)
	if xf == null:
		var fp := _session.footprint(def)
		if fp.is_empty():
			return _NO_CELL
		var b := fp.bounds()
		# shortcut: without a gridentrance point the door is taken to be 0.5 m outside the middle
		# of the footprint's -Z edge (its front after the node's rotation); real models may differ.
		xf = Transform3D(Basis(), Vector3(b.get_center().x, 0.0, b.position.y - 0.5))
	var origin: Vector3 = _global_transform_of(node) * (xf as Transform3D).origin
	return _grid.cell_at(Vector2(origin.x, origin.z))


## Cell-centre points (Godot x, z) from from_cell to to_cell, or empty when either end is off the
## lot or solid or no route exists. Entrance cells are walkable, so they work as goals.
func route(from_cell: Vector2i, to_cell: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _session == null or not _walkable(from_cell) or not _walkable(to_cell):
		return out
	for cell: Vector2i in _astar.get_id_path(from_cell, to_cell):
		out.append(_centre_of(cell))
	return out


## The walkable cell closest (straight-line) to `cell`, for a start that lands inside a block.
## Returns (-1, -1) when nothing on the lot is walkable.
func nearest_walkable(cell: Vector2i) -> Vector2i:
	if _session == null or _grid == null:
		return _NO_CELL
	if _walkable(cell):
		return cell
	# Rings outward from `cell`: a cell on ring r is at least r away, so stop once r * r passes the best found.
	# Ties go to the lowest (y, x), as a row-by-row scan of the whole lot would pick.
	var best := _NO_CELL
	var best_distance := INF
	var limit := maxi(_grid.size.x, _grid.size.y) + absi(cell.x) + absi(cell.y)
	for r in range(1, limit + 1):
		if float(r * r) > best_distance:
			break
		for y in range(cell.y - r, cell.y + r + 1):
			var step := 1 if absi(y - cell.y) == r else 2 * r  # whole top and bottom rows, only the ends of the others
			for x in range(cell.x - r, cell.x + r + 1, step):
				var candidate := Vector2i(x, y)
				if not _walkable(candidate):
					continue
				var distance := Vector2(candidate).distance_squared_to(Vector2(cell))
				if distance < best_distance or (distance == best_distance \
						and (y < best.y or (y == best.y and x < best.x))):
					best_distance = distance
					best = candidate
	return best


func _walkable(cell: Vector2i) -> bool:
	return _grid.in_bounds(cell) \
			and (_session.walkable(cell) or _entrance_cells.has(cell))


func _centre_of(cell: Vector2i) -> Vector2:
	return _grid.corner_of(cell) + Vector2(0.5, 0.5)


func _weight_of(cell: Vector2i) -> float:
	if _session.is_walkway(cell):
		return PATH_WEIGHT_SCALE
	return 1.0


## The first "gridentrance" transform of a def's mesh, cached per mesh. Null when it has none.
func _entrance_transform(def: BuildingDef) -> Variant:
	if _def_entrances.has(def.mesh_exterior):
		return _def_entrances[def.mesh_exterior]
	var xf: Variant = null
	var glb := BuildingCatalog.glb_path(_session.import_dir, def.mesh_exterior)
	if not glb.is_empty():
		var nodes_path := glb.get_basename() + ".nodes.json"
		if FileAccess.file_exists(nodes_path):
			xf = ActionPointDef.entrance_of(nodes_path)
	_def_entrances[def.mesh_exterior] = xf
	return xf


# The placed node's transform through its parents without needing to be in the scene tree
# (Node3D.global_transform() refuses to answer outside it, and tests build sessions that way).
func _global_transform_of(node: Node3D) -> Transform3D:
	var xf := node.transform
	var parent := node.get_parent()
	while parent is Node3D:
		xf = (parent as Node3D).transform * xf
		parent = parent.get_parent()
	return xf


func _on_placed(_id: int) -> void:
	refresh()


func _on_removed(_id: int, _refund: int) -> void:
	refresh()
