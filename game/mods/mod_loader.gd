class_name ModLoader
extends Node
## The mod loader (autoload `Mods`, listed first so it runs before the importer scene loads anything).
##
## A mod is a folder in user://mods with a mod.json; a .zip dropped there is unpacked into one at the next start. At
## start the enabled mods (settings [mods]) are put in load order, their content/ folders handed to ModContent, their
## themes/<id>.json files registered as modern UI themes (ModernTheme.register), and a mod with code has its code.pck or
## code.zip mounted and its res://mods/<id>/main.gd started. Changes apply at the next start: Godot cannot unmount a
## pack. Wiki: Mod-Format, Scripting-API.

const ROOT := "user://mods"
## Written before mods load and removed once the main menu shows: still there at the next start means that
## start crashed, and the game starts with every mod off (safe start).
const _LOADING_FLAG := "user://mods/.loading"
const _ID_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_-"
const CODE_FILES: Array[String] = ["code.pck", "code.zip"]

## Every mod found, in load order: {id, name, version, author, description, game, depends, load_after, dir, code,
## settings (ModSettings definitions), enabled, status, warnings}. status: "" (loaded or off), or why it did not
## load. warnings: the parts of a mod that were skipped (a bad setting or theme file), one line each.
var mods: Array[Dictionary] = []
## The mods that were on when the last start crashed (turned off this start), or empty.
var safe_start: PackedStringArray = []
## Code mods that were on but are now off, because their code is new or changed since the player agreed to run it.
var code_changed: PackedStringArray = []
## The running code mods' main.gd nodes, keyed by mod id.
var scripts := {}
## What the code mods get of the open school (null before one opens or with no code mods).
var game: ModGame = null

var _root := ROOT


func _init() -> void:
	name = "Mods"


func _enter_tree() -> void:
	# The test runner never loads the player's mods: tests start their own (start(root)).
	if not "res://tests/run.gd" in OS.get_cmdline_args():
		start()


## Finds, orders and loads the enabled mods from `root` (tests pass their own).
func start(root := ROOT) -> void:
	_root = root
	var abs_root := ProjectSettings.globalize_path(root)
	DirAccess.make_dir_recursive_absolute(abs_root)
	for file in DirAccess.get_files_at(abs_root):
		if file.get_extension().to_lower() == "zip":
			var err := install_zip(abs_root.path_join(file), abs_root)
			if err.is_empty():
				DirAccess.remove_absolute(abs_root.path_join(file))
			else:
				push_warning("Mods: %s: %s" % [file, err])
	var flag := abs_root.path_join(_LOADING_FLAG.get_file())
	if FileAccess.file_exists(flag):
		safe_start = FileAccess.get_file_as_string(flag).split("\n", false)
		DirAccess.remove_absolute(flag)
		UserSettings.set_mods_enabled(PackedStringArray())
		print("Mods: the last start did not reach the main menu; every mod is off (%s)" % ", ".join(safe_start))
	var found := scan(abs_root)
	code_changed = PackedStringArray()
	var enabled := UserSettings.mods_enabled()
	var agreed := _drop_unagreed(found, enabled)
	if agreed.size() != enabled.size():
		UserSettings.set_mods_enabled(agreed)
		print("Mods: code changed since it was turned on; off until turned on again (%s)" % ", ".join(code_changed))
	mods = arrange(found, UserSettings.mods_order(), agreed)
	var on := PackedStringArray()
	var dirs := PackedStringArray()
	for mod in mods:
		if mod.enabled and String(mod.status).is_empty():
			on.append(mod.id)
			dirs.append(mod.dir)
	ModContent.dirs = dirs
	ModernTheme.reset_mod_themes()
	for mod in mods:
		if mod.id in on:
			_register_themes(mod)
	if on.is_empty():
		return
	var f := FileAccess.open(flag, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(on))
		f.close()
	for mod in mods:
		if mod.id in on and mod.code:
			_start_code(mod)
	print("Mods: loaded ", ", ".join(on))


## The game reached the main menu: this start did not crash.
func started() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_root).path_join(_LOADING_FLAG.get_file()))


## The mod with this id, or {}.
func get_mod(id: String) -> Dictionary:
	for mod in mods:
		if mod.id == id:
			return mod
	return {}


