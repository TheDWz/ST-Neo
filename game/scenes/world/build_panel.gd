class_name BuildPanel
extends VBoxContainer
## Left-side build menu: group selector, item list with pre-rendered sprites and costs,
## ground painting tools with path-style picker, and a Bulldoze toggle button.

signal building_selected(def_id: String)
signal paint_selected(kind: String, style: int)
signal bulldoze_toggled(active: bool)

const GROUNDS_GROUP := "grounds"
const ERASE_TOOL := "erase"

const GROUPS: PackedStringArray = [
	"academic",
	"administration",
	"athletic",
	"entertainment",
	"food",
	"restrooms",
	"decorative/trees",
	"decorative/statues",
	"decorative/fountains",
	"decorative/signs",
	"decorative/other",
	"decorative/fences",
	"decorative/bushes",
	GROUNDS_GROUP,
]

const _FRIENDLY_NAME_FILES: PackedStringArray = [
	"ui/building_friendly_name_text.json",
	"ui/decoration_friendly_name_text.json",
]

const _PATH_DIR := "textures/pathtextures"
const _LAWN_DIR := "textures/lawntextures"
const _PATH_STYLE_COUNT := 16
const _ICON_SIZE := Vector2i(48, 25)
const _GROUND_ICON_SIZE := Vector2i(28, 28)
const _STYLE_ICON_SIZE := Vector2i(32, 32)

var _ui_built := false
var _group_select: OptionButton = null
var _item_list: ItemList = null
var _style_list: ItemList = null
var _bulldoze_button: Button = null

var _import_dir := ""
var _catalog: BuildingCatalog = null
var _rules: SimRules = null
var _strings: Dictionary = {}
var _icon_cache: Dictionary = {}
var _ground_icon_cache: Dictionary = {}
var _active_groups := PackedStringArray()
var _current_group := ""
var _path_style := 0


func _ready() -> void:
	_ensure_ui()


## Populates the panel for `catalog` and `rules`, loading display names and sprites from `import_dir`.
func setup(import_dir: String, catalog: BuildingCatalog, rules: SimRules = null) -> void:
	_ensure_ui()
	if import_dir != _import_dir:
		_import_dir = import_dir
		_icon_cache.clear()
		_ground_icon_cache.clear()
		_strings = _load_friendly_names(_import_dir)
	_catalog = catalog
	_rules = rules if rules != null else SimRules.new()
	_path_style = 0
	_bulldoze_button.set_pressed_no_signal(false)
	_rebuild_path_styles()
	_style_list.visible = false
	_rebuild_groups()


## Clears all groups, items, and active toggle state.
func clear() -> void:
	_ensure_ui()
	_catalog = null
	_rules = null
	_current_group = ""
	_path_style = 0
	_active_groups = PackedStringArray()
	_group_select.clear()
	_item_list.clear()
	_style_list.clear()
	_style_list.visible = false
	_bulldoze_button.set_pressed_no_signal(false)


## Selects `group` (e.g. "food", "decorative/trees") and refreshes the item list.
func select_group(group: String) -> bool:
	_ensure_ui()
	var key := group.strip_edges().replace("\\", "/").to_lower()
	for i in _active_groups.size():
		if _active_groups[i] == key:
			_group_select.select(i)
			_populate_group(_active_groups[i])
			return true
	return false


## Returns the localized display name for `def`, falling back to `def.id`.
func display_name_for(def: BuildingDef) -> String:
	if not def.friendly_name.is_empty() and _strings.has(def.friendly_name):
		var found := String(_strings[def.friendly_name])
		if not found.is_empty():
			return found
	return def.id


## Updates the Bulldoze button's pressed state without firing `bulldoze_toggled`.
func set_bulldoze_pressed(pressed: bool) -> void:
	_ensure_ui()
	_bulldoze_button.set_pressed_no_signal(pressed)


## Clears any selected entry in the item list and hides the path-style picker.
func clear_selection() -> void:
	_ensure_ui()
	_item_list.deselect_all()
	_style_list.visible = false


## Hides the path-style picker without disturbing building selection.
func hide_path_styles() -> void:
	_ensure_ui()
	_style_list.visible = false


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	add_theme_constant_override("separation", 6)

	_group_select = OptionButton.new()
	_group_select.name = "GroupSelect"
	_group_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_group_select.item_selected.connect(_on_group_selected)
	add_child(_group_select)

	_item_list = ItemList.new()
	_item_list.name = "ItemList"
	_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_list.fixed_icon_size = _ICON_SIZE
	_item_list.allow_reselect = true
	_item_list.item_selected.connect(_on_item_selected)
	add_child(_item_list)

	_style_list = ItemList.new()
	_style_list.name = "PathStyleList"
	_style_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_list.size_flags_stretch_ratio = 2.5
	_style_list.fixed_icon_size = _STYLE_ICON_SIZE
	_style_list.max_columns = 2
	_style_list.same_column_width = true
	_style_list.allow_reselect = true
	_style_list.visible = false
	_style_list.item_selected.connect(_on_style_selected)
	add_child(_style_list)

	_bulldoze_button = Button.new()
	_bulldoze_button.name = "BulldozeButton"
	_bulldoze_button.text = "Bulldoze"
	_bulldoze_button.toggle_mode = true
	_bulldoze_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bulldoze_button.toggled.connect(_on_bulldoze_toggled)
	add_child(_bulldoze_button)


