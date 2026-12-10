class_name BuildPanel
extends VBoxContainer
## Left-side build menu: group selector, item list with pre-rendered sprites and costs,
## and a Bulldoze toggle button.

signal building_selected(def_id: String)
signal bulldoze_toggled(active: bool)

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
]

const _FRIENDLY_NAME_FILES: PackedStringArray = [
	"ui/building_friendly_name_text.json",
	"ui/decoration_friendly_name_text.json",
]

const _ICON_SIZE := Vector2i(48, 25)

var _ui_built := false
var _group_select: OptionButton = null
var _item_list: ItemList = null
var _bulldoze_button: Button = null

var _import_dir := ""
var _catalog: BuildingCatalog = null
var _strings: Dictionary = {}
var _icon_cache: Dictionary = {}
var _active_groups := PackedStringArray()


func _ready() -> void:
	_ensure_ui()


## Populates the panel for `catalog`, loading display names and build-menu sprites from `import_dir`.
func setup(import_dir: String, catalog: BuildingCatalog) -> void:
	_ensure_ui()
	if import_dir != _import_dir:
		_import_dir = import_dir
		_icon_cache.clear()
		_strings = _load_friendly_names(_import_dir)
	_catalog = catalog
	_bulldoze_button.set_pressed_no_signal(false)
	_rebuild_groups()


## Clears all groups, items, and active toggle state.
func clear() -> void:
	_ensure_ui()
	_catalog = null
	_active_groups = PackedStringArray()
	_group_select.clear()
	_item_list.clear()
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


## Clears any selected entry in the item list.
func clear_selection() -> void:
	_ensure_ui()
	_item_list.deselect_all()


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
		if _catalog.in_group(group).is_empty():
			continue
		var idx := _active_groups.size()
		_active_groups.append(group)
		_group_select.add_item(_group_label(group), idx)
	if not _active_groups.is_empty():
		_group_select.select(0)
		_populate_group(_active_groups[0])


func _populate_group(group: String) -> void:
	_item_list.clear()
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
	var def_id := String(_item_list.get_item_metadata(index))
	if def_id.is_empty():
		return
	_bulldoze_button.set_pressed_no_signal(false)
	building_selected.emit(def_id)


func _on_bulldoze_toggled(toggled_on: bool) -> void:
	if toggled_on:
		_item_list.deselect_all()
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
