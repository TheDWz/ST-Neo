class_name ImporterScreen
extends Control
## First-run importer UI: lets the player choose a disc, disc image, or install folder
## and runs ImportJob on a background thread. It is the main scene: with a
## current import it forwards straight to the shell menu.

const _OUT_DIR := "user://import"
const _SHELL_SCENE := "res://scenes/shell/shell.tscn"
const _MAX_SHOWN_ERRORS := 20
const _SCENE := "res://scenes/importer/importer.tscn"
const _ANDROID_PICK_DIR := "/storage/emulated/0/Download"
const _ALL_FILES_ACCESS := "android.permission.MANAGE_EXTERNAL_STORAGE"
const _MIN_BUTTON_MM := 9.0

## Set by reimport() so the importer stays open instead of forwarding to the shell.
static var _stay_open := false

## The OS calls behind the Android storage gate; tests replace them.
var is_android := OS.get_name() == "Android"
var storage_granted: Callable = func() -> bool: return OS.get_granted_permissions().has(_ALL_FILES_ACCESS)
var request_storage: Callable = func() -> void: OS.request_permissions()  # opens Android's All files access screen
var _source_path := ""
var _waiting_dialog: FileDialog  # the dialog to open when the player is back from the settings screen
var _already_imported := false
var _job: ImportJob
var _thread: Thread  # the import runs on its own thread, not WorkerThreadPool (ImportJob._run_workers)
var _task_mutex := Mutex.new()
var _task_done := false
var _task_report: Dictionary = {}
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


func _ready() -> void:
	UserSettings.apply(get_window())  # the first scene, so the player's settings hold from the start
	set_process(false)
	_scale_for_phone()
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


## Text and buttons that a phone's screen can read: the window's content scale follows the density (Android's
## 160 dpi = 1), and every button is at least 9 mm high. Undone on leaving, so the shell is untouched.
static func phone_scale(dpi: int) -> float:
	return clampf(dpi / 160.0, 1.0, 4.0)


static func min_button_height(dpi: int, factor: float) -> float:
	return _MIN_BUTTON_MM / 25.4 * dpi / factor


func _scale_for_phone() -> void:
	if not is_android:
		return
	var dpi := DisplayServer.screen_get_dpi()
	var factor := phone_scale(dpi)
	get_window().content_scale_factor = factor
	for b in [_choose_folder_button, _choose_image_button, _import_button, _open_viewer_button, _cancel_button]:
		(b as Button).custom_minimum_size.y = min_button_height(dpi, factor)


func _exit_tree() -> void:
	if is_android:
		get_window().content_scale_factor = 1.0
	DisplayServer.screen_set_keep_on(false)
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
	_open_dialog(_folder_dialog)


func _on_choose_image_pressed() -> void:
	_open_dialog(_image_dialog)


## Android hides the shared folders' files from an app without All files access: ask for it first and open the
## dialog when the player is back (granted or not, so a wrong answer from the OS never locks the importer).
func _open_dialog(dialog: FileDialog) -> void:
	if is_android and not storage_granted.call():
		_waiting_dialog = dialog
		_status_label.text = \
				"ST-Neo needs All files access to read the disc image you copied to this device: allow it on the next screen."
		_status_label.visible = true
		request_storage.call()
		return
	_show_dialog(dialog)


func _show_dialog(dialog: FileDialog) -> void:
	if is_android:
		dialog.current_dir = _ANDROID_PICK_DIR
		dialog.popup_centered_ratio(0.9)
	else:
		dialog.popup_centered()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN) and _waiting_dialog != null:
		var dialog := _waiting_dialog
		_waiting_dialog = null
		_refresh_source_status()  # hides the permission sentence
		_show_dialog(dialog)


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
	DisplayServer.screen_set_keep_on(true)  # a phone that sleeps mid-import stops it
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
	DisplayServer.screen_set_keep_on(false)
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
