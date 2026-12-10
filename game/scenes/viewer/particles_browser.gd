extends Control
## Particle systems browser tab: lists every imported .psys JSON under <import>/particles/
## and previews the selected emitter live in a 3D orbit viewport.

const _IMPORT_DIR_ARG := "--import-dir="

## Import directory holding particles/; overridden by the --import-dir=PATH user argument.
var import_dir: String = "user://import"

var _filter: LineEdit = null
var _tree: Tree = null
var _status_label: Label = null
var _viewport: SubViewport = null
var _camera: OrbitCamera = null
var _ground_grid: MeshInstance3D = null
var _emitter_root: Node3D = null

var _bound := false
var _dir_set := false
var _resolved_import_dir := ""
var _entries: Array[Dictionary] = []
var _item_by_name: Dictionary = {}
var _current_emitter: PsysEmitter = null
var _selected_path := ""
var _suppress_select_signal := false


func _ready() -> void:
	_bind()
	if not _dir_set:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with(_IMPORT_DIR_ARG):
				var val := arg.substr(_IMPORT_DIR_ARG.length())
				if not val.is_empty():
					import_dir = val
		set_import_dir(import_dir)


## Rescans <path>/particles/*.json and repopulates the list.
func set_import_dir(path: String) -> void:
	_bind()
	_dir_set = true
	import_dir = path
	_resolved_import_dir = _resolve_path(path)
	_entries = _scan_particles(_resolved_import_dir)
	_rebuild_tree()


## Selects and previews the particle system with the given base name (case-insensitive).
func select_system(system_name: String) -> bool:
	_bind()
	var key := system_name.strip_edges().to_lower()
	for entry in _entries:
		if String(entry["name"]).to_lower() == key:
			if _item_by_name.has(key):
				var item: TreeItem = _item_by_name[key]
				_suppress_select_signal = true
				item.select(0)
				_tree.scroll_to_item(item)
				_suppress_select_signal = false
			return _select(entry)
	return false


## Returns the currently active PsysEmitter node, or null.
func get_current_emitter() -> PsysEmitter:
	return _current_emitter


## Returns the SubViewport rendering the active particle system.
func get_viewport_node() -> SubViewport:
	_bind()
	return _viewport


func _bind() -> void:
	if _bound:
		return
	_bound = true
	_filter = $MarginContainer/HSplitContainer/Sidebar/FilterEdit
	_tree = $MarginContainer/HSplitContainer/Sidebar/Tree
	_status_label = $MarginContainer/HSplitContainer/Sidebar/StatusLabel
	_viewport = $MarginContainer/HSplitContainer/ViewportContainer/Viewport
	_camera = $MarginContainer/HSplitContainer/ViewportContainer/Viewport/OrbitCamera
	_ground_grid = $MarginContainer/HSplitContainer/ViewportContainer/Viewport/GroundGrid
	_emitter_root = $MarginContainer/HSplitContainer/ViewportContainer/Viewport/EmitterRoot
	_filter.text_changed.connect(_on_filter_changed)
	_tree.item_selected.connect(_on_item_selected)
	_update_ground_grid(4.0)
	_frame_range(4.0)


func _rebuild_tree() -> void:
	_clear_emitter()
	_selected_path = ""
	_tree.clear()
	_item_by_name.clear()
	var root_item := _tree.create_item()
	var query := _filter.text.strip_edges().to_lower()
	for entry in _entries:
		var sys_name := String(entry["name"])
		if not query.is_empty() and not sys_name.to_lower().contains(query):
			continue
		var item := _tree.create_item(root_item)
		item.set_text(0, sys_name)
		item.set_metadata(0, entry)
		_item_by_name[sys_name.to_lower()] = item
	if _entries.is_empty():
		_status_label.text = "No particles in %s" % import_dir
	elif root_item.get_child_count() == 0:
		_status_label.text = "No matches"
	else:
		_status_label.text = "%d systems" % root_item.get_child_count()


func _select(entry: Dictionary) -> bool:
	var path := String(entry.get("path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	if _current_emitter != null and path == _selected_path:
		return true

	_clear_emitter()
	_selected_path = path

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		_status_label.text = "Invalid particle JSON"
		return false

	var settings := Psys.parse(parsed as Array)
	var tex_path := Psys.texture_path(_resolved_import_dir, String(settings["source_art"]))
	var texture: Texture2D = null
	if not tex_path.is_empty() and FileAccess.file_exists(tex_path):
		var img := Image.load_from_file(tex_path)
		if img != null:
			texture = ImageTexture.create_from_image(img)

	var emitter := PsysEmitter.new()
	emitter.name = String(entry["name"])
	emitter.setup(settings, texture)
	_emitter_root.add_child(emitter)
	_current_emitter = emitter

	var range_m := maxf(float(settings.get("range", 4.0)), 1.0)
	_update_ground_grid(range_m)
	_frame_range(range_m)
	_status_label.text = "%s (range %.1f m)" % [String(entry["name"]), range_m]
	return true


func _clear_emitter() -> void:
	if _current_emitter != null:
		if _current_emitter.get_parent() != null:
			_current_emitter.get_parent().remove_child(_current_emitter)
		_current_emitter.free()
		_current_emitter = null


func _frame_range(range_m: float) -> void:
	var half := range_m * 0.5
	_camera.frame(AABB(Vector3(-half, 0.0, -half), Vector3(range_m, range_m, range_m)))


func _update_ground_grid(range_m: float) -> void:
	var extent := maxi(4, int(ceil(range_m)))
	var step := 1 if extent <= 12 else (2 if extent <= 24 else 5)
	var half := float(extent)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var grid_col := Color(0.24, 0.26, 0.3, 1.0)
	var axis_x := Color(0.55, 0.25, 0.25, 1.0)
	var axis_z := Color(0.25, 0.35, 0.55, 1.0)

	var i := -extent
	while i <= extent:
		var f := float(i)
		var col_x := axis_x if i == 0 else grid_col
		verts.append(Vector3(-half, 0.0, f))
		verts.append(Vector3(half, 0.0, f))
		colors.append(col_x)
		colors.append(col_x)

		var col_z := axis_z if i == 0 else grid_col
		verts.append(Vector3(f, 0.0, -half))
		verts.append(Vector3(f, 0.0, half))
		colors.append(col_z)
		colors.append(col_z)
		i += step

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.surface_set_material(0, mat)
	_ground_grid.mesh = mesh


func _on_filter_changed(_text: String) -> void:
	_rebuild_tree()


func _on_item_selected() -> void:
	if _suppress_select_signal:
		return
	var item := _tree.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if meta is Dictionary:
		_select(meta as Dictionary)


static func _scan_particles(root: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var dir_path := root.path_join("particles")
	if not DirAccess.dir_exists_absolute(dir_path):
		return entries
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return entries
	var files := dir.get_files()
	files.sort()
	for file_name in files:
		if not file_name.to_lower().ends_with(".json"):
			continue
		entries.append({
			"name": file_name.get_basename(),
			"path": dir_path.path_join(file_name),
		})
	return entries


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