func _rebuild_groups() -> void:
	_group_select.clear()
	_item_list.clear()
	_active_groups = PackedStringArray()
	if _catalog == null:
		return
	for group: String in GROUPS:
		if group != GROUNDS_GROUP and _catalog.in_group(group).is_empty():
			continue
		var idx := _active_groups.size()
		_active_groups.append(group)
		_group_select.add_item(_group_label(group), idx)
	if not _active_groups.is_empty():
		_group_select.select(0)
		_populate_group(_active_groups[0])


func _populate_group(group: String) -> void:
	_current_group = group
	_item_list.clear()
	_style_list.visible = false
	if group == GROUNDS_GROUP:
		_item_list.fixed_icon_size = _GROUND_ICON_SIZE
		_populate_grounds()
		return
	_item_list.fixed_icon_size = _ICON_SIZE
	if _catalog == null:
		return
	for def: BuildingDef in _catalog.in_group(group):
		var label := "%s - $%d" % [display_name_for(def), def.cost]
		var icon := _icon_for(def)
		var idx: int
		if icon != null:
			idx = _item_list.add_item(label, icon)
		else:
			idx = _item_list.add_item(label)
		_item_list.set_item_metadata(idx, def.id)


func _populate_grounds() -> void:
	var r := _rules if _rules != null else SimRules.new()
	var tools: Array[Dictionary] = [
		{"label": "Path - $%d" % r.path_cost, "kind": GroundTiles.PATH, "icon": _path_texture_rel(_path_style)},
		{"label": "Grass - $%d" % r.grass_cost, "kind": GroundTiles.GRASS, "icon": _LAWN_DIR.path_join("grass1.png")},
		{"label": "Flowers - $%d" % r.flower_cost, "kind": GroundTiles.FLOWERS, "icon": _LAWN_DIR.path_join("flowers01.png")},
		{"label": "Erase", "kind": ERASE_TOOL, "icon": ""},
	]
	for tool: Dictionary in tools:
		var label := String(tool["label"])
		var rel := String(tool["icon"])
		var icon := _ground_icon(rel) if not rel.is_empty() else null
		var idx := _item_list.add_item(label, icon) if icon != null else _item_list.add_item(label)
		_item_list.set_item_metadata(idx, String(tool["kind"]))


func _rebuild_path_styles() -> void:
	_style_list.clear()
	for style in _PATH_STYLE_COUNT:
		var icon := _ground_icon(_path_texture_rel(style))
		var label := "Style %d" % style
		var idx := _style_list.add_item(label, icon) if icon != null else _style_list.add_item(label)
		_style_list.set_item_metadata(idx, style)


func _ground_icon(rel_path: String) -> Texture2D:
	if _import_dir.is_empty():
		return null
	if _ground_icon_cache.has(rel_path):
		return _ground_icon_cache[rel_path] as Texture2D
	var full := _import_dir.path_join(rel_path)
	var tex: Texture2D = null
	if FileAccess.file_exists(full):
		var img := Image.load_from_file(full)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	_ground_icon_cache[rel_path] = tex
	return tex


static func _path_texture_rel(style: int) -> String:
	return _PATH_DIR.path_join("walkway_%02d.png" % style)


func _icon_for(def: BuildingDef) -> Texture2D:
	if _import_dir.is_empty() or def.sprite_name.is_empty():
		return null
	var key := def.sprite_name.to_lower()
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var tex := BuildSprites.texture_for(_import_dir, def.sprite_name)
	_icon_cache[key] = tex
	return tex


func _on_group_selected(index: int) -> void:
	if index < 0 or index >= _active_groups.size():
		return
	_populate_group(_active_groups[index])


func _on_item_selected(index: int) -> void:
	var meta := String(_item_list.get_item_metadata(index))
	if meta.is_empty():
		return
	_bulldoze_button.set_pressed_no_signal(false)
	if _current_group == GROUNDS_GROUP:
		var is_path := meta == GroundTiles.PATH
		_style_list.visible = is_path
		if is_path and _style_list.item_count > 0:
			_style_list.select(_path_style)
		paint_selected.emit(meta, _path_style if is_path else 0)
		return
	_style_list.visible = false
	building_selected.emit(meta)


func _on_style_selected(index: int) -> void:
	if index < 0 or index >= _PATH_STYLE_COUNT:
		return
	_path_style = index
	if _current_group == GROUNDS_GROUP and _item_list.item_count > 0:
		var icon := _ground_icon(_path_texture_rel(_path_style))
		if icon != null:
			_item_list.set_item_icon(0, icon)
	_bulldoze_button.set_pressed_no_signal(false)
	paint_selected.emit(GroundTiles.PATH, _path_style)


func _on_bulldoze_toggled(toggled_on: bool) -> void:
	if toggled_on:
		_item_list.deselect_all()
		_style_list.visible = false
	bulldoze_toggled.emit(toggled_on)


static func _group_label(group: String) -> String:
	if group.begins_with("decorative/"):
		return "Decorative: " + group.substr(11).capitalize()
	return group.capitalize()


static func _load_friendly_names(root: String) -> Dictionary:
	var out: Dictionary = {}
	if root.is_empty():
		return out
	for rel: String in _FRIENDLY_NAME_FILES:
		var full := root.path_join(rel)
		if not FileAccess.file_exists(full):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
		if not parsed is Dictionary:
			continue
		var table: Variant = (parsed as Dictionary).get("strings")
		if not table is Dictionary:
			continue
		for key: Variant in table as Dictionary:
			out[String(key)] = String((table as Dictionary)[key])
	return out
