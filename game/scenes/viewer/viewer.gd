extends HSplitContainer
## Asset viewer shell (Models tab): browses imported .glb models alongside their
## INI metadata, build-menu reference sprite, and live per-part visibility toggles.

const _DEFAULT_IMPORT_DIR := "user://import"
const _IMPORT_DIR_ARG := "--import-dir="

var import_dir := ""

var _filter_edit: LineEdit
var _catalog_tree: Tree
var _viewport: SubViewport
var _camera: OrbitCamera
var _model_root: Node3D
var _title_label: Label
var _cost_label: Label
var _clip_row: HBoxContainer
var _clip_picker: OptionButton
var _sprite_rect: TextureRect
var _parts_tree: Tree

var _ui_bound := false
var _resolved_import_dir := ""
var _entries: Array[Dictionary] = []
var _item_by_glb: Dictionary = {}
var _current_model: Node = null
var _anim_player: AnimationPlayer = null
var _suppress_select_signal := false


func _ready() -> void:
	_bind_ui()
	if _resolved_import_dir.is_empty():
		if import_dir.is_empty():
			import_dir = _import_dir_from_args()
		set_import_dir(import_dir)


func _bind_ui() -> void:
	if _ui_bound:
		return
	_ui_bound = true
	_filter_edit = $Sidebar/FilterEdit
	_catalog_tree = $Sidebar/CatalogTree
	_viewport = $Tabs/Models/ViewportContainer/Viewport
	_camera = $Tabs/Models/ViewportContainer/Viewport/OrbitCamera
	_model_root = $Tabs/Models/ViewportContainer/Viewport/ModelRoot
	_title_label = $Tabs/Models/InfoRow/MetaBox/TitleLabel
	_cost_label = $Tabs/Models/InfoRow/MetaBox/CostLabel
	_clip_row = $Tabs/Models/InfoRow/MetaBox/ClipRow
	_clip_picker = $Tabs/Models/InfoRow/MetaBox/ClipRow/ClipPicker
	_sprite_rect = $Tabs/Models/InfoRow/SpriteRect
	_parts_tree = $Tabs/Models/Parts
	_parts_tree.set_column_title(0, "Parts")
	_filter_edit.text_changed.connect(_on_filter_changed)
	_catalog_tree.item_selected.connect(_on_catalog_item_selected)
	_parts_tree.item_edited.connect(_on_part_edited)
	_clip_picker.item_selected.connect(_on_clip_selected)


## Default visibility rule for model nodes: hides LOD1-LOD9 and dead/dirty/filthy variants.
static func default_visible(node_name: String) -> bool:
	var lower := node_name.to_lower()
	# "filth": the data also spells it "Filthty"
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


## Switches the active import directory, rescans the catalog, and rebuilds the tree.
func set_import_dir(dir: String) -> void:
	_bind_ui()
	import_dir = dir
	_resolved_import_dir = _resolve_path(dir)
	_clear_current_model()
	_entries = Catalog.scan(_resolved_import_dir)
	_rebuild_catalog_tree(_filter_edit.text)
	$Tabs/Audio.set_import_dir(_resolved_import_dir)
	$Tabs/Particles.set_import_dir(_resolved_import_dir)
	$Tabs/World.set_import_dir(_resolved_import_dir)


## Returns the currently loaded catalog entries.
func get_entries() -> Array[Dictionary]:
	return _entries


## Returns the currently loaded model root node, or null.
func get_current_model() -> Node:
	return _current_model


## Returns the SubViewport rendering the 3D model.
func get_model_viewport() -> SubViewport:
	return _viewport


## Returns the AnimationPlayer of the currently loaded model, or null.
func get_animation_player() -> AnimationPlayer:
	return _anim_player


## Returns the clip picker OptionButton.
func get_clip_picker() -> OptionButton:
	return _clip_picker