## Stores the player's value `v` for setting `def` of mod `id` (ModSettings) and tells the mod's running code
## (`_setting_changed`), if any.
func set_setting(id: String, def: Dictionary, v: Variant) -> void:
	var now: Variant = ModSettings.set_value(id, def, v)
	var script: Variant = scripts.get(id)
	if script is StNeoMod:
		(script as StNeoMod)._setting_changed(String(def["key"]), now)


## Saves the load order and the enabled set (from `mods`' order and `enabled` flags); applies at the next start.
func save_choices() -> void:
	var choices := _choices()
	UserSettings.set_mods_order(choices[0])
	UserSettings.set_mods_enabled(choices[1])


## Finds the mods again (one was just installed), keeping the order and on/off choices made so far. Loads nothing:
## that only happens at start.
func rescan() -> void:
	var choices := _choices()
	var found := scan(folder())
	var agreed := _drop_unagreed(found, choices[1])
	mods = arrange(found, choices[0], agreed)
	if agreed.size() != choices[1].size():
		save_choices()


## The player agreed to run this code mod's code as it is now (id and code hash in settings [mods] trusted).
static func is_trusted(mod: Dictionary) -> bool:
	return trust_key(mod) in UserSettings.mods_trusted()


## Remembers that the player agreed to run this mod's current code, replacing what they agreed to for it before.
static func trust(mod: Dictionary) -> void:
	var keep := PackedStringArray()
	for key in UserSettings.mods_trusted():
		if key != mod.id and not key.begins_with(String(mod.id) + ":"):
			keep.append(key)
	keep.append(trust_key(mod))
	UserSettings.set_mods_trusted(keep)


static func trust_key(mod: Dictionary) -> String:
	return "%s:%s" % [mod.id, mod.code_hash]


# `enabled` without the code mods whose current code the player has not agreed to; those go in code_changed.
# Enabled ids with no mod in `found` stay, so a mod taken out for a while is still on when it comes back.
func _drop_unagreed(found: Array[Dictionary], enabled: PackedStringArray) -> PackedStringArray:
	var by_id := {}
	for mod in found:
		by_id[mod.id] = mod
	var keep := PackedStringArray()
	for id in enabled:
		var mod: Dictionary = by_id.get(id, {})
		if not mod.is_empty() and mod.code and not is_trusted(mod):
			if not id in code_changed:
				code_changed.append(id)
		else:
			keep.append(id)
	return keep


## Unpacks the mod .zip at `zip_path` into the mods folder and finds the mods again; "" or what was wrong.
func install(zip_path: String) -> String:
	var err := install_zip(zip_path, folder())
	if err.is_empty():
		rescan()
	return err


## The mods folder as an OS path.
func folder() -> String:
	return ProjectSettings.globalize_path(_root)


## [load order, enabled ids] from `mods`.
func _choices() -> Array[PackedStringArray]:
	var order := PackedStringArray()
	var enabled := PackedStringArray()
	for mod in mods:
		order.append(mod.id)
		if mod.enabled:
			enabled.append(mod.id)
	return [order, enabled]


## A school opened (a new level or before a save is put back): hands every code mod a fresh ModGame.
func level_loaded(view: Node) -> void:
	game = ModGame.new(view) if not scripts.is_empty() else null
	for m: StNeoMod in scripts.values():
		m._level_loaded(game)


## The school's day ended (game.session.clock.day is the day that ended).
func day_ended() -> void:
	for m: StNeoMod in scripts.values():
		m._day_ended(game)


## Every code mod's saved state by id, and every loaded mod's id and version, for a save.
func save_states() -> Dictionary:
	var states := {}
	for id: String in scripts:
		var d: Dictionary = (scripts[id] as StNeoMod)._save_state()
		if not d.is_empty():
			states[id] = d
	return states


## The loaded mods as [{id, version}] (a save's info.mods).
func loaded_list() -> Array:
	var out := []
	for mod in mods:
		if mod.enabled and String(mod.status).is_empty():
			out.append({"id": mod.id, "version": mod.version})
	return out


## Of a save's info.mods, the names (or ids) of the mods that are not loaded now.
func missing_from(saved: Array) -> PackedStringArray:
	var missing := PackedStringArray()
	var loaded := {}
	for m: Dictionary in loaded_list():
		loaded[m.id] = true
	for m: Variant in saved:
		if m is Dictionary and not loaded.has(String(m.get("id", ""))):
			missing.append(String(m.get("id", "")))
	return missing


