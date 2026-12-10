extends Control
## World browser tab: lets the user pick a scenario level, renders its terrain, sky, and fog
## inside a SubViewport with a GameCamera, and exposes HUD zoom and 90-degree rotation controls.

const _IMPORT_DIR_ARG := "--import-dir="

## Import directory holding terrain/ and scenario/; overridden by --import-dir=PATH when standalone.
var import_dir: String = "user://import"

var _level_select: OptionButton = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var _rotate_left_button: Button = null
var _rotate_right_button: Button = null
var _status_label: Label = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _world: World = null
var _camera: GameCamera = null

var _bound := false
var _dir_set := false
var _resolved_import_dir := ""
var _levels: Array[Dictionary] = []
var _hovered := false


func _ready() -> void:
	_bind()
	if not _dir_set:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with(_IMPORT_DIR_ARG):
				var val := arg.substr(_IMPORT_DIR_ARG.length())
				if not val.is_empty():
					import_dir = val
		set_import_dir(import_dir)


func _process(_delta: float) -> void:
	if _camera == null:
		return
	_camera.pan_input_active = is_visible_in_tree() and _is_view_hovered() and not _is_text_focused()


func _unhandled_key_input(event: InputEvent) -> void:
	if _camera == null or not is_visible_in_tree() or not _is_view_hovered() or _is_text_focused():
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_Q or ke.keycode == KEY_E
				or ke.physical_keycode == KEY_Q or ke.physical_keycode == KEY_E):
			_camera.handle_input(event)
			get_viewport().set_input_as_handled()


## Rescans <path>/terrain/levels.json and repopulates the level selector.
func set_import_dir(path: String) -> void:
	_bind()
	_dir_set = true
	import_dir = path
	_resolved_import_dir = _resolve_path(path)
	_world.clear_scenario()
	_levels = Scenario.levels(_resolved_import_dir)
	_rebuild_level_select()


## Selects and loads the level matching unique_name or display name (case-insensitive).
func select_level(unique_name: String) -> bool:
	_bind()
	var key := unique_name.strip_edges().to_lower()
	for i in _levels.size():
		var lvl := _levels[i]
		if String(lvl["unique_name"]).to_lower() == key or String(lvl["name"]).to_lower() == key:
			_level_select.select(i)
			return _load_level_at(i)
	return false


## Returns the World node inside the SubViewport.
func get_world() -> World:
	_bind()
	return _world


## Returns the GameCamera node inside the SubViewport.
func get_camera() -> GameCamera:
	_bind()
	return _camera


## Returns the SubViewport rendering the active scenario.
func get_viewport_node() -> SubViewport:
	_bind()
	return _viewport


func _bind() -> void:
	if _bound:
		return
	_bound = true
	_level_select = $MarginContainer/VBoxContainer/TopBar/LevelSelect
	_zoom_in_button = $MarginContainer/VBoxContainer/TopBar/ZoomInButton
	_zoom_out_button = $MarginContainer/VBoxContainer/TopBar/ZoomOutButton
	_rotate_left_button = $MarginContainer/VBoxContainer/TopBar/RotateLeftButton
	_rotate_right_button = $MarginContainer/VBoxContainer/TopBar/RotateRightButton
	_status_label = $MarginContainer/VBoxContainer/TopBar/StatusLabel
	_viewport_container = $MarginContainer/VBoxContainer/ViewportContainer
	_viewport = $MarginContainer/VBoxContainer/ViewportContainer/Viewport
	_world = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/World
	_camera = $MarginContainer/VBoxContainer/ViewportContainer/Viewport/GameCamera

	_camera.accept_unhandled_keys = false
	_camera.pan_input_active = false

	_level_select.item_selected.connect(_on_level_selected)
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	_rotate_left_button.pressed.connect(_on_rotate_left_pressed)
	_rotate_right_button.pressed.connect(_on_rotate_right_pressed)
	_viewport_container.mouse_entered.connect(_on_viewport_mouse_entered)
	_viewport_container.mouse_exited.connect(_on_viewport_mouse_exited)


func _rebuild_level_select() -> void:
	_level_select.clear()
	for i in _levels.size():
		_level_select.add_item(String(_levels[i]["name"]), i)
	_level_select.select(-1)
	if _levels.is_empty():
		_level_select.text = "No levels"
		_status_label.text = "No levels in %s" % import_dir
	else:
		_level_select.text = "Select level..."
		_status_label.text = "%d levels" % _levels.size()


func _load_level_at(index: int) -> bool:
	if index < 0 or index >= _levels.size():
		return false
	var lvl := _levels[index]
	var unique_name := String(lvl["unique_name"])
	if not _world.load_scenario(_resolved_import_dir, unique_name):
		_status_label.text = "Failed to load %s" % unique_name
		return false

	var settings := _world.get_settings()
	_camera.configure_scenario(settings)
	var aabb := _world.camera_bounds()
	_camera.bounds = aabb
	if aabb.size.length_squared() > 1e-6:
		_camera.focus(aabb.get_center())
	else:
		_camera.focus(Vector3.ZERO)
	_world.sync_sky()

	var desc := String(lvl["description"])
	_status_label.text = desc if not desc.is_empty() else String(lvl["name"])
	return true


func _is_view_hovered() -> bool:
	if _hovered:
		return true
	if _viewport_container == null or not _viewport_container.is_visible_in_tree():
		return false
	var local_pos := _viewport_container.get_local_mouse_position()
	return Rect2(Vector2.ZERO, _viewport_container.size).has_point(local_pos)


func _is_text_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focused := vp.gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit


func _on_level_selected(index: int) -> void:
	_load_level_at(index)


func _on_zoom_in_pressed() -> void:
	_camera.zoom_in()


func _on_zoom_out_pressed() -> void:
	_camera.zoom_out()


func _on_rotate_left_pressed() -> void:
	_camera.rotate_left()


func _on_rotate_right_pressed() -> void:
	_camera.rotate_right()


func _on_viewport_mouse_entered() -> void:
	_hovered = true


func _on_viewport_mouse_exited() -> void:
	_hovered = false


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
