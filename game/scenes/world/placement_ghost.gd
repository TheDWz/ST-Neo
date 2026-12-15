# SPDX-License-Identifier: GPL-3.0-or-later
class_name PlacementGhost
extends RefCounted
## The building being placed or moved (WorldView's placement tool): its see-through model, the cell it would go on and
## the way it faces. WorldView makes the model, puts it in the world and shows why a spot is refused; this keeps it
## on the BuildSession's grid.

const OK_COLOR := Color(0.2, 1.0, 0.2, 0.45)
const BAD_COLOR := Color(1.0, 0.2, 0.2, 0.45)

## The session placed on: WorldView sets it with each level, and clears it between levels.
var session: BuildSession
## The building placed, and its model in the world; both null while not placing.
var def: BuildingDef
var node: Node3D
## The see-through material of a decoration's model (a building's model looks like the building, with brackets), or
## null.
var tint: StandardMaterial3D
## Quarter turns, 0-3.
var rot := 0
## The footprint's corner cell for the last ground point.
var cell := Vector2i.ZERO
## The placed building being moved, or 0 for a new one.
var moving := 0
## The last ground point the model was put at, once there is one.
var point := Vector3.ZERO
var has_point := false


## Gives every mesh of `model` one see-through, unshaded material (OK_COLOR) and returns it.
static func tint_model(model: Node) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = OK_COLOR
	_apply_material(model, mat)
	return mat


static func _apply_material(root: Node, mat: Material) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in root.get_children():
		_apply_material(child, mat)


## Starts placing `d` with `model` (already in the world), facing the default way. A decoration's model is tinted.
func start(d: BuildingDef, model: Node3D) -> void:
	def = d
	node = model
	tint = tint_model(model) if d.is_decoration else null
	rot = 0


## Puts the footprint's centre on ground point `p`. Returns why the building can't go there, or "".
func move_to(p: Vector3) -> String:
	point = p
	has_point = true
	cell = session.grid.cell_at(Vector2(p.x, p.z)) - session.footprint(def).cell_size(rot) / 2
	node.transform = session.plan(def, cell, rot)["transform"] as Transform3D
	var reason := refusal()
	if tint != null:
		tint.albedo_color = OK_COLOR if reason.is_empty() else BAD_COLOR
	return reason


## Why the building can't go where the model is now, or "".
func refusal() -> String:
	return session.check(def, cell, rot, moving)


## Stops placing and frees the model.
func clear() -> void:
	moving = 0
	if node != null:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()
		node = null
	tint = null
	def = null
	has_point = false