## Gives each code mod its part of a loaded save (`states` from save_states()).
func load_states(states: Dictionary) -> void:
	for id: String in scripts:
		(scripts[id] as StNeoMod)._load_state(states.get(id, {}))


## Whether the game can restart itself to apply mod changes (not on Android, where the player reopens it).
static func can_restart() -> bool:
	return not OS.has_feature("android") and not OS.has_feature("web")


## Quits and starts the game again with the same arguments.
func restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


## Every mod folder in `abs_root` with a readable mod.json, sorted by id; a bad one has a status saying why.
# SHA-256 of the mod's code file, "" without one: a new or changed code file has to be agreed to again.
static func _code_hash(dir: String) -> String:
	for f in CODE_FILES:
		if FileAccess.file_exists(dir.path_join(f)):
			return FileAccess.get_sha256(dir.path_join(f))
	return ""


static func scan(abs_root: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var folders := Array(DirAccess.get_directories_at(abs_root))
	folders.sort()
	for folder: String in folders:
		var dir := abs_root.path_join(folder)
		var mod := read_manifest(dir)
		if mod.is_empty():
			continue
		if seen.has(mod.id):
			mod.status = "same id as the mod in %s" % seen[mod.id]
		seen[mod.id] = folder
		out.append(mod)
	return out


## The mod in `dir` from its mod.json, or {} without one. A bad manifest gives a mod with a status.
static func read_manifest(dir: String) -> Dictionary:
	var path := dir.path_join("mod.json")
	if not FileAccess.file_exists(path):
		return {}
	var mod := {"id": dir.get_file(), "name": dir.get_file(), "version": "", "author": "", "description": "",
			"game": "", "depends": PackedStringArray(), "load_after": PackedStringArray(), "dir": dir,
			"code": CODE_FILES.any(func(f: String) -> bool: return FileAccess.file_exists(dir.path_join(f))),
			"code_hash": _code_hash(dir),
			"settings": [], "enabled": false, "status": "", "warnings": PackedStringArray()}
	var json := JSON.new()  # parse() reports a bad file here, not as an engine error
	var parsed: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
	if not parsed is Dictionary:
		mod.status = "mod.json is not valid JSON"
		return mod
	var m := parsed as Dictionary
	for key in ["id", "name", "version", "author", "description", "game"]:
		if m.has(key):
			mod[key] = String(m[key]).strip_edges()
	for key in ["depends", "load_after"]:
		if m.get(key) is Array:
			mod[key] = PackedStringArray((m[key] as Array).map(func(v: Variant) -> String: return String(v)))
	var settings := ModSettings.parse(m.get("settings"))
	mod.settings = settings.defs
	mod.warnings = settings.warnings
	if not valid_id(mod.id):
		mod.status = "id must be lower-case letters, digits, - and _"
	elif not String(mod.game).is_empty() and version_less(game_version(), mod.game):
		mod.status = "needs ST-Neo %s or newer" % mod.game
	return mod


## Puts `found` in load order: the saved `order` first, new mods after it by id, then moved so each mod loads
## after its depends and load_after. Sets `enabled`, and a status on an enabled mod whose dependency is missing or
## off (it does not load).
static func arrange(found: Array[Dictionary], order: PackedStringArray,
		enabled: PackedStringArray) -> Array[Dictionary]:
	var by_id := {}
	for mod in found:
		by_id[mod.id] = mod
		mod.enabled = mod.id in enabled
	var listed: Array[Dictionary] = []
	for id in order:
		if by_id.has(id) and not by_id[id] in listed:
			listed.append(by_id[id])
	for mod in found:
		if not mod in listed:
			listed.append(mod)
	# Stable placement: each mod goes after everything it must follow (a cycle keeps the listed order).
	var out: Array[Dictionary] = []
	var placing := {}
	var place := func(mod: Dictionary, again: Callable) -> void:
		if mod in out or placing.has(mod.id):
			return
		placing[mod.id] = true
		for dep: String in Array(mod.depends) + Array(mod.load_after):
			if by_id.has(dep):
				again.call(by_id[dep], again)
		out.append(mod)
	for mod in listed:
		place.call(mod, place)
	for mod in out:
		if not (mod.enabled and String(mod.status).is_empty()):
			continue
		for dep: String in mod.depends:
			if not by_id.has(dep):
				mod.status = "needs the mod %s" % dep
			elif not by_id[dep].enabled or not String(by_id[dep].status).is_empty():
				mod.status = "needs the mod %s turned on" % dep
	return out


## Unpacks a mod .zip into `abs_root`/<its id>/, replacing an older copy. The zip holds mod.json at its top or in
## one folder. Returns "" or what was wrong; nothing is written outside that folder.
static func install_zip(zip_path: String, abs_root: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return "not a zip file"
	var files := zip.get_files()
	var prefix := ""
	if not "mod.json" in files:
		var found := Array(files).filter(func(f: String) -> bool: return f.count("/") == 1 and f.ends_with("/mod.json"))
		if found.size() != 1:
			zip.close()
			return "no mod.json in the zip"
		prefix = String(found[0]).get_base_dir() + "/"
	var manifest: Variant = JSON.parse_string(zip.read_file(prefix + "mod.json").get_string_from_utf8())
	var id := String((manifest as Dictionary).get("id", "")) if manifest is Dictionary else ""
	if not valid_id(id):
		zip.close()
		return "mod.json has no valid id"
	var target := abs_root.path_join(id)
	if DirAccess.dir_exists_absolute(target):
		_remove_tree(target)
	for file in files:
		if not file.begins_with(prefix) or file.ends_with("/"):
			continue
		var rel := file.substr(prefix.length())
		if rel.is_absolute_path() or ".." in rel.split("/") or "\\" in rel or ":" in rel:
			continue  # never outside the mod's folder
		var out := target.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null:
			zip.close()
			return "cannot write %s" % out
		f.store_buffer(zip.read_file(file))
		f.close()
	zip.close()
	return ""


static func valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64:
		return false
	for c in id:
		if not c in _ID_CHARS:
			return false
	return true


## This game's version (project.godot application/config/version).
static func game_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "1.0"))


