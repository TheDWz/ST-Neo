class_name InteriorView
extends Control
## Full-screen 3D view of a building's interior (or outdoor ride/field cameras) rendered in its
## own SubViewport/World3D, using the mesh's baked camera nodes (type 107) with a raised-corner
## AABB fallback, camera cycling, zoom, and an occupant placement hook for Part 2.

signal closed
signal camera_changed(index: int)

const _INDOOR_BG := Color(0.08, 0.09, 0.12, 1.0)
const _OUTDOOR_BG := Color(0.45, 0.68, 0.92, 1.0)
const _DEFAULT_AMBIENT_ENERGY := 0.9
const _DEFAULT_LIGHT_ENERGY := 0.5
const _DEFAULT_VFOV_DEG := 50.0
const _MIN_FOV_DEG := 15.0
const _MAX_FOV_DEG := 120.0
const _SOURCE_ASPECT := 4.0 / 3.0
const _ZOOM_STEP := 1.15
const _ZOOM_MIN_MULT := 0.45
const _ZOOM_MAX_MULT := 1.45
const _FALLBACK_YAW_DEG := 45.0
const _FALLBACK_PITCH_DEG := 35.0
const _FALLBACK_MARGIN := 1.12
const _OUTDOOR_CAMERA_GROUPS: PackedStringArray = ["entertainment", "athletic"]
const _STAT_ACADEMICS_STEM := "particle_academics"
const _STAT_ATHLETICS_STEM := "particle_athletics"
const _STAT_HEAD_CLEARANCE := 0.2
const _DEFAULT_OCCUPANT_HEIGHT := 1.7
const _STAT_PARTICLES_PER_SECOND := 0.3  # Matched by eye to the original: one icon per student every few seconds.
const _STAT_SIZE_MULTIPLIER := 2.0  # The original's icon is about the width of a student's face.
const _STAT_SIDE_DRIFT := 0.25  # m/s random horizontal push, so icons do not rise in a straight column.
const _STAT_SPRITE_CELLS := [  # The two halves of Particle_Learn/Athletics.tga (object, plus).
	Rect2(0.0, 0.0, 0.5, 0.5),
	Rect2(0.5, 0.5, 0.5, 0.5),
]

var _margin: MarginContainer = null
var _top_bar: HBoxContainer = null
var _back_button: Button = null
var _title_label: Label = null
var _prev_cam_button: Button = null
var _camera_label: Label = null
var _next_cam_button: Button = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _world_env: WorldEnvironment = null
var _light: DirectionalLight3D = null
var _camera: Camera3D = null
var _room_root: Node3D = null
var _occupants_root: Node3D = null

var _bound := false
var _compact := false
var _current_def: BuildingDef = null
var _room_scene: Node3D = null
var _room_aabb := AABB()
var _cameras: Array[Dictionary] = []
var _action_points: Array[Dictionary] = []
var _named_points: Dictionary = {}
var _occupants := InteriorOccupants.new()
var _import_dir := ""
var _stat_rng := RandomNumberGenerator.new()
var _stat_emitters: Dictionary = {}  # occupant Node3D -> PsysEmitter
var _camera_index := 0
var _base_fov := _DEFAULT_VFOV_DEG
var _zoom_mult := 1.0
var _touch_on_view := false  # the finger down began on the room's view, not on a button


func _ready() -> void:
	_bind()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()


## Returns the .glb path to display for `def` in the interior view, or "" if none is available.
## Uses `mesh_interior` when set, unless it is an outdoor ride whose interior is a camera-less
## placeholder while its exterior carries ride cameras (GoCarts). Also supports outdoor rides and
## athletic fields without a separate interior mesh (e.g. RollerCoaster, HalfPipe, MiniGolf).
static func mesh_path_for(import_dir: String, def: BuildingDef) -> String:
	if def == null or import_dir.is_empty():
		return ""
	var is_outdoor_group := not def.is_decoration and def.group.to_lower() in _OUTDOOR_CAMERA_GROUPS
	if not def.mesh_interior.is_empty():
		var int_glb := BuildingCatalog.glb_path(import_dir, def.mesh_interior)
		if is_outdoor_group and not def.mesh_exterior.is_empty() \
				and read_cameras(int_glb.get_basename() + ".nodes.json").is_empty():
			var ext_glb := BuildingCatalog.glb_path(import_dir, def.mesh_exterior)
			if not ext_glb.is_empty() and FileAccess.file_exists(ext_glb) \
					and not read_cameras(ext_glb.get_basename() + ".nodes.json").is_empty():
				return ext_glb
		return int_glb
	if is_outdoor_group and not def.mesh_exterior.is_empty():
		var ext := BuildingCatalog.glb_path(import_dir, def.mesh_exterior)
		if not ext.is_empty() and FileAccess.file_exists(ext) \
				and not read_cameras(ext.get_basename() + ".nodes.json").is_empty():
			return ext
	return ""


