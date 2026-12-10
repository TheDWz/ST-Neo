extends Control
## World browser tab: lets the user pick a scenario level, renders its terrain, sky, and fog
## inside a SubViewport with a GameCamera, and provides build mode, bulldozer, and a HUD strip.

const _IMPORT_DIR_ARG := "--import-dir="
const _GHOST_OK_COLOR := Color(0.2, 1.0, 0.2, 0.45)
const _GHOST_BAD_COLOR := Color(1.0, 0.2, 0.2, 0.45)

## Import directory holding terrain/ and scenario/; overridden by --import-dir=PATH when standalone.
var import_dir: String = "user://import"

var _level_select: OptionButton = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var _rotate_left_button: Button = null
var _rotate_right_button: Button = null
var _status_label: Label = null
var _money_label: Label = null
var _day_label: Label = null
var _speed_buttons: Dictionary = {}  # speed (int) -> Button
var _speed_group: ButtonGroup = null
var _build_panel: BuildPanel = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _world: World = null
var _camera: GameCamera = null

var _bound := false
var _dir_set := false
var _resolved_import_dir := ""
var _levels: Array[Dictionary] = []
var _hovered := false

var _session: BuildSession = null
var _placing_def: BuildingDef = null
var _ghost: Node3D = null
var _ghost_mat: StandardMaterial3D = null
var _ghost_rot := 0
var _ghost_cell := Vector2i.ZERO
var _has_ghost_point := false
var _last_ground_point := Vector3.ZERO
var _bulldozing := false
var _last_day := -1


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
	if _camera != null:
		_camera.pan_input_active = is_visible_in_tree() and _is_view_hovered() and not _is_text_focused()
	if _session != null and _session.clock.day != _last_day:
		_last_day = _session.clock.day
		_day_label.text = "Day %d" % _last_day


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _is_text_focused():
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE):
			if _ghost != null or _bulldozing:
				cancel_placement()
				get_viewport().set_input_as_handled()
				return
		if _camera == null or not _is_view_hovered():
			return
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
	_clear_session()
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


## Returns the active BuildSession for the loaded level, or null if no level is loaded.
func get_build_session() -> BuildSession:
	_bind()
	return _session


## Starts placing `def_id`, adding a translucent tinted ghost under the World.
func begin_placement(def_id: String) -> bool:
	_bind()
	if _session == null:
		return false
	var def := _session.catalog.get_def(def_id)
	if def == null:
		return false
	var glb := BuildingCatalog.glb_path(_resolved_import_dir, def.mesh_exterior)
	if glb.is_empty() or not FileAccess.file_exists(glb):
		return false
	var ghost := MeshBuilder.load_glb(glb)
	if ghost == null:
		return false

	_clear_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = _GHOST_OK_COLOR
	_apply_ghost_material(ghost, mat)

	ghost.name = "PlacementGhost"
	_world.add_child(ghost)
	_ghost = ghost
	_ghost_mat = mat
	_placing_def = def
	_ghost_rot = 0

	var mid := _session.grid.corner_of(_session.grid.size / 2)
	set_ghost_ground_point(Vector3(mid.x, _world.start_point().y, mid.y))
	return true


## Snaps the active ghost's footprint centre to ground point `p`, tints it, and updates the status.
func set_ghost_ground_point(p: Vector3) -> void:
	_bind()
	if _session == null or _placing_def == null or _ghost == null:
		return
	_last_ground_point = p
	_has_ghost_point = true
	var fp := _session.footprint(_placing_def)
	var cell := _session.grid.cell_at(Vector2(p.x, p.z)) - fp.cell_size(_ghost_rot) / 2
	_ghost_cell = cell
	var planned := _session.plan(_placing_def, cell, _ghost_rot)
	_ghost.transform = planned["transform"] as Transform3D
	var reason := _session.check(_placing_def, cell, _ghost_rot)
	if _ghost_mat != null:
		_ghost_mat.albedo_color = _GHOST_OK_COLOR if reason.is_empty() else _GHOST_BAD_COLOR
	_status_label.text = reason