## Whether dotted version a is older than b ("1.2" < "1.10").
static func version_less(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p < q
	return false


func _start_code(mod: Dictionary) -> void:
	for file: String in CODE_FILES:
		var pack := String(mod.dir).path_join(file)
		if FileAccess.file_exists(pack):
			if not ProjectSettings.load_resource_pack(pack, true):
				mod.status = "%s could not be mounted" % file
				return
			break
	var main := "res://mods/%s/main.gd" % mod.id
	var script: Variant = load(main) if ResourceLoader.exists(main) else null
	var node: Variant = \
			(script as GDScript).new() if script is GDScript and (script as GDScript).can_instantiate() else null
	if not node is StNeoMod:
		if node is Node:
			(node as Node).free()
		mod.status = "%s is missing or does not extend StNeoMod" % main
		push_warning("Mods: " + mod.status)
		return
	var m := node as StNeoMod
	m.name = mod.id
	m.mod_id = mod.id
	m.mod_dir = mod.dir
	add_child(m)
	scripts[mod.id] = m
	m._mod_loaded()


## Registers the mod's themes/<id>.json ({"name", "base", "tokens"}); a bad one is skipped and noted in its warnings.
static func _register_themes(mod: Dictionary) -> void:
	var dir := String(mod.dir).path_join("themes")
	if not DirAccess.dir_exists_absolute(dir):
		return
	var warnings: PackedStringArray = mod.warnings
	for file in DirAccess.get_files_at(dir):
		if file.get_extension().to_lower() != "json":
			continue
		var json := JSON.new()  # parse() reports a bad file here, not as an engine error
		var data: Variant = json.data if json.parse(FileAccess.get_file_as_string(dir.path_join(file))) == OK else null
		var err := "not a JSON object"
		if data is Dictionary:
			var d := data as Dictionary
			err = "\"tokens\" must be an object" if not d.get("tokens", {}) is Dictionary else ModernTheme.register(
					file.get_basename(), str(d.get("name", "")), d.get("tokens", {}), str(d.get("base", "glass")), mod.dir)
		if not err.is_empty():
			warnings.append("themes/%s: %s" % [file, err])
			push_warning("Mods: %s: themes/%s: %s" % [mod.id, file, err])
	mod.warnings = warnings


static func _remove_tree(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
