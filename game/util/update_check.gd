# SPDX-License-Identifier: GPL-3.0-or-later
class_name UpdateCheck
extends HTTPRequest
## "Check for updates" on the ST-Neo settings page: asks GitHub for ST-Neo's latest release and compares its tag
## (v1.2.1) with this build's version. The request carries nothing about the player.

const API := "https://api.github.com/repos/TheDWz/ST-Neo/releases/latest"
const PAGE := "https://github.com/TheDWz/ST-Neo/releases/latest"


## Starts a check under `parent`; `done` gets verdict()'s [text, url] when it ends.
static func start(parent: Node, done: Callable) -> void:
	var req := UpdateCheck.new()
	req.timeout = 15.0
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		done.call(verdict(result, code, body, ModLoader.game_version())))
	if req.request(API, ["User-Agent: ST-Neo/" + ModLoader.game_version(), "Accept: application/vnd.github+json"]) != OK:
		req.queue_free()
		done.call(verdict(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), ModLoader.game_version()))


## What the check found: [the status text, the release page to open or ""].
static func verdict(result: int, code: int, body: PackedByteArray, current: String) -> Array:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return ["Couldn't reach GitHub. Check your connection.", ""]
	var json := JSON.new()
	var data: Variant = json.data if json.parse(body.get_string_from_utf8()) == OK else null
	if typeof(data) != TYPE_DICTIONARY or not data.get("tag_name") is String:
		return ["Couldn't read GitHub's answer.", ""]
	var latest := String(data["tag_name"]).trim_prefix("v")
	if not ModLoader.version_less(current, latest):
		return ["ST-Neo %s is the latest version." % current, ""]
	var url := String(data.get("html_url", PAGE))
	if not url.begins_with("https://github.com/"):  # only ever open GitHub
		url = PAGE
	return ["ST-Neo %s is out. Its download page is open in your browser." % latest, url]
