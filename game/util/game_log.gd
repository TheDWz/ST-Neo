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
	file.store_string("ST-Neo log, session started %s\nST-Neo %s, Godot %s on %s %s (%s)\n" % [
			_stamp(Time.get_datetime_string_from_system()), ProjectSettings.get_setting("application/config/version", "?"),
			Engine.get_version_info()["string"], OS.get_name(), OS.get_version(), OS.get_model_name()])
	file.flush()
	OS.add_logger(FileLog.new(file))
	if OS.has_feature("android"):
		_android_exits(file)


## TEMPORARY (owner's Android crash, 2026-12-14): delete this, _EXIT_REASONS and its call before any public release
## (docs/HANDOVER.md, "Before any public release").
## Android records why the app's last processes ended (a crash in the engine, out of memory, ...), which the app's own
## log can't: writes the last few into this log, and a native crash's report (tombstone, protobuf) or an ANR's traces
## next to it as exit-<time>.trace, for Export logs. Through JavaClassWrapper and the AndroidRuntime singleton.
func _android_exits(file: FileAccess) -> void:
	if not Engine.has_singleton("AndroidRuntime"):
		print("Android exit reasons: no AndroidRuntime")
		return
	var context: Variant = Engine.get_singleton("AndroidRuntime").call("getActivity")  # a Context
	var manager: Variant = context.call("getSystemService", "activity") if context != null else null
	var exits: Variant = manager.call("getHistoricalProcessExitReasons", context.call("getPackageName"), 0, 5) \
			if manager != null else null
	if exits == null:
		print("Android exit reasons: not available")
		return
	var keep := PackedStringArray()
	# toArray, not get(i): in a release build JavaClassWrapper's List.get(int) returns null.
	var infos: Variant = exits.call("toArray")
	for info: Variant in infos if infos is Array else []:
		var reason: int = info.call("getReason")
		var when := Time.get_datetime_string_from_unix_time(int(info.call("getTimestamp")) / 1000
				+ int(Time.get_time_zone_from_system()["bias"]) * 60)
		print("Android: an earlier run ended %s: %s (%s), memory %d MB" % [_stamp(when),
				_EXIT_REASONS.get(reason, str(reason)), info.call("getDescription"), int(info.call("getRss")) / 1024])
		if reason in [5, 6]:  # REASON_CRASH_NATIVE, REASON_ANR: Android keeps a report
			var name := "exit-%s.trace" % _stamp(when)
			keep.append(name)
			if not FileAccess.file_exists(DIR.path_join(name)):
				var stream: Variant = info.call("getTraceInputStream")
				if stream != null:
					var out := FileAccess.open(DIR.path_join(name), FileAccess.WRITE)
					var bytes: Variant = stream.call("readAllBytes")
					if bytes is PackedByteArray:
						out.store_buffer(bytes)
					else:  # byte by byte, in case JavaClassWrapper doesn't convert the byte[]
						var b: int = stream.call("read")
						while b >= 0:
							out.store_8(b)
							b = stream.call("read")
					stream.call("close")
	for old in DirAccess.get_files_at(DIR):
		if old.begins_with("exit-") and not old in keep:
			DirAccess.remove_absolute(DIR.path_join(old))
	file.flush()


const _EXIT_REASONS := {0: "unknown", 1: "exit itself", 2: "signaled", 3: "low memory", 4: "crash (Java)",
		5: "crash (native)", 6: "not responding", 7: "init failure", 8: "permission change", 9: "excessive resources",
		10: "user requested", 11: "user stopped", 12: "dependency died", 13: "other", 14: "freezer",
		15: "package state change", 16: "package updated"}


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


## Zips every log in `log_dir` into `out_dir` (the Downloads folder unless given) as ST-Neo-logs-<now>.zip, so a
## player can attach them to a bug report (on Android the logs are in the app's private storage). Its path, or "".
static func export_logs(out_dir := "", log_dir := DIR) -> String:
	return zip_files(log_dir, out_dir, "ST-Neo-logs", "")  # the logs and Android's exit reports


## Zips the files ending in `suffix` under `src` (subfolders too, by their path under it) into `out_dir` (the
## Downloads folder unless given) as <prefix>-<now>.zip. Its path, or "".
## With `exact`, `suffix` is the one file name to take.
static func zip_files(src: String, out_dir: String, prefix: String, suffix: String, exact := false) -> String:
	if out_dir.is_empty():
		out_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if out_dir.is_empty():
		out_dir = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := out_dir.path_join("%s-%s.zip" % [prefix, _stamp(Time.get_datetime_string_from_system())])
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	_zip_dir(zip, src, "", suffix, exact)
	zip.close()
	return path


static func _zip_dir(zip: ZIPPacker, dir: String, under: String, suffix: String, exact: bool) -> void:
	var names := Array(DirAccess.get_files_at(dir))
	names.sort()
	for name: String in names:
		if name == suffix if exact else name.ends_with(suffix):
			zip.start_file(under.path_join(name))
			zip.write_file(FileAccess.get_file_as_bytes(dir.path_join(name)))
			zip.close_file()
	for sub in DirAccess.get_directories_at(dir):
		if not exact:
			_zip_dir(zip, dir.path_join(sub), under.path_join(sub), suffix, exact)


## Exports for a button, "logs" or "saves", into Downloads: [saved, what to tell the player]. `save_name` exports
## only that save, else every save. On Android without All files access the Downloads folder may refuse the file:
## then it asks for access and says to press again.
static func export_for_player(what := "logs", save_name := "") -> Array:
	var path := ""
	if what == "logs":
		path = export_logs()
	elif save_name.is_empty():
		path = zip_files(SaveGame.dir, "", "ST-Neo-saves", SaveGame.EXTENSION)
	else:
		path = zip_files(SaveGame.dir, "", "ST-Neo-save-" + save_name.validate_filename(),
				SaveGame.path_of(save_name).get_file(), true)
		what = "save"
	if not path.is_empty():
		print("Exported %s to %s" % [what, path])
		return [true, "%s saved in Downloads: %s" % [what.capitalize(), path.get_file()]]
	if OS.has_feature("android") and not OS.get_granted_permissions().has("android.permission.MANAGE_EXTERNAL_STORAGE"):
		OS.request_permissions()  # opens Android's All files access screen
		return [false, "Allow file access, then press Export %s again." % what]
	return [false, "Couldn't save the %s in Downloads." % what]


# File-name-safe: 2026-12-13T07:38:00 -> 2026-12-13_07-38-00.
static func _stamp(datetime: String) -> String:
	return datetime.replace("T", "_").replace(":", "-")