## Rotates the active placement ghost 90 degrees and re-applies the last ground point.
func rotate_ghost() -> void:
	_bind()
	if _placing_def == null or _ghost == null:
		return
	_ghost_rot = (_ghost_rot + 1) % 4
	if _has_ghost_point:
		set_ghost_ground_point(_last_ground_point)


## Places the active building at the ghost's current cell. Returns its id, or 0 on failure.
func confirm_placement(keep_tool: bool) -> int:
	_bind()
	if _session == null or _placing_def == null or _ghost == null or not _has_ghost_point:
		return 0
	var reason := _session.check(_placing_def, _ghost_cell, _ghost_rot)
	if not reason.is_empty():
		_status_label.text = reason
		return 0
	var id := _session.place(_placing_def, _ghost_cell, _ghost_rot)
	if id <= 0:
		return 0
	if keep_tool:
		set_ghost_ground_point(_last_ground_point)
	else:
		cancel_placement()
	return id


## Ends any active placement or bulldoze mode and frees the ghost.
func cancel_placement() -> void:
	_bind()
	_clear_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)
	_build_panel.clear_selection()
	_status_label.text = ""


## Activates bulldoze mode (cancelling any active placement ghost).
func begin_bulldoze() -> void:
	_bind()
	_clear_ghost()
	if _session == null:
		_bulldozing = false
		_build_panel.set_bulldoze_pressed(false)
		return
	_bulldozing = true
	_build_panel.clear_selection()
	_build_panel.set_bulldoze_pressed(true)
	_status_label.text = "Bulldoze"


## Sells whatever placed building occupies the grid cell under `p`. Returns the refund, or -1.
func bulldoze_at(p: Vector3) -> int:
	_bind()
	if _session == null:
		return -1
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	var id := _session.building_at(cell)
	if id <= 0:
		return -1
	var refund := _session.remove(id)
	if refund >= 0:
		_status_label.text = "Sold for $%d" % refund
	return refund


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

	_money_label = $MarginContainer/VBoxContainer/HudBar/MoneyLabel
	_day_label = $MarginContainer/VBoxContainer/HudBar/DayLabel
	_speed_group = ButtonGroup.new()
	var speed_nodes: Dictionary = {
		0: $MarginContainer/VBoxContainer/HudBar/SpeedPauseButton,
		1: $MarginContainer/VBoxContainer/HudBar/Speed1xButton,
		2: $MarginContainer/VBoxContainer/HudBar/Speed2xButton,
		4: $MarginContainer/VBoxContainer/HudBar/Speed4xButton,
	}
	for speed: int in speed_nodes:
		var btn: Button = speed_nodes[speed]
		btn.button_group = _speed_group
		btn.pressed.connect(_on_speed_pressed.bind(speed))
		_speed_buttons[speed] = btn

	_build_panel = $MarginContainer/VBoxContainer/Content/BuildPanel
	_viewport_container = $MarginContainer/VBoxContainer/Content/ViewportContainer
	_viewport = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport
	_world = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport/World
	_camera = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport/GameCamera

	_camera.accept_unhandled_keys = false
	_camera.pan_input_active = false

	_level_select.item_selected.connect(_on_level_selected)
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	_rotate_left_button.pressed.connect(_on_rotate_left_pressed)
	_rotate_right_button.pressed.connect(_on_rotate_right_pressed)
	_build_panel.building_selected.connect(_on_build_panel_selected)
	_build_panel.bulldoze_toggled.connect(_on_build_panel_bulldoze_toggled)
	_viewport_container.mouse_entered.connect(_on_viewport_mouse_entered)
	_viewport_container.mouse_exited.connect(_on_viewport_mouse_exited)
	_viewport_container.gui_input.connect(_on_viewport_gui_input)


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
	_clear_session()
	var lvl := _levels[index]
	var unique_name := String(lvl["unique_name"])
	if not _world.load_scenario(_resolved_import_dir, unique_name):
		_status_label.text = "Failed to load %s" % unique_name
		return false

	var settings := _world.get_settings()
	_camera.configure_scenario(settings)
	var aabb := _world.camera_bounds()
	_camera.bounds = aabb
	_camera.focus(_world.start_point())
	_world.sync_sky()

	_session = BuildSession.new()
	_session.name = "BuildSession"
	add_child(_session)
	if DirAccess.dir_exists_absolute(_resolved_import_dir.path_join("buildings")):
		_session.setup(_resolved_import_dir, _world)
	else:
		_session.setup(_resolved_import_dir, _world, BuildingCatalog.new())
	_session.ledger.changed.connect(_on_money_changed)
	_on_money_changed(_session.ledger.money)
	_last_day = _session.clock.day
	_day_label.text = "Day %d" % _last_day
	_select_speed(1)
	_build_panel.setup(_resolved_import_dir, _session.catalog)

	var desc := String(lvl["description"])
	_status_label.text = desc if not desc.is_empty() else String(lvl["name"])
	return true