## Returns true if `def` can be opened in InteriorView from `import_dir`.
static func has_interior(import_dir: String, def: BuildingDef) -> bool:
	var path := mesh_path_for(import_dir, def)
	return not path.is_empty() and FileAccess.file_exists(path)


## Reads type-107 camera nodes from a .nodes.json sidecar, sorted by camera id.
## The importer writes type-107 nodes with kind "sun"; in interiors and outdoor rides their
## world matrix gives (row 0 = forward, row 1 = -right, row 2 = up, origin = eye) and params
## gives [camera_id, horizontal_fov_rad, near_clip, far_clip].
static func read_cameras(nodes_json_path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if nodes_json_path.is_empty() or not FileAccess.file_exists(nodes_json_path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_json_path))
	if not parsed is Array:
		return out
	for entry_var: Variant in parsed as Array:
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		if int(entry.get("id", 0)) != 107 and String(entry.get("kind", "")) != "sun":
			continue
		var raw_world: Variant = entry.get("world")
		if not raw_world is Array or (raw_world as Array).size() != 12:
			continue
		var world_mat := PackedFloat32Array()
		world_mat.resize(12)
		var arr := raw_world as Array
		for i in 12:
			world_mat[i] = float(arr[i])
		var xf := MeshBuilder.local_to_transform(world_mat)
		var cam_basis := Basis(xf.basis.z, xf.basis.y, -xf.basis.x).orthonormalized()
		if cam_basis.determinant() <= 0.0:
			var fwd := xf.basis.x.normalized()
			if fwd.length_squared() < 1e-6:
				fwd = Vector3.FORWARD
			var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.BACK
			cam_basis = Basis.looking_at(fwd, up)

		var params_var: Variant = entry.get("params", [])
		var params: Array = params_var if params_var is Array else []
		var cam_id := int(params[0]) if params.size() > 0 else out.size() + 1
		# Source cameras store 4:3 horizontal FOV (3ds Max 36mm aperture). Convert to vertical FOV
		# with KEEP_HEIGHT so 4:3 framing is exact and widescreen viewports expand horizontally
		# instead of cropping the top and bottom of rooms.
		var fov_deg := _DEFAULT_VFOV_DEG
		if params.size() > 1 and float(params[1]) > 0.05:
			var hfov_rad := clampf(float(params[1]), 0.1, 2.8)
			var vfov_rad := 2.0 * atan(tan(hfov_rad * 0.5) / _SOURCE_ASPECT)
			fov_deg = clampf(rad_to_deg(vfov_rad), _MIN_FOV_DEG, _MAX_FOV_DEG)
		var near_clip := 0.2
		if params.size() > 2 and float(params[2]) > 0.0:
			near_clip = clampf(float(params[2]), 0.05, 0.5)
		var far_clip := 1000.0
		if params.size() > 3 and float(params[3]) > near_clip:
			far_clip = maxf(float(params[3]), 100.0)

		out.append({
			"id": cam_id,
			"transform": Transform3D(cam_basis, xf.origin),
			"fov": fov_deg,
			"near": near_clip,
			"far": far_clip,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	return out


## Default visibility rule for interior mesh children: hides lower-detail LOD1..LOD9 and
## dead/dirty/filthy variants so they do not Z-fight with the primary room mesh.
static func default_visible(node_name: String) -> bool:
	var lower := node_name.to_lower()
	if lower.contains("dead") or lower.contains("dirty") or lower.contains("filth"):
		return false
	var idx := lower.find("lod")
	while idx != -1:
		var next_idx := idx + 3
		if next_idx < lower.length():
			var c := lower.unicode_at(next_idx)
			if c >= 49 and c <= 57:  # '1'..'9'
				return false
		idx = lower.find("lod", idx + 1)
	return true


## Applies default_visible() recursively to all Node3D descendants of `root`.
static func apply_default_visibility(root: Node) -> void:
	_apply_default_visibility(root, true)


## Opens `def`'s interior (or outdoor ride/field) from `import_dir`. Returns false on failure.
func open_building(import_dir: String, def: BuildingDef, display_name: String = "") -> bool:
	var glb := mesh_path_for(import_dir, def)
	if glb.is_empty():
		return false
	var title := display_name
	if title.is_empty():
		title = def.friendly_name if not def.friendly_name.is_empty() else (
				def.unique_name if not def.unique_name.is_empty() else def.id)
	var is_outdoor := def.mesh_interior.is_empty() \
			or (not def.mesh_exterior.is_empty() and glb == BuildingCatalog.glb_path(import_dir, def.mesh_exterior))
	if not open_glb(glb, title, is_outdoor):
		return false
	_current_def = def
	return true


## Loads an interior .glb directly into the SubViewport, reads any sidecar cameras and action
## points, frames the camera, and plays the mesh's Idle clip if present.
func open_glb(glb_path: String, title: String = "", outdoor: bool = false) -> bool:
	_bind()
	clear()
	if glb_path.is_empty() or not FileAccess.file_exists(glb_path):
		return false
	var scene := MeshBuilder.load_glb(glb_path)
	if scene == null:
		return false

	_room_scene = scene
	_room_root.add_child(scene)
	_apply_default_visibility(scene, true)
	_pose_idle_animation(scene)

	_room_aabb = _compute_room_aabb(_room_root)
	var nodes_path := glb_path.get_basename() + ".nodes.json"
	_cameras = read_cameras(nodes_path)
	if FileAccess.file_exists(nodes_path):
		_action_points = ActionPointDef.points_in(nodes_path)
		_named_points = InteriorOccupants.read_named_points(nodes_path)
	if _cameras.is_empty():
		_cameras = [_build_fallback_camera(_room_aabb)]

	_configure_environment(outdoor)
	_title_label.text = title if not title.is_empty() else glb_path.get_file().get_basename()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	select_camera(0)
	return true


## Unloads the active room and clears occupants, cameras, and action points.
func clear() -> void:
	_occupants.clear()
	clear_occupants()
	_import_dir = ""
	if _room_scene != null:
		if is_instance_valid(_room_scene):
			if _room_scene.get_parent() != null:
				_room_scene.get_parent().remove_child(_room_scene)
			_room_scene.free()
		_room_scene = null
	_current_def = null
	_room_aabb = AABB()
	_cameras.clear()
	_action_points.clear()
	_named_points.clear()
	_camera_index = 0
	_base_fov = _DEFAULT_VFOV_DEG
	_zoom_mult = 1.0
	if _bound:
		_title_label.text = ""
		_update_camera_controls()
		if _viewport != null and is_instance_valid(_viewport):
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Removes and frees all occupant nodes placed under the occupants root, plus their stat icons.
func clear_occupants() -> void:
	_clear_stat_emitters()
	_occupants.clear_occupants()
	if _occupants_root == null or not is_instance_valid(_occupants_root):
		return
	for child in _occupants_root.get_children():
		_occupants_root.remove_child(child)
		child.free()


## Connects the open interior to `sim` for placed `building_id` and populates its current occupants.
## Reuses `crowd`'s cached character models and action-point definitions when provided.
func bind_sim(import_dir: String, sim: SchoolSim, building_id: int,
		crowd: Crowd = null, seed_value: int = 1) -> void:
	_bind()
	clear_occupants()
	if sim == null or building_id <= 0:
		_occupants.clear()
		return
	_import_dir = import_dir
	_stat_rng.seed = seed_value
	_occupants.setup(import_dir, sim, building_id, _current_def, _occupants_root,
			_action_points, _named_points, crowd, seed_value)
	_occupants.sync(0.0)


## Disconnects from SchoolSim and removes live occupants.
func unbind_sim() -> void:
	_import_dir = ""
	_occupants.clear()
	clear_occupants()


## Syncs live occupants with SchoolSim, advances animations/wandering by `game_dt` game seconds,
## and keeps the students' stat icons in step with the room.
func sync_occupants(game_dt: float = 0.0) -> void:
	_occupants.sync(game_dt)
	_sync_stat_emitters()
	if game_dt <= 0.0:
		return
	for em_var: Variant in _stat_emitters.values():
		var em := em_var as PsysEmitter
		if em != null and is_instance_valid(em):
			em.step(game_dt)


## Returns metadata for every live occupant managed from SchoolSim.
func get_occupant_entries() -> Array[Dictionary]:
	return _occupants.get_entries()


## Returns the number of occupants currently inside the room.
func get_occupant_count() -> int:
	if _occupants.is_bound():
		return _occupants.get_count()
	if _occupants_root == null or not is_instance_valid(_occupants_root):
		return 0
	return _occupants_root.get_child_count()


## Part 2 hook: places occupant Node3D instances at mesh-space transforms (or action point dicts).
## Each entry supports:
##   "node": Node3D (required; owned and freed by InteriorView on clear_occupants / clear)
##   "transform": Transform3D (optional; falls back to entry["point"]["transform"] or IDENTITY)
##   "clip": String (optional; animation clip name to play on the occupant's AnimationPlayer)
func set_occupants(placements: Array[Dictionary]) -> void:
	_bind()
	clear_occupants()
	for entry in placements:
		var node := entry.get("node") as Node3D
		if node == null:
			continue
		var xf := Transform3D.IDENTITY
		if entry.has("transform") and entry["transform"] is Transform3D:
			xf = entry["transform"] as Transform3D
		elif entry.has("point") and entry["point"] is Dictionary:
			var pt := entry["point"] as Dictionary
			if pt.has("transform") and pt["transform"] is Transform3D:
				xf = pt["transform"] as Transform3D
		node.transform = xf
		_occupants_root.add_child(node)
		var clip := String(entry.get("clip", ""))
		if not clip.is_empty():
			_play_clip_on(node, clip)


## Selects camera `index` (0-based), resets zoom to 1x, and updates the active Camera3D.
func select_camera(index: int) -> bool:
	_bind()
	if index < 0 or index >= _cameras.size():
		return false
	_camera_index = index
	_zoom_mult = 1.0
	var cam_info: Dictionary = _cameras[index]
	_base_fov = float(cam_info["fov"])
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.transform = cam_info["transform"] as Transform3D
	_camera.near = float(cam_info["near"])
	_camera.far = float(cam_info["far"])
	_apply_zoom()
	_update_camera_controls()
	camera_changed.emit(_camera_index)
	return true


## Cycles to the next camera angle when the room has more than one camera.
func next_camera() -> void:
	if _cameras.size() <= 1:
		return
	select_camera((_camera_index + 1) % _cameras.size())


## Cycles to the previous camera angle when the room has more than one camera.
func prev_camera() -> void:
	if _cameras.size() <= 1:
		return
	select_camera((_camera_index - 1 + _cameras.size()) % _cameras.size())


## Zooms in by narrowing the active camera's horizontal FOV.
func zoom_in() -> void:
	_bind()
	_zoom_mult = clampf(_zoom_mult / _ZOOM_STEP, _ZOOM_MIN_MULT, _ZOOM_MAX_MULT)
	_apply_zoom()


## Zooms out by widening the active camera's horizontal FOV.
func zoom_out() -> void:
	_bind()
	_zoom_mult = clampf(_zoom_mult * _ZOOM_STEP, _ZOOM_MIN_MULT, _ZOOM_MAX_MULT)
	_apply_zoom()


## Enables or disables compact preview mode (hides the top bar and outer margins for info panel previews).
func set_compact_mode(enabled: bool) -> void:
	_bind()
	_compact = enabled
	_top_bar.visible = not enabled
	var pad := 0 if enabled else 8
	_margin.add_theme_constant_override("margin_left", pad)
	_margin.add_theme_constant_override("margin_top", pad)
	_margin.add_theme_constant_override("margin_right", pad)
	_margin.add_theme_constant_override("margin_bottom", pad)


## Shows or hides the Back/camera/zoom bar and its margins (the imported full-screen frame replaces them).
func set_top_bar_visible(visible_bar: bool) -> void:
	_bind()
	_top_bar.visible = visible_bar
	var pad := 8 if visible_bar else 0
	for side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, pad)


## Returns true when rendered in compact info-panel preview mode.
func is_compact_mode() -> bool:
	return _compact


## Returns the currently open BuildingDef, or null if opened directly via open_glb().
func get_building_def() -> BuildingDef:
	return _current_def


## Returns the combined AABB of visible geometry in the loaded room.
func get_room_aabb() -> AABB:
	return _room_aabb


## Returns the active Camera3D inside the SubViewport.
func get_camera() -> Camera3D:
	_bind()
	return _camera


## Returns the SubViewport rendering the interior.
func get_viewport_node() -> SubViewport:
	_bind()
	return _viewport


## Returns the root Node3D holding the loaded room geometry.
func get_room_root() -> Node3D:
	_bind()
	return _room_root


## Returns the Node3D container for interior occupants (mesh-space origin matches RoomRoot).
func get_occupants_root() -> Node3D:
	_bind()
	return _occupants_root


## Returns the loaded action points from the interior's .nodes.json sidecar.
func get_action_points() -> Array[Dictionary]:
	return _action_points.duplicate()


## Returns the number of cameras available for the loaded interior.
func get_camera_count() -> int:
	return _cameras.size()


## Returns the 0-based index of the active camera.
func get_camera_index() -> int:
	return _camera_index


## Returns true when the loaded room's AABB is non-empty and intersects the active camera's frustum.
func is_room_in_frustum() -> bool:
	_bind()
	if _room_scene == null or _room_aabb.size.length_squared() <= 1e-6:
		return false
	return _aabb_intersects_camera_frustum(_room_aabb, _camera, _viewport_aspect())


func _sync_stat_emitters() -> void:
	if not _occupants.is_bound() or _import_dir.is_empty():
		_clear_stat_emitters()
		return
	var desired: Dictionary = {}  # occupant Node3D -> particle stem
	for entry in _occupants.get_entries():
		if bool(entry["is_staff"]):
			continue
		var stem := _stat_stem_for(int(entry["kind"]))
		var node := entry["node"] as Node3D
		if not stem.is_empty() and node != null and is_instance_valid(node):
			desired[node] = stem
	for node_var: Variant in _stat_emitters.keys():
		if not is_instance_valid(node_var) or not desired.has(node_var):
			_remove_stat_emitter(node_var)
	for node_var: Variant in desired.keys():
		var stem := String(desired[node_var])
		var em_var: Variant = _stat_emitters.get(node_var)
		if is_instance_valid(em_var) and (em_var as PsysEmitter).name == stem:
			continue
		_remove_stat_emitter(node_var)
		_add_stat_emitter(node_var as Node3D, stem)


func _add_stat_emitter(node: Node3D, stem: String) -> void:
	var overrides := {
		"volume_generator": {"particles_per_second": _STAT_PARTICLES_PER_SECOND},
		"particle_size_multiplier": _STAT_SIZE_MULTIPLIER,
		"side_drift": _STAT_SIDE_DRIFT,
		"sprite_cells": _STAT_SPRITE_CELLS,
	}
	var em := Psys.create_emitter(_import_dir, stem, overrides, false, _stat_rng)
	if em == null:
		return
	em.position = Vector3(0.0, _occupant_height(node) + _STAT_HEAD_CLEARANCE, 0.0)
	node.add_child(em)
	_stat_emitters[node] = em


func _remove_stat_emitter(key: Variant) -> void:
	var em_var: Variant = _stat_emitters.get(key)
	_stat_emitters.erase(key)
	if not is_instance_valid(em_var):
		return
	var em := em_var as PsysEmitter
	if em.get_parent() != null:
		em.get_parent().remove_child(em)
	em.free()


func _clear_stat_emitters() -> void:
	for key: Variant in _stat_emitters.keys():
		_remove_stat_emitter(key)


## Stat icon shown above a student's head at an action point of `kind`, or "" for other points.
static func _stat_stem_for(kind: int) -> String:
	match kind:
		ActionPointDef.Kind.LEARN:
			return _STAT_ACADEMICS_STEM
		SchoolSim.FITNESS_POINT:
			return _STAT_ATHLETICS_STEM
	return ""


## Height of `node`'s visible geometry above its own origin, in room space.
static func _occupant_height(node: Node3D) -> float:
	var res := _collect_mesh_aabb(node, Transform3D.IDENTITY, true)
	if not bool(res["has_aabb"]):
		return _DEFAULT_OCCUPANT_HEIGHT
	return maxf(0.2, (res["aabb"] as AABB).end.y - node.position.y)


func _bind() -> void:
	if _bound:
		return
	_bound = true
	_margin = $MarginContainer
	_top_bar = $MarginContainer/VBoxContainer/TopBar
	_back_button = $MarginContainer/VBoxContainer/TopBar/BackButton
	_title_label = $MarginContainer/VBoxContainer/TopBar/TitleLabel
	_prev_cam_button = $MarginContainer/VBoxContainer/TopBar/PrevCameraButton
	_camera_label = $MarginContainer/VBoxContainer/TopBar/CameraLabel
	_next_cam_button = $MarginContainer/VBoxContainer/TopBar/NextCameraButton
	_zoom_in_button = $MarginContainer/VBoxContainer/TopBar/ZoomInButton
	_zoom_out_button = $MarginContainer/VBoxContainer/TopBar/ZoomOutButton
	_viewport_container = $MarginContainer/VBoxContainer/ViewportContainer
	_viewport = $MarginContainer/VBoxContainer/ViewportContainer/Viewport
	_world_env = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/WorldEnvironment
	_light = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/DirectionalLight3D
	_camera = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/Camera3D
	_room_root = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/RoomRoot
	_occupants_root = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/OccupantsRoot

	_back_button.pressed.connect(_on_back_pressed)
	_prev_cam_button.pressed.connect(prev_camera)
	_next_cam_button.pressed.connect(next_camera)
	_zoom_in_button.pressed.connect(zoom_in)
	_zoom_out_button.pressed.connect(zoom_out)
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	TouchInput.pinch.connect(_on_touch_pinch)
	TouchInput.ended.connect(_on_touch_ended)
	_update_camera_controls()
	if _room_scene == null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_back_pressed() -> void:
	closed.emit()


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _compact:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and TouchInput.active:
			_touch_on_view = true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in()
			_viewport_container.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_out()
			_viewport_container.accept_event()


func _on_touch_pinch(factor: float) -> void:
	if _touch_on_view and not _compact and factor > 0.0:
		_zoom_mult = clampf(_zoom_mult / factor, _ZOOM_MIN_MULT, _ZOOM_MAX_MULT)
		_apply_zoom()


func _on_touch_ended() -> void:
	_touch_on_view = false


func _apply_zoom() -> void:
	if _camera != null:
		_camera.fov = clampf(_base_fov * _zoom_mult, _MIN_FOV_DEG, _MAX_FOV_DEG)


func _update_camera_controls() -> void:
	var multi := _cameras.size() > 1
	_prev_cam_button.visible = multi
	_next_cam_button.visible = multi
	_camera_label.visible = not _cameras.is_empty()
	if not _cameras.is_empty():
		_camera_label.text = "Cam %d/%d" % [_camera_index + 1, _cameras.size()]


func _configure_environment(outdoor: bool) -> void:
	var env := _world_env.environment
	if env == null:
		env = Environment.new()
		_world_env.environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = _OUTDOOR_BG if outdoor else _INDOOR_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = _DEFAULT_AMBIENT_ENERGY
	if _light != null:
		_light.light_color = Color.WHITE
		_light.light_energy = _DEFAULT_LIGHT_ENERGY
		_light.light_specular = 0.0
		_light.shadow_enabled = false


func _viewport_aspect() -> float:
	if _viewport != null and _viewport.size.x > 0 and _viewport.size.y > 0:
		return float(_viewport.size.x) / float(_viewport.size.y)
	return 4.0 / 3.0


func _build_fallback_camera(aabb: AABB) -> Dictionary:
	var yaw := deg_to_rad(_FALLBACK_YAW_DEG)
	var pitch := deg_to_rad(_FALLBACK_PITCH_DEG)
	var cos_p := cos(pitch)
	var dir := Vector3(sin(yaw) * cos_p, sin(pitch), cos(yaw) * cos_p)
	var cam_basis := Basis.looking_at(-dir, Vector3.UP)

	if aabb.size.length_squared() <= 1e-6:
		return {
			"id": 1,
			"transform": Transform3D(cam_basis, aabb.position + dir * 10.0),
			"fov": _DEFAULT_VFOV_DEG,
			"near": 0.1,
			"far": 1000.0,
		}

	var center := aabb.get_center()
	var half := aabb.size * 0.5
	var right := cam_basis.x
	var up := cam_basis.y
	var back := cam_basis.z
	var proj_x := absf(right.x) * half.x + absf(right.y) * half.y + absf(right.z) * half.z
	var proj_y := absf(up.x) * half.x + absf(up.y) * half.y + absf(up.z) * half.z
	var proj_z := absf(back.x) * half.x + absf(back.y) * half.y + absf(back.z) * half.z

	var aspect := _viewport_aspect()
	var tan_half_v := tan(deg_to_rad(_DEFAULT_VFOV_DEG) * 0.5)
	var tan_half_h := tan_half_v * maxf(aspect, 0.1)
	var dist_h := (proj_x * _FALLBACK_MARGIN) / maxf(tan_half_h, 1e-4) + proj_z
	var dist_v := (proj_y * _FALLBACK_MARGIN) / maxf(tan_half_v, 1e-4) + proj_z
	var dist := maxf(maxf(dist_h, dist_v), 1.0)
	return {
		"id": 1,
		"transform": Transform3D(cam_basis, center + dir * dist),
		"fov": _DEFAULT_VFOV_DEG,
		"near": clampf(dist * 0.01, 0.05, 0.5),
		"far": maxf(1000.0, dist * 10.0),
	}


static func _apply_default_visibility(node: Node, is_root: bool) -> void:
	if not is_root and node is Node3D:
		(node as Node3D).visible = default_visible(node.name)
	for child in node.get_children():
		_apply_default_visibility(child, false)


static func _pose_idle_animation(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	var chosen := ""
	for cname in list:
		if String(cname).to_lower() == "idle":
			chosen = String(cname)
			break
	if chosen.is_empty():
		return
	var anim := ap.get_animation(chosen)
	if anim != null and anim.loop_mode == Animation.LOOP_NONE:
		anim.loop_mode = Animation.LOOP_LINEAR
	ap.play(chosen)
	ap.seek(0.0, true)


static func _play_clip_on(root: Node, clip_name: String) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var target := clip_name.to_lower()
	for cname in ap.get_animation_list():
		if String(cname).to_lower() == target:
			var anim := ap.get_animation(cname)
			if anim != null and anim.loop_mode == Animation.LOOP_NONE:
				anim.loop_mode = Animation.LOOP_LINEAR
			ap.play(cname)
			ap.seek(0.0, true)
			return


static func _compute_room_aabb(root: Node3D) -> AABB:
	var visible_res := _collect_mesh_aabb(root, Transform3D.IDENTITY, true)
	if bool(visible_res["has_aabb"]):
		return visible_res["aabb"] as AABB
	var all_res := _collect_mesh_aabb(root, Transform3D.IDENTITY, false)
	if bool(all_res["has_aabb"]):
		return all_res["aabb"] as AABB
	return AABB()


static func _collect_mesh_aabb(node: Node, parent_xform: Transform3D, visible_only: bool) -> Dictionary:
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
		var child_res := _collect_mesh_aabb(child, xform, visible_only)
		if bool(child_res["has_aabb"]):
			var box: AABB = child_res["aabb"]
			total = total.merge(box) if has_aabb else box
			has_aabb = true
	return {"has_aabb": has_aabb, "aabb": total}


static func _aabb_intersects_camera_frustum(aabb: AABB, cam: Camera3D, aspect: float) -> bool:
	var xf := cam.transform
	var origin := xf.origin
	var right := xf.basis.x.normalized()
	var up := xf.basis.y.normalized()
	var fwd := -xf.basis.z.normalized()

	var tan_hx: float
	var tan_hy: float
	var half_fov := deg_to_rad(cam.fov) * 0.5
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		tan_hx = tan(half_fov)
		tan_hy = tan_hx / maxf(aspect, 0.1)
	else:
		tan_hy = tan(half_fov)
		tan_hx = tan_hy * maxf(aspect, 0.1)

	# 6 frustum planes with inward-pointing normals: [normal, point_on_plane].
	var planes: Array[Array] = [
		[fwd, origin + fwd * cam.near],
		[-fwd, origin + fwd * cam.far],
		[(fwd * tan_hx + right).normalized(), origin],
		[(fwd * tan_hx - right).normalized(), origin],
		[(fwd * tan_hy + up).normalized(), origin],
		[(fwd * tan_hy - up).normalized(), origin],
	]
	for pl in planes:
		var n: Vector3 = pl[0]
		var p0: Vector3 = pl[1]
		var pv := Vector3(
			aabb.end.x if n.x >= 0.0 else aabb.position.x,
			aabb.end.y if n.y >= 0.0 else aabb.position.y,
			aabb.end.z if n.z >= 0.0 else aabb.position.z,
		)
		if n.dot(pv - p0) < 0.0:
			return false
	return true
