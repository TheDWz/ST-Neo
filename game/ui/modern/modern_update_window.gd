# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernUpdateWindow
extends ModernPopupWindow
## The update prompt (UpdateCheck): offers a newer release with Later, Skip this version and Update. Update downloads
## it here, with progress and Cancel, then installs it: Android's installer opens (the player confirms there), and on
## Windows and Linux the game restarts into it. Where the game can't update itself (macOS, a folder it can't write)
## Update opens the release page instead. The host frees the window on `closed`.

var _found: Dictionary
var _req: UpdateCheck  # the download, while it runs
var _path := ""  # the verified download
var _self_update: bool
var _exe := OS.get_executable_path()  # read before the swap: afterwards Linux reports the replaced file


## `found` is UpdateCheck.verdict()'s answer for a newer release; `self_update` whether this build can install it
## (UpdateCheck.can_self_update(), given by tests).
func _init(found: Dictionary, self_update := UpdateCheck.can_self_update()) -> void:
	super._init("ST-Neo", "Update available")
	name = "UpdateWindow"
	_found = found
	_self_update = self_update and not (found.get("asset", {}) as Dictionary).is_empty()
	action_requested.connect(_on_action)
	_offer()


## The text the window shows now (tests).
func message() -> String:
	var label := body.get_child(0) as Label if body.get_child_count() > 0 else null
	return label.text if label != null else ""


func _offer() -> void:
	var text := "ST-Neo %s is out." % _found["version"]
	if _self_update:
		text += " The download is %d MB." % ceili(float(_found["asset"]["size"]) / 1048576.0)
	set_content(text, [{"id": "skip", "label": "Skip this version"}, {"id": "later", "label": "Later"},
			{"id": "update", "label": "Update" if _self_update else "Download page", "primary": true}])


func _on_action(id: String) -> void:
	match id:
		"later", "close":
			closed.emit()
		"skip":
			UserSettings.set_update_skipped(String(_found["tag"]))
			closed.emit()
		"update":
			if _self_update:
				_download()
			else:
				OS.shell_open(String(_found["url"]))
				closed.emit()
		"cancel":
			if _req != null:
				_req.cancel_request()
				_req.queue_free()
				DirAccess.remove_absolute(UpdateCheck.target_path(_found["asset"]))
			closed.emit()
		"install":
			_install()
		"restart":
			OS.create_process(_exe, OS.get_cmdline_args())
			get_tree().quit()


func _download() -> void:
	set_content("Downloading… 0%", [{"id": "cancel", "label": "Cancel"}])
	_req = UpdateCheck.download(self, _found["asset"], func(done: float) -> void:
		(body.get_child(0) as Label).text = "Downloading… %d%%" % floori(done * 100.0), _downloaded)


func _downloaded(problem: String, path: String) -> void:
	_req = null
	if not problem.is_empty():
		set_content(problem, [{"id": "close", "label": "Close"}])
		return
	_path = path
	_install()


func _install() -> void:
	var problem := UpdateCheck.install(_path)
	if not problem.is_empty():
		set_content(problem, [{"id": "close", "label": "Close"}])
	elif OS.has_feature("android"):
		set_content("Android will ask you to install it. If it asks to allow ST-Neo to install apps, allow it, then "
				+ "come back here.", [{"id": "close", "label": "Close"}, {"id": "install", "label": "Install",
				"primary": true}])
	else:
		set_content("Ready. ST-Neo will restart to finish.", [{"id": "restart", "label": "Restart now",
				"primary": true}])