func _clear_session() -> void:
	_clear_ghost()
	_bulldozing = false
	if _session != null:
		if _session.ledger.changed.is_connected(_on_money_changed):
			_session.ledger.changed.disconnect(_on_money_changed)
		if _session.get_parent() != null:
			_session.get_parent().remove_child(_session)
		_session.free()
		_session = null
	if _world != null:
		var placed := _world.get_node_or_null("Placed")
		if placed != null:
			_world.remove_child(placed)
			placed.free()
	_last_day = -1
	_money_label.text = "$0"
	_day_label.text = "Day 0"
	_build_panel.clear()


func _clear_ghost() -> void:
	if _ghost != null:
		if _ghost.get_parent() != null:
			_ghost.get_parent().remove_child(_ghost)
		_ghost.free()
		_ghost = null
	_ghost_mat = null
	_placing_def = null
	_has_ghost_point = false


func _select_speed(speed: int) -> void:
	if _speed_buttons.has(speed):
		(_speed_buttons[speed] as Button).set_pressed_no_signal(true)
	if _session != null:
		_session.clock.speed = speed


func _ground_point_at(vp_pos: Vector2) -> Variant:
	if _camera == null or _world == null:
		return null
	var origin := _camera.project_ray_origin(vp_pos)
	var dir := _camera.project_ray_normal(vp_pos)
	if absf(dir.y) < 1e-6:
		return null
	var t := (_world.start_point().y - origin.y) / dir.y
	if t < 0.0:
		return null
	return origin + dir * t


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _session == null or (_ghost == null and not _bulldozing):
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _ghost != null and (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0:
			var hit: Variant = _ground_point_at(_viewport.get_mouse_position())
			if hit is Vector3:
				set_ghost_ground_point(hit as Vector3)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit: Variant = _ground_point_at(_viewport.get_mouse_position())
				if _ghost != null:
					if hit is Vector3:
						set_ghost_ground_point(hit as Vector3)
					confirm_placement(mb.shift_pressed)
				elif _bulldozing and hit is Vector3:
					bulldoze_at(hit as Vector3)
			_viewport_container.accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and _ghost != null:
			if mb.pressed:
				rotate_ghost()
			_viewport_container.accept_event()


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


func _on_money_changed(money: int) -> void:
	_money_label.text = _format_money(money)


func _on_speed_pressed(speed: int) -> void:
	if _session != null:
		_session.clock.speed = speed


func _on_build_panel_selected(def_id: String) -> void:
	begin_placement(def_id)


func _on_build_panel_bulldoze_toggled(active: bool) -> void:
	if active:
		begin_bulldoze()
	else:
		cancel_placement()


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


static func _apply_ghost_material(root: Node, mat: Material) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in root.get_children():
		_apply_ghost_material(child, mat)


static func _format_money(amount: int) -> String:
	var sign_str := "-" if amount < 0 else ""
	var digits := str(absi(amount))
	var parts := PackedStringArray()
	var i := digits.length()
	while i > 3:
		i -= 3
		parts.append(digits.substr(i, 3))
	parts.append(digits.substr(0, i))
	parts.reverse()
	return "%s$%s" % [sign_str, ",".join(parts)]


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
