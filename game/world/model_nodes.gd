# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModelNodes
extends RefCounted
## Rules shared by everything that shows an imported model (the world, interiors, events and the viewer): which
## nodes start hidden, and the bounds of the meshes under a node.


## False for the nodes a model shows only at a distance or in some state: LOD1-LOD9, and dead, dirty or filthy
## variants (they would Z-fight with the main mesh).
static func default_visible(node_name: String) -> bool:
	var lower := node_name.to_lower()
	# "filth": the data also spells it "Filthty"
	if lower.contains("dead") or lower.contains("dirty") or lower.contains("filth"):
		return false
	return not is_lower_lod(node_name)


## True for a lower level of detail: "lod" followed by 1-9 anywhere in the name, in any case.
static func is_lower_lod(node_name: String) -> bool:
	var lower := node_name.to_lower()
	var idx := lower.find("lod")
	while idx != -1:
		var next_idx := idx + 3
		if next_idx < lower.length():
			var c := lower.unicode_at(next_idx)
			if c >= 49 and c <= 57:  # '1'..'9'
				return true
		idx = lower.find("lod", idx + 1)
	return false


## The bounds of every mesh under `node` (placed by `parent_xform`) as {has_aabb, aabb}; `visible_only` skips
## hidden branches.
static func mesh_bounds(node: Node, parent_xform: Transform3D, visible_only: bool) -> Dictionary:
	var has_aabb := false
	var total := AABB()
	var xform := parent_xform
	if node is Node3D:
		var n3 := node as Node3D
		if visible_only and not n3.visible:
			return {"has_aabb": false, "aabb": AABB()}
		xform = parent_xform * n3.transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				total = xform * mi.mesh.get_aabb()
				has_aabb = true
	for child in node.get_children():
		var child_res := mesh_bounds(child, xform, visible_only)
		if bool(child_res["has_aabb"]):
			var box: AABB = child_res["aabb"]
			total = total.merge(box) if has_aabb else box
			has_aabb = true
	return {"has_aabb": has_aabb, "aabb": total}
