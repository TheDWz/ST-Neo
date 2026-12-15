# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModSettings
extends RefCounted
## A mod's settings: declared in its mod.json "settings" list, shown by the config wheel in the Mods list
## (ModernModsList), stored in settings.cfg [mod_settings] under the mod's id, read by code mods (StNeoMod.setting)
## and storylines (the "setting" trigger). Wiki: Mod-Format.

const TYPES := ["toggle", "choice", "number", "text"]
const TEXT_MAX := 100
const _KEYS := ["key", "label", "type", "default", "help", "options", "min", "max", "step"]


## The good entries of a mod.json "settings" value, each with its default filled in, and a line per bad one:
## {"defs": Array[Dictionary], "warnings": PackedStringArray}.
static func parse(raw: Variant) -> Dictionary:
	var defs: Array[Dictionary] = []
	var warnings := PackedStringArray()
	if raw == null:
		return {"defs": defs, "warnings": warnings}
	if not raw is Array:
		warnings.append("settings: must be a list")
		return {"defs": defs, "warnings": warnings}
	var seen := {}
	for i in (raw as Array).size():
		var e: Variant = raw[i]
		var problem := _problem(e, seen)
		if not problem.is_empty():
			warnings.append("settings %d: %s" % [i + 1, problem])
			continue
		var def := (e as Dictionary).duplicate()
		def["help"] = String(def.get("help", ""))
		if def["type"] == "number":
			def["step"] = float(def.get("step", 1.0))
		def["default"] = coerce(def, def.get("default"))
		seen[def["key"]] = true
		defs.append(def)
	return {"defs": defs, "warnings": warnings}


## `v` as this setting can hold it: a bool, one of the options, a number in range on the step, trimmed text;
## anything else gives the default (or the first valid value when the default itself is wrong).
static func coerce(def: Dictionary, v: Variant) -> Variant:
	match String(def["type"]):
		"toggle":
			if v is bool:
				return v
			return bool(def.get("default")) if def.get("default") is bool else false
		"choice":
			var options: Array = def["options"]
			if v is String and v in options:
				return v
			return def["default"] if def.get("default") in options else options[0]
		"number":
			var low := float(def["min"])
			var step := float(def["step"])
			var high := low + floorf((float(def["max"]) - low) / step + 0.0001) * step  # the top value on the step
			var n := float(v) if v is int or v is float else (float(def["default"]) if def.get("default") is float
					or def.get("default") is int else low)
			n = clampf(snappedf(n - low, step) + low, low, high)
			return n
		"text":
			if v is String:
				return (v as String).strip_edges().left(TEXT_MAX)
			return String(def["default"]).left(TEXT_MAX) if def.get("default") is String else ""
	return null


## The setting's current value for mod `mod_id`: the stored one, coerced, else its default.
static func value(mod_id: String, def: Dictionary) -> Variant:
	var stored := UserSettings.mod_settings(mod_id)
	return coerce(def, stored[def["key"]]) if stored.has(def["key"]) else def["default"]


## Stores `v` for the setting `def` of mod `mod_id` and tells the mod's running code (`_setting_changed`), if any.
static func set_value(mod_id: String, def: Dictionary, v: Variant) -> void:
	var stored := UserSettings.mod_settings(mod_id)
	var now: Variant = coerce(def, v)
	stored[def["key"]] = now
	UserSettings.set_mod_settings(mod_id, stored)
	var loop := Engine.get_main_loop() as SceneTree
	var loader := loop.root.get_node_or_null("Mods") as ModLoader if loop != null else null
	var script: Variant = loader.scripts.get(mod_id) if loader != null else null
	if script is StNeoMod:
		(script as StNeoMod)._setting_changed(String(def["key"]), now)


## The definition named `key` in `defs`, or {}.
static func find(defs: Array, key: String) -> Dictionary:
	for def: Dictionary in defs:
		if def["key"] == key:
			return def
	return {}


static func _problem(e: Variant, seen: Dictionary) -> String:
	if not e is Dictionary:
		return "must be an object"
	var d := e as Dictionary
	for k: String in d:
		if not k in _KEYS:
			return "unknown key \"%s\"" % k
	if not d.get("key") is String or not ModLoader.valid_id(d["key"]):
		return "\"key\" must be lower-case letters, digits, - and _"
	if seen.has(d["key"]):
		return "a second setting with the key \"%s\"" % d["key"]
	if not d.get("label") is String or String(d["label"]).strip_edges().is_empty():
		return "\"%s\" needs a \"label\"" % d["key"]
	if not d.get("type") in TYPES:
		return "\"%s\": \"type\" must be %s" % [d["key"], ", ".join(TYPES)]
	if d.has("help") and not d["help"] is String:
		return "\"%s\": \"help\" must be text" % d["key"]
	match String(d["type"]):
		"choice":
			var options: Variant = d.get("options")
			if not options is Array or (options as Array).is_empty() \
					or not (options as Array).all(func(o: Variant) -> bool: return o is String):
				return "\"%s\" needs \"options\": a list of text" % d["key"]
		"number":
			for k in ["min", "max"]:
				if not (d.get(k) is float or d.get(k) is int):
					return "\"%s\" needs a number in \"%s\"" % [d["key"], k]
			if float(d["min"]) > float(d["max"]):
				return "\"%s\": \"min\" is more than \"max\"" % d["key"]
			if d.has("step") and not ((d["step"] is float or d["step"] is int) and float(d["step"]) > 0.0):
				return "\"%s\": \"step\" must be a number above 0" % d["key"]
	return ""
