class_name ImporterScreen
extends Control
## First-run importer UI: lets the player choose a disc, disc image, or install folder
## and runs ImportJob on a background thread. It is the main scene: with a
## current import it forwards straight to the shell menu.

const _OUT_DIR := "user://import"
const _SHELL_SCENE := "res://scenes/shell/shell.tscn"
const _MAX_SHOWN_ERRORS := 20
const _SCENE := "res://scenes/importer/importer.tscn"

## Set by reimport() so the importer stays open instead of forwarding to the shell.
static var _stay_open := false

@onready var _choose_folder_button: Button = $MarginContainer/VBoxContainer/SourceButtons/ChooseFolderButton
@onready var _choose_image_button: Button = $MarginContainer/VBoxContainer/SourceButtons/ChooseImageButton
@onready var _import_button: Button = $MarginContainer/VBoxContainer/SourceButtons/ImportButton
@onready var _open_viewer_button: Button = $MarginContainer/VBoxContainer/SourceButtons/OpenViewerButton
@onready var _path_label: Label = $MarginContainer/VBoxContainer/PathLabel
@onready var _status_label: Label = $MarginContainer/VBoxContainer/StatusLabel
@onready var _progress_box: VBoxContainer = $MarginContainer/VBoxContainer/ProgressBox
@onready var _progress_bar: ProgressBar = $MarginContainer/VBoxContainer/ProgressBox/ProgressBar
@onready var _current_file_label: Label = $MarginContainer/VBoxContainer/ProgressBox/CurrentFileLabel
@onready var _cancel_button: Button = $MarginContainer/VBoxContainer/ProgressBox/CancelButton
@onready var _summary_label: Label = $MarginContainer/VBoxContainer/SummaryLabel
@onready var _errors_text: TextEdit = $MarginContainer/VBoxContainer/ErrorsText
@onready var _folder_dialog: FileDialog = $FolderDialog
@onready var _image_dialog: FileDialog = $ImageDialog

var _source_path := ""
var _already_imported := false
var _job: ImportJob
var _thread: Thread  # the import runs on its own thread, not WorkerThreadPool (ImportJob._run_workers)
var _task_mutex := Mutex.new()
var _task_done := false
var _task_report: Dictionary = {}


func _ready() -> void:
	UserSettings.apply(get_window())  # the first scene, so the player's settings hold from the start
	set_process(false)
	_choose_folder_button.pressed.connect(_on_choose_folder_pressed)
	_choose_image_button.pressed.connect(_on_choose_image_pressed)
	_import_button.pressed.connect(_on_import_pressed)
	_open_viewer_button.pressed.connect(_on_open_viewer_pressed)
	_cancel_button.pressed.connect(_on_cancel_pressed)
	_folder_dialog.dir_selected.connect(_on_source_selected)
	_image_dialog.file_selected.connect(_on_source_selected)
	if OS.get_cmdline_user_args().has("--smoke"):
		# Export smoke test (tools/build.sh, CI): the build started and reached the importer.
		print("ST-Neo smoke: importer reached")
		get_tree().quit.call_deferred(0)
		return
	if _stay_open:
		_stay_open = false
		return
	_open_shell_if_current.call_deferred()


## Opens the importer to import a disc again (for the settings page). The current import stays
## until a new one starts; "Import again" replaces it.
static func reimport(tree: SceneTree) -> void:
	_stay_open = true
	tree.change_scene_to_file(_SCENE)


func _open_shell_if_current() -> void:
	if ImportJob.has_current_import(_OUT_DIR) and FileAccess.file_exists(_OUT_DIR.path_join("ui/shell/main/layout.json")):
		get_tree().change_scene_to_file(_SHELL_SCENE)


func _exit_tree() -> void:
	if _thread != null:
		if _job != null:
			_job.cancel()
		_thread.wait_to_finish()
		_thread = null


func _process(_delta: float) -> void:
	if _job != null:
		var prog := _job.get_progress()
		var tot: int = prog["total"]
		var dn: int = prog["done"]
		var cur: String = prog["current"]
		if tot > 0:
			_progress_bar.max_value = tot
			_progress_bar.value = dn
		else:
			_progress_bar.max_value = 1
			_progress_bar.value = 0
		_current_file_label.text = cur if not cur.is_empty() else "Preparing..."

	_task_mutex.lock()
	var finished := _task_done
	var report := _task_report if finished else {}
	_task_mutex.unlock()

	if finished:
		_thread.wait_to_finish()
		_thread = null
		_job = null
		set_process(false)
		_on_import_finished(report)


