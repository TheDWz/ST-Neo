# SPDX-License-Identifier: GPL-3.0-or-later
class_name WorldCursors
extends Node3D
## Multiplayer (docs/multiplayer.md): the other players' pointers on the lot, each a disc in the player's colour with
## their name and what they are doing. Each player sends theirs about 10 times a second (WorldNet.frame).

const SEND_SECONDS := 0.1
## A pointer not heard from for this long is hidden: it left the lot, or the player is in a menu.
const QUIET_SECONDS := 2.0
const _REPEAT_SECONDS := 0.5  # a pointer that rests is sent again this often, so it stays shown (and lost ones heal)
const _VIEW_UNITS := 40.0  # a marker is built for a view this many units tall, and scaled to the camera's
const _GLIDE := 12.0  # how fast a marker closes on the last place heard, per second

var _markers := {}  # peer -> {"node": Node3D, "label": Label3D, "to": Vector3, "age": float}
var _since := 0.0
var _since_sent := 0.0
var _sent := {}


## Shows `peer`'s pointer from `data` ({"at": Vector3 or null, "tool": String}).
func show_cursor(net: NetSession, peer: int, data: Dictionary) -> void:
	if not net.players.has(peer):
		return
	if not _markers.has(peer):
		_markers[peer] = _marker(net.color_of(peer))
	var m: Dictionary = _markers[peer]
	var at: Variant = data.get("at")
	var tool := String(data.get("tool", ""))
	(m["label"] as Label3D).text = net.name_of(peer) + ("\n" + tool if not tool.is_empty() else "")
	if at is Vector3:
		if float(m["age"]) >= QUIET_SECONDS:  # back after a while: appear there, don't glide across the lot
			(m["node"] as Node3D).position = at
		m["to"] = at
	m["age"] = 0.0 if at is Vector3 else QUIET_SECONDS


## Sends this player's pointer (`at`, the lot point under it, or null; `tool`, what they are doing) when it changed or
## rests, and moves and ages the others'.
func tick(delta: float, net: NetSession, at: Variant, tool: String) -> void:
	_since += delta
	_since_sent += delta
	if _since >= SEND_SECONDS:
		_since = 0.0
		var d := {"at": at, "tool": tool}
		if d != _sent or at != null and _since_sent >= _REPEAT_SECONDS:
			_sent = d
			_since_sent = 0.0
			net.send_cursor(d)
	var size := _view_height() / _VIEW_UNITS
	for peer: int in _markers.keys():
		var m: Dictionary = _markers[peer]
		var node: Node3D = m["node"]
		if not net.players.has(peer):
			node.queue_free()
			_markers.erase(peer)
			continue
		m["age"] = float(m["age"]) + delta
		node.visible = float(m["age"]) < QUIET_SECONDS
		node.scale = Vector3.ONE * size
		node.position = node.position.lerp(m.get("to", node.position), minf(1.0, delta * _GLIDE))


# How much of the lot the camera shows from top to bottom, in metres. (Label3D.fixed_size can't be used: the game's
# camera is far away with a lens of a few degrees, which would blow a label up to fill the screen.)
func _view_height() -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return _VIEW_UNITS
	var focus: float = (cam as GameCamera).distance if cam is GameCamera else cam.global_position.length()
	return maxf(1.0, 2.0 * focus * tan(deg_to_rad(cam.fov) * 0.5))


## The markers shown now, by peer (tests).
func markers() -> Dictionary:
	return _markers


func _marker(color: Color) -> Dictionary:
	var node := Node3D.new()
	add_child(node)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true  # seen through buildings
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 0.05
	disc.mesh = mesh
	disc.material_override = mat
	disc.position.y = 0.1
	node.add_child(disc)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.013
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM  # its second line grows upward, off the disc
	label.font_size = 56
	label.outline_size = 16
	label.modulate = color.lightened(0.3)
	label.position.y = 1.0
	node.add_child(label)
	return {"node": node, "label": label, "age": QUIET_SECONDS}
