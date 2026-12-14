class_name Footprint
extends RefCounted
## The ground a building covers, from the "footprint" boxes in its mesh's .nodes.json sidecar.
## Rects are in the building's own space on the Godot XZ plane (x, z), in metres.

var rects: Array[Rect2] = []


## Reads every area whose name starts with `area_name` from a .nodes.json sidecar. Returns an empty Footprint if
## the file is missing or has none.
static func load_nodes(nodes_path: String, area_name: String = "footprint") -> Footprint:
	var fp := Footprint.new()
	if not FileAccess.file_exists(nodes_path):
		return fp
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_path))
	if not parsed is Array:
		return fp
	for entry_var: Variant in parsed as Array:
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		# Prefix match: the Large Detention Center names one of its bodies "unwalkable02".
		if String(entry.get("kind", "")) != "area" or not String(entry.get("name", "")).to_lower().begins_with(area_name):
			continue
		var r := box_to_rect(entry)
		if r.has_area():
			fp.rects.append(r)
	return fp


## Footprint of a catalog entry, from the .nodes.json next to its exterior .glb.
static func for_def(import_dir: String, def: BuildingDef) -> Footprint:
	var glb := BuildingCatalog.glb_path(import_dir, def.mesh_exterior)
	if glb.is_empty():
		return Footprint.new()
	var fp := load_nodes(glb.get_basename() + ".nodes.json")
	if fp.is_empty() and def.group == "decorative/fences":
		# Fence meshes carry no footprint node: each is a 1 m panel centred on its origin, placed one
		# at a time like a building in the original.
		# shortcut: a fence takes a whole cell; the original may let fences share cell edges.
		fp.rects.append(Rect2(-0.5, -0.5, 1.0, 1.0))
	if fp.is_empty() and def.footprint_size != Vector2.ZERO:  # a mod's model without a footprint box
		fp.rects.append(Rect2(-def.footprint_size / 2.0, def.footprint_size))
	return fp


## The building's body (its "unwalkable" areas), from the same sidecar as for_def().
static func unwalkable_for(import_dir: String, def: BuildingDef) -> Footprint:
	var glb := BuildingCatalog.glb_path(import_dir, def.mesh_exterior)
	return Footprint.new() if glb.is_empty() else load_nodes(glb.get_basename() + ".nodes.json", "unwalkable")


## An area node's box (node-space min/max, file axes) as a Godot XZ rect, through its full matrix.
static func box_to_rect(entry: Dictionary) -> Rect2:
	var mn: Array = entry.get("min", [])
	var mx: Array = entry.get("max", [])
	var raw: Array = entry.get("world", [])
	if mn.size() != 3 or mx.size() != 3 or raw.size() != 12:
		return Rect2()
	var xf := MeshBuilder.local_to_transform(PackedFloat32Array(raw))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var c := Vector3(float(mx[0] if i & 1 else mn[0]), float(mx[1] if i & 2 else mn[1]), float(mx[2] if i & 4 else mn[2]))
		var g := xf * Vector3(c.x, c.z, -c.y)
		lo = Vector2(minf(lo.x, g.x), minf(lo.y, g.z))
		hi = Vector2(maxf(hi.x, g.x), maxf(hi.y, g.z))
	return Rect2(lo, hi - lo)


func is_empty() -> bool:
	return rects.is_empty()


## Bounding rect of all boxes.
func bounds() -> Rect2:
	if rects.is_empty():
		return Rect2()
	var b := rects[0]
	for r in rects:
		b = b.merge(r)
	return b


## Size in whole cells, for rotation `rot` (quarter turns).
func cell_size(rot: int) -> Vector2i:
	var s := bounds().size
	var cells := Vector2i(roundi(s.x), roundi(s.y))
	return Vector2i(cells.y, cells.x) if rot % 2 else cells


## Building transform that puts the footprint's bounds, turned `rot` quarter turns about the
## vertical axis, onto the cells starting at `corner` (a Godot XZ point on the grid), at height y.
func placement(corner: Vector2, rot: int, y: float = 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, -PI * 0.5 * posmod(rot, 4))
	var b := bounds()
	# Where the turned bounds' min corner lands before translation.
	var lo := Vector2(INF, INF)
	for p in [b.position, b.position + Vector2(b.size.x, 0), b.position + Vector2(0, b.size.y), b.end]:
		var g := basis * Vector3(p.x, 0, p.y)
		lo = Vector2(minf(lo.x, g.x), minf(lo.y, g.z))
	# Centre the turned footprint on its whole cells (sizes like 17.9 m sit inside 18 cells).
	var size := Vector2(cell_size(rot))
	var turned := Vector2(b.size.y, b.size.x) if rot % 2 else b.size
	var pad := (size - turned) * 0.5
	return Transform3D(basis, Vector3(corner.x - lo.x + pad.x, y, corner.y - lo.y + pad.y))


## Godot XZ rects the footprint covers once placed with `xf`.
func placed_rects(xf: Transform3D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in rects:
		var a := xf * Vector3(r.position.x, 0, r.position.y)
		var c := xf * Vector3(r.end.x, 0, r.end.y)
		out.append(Rect2(Vector2(minf(a.x, c.x), minf(a.z, c.z)), Vector2(absf(c.x - a.x), absf(c.z - a.z))))
	return out
