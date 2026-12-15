# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Mod settings (ModSettings): mod.json "settings" checked, values coerced and stored, and a running code mod told.
## The Mods list's config wheel is in test_mods_settings; the story trigger in test_mod_stories.

const _GOOD := [
	{"key": "loud", "label": "Loud", "type": "toggle", "default": true},
	{"key": "tone", "label": "Tone", "type": "choice", "options": ["Plain", "Cheerful"], "default": "Cheerful"},
	{"key": "every", "label": "Every", "type": "number", "min": 1, "max": 28, "step": 7, "default": 8},
	{"key": "motto", "label": "Motto", "type": "text", "default": "  Learn  "},
]


class Probe extends StNeoMod:
	var heard := []

	func _setting_changed(key: String, value: Variant) -> void:
		heard.append([key, value])


func test_parse_keeps_good_entries_and_names_bad_ones() -> void:
	var parsed := ModSettings.parse(_GOOD + [
		"x",
		{"key": "Bad Key", "label": "L", "type": "toggle"},
		{"key": "loud", "label": "Again", "type": "toggle"},
		{"key": "nolabel", "type": "toggle"},
		{"key": "kind", "label": "K", "type": "slider"},
		{"key": "pick", "label": "P", "type": "choice", "options": []},
		{"key": "range", "label": "R", "type": "number", "min": 5, "max": 1},
		{"key": "extra", "label": "E", "type": "text", "colour": "red"},
	])
	check_eq(parsed.defs.size(), 4, "the four good settings are kept")
	check_eq(parsed.warnings, PackedStringArray([
		"settings 5: must be an object",
		"settings 6: \"key\" must be lower-case letters, digits, - and _",
		"settings 7: a second setting with the key \"loud\"",
		"settings 8: \"nolabel\" needs a \"label\"",
		"settings 9: \"kind\": \"type\" must be toggle, choice, number, text",
		"settings 10: \"pick\" needs \"options\": a list of text",
		"settings 11: \"range\": \"min\" is more than \"max\"",
		"settings 12: unknown key \"colour\"",
	]), "each bad one is named")
	check_eq(ModSettings.parse(null).defs.size(), 0, "no settings is fine")
	check_eq(ModSettings.parse({"a": 1}).warnings, PackedStringArray(["settings: must be a list"]), "not a list")
	var defs: Array = parsed.defs
	check_eq(defs[2]["default"], 8.0, "a default is put on the step from min (1, 8, 15...)")
	check_eq(defs[3]["default"], "Learn", "text defaults are trimmed")


func test_values_are_coerced_to_the_setting() -> void:
	var defs: Array = ModSettings.parse(_GOOD).defs
	check_eq(ModSettings.coerce(defs[0], "yes"), true, "a toggle keeps its default for a non-bool")
	check_eq(ModSettings.coerce(defs[1], "Loud"), "Cheerful", "a choice not in the options gives the default")
	check_eq(ModSettings.coerce(defs[2], 100), 22.0, "a number is clamped and kept on the step")
	check_eq(ModSettings.coerce(defs[2], 10), 8.0, "and snapped to the nearest step")
	check_eq(ModSettings.coerce(defs[3], "x".repeat(150)).length(), ModSettings.TEXT_MAX, "text is cut to its limit")
	var odd: Array = ModSettings.parse([{"key": "c", "label": "C", "type": "choice", "options": ["A", "B"],
			"default": "Z"}]).defs
	check_eq(odd[0]["default"], "A", "a bad default falls back to the first option")


func test_values_are_stored_and_a_running_mod_is_told() -> void:
	var saved := UserSettings.path
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("mod_settings.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var defs: Array = ModSettings.parse(_GOOD).defs
	check_eq(ModSettings.value("probe", defs[1]), "Cheerful", "unset: the default")
	var loader := ModLoader.new()
	loader.mods = [{"id": "probe", "settings": defs}]
	var probe := Probe.new()
	probe.mod_id = "probe"
	loader.add_child(probe)
	Mods.scripts["probe"] = probe
	ModSettings.set_value("probe", defs[1], "Plain")
	ModSettings.set_value("probe", defs[2], 30)
	check_eq(UserSettings.mod_settings("probe"), {"tone": "Plain", "every": 22.0}, "stored, coerced")
	check_eq(ModSettings.value("probe", defs[1]), "Plain", "and read back")
	check_eq(probe.heard, [["tone", "Plain"], ["every", 22.0]], "the running mod hears each change")
	check_eq(probe.setting("tone"), "Plain", "setting() gives the value")
	check_eq(probe.setting("loud"), true, "or the default")
	check_eq(probe.setting("nope"), null, "null for a key the mod doesn't declare")
	Mods.scripts.erase("probe")
	loader.free()
	UserSettings.path = saved


func test_the_example_mods_settings() -> void:
	var examples := ProjectSettings.globalize_path("res://../mods/examples").simplify_path()
	for id: String in {"example-code": 2, "example-content": 1}:
		var mod := ModLoader.read_manifest(examples.path_join(id))
		check_eq(mod.warnings, PackedStringArray(), id + "'s settings are all good")
		check_eq((mod.settings as Array).size(), {"example-code": 2, "example-content": 1}[id], id + " has its settings")
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(examples.path_join("example-code/code/mods/example-code/main.gd"))
	check_eq(script.reload(), OK, "the example code mod compiles against the API")
