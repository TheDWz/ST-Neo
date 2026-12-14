class_name BuildSession
extends Node
## Building on a loaded World: placement on the lot grid, money, the calendar and daily running
## costs. The build-mode UI drives this; it holds the game state, not the input handling.

signal placed(id: int)
signal removed(id: int, refund: int)
signal relocated(id: int)

const RANKS := ["portable", "standard", "deluxe"]
## Buildings and decorations stand this far above the lot's ground: all 2,738 in the challenge saves do. A model's own
## lawn, curbs and built-in paths lie up to 5 mm below its origin, so on the ground itself the terrain hides them.
const STAND_HEIGHT := 0.1

var world: World
var catalog: BuildingCatalog
var grid: LotGrid
var ground: GroundTiles
var rules: SimRules
var ledger := Ledger.new()
var clock := SchoolClock.new()
## Tests that place buildings without their prerequisites turn this off.
var unlocks_enforced := true
var sales_scalar := 0.5
## A challenge school that starts built moves no money at its Day 0 -> 1 change (measured: Cheapskate kept
## its $1,000 into Day 1; a school built during Day 0 is charged, docs/challenges.md).
var quiet_day0_end := false
## UniqueNames unlocked whatever their prerequisites (a mod storyline's "unlock" effect; ModStories.unlocked).
var unlocked_names := {}
## Buildings a loaded save had that no longer exist (their mod is gone); see from_dict(drop_missing).
var dropped := 0
var import_dir := ""
var _root: Node3D
var _footprints := {}  # def id -> Footprint
var _bodies := {}  # def id -> Footprint of its unwalkable areas
var _aprons := {}  # placed id -> Array[Vector2i] of white apron cells
var _walkway := {}  # every apron cell -> true
var _placed := {}  # grid id -> {"def": BuildingDef, "node": Node3D, "built_at": float, "cell": Vector2i, "rot": int}


## Sets up a session on a World that has a scenario loaded.
func setup(dir: String, the_world: World, the_catalog: BuildingCatalog = null) -> void:
	import_dir = dir
	world = the_world
	catalog = the_catalog if the_catalog != null else BuildingCatalog.load_from(import_dir)
	grid = LotGrid.for_world(world)
	rules = SimRules.load_from(import_dir)
	clock.class_length = rules.class_length
	clock.break_length = rules.break_length
	clock.day_length = rules.day_length
	sales_scalar = rules.building_sales_scalar
	ground = GroundTiles.new()
	ground.name = "Ground"
	world.add_child(ground)
	ground.setup(import_dir, grid, world.ground_height())
	_root = Node3D.new()
	_root.name = "Placed"
	world.add_child(_root)
	clock.day_ended.connect(_on_day_ended)


# The placed buildings and painted ground live under the World; take them with the session.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Node in [_root, ground]:
			if is_instance_valid(n):
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				n.free()


func _process(delta: float) -> void:
	clock.advance(delta)


## Everything the session holds as plain values: money, the calendar, the lot's cells, the ground and
## each placed building (its def, cell, turn and age).
func to_dict() -> Dictionary:
	var items := []
	for id: int in _placed:
		var e: Dictionary = _placed[id]
		var cell: Vector2i = e["cell"]
		items.append({"id": id, "def": (e["def"] as BuildingDef).id, "cell": [cell.x, cell.y],
				"rot": e["rot"], "built_at": e["built_at"]})
	return {"ledger": ledger.to_dict(), "clock": clock.to_dict(), "sales_scalar": sales_scalar,
			"quiet_day0_end": quiet_day0_end,
			"grid": grid.to_dict(), "ground": ground.to_dict(), "placed": items}