## Selects and plays the named animation clip (case-insensitive), looping.
func select_clip(clip_name: String) -> bool:
	if _anim_player == null or _clip_picker == null:
		return false
	var target := clip_name.to_lower()
	for i in _clip_picker.item_count:
		if _clip_picker.get_item_text(i).to_lower() == target:
			_clip_picker.select(i)
			_play_clip(_clip_picker.get_item_text(i))
			return true
	return false


## Selects and loads the catalog entry matching glb_path (exact path or relative suffix).
func select_glb(glb_path: String) -> bool:
	var norm := glb_path.replace("\\", "/")
	for entry in _entries:
		var abs_path: String = entry["glb"]
		if abs_path == norm or abs_path.ends_with("/" + norm) or abs_path.to_lower().ends_with("/" + norm.to_lower()):
			if _item_by_glb.has(abs_path):
				var item: TreeItem = _item_by_glb[abs_path]
				var parent_item := item.get_parent()
				if parent_item != null:
					parent_item.collapsed = false
				_suppress_select_signal = true
				item.select(0)
				_catalog_tree.scroll_to_item(item)
				_suppress_select_signal = false
			return select_entry(entry)
	return false


## Loads a catalog entry's .glb into the viewport, updates the info row and Parts tree,
## and frames the camera on the visible geometry.
func select_entry(entry: Dictionary) -> bool:
	_bind_ui()
	_clear_current_model()
	var glb_path: String = entry.get("glb", "")
	var title: String = entry.get("title", "")
	var cost: int = int(entry.get("cost", -1))
	var sprite_name: String = entry.get("sprite", "")

	_title_label.text = title
	if cost >= 0:
		_cost_label.text = "Cost: $%d" % cost
		_cost_label.visible = true
	else:
		_cost_label.text = ""
		_cost_label.visible = false

	var sprite_tex := BuildSprites.texture_for(_resolved_import_dir, sprite_name)
	_sprite_rect.texture = sprite_tex
	_sprite_rect.visible = sprite_tex != null

	if glb_path.is_empty() or not FileAccess.file_exists(glb_path):
		return false

	var scene := MeshBuilder.load_glb(glb_path)
	if scene == null:
		return false

	_current_model = scene
	_model_root.add_child(scene)
	_populate_parts_tree(scene)
	_setup_clips(scene)
	_frame_visible_model(scene)
	return true


func _on_filter_changed(text: String) -> void:
	_rebuild_catalog_tree(text)


func _on_catalog_item_selected() -> void:
	if _suppress_select_signal:
		return
	var selected := _catalog_tree.get_selected()
	if selected == null:
		return
	var meta: Variant = selected.get_metadata(0)
	if meta is Dictionary:
		select_entry(meta as Dictionary)


func _on_part_edited() -> void:
	var item := _parts_tree.get_edited()
	if item == null:
		return
	var node: Variant = item.get_metadata(0)
	if node is Node3D and is_instance_valid(node):
		(node as Node3D).visible = item.is_checked(0)


func _on_clip_selected(index: int) -> void:
	if _clip_picker == null or index < 0 or index >= _clip_picker.item_count:
		return
	_play_clip(_clip_picker.get_item_text(index))


func _setup_clips(model_root: Node) -> void:
	_anim_player = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_clip_picker.clear()
	if _anim_player == null:
		_clip_row.visible = false
		return
	var clips := _anim_player.get_animation_list()
	if clips.is_empty():
		_anim_player = null
		_clip_row.visible = false
		return
	var default_idx := 0
	for i in clips.size():
		var cname := String(clips[i])
		_clip_picker.add_item(cname)
		if cname.to_lower() == "idle":
			default_idx = i
	_clip_row.visible = true
	_clip_picker.select(default_idx)
	_play_clip(_clip_picker.get_item_text(default_idx))


func _play_clip(clip_name: String) -> void:
	if _anim_player == null or not _anim_player.has_animation(clip_name):
		return
	var anim := _anim_player.get_animation(clip_name)
	if anim != null and anim.loop_mode == Animation.LOOP_NONE:
		anim.loop_mode = Animation.LOOP_LINEAR
	_anim_player.play(clip_name)
	_anim_player.seek(0.0, true)


