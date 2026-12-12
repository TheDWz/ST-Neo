# SPDX-License-Identifier: GPL-3.0-or-later
class_name BuildingPreview
extends SubViewportContainer
## A small 3D preview of a building's exterior (the imported .glb) on a transparent background, for the modern
## build card. It owns its World3D, so the main world never shows it.

var _viewport := SubViewport.new()
var _root := Node3D.new()
var _camera := Camera3D.new()
var _model: Node3D = null


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_viewport.add_child(_root)
	_camera.fov = 30.0
	_viewport.add_child(_camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	_viewport.add_child(sun)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)


## Shows the model in `glb_path` (nothing when it can't be loaded) and frames it.
func show_model(glb_path: String) -> void:
	clear()
	if glb_path.is_empty() or not FileAccess.file_exists(glb_path):
		return
	_model = MeshBuilder.load_glb(glb_path)
	if _model == null:
		return
	_root.add_child(_model)
	var box := _bounds(_model, Transform3D.IDENTITY)
	if not box.has_volume():
		return
	var center := box.get_center()
	var radius := box.size.length() * 0.5
	var dir := Vector3(1.0, 0.85, 1.0).normalized()
	_camera.position = center + dir * radius / sin(deg_to_rad(_camera.fov * 0.5)) * 1.05
	_camera.look_at_from_position(_camera.position, center)


func clear() -> void:
	if _model != null:
		_model.free()
		_model = null


static func _bounds(node: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = xf * (node as MeshInstance3D).get_aabb()
		first = false
	for child in node.get_children():
		var sub := _bounds(child, xf)
		if sub.has_volume():
			box = sub if first else box.merge(sub)
			first = false
	return box