## Loads what to_dict() saved into this freshly set-up session (the same level). Rebuilds the building
## nodes and emits `placed` for each so the views and the nav grid follow; nothing is charged.
## False if the save doesn't fit the lot or names a building this import lacks; with `drop_missing` (the player chose
## to load a save whose mods are gone) such buildings are left out instead and counted in `dropped`.
func from_dict(d: Dictionary, drop_missing := false) -> bool:
	assert(_placed.is_empty(), "BuildSession.from_dict wants a fresh session")
	var missing := {}
	for item: Dictionary in d["placed"]:
		if catalog.get_def(String(item["def"])) == null:
			if not drop_missing:
				push_warning("BuildSession: the save has a building this import lacks: %s" % item["def"])
				return false
			missing[int(item["id"])] = true
	if not grid.from_dict(d["grid"]):
		return false
	for id: int in missing:
		grid.release(id)
	dropped = missing.size()
	ledger.from_dict(d["ledger"])
	clock.from_dict(d["clock"])
	sales_scalar = float(d["sales_scalar"])
	quiet_day0_end = bool(d.get("quiet_day0_end", false))
	ground.from_dict(d["ground"])
	for item: Dictionary in d["placed"]:
		if missing.has(int(item["id"])):
			continue
		var def := catalog.get_def(String(item["def"]))
		var cell := Vector2i(int(item["cell"][0]), int(item["cell"][1]))
		var rot := int(item["rot"])
		var node := _instance(def)
		if node != null:
			node.transform = plan(def, cell, rot)["transform"]
			_root.add_child(node)
			world.add_shadow_pass(node)
		_placed[int(item["id"])] = {"def": def, "node": node, "built_at": float(item["built_at"]), "rot": rot,
				"cell": cell}
	for id: int in _placed:
		# Saves before 1.0.1 held the apron too: let it go, so it is open ground as now.
		var e: Dictionary = _placed[id]
		grid.keep_only(id, held_cells(e["def"], e["cell"], int(e["rot"])))
		_sync_apron(id)
		placed.emit(id)
	return true


func footprint(def: BuildingDef) -> Footprint:
	if not _footprints.has(def.id):
		_footprints[def.id] = Footprint.for_def(import_dir, def)
	return _footprints[def.id]