func _rebuild_catalog_tree(filter_text: String) -> void:
	_catalog_tree.clear()
	_item_by_glb.clear()
	var root := _catalog_tree.create_item()
	var query := filter_text.strip_edges().to_lower()
	var group_items: Dictionary = {}

	for entry in _entries:
		if not query.is_empty() and not _entry_matches(entry, query):
			continue
		var group_name: String = entry["group"]
		var group_label := group_name if not group_name.is_empty() else "(root)"
		var group_item: TreeItem
		if group_items.has(group_label):
			group_item = group_items[group_label]
		else:
			group_item = _catalog_tree.create_item(root)
			group_item.set_text(0, group_label)
			group_item.set_selectable(0, false)
			group_item.collapsed = query.is_empty()
			group_items[group_label] = group_item

		var item := _catalog_tree.create_item(group_item)
		item.set_text(0, String(entry["title"]))
		item.set_metadata(0, entry)
		_item_by_glb[String(entry["glb"])] = item


func _populate_parts_tree(model_root: Node) -> void:
	_parts_tree.clear()
	var tree_root := _parts_tree.create_item()
	if model_root.get_child_count() == 0:
		_add_part_item(model_root, tree_root)
		return
	for child in model_root.get_children():
		_add_part_item(child, tree_root)


func _add_part_item(node: Node, parent_item: TreeItem) -> void:
	var is_3d := node is Node3D
	var vis := true
	if is_3d:
		vis = default_visible(node.name)
		(node as Node3D).visible = vis

	var item := _parts_tree.create_item(parent_item)
	item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
	item.set_text(0, node.name)
	item.set_checked(0, vis)
	item.set_editable(0, is_3d)
	item.set_metadata(0, node)

	for child in node.get_children():
		_add_part_item(child, item)


func _frame_visible_model(model_root: Node) -> void:
	var bounds := _collect_visible_aabb(model_root, Transform3D.IDENTITY)
	if bounds["has_aabb"]:
		_camera.frame(bounds["aabb"] as AABB)
	else:
		_camera.frame(AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0)))


func _collect_visible_aabb(node: Node, parent_xform: Transform3D) -> Dictionary:
	var has_aabb := false
	var total := AABB()

	var xform := parent_xform
	if node is Node3D:
		var n3d := node as Node3D
		if not n3d.visible:
			return {"has_aabb": false, "aabb": AABB()}
		xform = parent_xform * n3d.transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				var world_box := xform * mi.mesh.get_aabb()
				total = world_box
				has_aabb = true

	for child in node.get_children():
		var child_res := _collect_visible_aabb(child, xform)
		if child_res["has_aabb"]:
			var child_box: AABB = child_res["aabb"]
			total = total.merge(child_box) if has_aabb else child_box
			has_aabb = true

	return {"has_aabb": has_aabb, "aabb": total}


func _clear_current_model() -> void:
	_anim_player = null
	if _clip_picker != null:
		_clip_picker.clear()
	if _clip_row != null:
		_clip_row.visible = false
	if _current_model != null:
		if _current_model.get_parent() != null:
			_current_model.get_parent().remove_child(_current_model)
		_current_model.free()
		_current_model = null
	if _parts_tree != null:
		_parts_tree.clear()


static func _entry_matches(entry: Dictionary, query: String) -> bool:
	if String(entry["title"]).to_lower().contains(query):
		return true
	if String(entry["group"]).to_lower().contains(query):
		return true
	if String(entry["section"]).to_lower().contains(query):
		return true
	return String(entry["glb"]).get_file().to_lower().contains(query)


static func _import_dir_from_args() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(_IMPORT_DIR_ARG):
			var value := arg.substr(_IMPORT_DIR_ARG.length())
			if not value.is_empty():
				return value
	return _DEFAULT_IMPORT_DIR


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
