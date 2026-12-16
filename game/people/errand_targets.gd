# SPDX-License-Identifier: GPL-3.0-or-later
class_name ErrandTargets
extends RefCounted
## The places outside where people run break errands: a building's action point (one person at a time) or its
## entrance (several inside at once). Each keeps who is using it, queuing for it and walking to it; Crowd moves the
## people. Targets live for one break and are not saved.

const QUEUE_SPACING := 0.9


## One errand place and the people at it.
class Target:
	var key := ""
	var building_id := 0
	var is_entrance := false
	var pos := Vector2.ZERO
	var facing := Vector2.ZERO
	var approach_cell := Vector2i(-1, -1)
	var def: ActionPointDef = null  # null at an entrance
	var capacity := 1
	var active: Array[PersonView] = []
	var waiting: Array[PersonView] = []
	var en_route: Array[PersonView] = []


var session: BuildSession = null
var nav: NavGrid = null
var ap_defs: Dictionary = {}  # lower-case ini path -> ActionPointDef (SchoolSim's; never cleared here)
var _by_key: Dictionary = {}  # target key -> Target
var _points_by_mesh: Dictionary = {}  # mesh_exterior -> Array[Dictionary]


## Drops every target (people keep walking; Crowd re-plans them).
func clear() -> void:
	_by_key.clear()


## Drops the targets and everything loaded for the last session.
func reset() -> void:
	_by_key.clear()
	ap_defs = {}
	_points_by_mesh.clear()
	session = null
	nav = null


func get_target(key: String) -> Target:
	return _by_key.get(key) as Target


## Drops the targets of a building that was sold or moved.
func forget_building(id: int) -> void:
	for key: Variant in _by_key.keys():
		if (_by_key[key] as Target).building_id == id:
			_by_key.erase(key)


## The action points of `def`'s exterior mesh of the given kinds; `outdoor_only` skips those inside its walls.
func matching_points(def: BuildingDef, kinds: Array[int], outdoor_only: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pt: Dictionary in _exterior_points_for(def):
		if not kinds.has(int(pt["kind"])):
			continue
		if outdoor_only and bool(pt["inside_unwalkable"]):
			continue
		out.append(pt)
	return out


## The least busy of `points` on building `building_id`, or null when none can be reached.
func pick_point(building_id: int, points: Array[Dictionary]) -> Target:
	var best: Target = null
	var best_load := 1 << 30
	for pt: Dictionary in points:
		var target := _point_target(building_id, pt)
		if target == null:
			continue
		var load_count := target.active.size() + target.waiting.size() + target.en_route.size()
		if load_count < best_load:
			best_load = load_count
			best = target
	return best


## Building `building_id`'s entrance as a target `capacity` people use at once, or null when it has none.
func entrance(building_id: int, capacity: int) -> Target:
	var key := "%d:door" % building_id
	if _by_key.has(key):
		return _by_key[key] as Target
	var door := nav.entrance_cell(building_id)
	if door.x < 0:
		return null
	var target := Target.new()
	target.key = key
	target.building_id = building_id
	target.is_entrance = true
	target.pos = session.grid.centre_of(door)
	target.facing = inward_direction(building_id, target.pos)
	target.approach_cell = door
	target.capacity = maxi(1, capacity)
	_by_key[key] = target
	return target


## The direction from `from_xz` towards the middle of building `building_id`'s footprint (north when unknown).
func inward_direction(building_id: int, from_xz: Vector2) -> Vector2:
	var def := session.def_of(building_id)
	var node := session.node_of(building_id)
	if def != null and node != null:
		var fp := session.footprint(def)
		if not fp.is_empty():
			var c := fp.bounds().get_center()
			var cw := NavGrid.global_transform_of(node) * Vector3(c.x, 0.0, c.y)
			var d := Vector2(cw.x, cw.z) - from_xz
			if d.length_squared() > 1e-6:
				return d.normalized()
	return Vector2(0.0, -1.0)


## Where the `slot`th person in `target`'s queue stands: behind the one before, stepping sideways off blocked cells.
func queue_slot_xz(target: Target, slot: int) -> Vector2:
	var base := target.pos
	var facing := target.facing
	var back := -facing if facing.length_squared() >= 1e-6 else Vector2(0.0, 1.0)
	var side := Vector2(-back.y, back.x)
	var door := nav.entrance_cell(target.building_id)
	var ideal := base + back * (float(slot) * QUEUE_SPACING)
	var candidates: Array[Vector2] = [
		ideal,
		ideal + side * QUEUE_SPACING,
		ideal - side * QUEUE_SPACING,
		ideal + side * (QUEUE_SPACING * 2.0),
		ideal - side * (QUEUE_SPACING * 2.0),
	]
	for cand in candidates:
		var cell := session.grid.cell_at(cand)
		if session.grid.in_bounds(cell) and (session.walkable(cell) or cell == door):
			return cand
	var fallback := nav.nearest_walkable(session.grid.cell_at(ideal))
	return session.grid.centre_of(fallback) if fallback.x >= 0 else base


func _point_target(building_id: int, pt: Dictionary) -> Target:
	var key := "%d:pt:%d" % [building_id, int(pt["index"])]
	if _by_key.has(key):
		return _by_key[key] as Target
	var node := session.node_of(building_id)
	if node == null:
		return null
	var world_xf := NavGrid.global_transform_of(node) * (pt["local_xf"] as Transform3D)
	var pos := Vector2(world_xf.origin.x, world_xf.origin.z)
	var facing := Vector2(world_xf.basis.x.x, world_xf.basis.x.z)
	if facing.length_squared() < 1e-6:
		facing = inward_direction(building_id, pos)
	else:
		facing = facing.normalized()
	var pt_cell := session.grid.cell_at(pos)
	var door := nav.entrance_cell(building_id)
	var approach := Vector2i(-1, -1)
	if session.grid.in_bounds(pt_cell) and (session.walkable(pt_cell) or pt_cell == door):
		approach = pt_cell
	elif door.x >= 0 and session.grid.centre_of(door).distance_to(pos) <= 2.5:
		approach = door
	else:
		approach = nav.nearest_walkable(pt_cell)
	if approach.x < 0:
		return null
	var target := Target.new()
	target.key = key
	target.building_id = building_id
	target.pos = pos
	target.facing = facing
	target.approach_cell = approach
	target.def = pt["def"] as ActionPointDef
	_by_key[key] = target
	return target


func _exterior_points_for(def: BuildingDef) -> Array[Dictionary]:
	if def == null or def.mesh_exterior.is_empty():
		return []
	if _points_by_mesh.has(def.mesh_exterior):
		return _points_by_mesh[def.mesh_exterior] as Array[Dictionary]
	var out: Array[Dictionary] = []
	var glb := BuildingCatalog.glb_path(session.import_dir, def.mesh_exterior)
	if not glb.is_empty():
		var nodes_path := glb.get_basename() + ".nodes.json"
		if FileAccess.file_exists(nodes_path):
			var unwalkable := Footprint.load_nodes(nodes_path, "unwalkable").rects
			var idx := 0
			for entry: Dictionary in ActionPointDef.points_in(nodes_path):
				var ap: ActionPointDef = ap_defs.get(String(entry["def_path"])) as ActionPointDef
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
	_points_by_mesh[def.mesh_exterior] = out
	return out