## The cells of `def`'s footprint that its body (every cell an "unwalkable" box overlaps) leaves free at `cell`/`rot`:
## the original lays its first walkway style there for every building, so a building stands on a white apron. A
## portable placed here gets a one-cell ring. In the challenge saves 337 of 338 buildings' aprons are exactly these
## cells (docs/formats.md, "Building placement and aprons"). Decorations and bodiless meshes get none.
func apron_cells(def: BuildingDef, cell: Vector2i, rot: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if def.is_decoration:
		return out
	if not _bodies.has(def.id):
		_bodies[def.id] = Footprint.unwalkable_for(import_dir, def)
	var body := _bodies[def.id] as Footprint
	if body.is_empty():
		return out
	var p := plan(def, cell, rot)
	var inside := {}
	for c: Vector2i in grid.cells_touching(body.placed_rects(p["transform"])):
		inside[c] = true
	for c: Vector2i in p["cells"]:
		if not inside.has(c):
			out.append(c)
	return out


## The cells `def` holds at `cell`/`rot`: its footprint less its apron. The apron stays open ground, as in the original:
## decorations stand on it and a neighbour's apron may overlap it, but no building's body may.
func held_cells(def: BuildingDef, cell: Vector2i, rot: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = plan(def, cell, rot)["cells"]
	if def.is_decoration:
		return cells
	var apron := {}
	for c: Vector2i in apron_cells(def, cell, rot):
		apron[c] = true
	return cells.filter(func(c: Vector2i) -> bool: return not apron.has(c))


# Recomputes building `id`'s apron (or drops it when `id` is gone) and hands every apron to the ground.
func _sync_apron(id: int) -> void:
	if _placed.has(id):
		var e: Dictionary = _placed[id]
		_aprons[id] = apron_cells(e["def"], e["cell"], int(e["rot"]))
	else:
		_aprons.erase(id)
	_walkway = {}
	for cs: Array in _aprons.values():
		for c: Vector2i in cs:
			_walkway[c] = true
	if ground != null:
		ground.set_aprons(_walkway)


## True where a person can stand: a free cell, which includes the white walkway round a building (its body holds
## the rest) but not a decoration standing on it.
func walkable(cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and grid.state(cell) == LotGrid.FREE


## True on painted path and on a building's walkway, which people prefer.
func is_walkway(cell: Vector2i) -> bool:
	return _walkway.has(cell) or (ground != null and String(ground.tile_at(cell).get("kind", "")) == GroundTiles.PATH)


## Transform and cells for `def` with its footprint's min corner on `cell`, turned `rot` quarters.
func plan(def: BuildingDef, cell: Vector2i, rot: int) -> Dictionary:
	var fp := footprint(def)
	var xf := fp.placement(grid.corner_of(cell), rot, world.ground_height() + STAND_HEIGHT)
	if not def.is_decoration:  # the original puts a building's origin on a grid point (all 338 in the challenge saves)
		xf.origin = Vector3(roundf(xf.origin.x), xf.origin.y, roundf(xf.origin.z))
	return {"transform": xf, "cells": grid.cells_under(fp.placed_rects(xf))}


## Player text for a refusal id from check() / check_paint() ("" stays "").
static func refusal_text(reason: String) -> String:
	return {"blocked": "Can't build there", "money": "Not enough money", "locked": "Not unlocked yet",
			"path": "Can't build on a path", "no footprint": "Can't build that"}.get(reason, reason)


## Why `def` can't go there ("" if it can): "locked", "money", "blocked" or "no footprint".
## Painted path is no obstacle: a building clears it, a decoration stands on it (_clear_paths), as in the original.
func check(def: BuildingDef, cell: Vector2i, rot: int, moving_id := 0) -> String:
	if moving_id == 0 and unlocks_enforced and not missing_prerequisites(def).is_empty():
		return "locked"
	if footprint(def).is_empty():
		return "no footprint"
	var cells := held_cells(def, cell, rot)
	if not grid.can_take(cells, moving_id):
		return "blocked"
	if not def.is_decoration:
		# Its body can't go on another building's walkway; its own walkway can lie on open ground, decorations and
		# other walkways, but not on a building or the map's blocked cells.
		var others := {}
		for id: int in _aprons:
			if id != moving_id:
				for c: Vector2i in _aprons[id]:
					others[c] = true
		for c in cells:
			if others.has(c):
				return "blocked"
		for c: Vector2i in apron_cells(def, cell, rot):
			var s := grid.state(c)
			if not grid.in_bounds(c) or s == LotGrid.BLOCKED or (s != moving_id and _placed.has(s) \
					and not (_placed[s]["def"] as BuildingDef).is_decoration):
				return "blocked"
	if moving_id == 0 and not ledger.can_afford(def.cost):
		return "money"
	return ""


## How many `def` count as built (docs/unlocks.md): each standing building in def's family (same Type and
## CategoryIconName) of the same or a higher rank counts, so a Large X also counts as a Small X and
## Candy Machine A as B.
func built_count(def: BuildingDef) -> int:
	var n := 0
	for id: int in _placed:
		var other: BuildingDef = _placed[id]["def"]
		if other.id == def.id or (not def.is_decoration and not other.is_decoration and other.type == def.type \
				and not def.raw.get("categoryiconname", "").is_empty() \
				and other.raw.get("categoryiconname", "") == def.raw["categoryiconname"] \
				and _rank(other) >= _rank(def)):
			n += 1
	return n


func _rank(def: BuildingDef) -> int:
	return maxi(RANKS.find(def.classification_icon.to_lower()), 0)


## The prerequisites of `def` that aren't built yet, in LockValue order; empty once it is unlocked.
## A name matching no building is skipped (met), and a type already standing is unlocked whatever it needs.
func missing_prerequisites(def: BuildingDef) -> Array[BuildingDef]:
	var missing: Array[BuildingDef] = []
	if not def.locked or def.lock_type.to_lower() != "prereq" or built_count(def) > 0 \
			or unlocked_names.has(def.unique_name):
		return missing
	for key in def.lock_values:
		var required := catalog.by_unique_name(key)
		if required != null and built_count(required) == 0:
			missing.append(required)
	return missing


## Builds `def` there and returns its id, or 0 if check() fails.
func place(def: BuildingDef, cell: Vector2i, rot: int) -> int:
	if not check(def, cell, rot).is_empty():
		return 0
	var p := plan(def, cell, rot)
	var held := held_cells(def, cell, rot)
	var id := grid.take(held)
	ledger.spend(def.cost, "build", def.id)
	if not def.is_decoration:
		clock.start()  # only a building sends the bus; decorations and paths don't
	var node := _instance(def)
	if node != null:
		node.transform = p["transform"]
		_root.add_child(node)
		world.add_shadow_pass(node)
	_placed[id] = {"def": def, "node": node, "built_at": clock.total_seconds, "rot": rot, "cell": cell}
	_clear_paths(def, held)
	_sync_apron(id)
	placed.emit(id)
	return id


# Painted path under a placed building's body goes; on its apron it stays and shows instead of the apron's own walkway
# (the original's school authors repainted aprons). Decorations stand on path and lawns stay, as in the original.
func _clear_paths(def: BuildingDef, cells: Array) -> void:
	if ground == null or def.is_decoration:
		return
	for c: Vector2i in cells:
		if String(ground.tile_at(c).get("kind", "")) == GroundTiles.PATH:
			ground.clear_tile(c)


## Moves the existing object without buying it again or resetting its age or condition.
func relocate(id: int, cell: Vector2i, rot: int) -> bool:
	var def := def_of(id)
	if def == null or not check(def, cell, rot, id).is_empty():
		return false
	var placement := plan(def, cell, rot)
	var held := held_cells(def, cell, rot)
	if not grid.relocate(id, held):
		return false
	var node := node_of(id)
	if node != null:
		node.transform = placement["transform"]
	_placed[id]["rot"] = rot
	_placed[id]["cell"] = cell
	_clear_paths(def, held)
	_sync_apron(id)
	relocated.emit(id)
	return true


func rotation_of(id: int) -> int:
	return int(_placed[id]["rot"])


## Why painting `cell` as `kind` would be refused ("" if it would be painted): "blocked", "money",
## or "same" when the tile already is this kind (and path style), which paint() treats as free.
func check_paint(cell: Vector2i, kind: String, style: int = 0) -> String:
	if not grid.in_bounds(cell) or grid.state(cell) != LotGrid.FREE:
		return "blocked"
	var current := ground.tile_at(cell)
	if not current.is_empty() and String(current["kind"]) == kind \
			and (kind != GroundTiles.PATH or int(current["style"]) == style):
		return "same"
	var cost := ground_cost(kind)
	if cost < 0 or not ledger.can_afford(cost):
		return "money"
	return ""


## Paints a ground tile on a free cell and charges its cost (paths don't start the clock).
## Repainting the same kind (and path style) costs nothing; a different kind replaces the tile.
func paint(cell: Vector2i, kind: String, style: int = 0) -> bool:
	var reason := check_paint(cell, kind, style)
	if reason == "same":
		return true
	if not reason.is_empty():
		return false
	var cost := ground_cost(kind)
	# Paint first so a refused tile can't take the money.
	if not ground.set_tile(cell, kind, style):
		return false
	ledger.spend(cost, "grounds", kind)
	return true


## Removes a ground tile. Returns false if there was none.
# shortcut: no refund, like the original's bulldozer; the exact refund is unmeasured.
func unpaint(cell: Vector2i) -> bool:
	return ground.clear_tile(cell)


## What selling `id` would return now.
func sale_value(id: int) -> int:
	if not _placed.has(id):
		return 0
	var e: Dictionary = _placed[id]
	var def: BuildingDef = e["def"]
	return Ledger.sale_value(def.cost, def.decay, clock.total_seconds - float(e["built_at"]), sales_scalar)


## Sells `id` for its sale_value(). Returns the refund, or -1 if there is no such building.
## With `sell` false it is destroyed with no refund (a fire); the return is then 0.
func remove(id: int, sell := true) -> int:
	if not _placed.has(id):
		return -1
	var refund := sale_value(id) if sell else 0
	var e: Dictionary = _placed[id]
	if sell:
		ledger.earn(refund, "sell", (e["def"] as BuildingDef).id)
	if e["node"] != null:
		(e["node"] as Node).queue_free()
	grid.release(id)
	_placed.erase(id)
	_sync_apron(id)
	removed.emit(id, refund)
	return refund


## Id of the building on `cell`, or 0.
func building_at(cell: Vector2i) -> int:
	var s := grid.state(cell)
	return s if _placed.has(s) else 0


## The Node3D of placed building `id`, or null.
func node_of(id: int) -> Node3D:
	return _placed[id]["node"] if _placed.has(id) else null


## Game seconds since building `id` was placed.
func age_of(id: int) -> float:
	return clock.total_seconds - float(_placed[id]["built_at"]) if _placed.has(id) else 0.0


func def_of(id: int) -> BuildingDef:
	return _placed[id]["def"] if _placed.has(id) else null


func placed_ids() -> Array:
	return _placed.keys()


## Cost of painting one tile of `kind`, or -1 for a kind that can't be painted.
func ground_cost(kind: String) -> int:
	match kind:
		GroundTiles.PATH:
			return rules.path_cost
		GroundTiles.GRASS:
			return rules.grass_cost
		GroundTiles.FLOWERS:
			return rules.flower_cost
	return -1


func _instance(def: BuildingDef) -> Node3D:
	var glb := BuildingCatalog.glb_path(import_dir, def.mesh_exterior)
	if glb.is_empty() or not FileAccess.file_exists(glb):
		push_warning("BuildSession: no mesh for %s" % def.id)
		return null
	var node := MeshBuilder.load_glb(glb)
	if node != null and def.is_decoration:
		World.pose_attachment(node)
	return node


# Each building's OperatingCost is charged at the end of every day (measured: one $800 soda
# machine, 0 students, costs $10 a day and nothing is earned).
# shortcut: income at 0 students is 0 as measured; student income and salaries come with M5.
func _on_day_ended(day: int) -> void:
	if day == 1 and quiet_day0_end:
		return
	var total := 0
	for e: Dictionary in _placed.values():
		total += (e["def"] as BuildingDef).operating_cost
	if total > 0:
		ledger.charge(total, "operating")
