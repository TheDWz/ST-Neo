# SPDX-License-Identifier: GPL-3.0-or-later
class_name UpdateCheck
extends HTTPRequest
## Updates from GitHub: asks the API for ST-Neo's latest release and compares its tag (v1.2.1) with this build's
## version; picks the release file for this platform and, when the player presses Update (ModernUpdateWindow),
## downloads it, checks its size and SHA-256 against GitHub's, and installs it: on Android by handing the APK to the
## system installer (OS.shell_open goes through the app's FileProvider; Android only accepts our release key's
## builds), on Windows and Linux by swapping the executable and restarting. The requests carry nothing about the
## player. docs/PLAYING.md "Check for updates".

const API := "https://api.github.com/repos/TheDWz/ST-Neo/releases/latest"
const PAGE := "https://github.com/TheDWz/ST-Neo/releases/latest"
const DIR := "user://updates"
const _GITHUB := "https://github.com/"

static var _cleaned := false
static var _exe := ""  # install(): the executable it replaced, for restart()
var _progress := Callable()  # download(): told the fraction done each frame
var _size := 0


## Starts a check under `parent`; `done` gets verdict()'s dictionary when it ends.
static func start(parent: Node, done: Callable) -> void:
	var req := UpdateCheck.new()
	req.timeout = 15.0
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		done.call(verdict(result, code, body, ModLoader.game_version())))
	if req.request(API, _headers()) != OK:
		req.queue_free()
		done.call(verdict(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), ModLoader.game_version()))


## What the check found: {"text": the status line, "newer": bool}, and for a newer release also "version", "tag",
## "url" (its page, always on GitHub) and "asset" (pick_asset(): this platform's file, or {} when there is none).
static func verdict(result: int, code: int, body: PackedByteArray, current: String, platform := OS.get_name(),
		arch := Engine.get_architecture_name()) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return {"text": "Couldn't reach GitHub. Check your connection.", "newer": false}
	var json := JSON.new()
	var data: Variant = json.data if json.parse(body.get_string_from_utf8()) == OK else null
	if typeof(data) != TYPE_DICTIONARY or not data.get("tag_name") is String:
		return {"text": "Couldn't read GitHub's answer.", "newer": false}
	var tag := String(data["tag_name"])
	var latest := tag.trim_prefix("v")
	if not ModLoader.version_less(current, latest):
		return {"text": "ST-Neo %s is the latest version." % current, "newer": false}
	var url := String(data.get("html_url", PAGE))
	if not url.begins_with(_GITHUB):  # only ever open GitHub
		url = PAGE
	return {"text": "ST-Neo %s is out." % latest, "newer": true, "version": latest, "tag": tag, "url": url,
			"asset": pick_asset(data.get("assets"), platform, arch)}


## The release file for this platform from the API's "assets": {name, url, size, sha256}, or {} when there is none
## (macOS: its .app can't be swapped in place) or it lacks a GitHub download link, a size or a SHA-256 digest.
static func pick_asset(assets: Variant, platform: String, arch: String) -> Dictionary:
	var names: Array = []
	match platform:
		"Android":
			names = ["ST-Neo-arm64.apk", "ST-Neo.apk"] if arch == "arm64" else ["ST-Neo.apk"]
		"Windows":
			names = ["ST-Neo.exe"]
		"Linux":
			names = ["ST-Neo.x86_64"] if arch == "x86_64" else []
	if not assets is Array:
		return {}
	for want: String in names:
		for a: Variant in assets:
			if not a is Dictionary or a.get("name") != want:
				continue
			var url := String(a.get("browser_download_url", ""))
			var digest := String(a.get("digest", "")) if a.get("digest") is String else ""
			var size := int(a.get("size", 0)) if a.get("size") is float or a.get("size") is int else 0
			if url.begins_with(_GITHUB) and size > 0 and digest.begins_with("sha256:") and digest.length() == 71:
				return {"name": want, "url": url, "size": size, "sha256": digest.trim_prefix("sha256:").to_lower()}
	return {}


