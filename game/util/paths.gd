# SPDX-License-Identifier: GPL-3.0-or-later
class_name Paths
extends RefCounted
## Turning the folder paths the game keeps (often user://) into the absolute ones DirAccess needs.


## `path` with user:// and res:// made absolute and any trailing slash dropped.
static func absolute(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
