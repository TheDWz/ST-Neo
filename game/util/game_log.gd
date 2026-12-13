extends Node
## The game's log: each session writes user://logs/latest.log. At start the previous latest.log becomes
## log-<its start time>.log, and only the newest KEEP of those stay. Godot's own godot.log is off (project.godot).

const DIR := "user://logs"
const KEEP := 5


class FileLog extends Logger:
	var _file: FileAccess
	var _mutex := Mutex.new()

	func _init(file: FileAccess) -> void:
		_file = file

	func _log_message(message: String, _error: bool) -> void:
		_write(message)

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
		_write("%s: %s\n   at: %s (%s:%d)\n" % [kind, rationale if not rationale.is_empty() else code, function, file, line])

	func _write(text: String) -> void:
		_mutex.lock()
		_file.store_string(text)
		_file.flush()  # so a crash keeps the last lines
		_mutex.unlock()


func _init() -> void:
	# The test runner and tools (-s scripts) don't log here.
	if OS.get_cmdline_args().has("-s") or OS.get_cmdline_args().has("--script"):
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	rotate(DIR, KEEP)
	var file := FileAccess.open(DIR.path_join("latest.log"), FileAccess.WRITE)
	if file == null:
		return
	file.store_string("ST-Neo log, session started %s\nGodot %s on %s\n" % [_stamp(Time.get_datetime_string_from_system()),
			Engine.get_version_info()["string"], OS.get_name()])
	file.flush()
	OS.add_logger(FileLog.new(file))


## Renames `dir`/latest.log to log-<start time>.log and deletes all but the newest `keep` of those.
static func rotate(dir: String, keep: int) -> void:
	var latest := dir.path_join("latest.log")
	if FileAccess.file_exists(latest):
		var f := FileAccess.open(latest, FileAccess.READ)
		var first := f.get_line() if f != null else ""
		f = null
		var stamp := first.get_slice("session started ", 1).strip_edges()
		if stamp.is_empty():
			var local := FileAccess.get_modified_time(latest) + int(Time.get_time_zone_from_system()["bias"]) * 60
			stamp = _stamp(Time.get_datetime_string_from_unix_time(local))
		var target := dir.path_join("log-%s.log" % stamp)
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		DirAccess.rename_absolute(latest, target)
	var old: Array = Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool:
		return n.begins_with("log-") and n.ends_with(".log"))
	old.sort()  # the stamps sort by time
	for i in maxi(old.size() - keep, 0):
		DirAccess.remove_absolute(dir.path_join(old[i]))


# File-name-safe: 2026-12-13T07:38:00 -> 2026-12-13_07-38-00.
static func _stamp(datetime: String) -> String:
	return datetime.replace("T", "_").replace(":", "-")