## Whether this build can update itself: an exported build on Android, or on Windows or Linux from a folder it may
## write to (not one the system or a store manages).
static func can_self_update() -> bool:
	if not OS.has_feature("template"):
		return false
	if OS.has_feature("android"):
		return true
	if not (OS.has_feature("windows") or OS.has_feature("linuxbsd")):
		return false
	var probe := OS.get_executable_path() + ".new"
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


## Where `asset` is downloaded to: the app's updates folder on Android, beside the executable elsewhere.
static func target_path(asset: Dictionary) -> String:
	if OS.has_feature("android"):
		return ProjectSettings.globalize_path(DIR).path_join(String(asset["name"]))
	return OS.get_executable_path() + ".new"


## Downloads `asset` to target_path() under `parent`. `progress` gets the fraction done; `done` gets "" and the path,
## or what went wrong (the file is then gone). Free the returned request to cancel.
static func download(parent: Node, asset: Dictionary, progress: Callable, done: Callable) -> UpdateCheck:
	var path := target_path(asset)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var req := UpdateCheck.new()
	req.download_file = path
	req.use_threads = true
	req._progress = progress
	req._size = int(asset["size"])
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		req.queue_free()
		var problem := "Download failed. Check your connection and try again." \
				if result != HTTPRequest.RESULT_SUCCESS or code != 200 \
				else verify_file(path, int(asset["size"]), String(asset["sha256"]))
		if not problem.is_empty():
			DirAccess.remove_absolute(path)
		done.call(problem, path))
	if req.request(String(asset["url"]), PackedStringArray(["User-Agent: ST-Neo/" + ModLoader.game_version()])) != OK:
		req.queue_free()
		done.call("Download failed. Check your connection and try again.", path)
	return req


## "" when the file at `path` is `size` bytes with this SHA-256 (hex), else what is wrong with it.
static func verify_file(path: String, size: int, sha256: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != size:
		return "The download was incomplete. Try again."
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(1 << 20))
	if ctx.finish().hex_encode() != sha256.to_lower():
		return "The download didn't match the release. Try again."
	return ""


## Installs a verified download: Android opens the system installer (the player confirms there); Windows and Linux
## swap the executable (then restart()). Returns "" or what went wrong.
static func install(path: String) -> String:
	if OS.has_feature("android"):
		return "" if OS.shell_open(path) == OK else "Android couldn't open the installer."
	_exe = OS.get_executable_path()  # before the swap: afterwards Linux reports the replaced file
	return "" if swap(path, _exe) == OK else "Couldn't replace ST-Neo's program file."


## Starts the swapped-in executable with this run's arguments and quits this one.
static func restart(tree: SceneTree) -> void:
	OS.create_process(_exe, OS.get_cmdline_args())
	tree.quit()


## Puts the new executable `new_path` in place of `exe`. A running Windows .exe can be renamed but not replaced, so it
## moves aside to <exe>.old first (removed at the next start); Linux renames over it.
static func swap(new_path: String, exe: String) -> Error:
	var old := exe + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	var err := DirAccess.rename_absolute(exe, old)
	if err != OK:
		return err
	err = DirAccess.rename_absolute(new_path, exe)
	if err != OK:
		DirAccess.rename_absolute(old, exe)  # put the working one back
		return err
	FileAccess.set_unix_permissions(exe, 493)  # rwxr-xr-x (0755)
	if not OS.has_feature("windows"):
		DirAccess.remove_absolute(old)
	return OK


## Once a launch, at the first main menu: removes downloaded APKs (installed or not) and a swapped-out or
## half-downloaded executable. Not again later, while Android's installer may still be reading the APK.
static func cleanup() -> void:
	if _cleaned:
		return
	_cleaned = true
	var dir := ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	if OS.has_feature("template") and not OS.has_feature("android"):
		for leftover in [OS.get_executable_path() + ".old", OS.get_executable_path() + ".new"]:
			if FileAccess.file_exists(leftover):
				DirAccess.remove_absolute(leftover)


static func _headers() -> PackedStringArray:
	return PackedStringArray(["User-Agent: ST-Neo/" + ModLoader.game_version(), "Accept: application/vnd.github+json"])


func _process(_delta: float) -> void:
	if _progress.is_valid() and _size > 0:
		_progress.call(clampf(float(get_downloaded_bytes()) / _size, 0.0, 1.0))
