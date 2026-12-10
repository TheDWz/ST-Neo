extends Control
## Audio browser tab: lists every imported sound and music file, grouped by folder, and plays the
## selected one. Works standalone as a full-rect Control.

const _IMPORT_DIR_ARG := "--import-dir="

## Import directory holding sounds/ and music; overridden by the --import-dir=PATH user argument.
var import_dir: String = "user://import"

var _filter: LineEdit = null
var _play_button: Button = null
var _tree: Tree = null
var _duration_label: Label = null
var _player: AudioStreamPlayer = null
var _entries: Array[Dictionary] = []
var _selected: Dictionary = {}
var _stream: AudioStream = null


func _ready() -> void:
	_bind()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(_IMPORT_DIR_ARG):
			import_dir = arg.trim_prefix(_IMPORT_DIR_ARG)
	_filter.text_changed.connect(_on_filter_changed)
	_tree.item_selected.connect(_on_item_selected)
	_tree.item_activated.connect(_on_item_activated)
	_play_button.pressed.connect(_on_play_button_pressed)
	_player.finished.connect(_on_player_finished)
	set_import_dir(import_dir)


## Rescans the catalog under path and repopulates the tree.
func set_import_dir(path: String) -> void:
	_bind()
	import_dir = path
	_entries = AudioCatalog.scan(import_dir)
	_rebuild_tree()


## Resolves the scene's nodes, so set_import_dir() also works before the node enters the tree.
func _bind() -> void:
	if _tree != null:
		return
	_filter = $MarginContainer/VBoxContainer/TopBar/FilterEdit
	_play_button = $MarginContainer/VBoxContainer/TopBar/PlayButton
	_tree = $MarginContainer/VBoxContainer/Tree
	_duration_label = $MarginContainer/VBoxContainer/DurationLabel
	_player = $AudioStreamPlayer


func _rebuild_tree() -> void:
	_stop()
	_selected = {}
	_stream = null
	_tree.clear()
	_duration_label.text = ""
	var root_item := _tree.create_item()
	var filter := _filter.text.strip_edges().to_lower()
	var group_items: Dictionary = {}
	for entry in _entries:
		var group := String(entry["group"])
		var name := String(entry["name"])
		if not filter.is_empty() and not (name.to_lower().contains(filter)
				or group.to_lower().contains(filter)):
			continue
		var group_item: TreeItem = null
		if group_items.has(group):
			group_item = group_items[group]
		else:
			group_item = _tree.create_item(root_item)
			group_item.set_text(0, group)
			group_item.set_selectable(0, false)
			group_items[group] = group_item
		var item := _tree.create_item(group_item)
		item.set_text(0, name)
		item.set_metadata(0, entry)
	if _entries.is_empty():
		_duration_label.text = "No audio in %s" % import_dir
	elif root_item.get_child_count() == 0:
		_duration_label.text = "No matches"


func _current_entry() -> Dictionary:
	var item := _tree.get_selected()
	if item == null:
		return {}
	var meta: Variant = item.get_metadata(0)
	if meta is Dictionary:
		return meta
	return {}


func _select(entry: Dictionary) -> void:
	if _stream != null and entry.get("path") == _selected.get("path"):
		return
	_stop()
	_player.stream = null
	_selected = entry
	_stream = null
	if _selected.is_empty():
		_duration_label.text = ""
		return
	_stream = AudioCatalog.load_stream(_selected)
	if _stream == null:
		_selected = {}
		_duration_label.text = "Cannot load audio"
		return
	_duration_label.text = "%.2f s" % _stream.get_length()


func _play() -> void:
	if _stream == null:
		return
	_player.stream = _stream
	_player.play()
	_play_button.text = "Stop"


func _stop() -> void:
	_player.stop()
	_play_button.text = "Play"


func _on_filter_changed(_text: String) -> void:
	_rebuild_tree()


func _on_item_selected() -> void:
	_select(_current_entry())


func _on_item_activated() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	_select(entry)
	_play()


func _on_play_button_pressed() -> void:
	if _player.playing:
		_stop()
		return
	if _stream == null:
		_select(_current_entry())
	_play()


func _on_player_finished() -> void:
	_play_button.text = "Play"