func _on_choose_folder_pressed() -> void:
	_folder_dialog.popup_centered()


func _on_choose_image_pressed() -> void:
	_image_dialog.popup_centered()


func _on_source_selected(path: String) -> void:
	_source_path = path
	_path_label.text = path
	_summary_label.visible = false
	_errors_text.visible = false
	_refresh_source_status()


func _refresh_source_status() -> void:
	if _source_path.is_empty():
		_import_button.disabled = true
		_import_button.text = "Import"
		_status_label.visible = false
		_open_viewer_button.visible = false
		_already_imported = false
		return
	_already_imported = ImportJob.is_current(_source_path, _OUT_DIR)
	_import_button.disabled = false
	if _already_imported:
		_status_label.text = "Already imported"
		_status_label.visible = true
		_import_button.text = "Import again"
		_open_viewer_button.visible = true
	else:
		_status_label.visible = false
		_import_button.text = "Import"
		_open_viewer_button.visible = false


func _on_import_pressed() -> void:
	if _source_path.is_empty() or _thread != null:
		return
	var clean_first := _already_imported
	_choose_folder_button.disabled = true
	_choose_image_button.disabled = true
	_import_button.disabled = true
	_open_viewer_button.visible = false
	_status_label.visible = false
	_summary_label.visible = false
	_errors_text.visible = false
	_progress_box.visible = true
	_progress_bar.max_value = 1
	_progress_bar.value = 0
	_current_file_label.text = "Cleaning previous import..." if clean_first else "Starting..."
	_cancel_button.disabled = false
	_cancel_button.text = "Cancel"

	_job = ImportJob.new(_source_path, _OUT_DIR)
	_task_mutex.lock()
	_task_done = false
	_task_report = {}
	_task_mutex.unlock()

	_thread = Thread.new()
	_thread.start(_run_import_task.bind(_job, clean_first))
	set_process(true)


func _run_import_task(job: ImportJob, clean_first: bool) -> void:
	if clean_first:
		ImportJob.remove_dir_recursive(_OUT_DIR)
	var report := job.run()
	_task_mutex.lock()
	_task_report = report
	_task_done = true
	_task_mutex.unlock()


func _on_cancel_pressed() -> void:
	if _job != null:
		_job.cancel()
		_cancel_button.disabled = true
		_cancel_button.text = "Cancelling..."


func _on_import_finished(report: Dictionary) -> void:
	_progress_box.visible = false
	_choose_folder_button.disabled = false
	_choose_image_button.disabled = false

	var imported_total := 0
	var imported: Dictionary = report.get("imported", {})
	for k in imported:
		imported_total += int(imported[k])

	var skipped_total := 0
	var skipped: Dictionary = report.get("skipped", {})
	for k in skipped:
		var entry: Dictionary = skipped[k]
		skipped_total += int(entry.get("count", 0))

	var unsupported_count := (report.get("unsupported", []) as Array).size()
	var errors: Array = report.get("errors", [])
	var errors_count := errors.size()
	var seconds := float(report.get("seconds", 0.0))
	var prefix := "Import cancelled. " if bool(report.get("cancelled", false)) else "Import finished. "

	_summary_label.text = "%sImported: %d, Skipped: %d, Unsupported: %d, Errors: %d (%.2fs)" % [
		prefix, imported_total, skipped_total, unsupported_count, errors_count, seconds
	]
	_summary_label.visible = true

	if errors_count > 0:
		var lines: PackedStringArray = []
		var shown := mini(errors_count, _MAX_SHOWN_ERRORS)
		for i in shown:
			var err: Dictionary = errors[i]
			lines.append("%s: %s" % [String(err.get("path", "")), String(err.get("error", ""))])
		if errors_count > _MAX_SHOWN_ERRORS:
			lines.append("... and %d more (see report.json)" % (errors_count - _MAX_SHOWN_ERRORS))
		_errors_text.text = "\n".join(lines)
		_errors_text.visible = true
	else:
		_errors_text.visible = false

	_refresh_source_status()
	if errors_count == 0 and not bool(report.get("cancelled", false)):
		_open_viewer_button.visible = true
		_open_shell_if_current()


func _on_open_viewer_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/viewer/viewer.tscn")
