# SPDX-License-Identifier: GPL-3.0-or-later
class_name SaveGame
extends RefCounted
## ST-Neo's own save file: one gzip-compressed JSON file per save, `<dir>/<name>.stsave`:
## {"format": 1, "info": {name, saved_at, level, day, money, students}, "state": {...}}.
## `state` is built by the world view from each holder's to_dict(); this class only owns the file.
## A save converted from the original's .sts holds {"sts": <StsReader.read() result>} as its state instead.

const FORMAT := 1
const EXTENSION := ".stsave"
## First four bytes of every file FileAccess.open_compressed writes.
const _MAGIC := 0x46504347
const _FLOAT_KEY := "$float"

## Where saves live. Tests point it at a scratch directory.
static var dir := "user://saves"


## The file a save called `save_name` lives in, in `folder` or `dir` ("" for a name with nothing usable in it).
static func path_of(save_name: String, folder := "") -> String:
	var stem := save_name.strip_edges().validate_filename()
	return "" if stem.is_empty() else (dir if folder.is_empty() else folder).path_join(stem + EXTENSION)


## `base` if no save has that name, else "base 2", "base 3", ... the first that is free (a pad has no keyboard, so
## its default name must not overwrite a save).
static func free_name(base: String, folder := "") -> String:
	var candidate := base
	var n := 2
	while FileAccess.file_exists(path_of(candidate, folder)):
		candidate = "%s %d" % [base, n]
		n += 1
	return candidate


## Writes `state` as the save `save_name` (replacing one of that name). `level` is the level's unique name;
## `day`, `money` and `students` fill the info the Save and Load screens show. `folder` replaces `dir`.
static func save(save_name: String, level: String, day: int, money: int, students: int, state: Dictionary,
		folder := "", mods: Array = []) -> Error:
	var path := path_of(save_name, folder)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var made := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if made != OK:
		return made
	var info := {"name": save_name.strip_edges(), "saved_at": int(Time.get_unix_time_from_system()),
			"level": level, "day": day, "money": money, "students": students}
	if not mods.is_empty():
		info["mods"] = mods  # [{id, version}]: the mods the school was played with (loading warns if one is gone)
	# Written beside the target and renamed over it, so a failed write never destroys an older save.
	var temp := path + ".tmp"
	var file := FileAccess.open_compressed(temp, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_text({"format": FORMAT, "info": info, "state": state}))
	var failed := file.get_error()
	file.close()
	if failed != OK:
		DirAccess.remove_absolute(temp)
		return failed
	return DirAccess.rename_absolute(temp, path)


## The whole save {format, info, state}, or {} if there is no such save or the file isn't one of ours.
static func load_save(save_name: String) -> Dictionary:
	return _read(path_of(save_name))


## The save in file `path` (anywhere, e.g. a challenge's school in the import), or {} as load_save().
static func load_file(path: String) -> Dictionary:
	return _read(path)


## The info of every save, sorted by name (case-insensitive): {name, saved_at, level, day, money, students}.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(dir):  # nothing saved yet
		return out
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(EXTENSION):
			var save := _read(dir.path_join(file))
			if not save.is_empty():
				out.append(save["info"])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).naturalnocasecmp_to(String(b["name"])) < 0)
	return out


## The file's text form. Godot's JSON reader is off in the last digit for about one float in ten, and a reloaded
## school would drift from the saved one, so every float travels as its exact bits.
static func to_text(data: Variant) -> String:
	return JSON.stringify(_encode(data))


static func from_text(text: String) -> Variant:
	return _decode(JSON.parse_string(text))


static func _encode(v: Variant) -> Variant:
	if v is float:
		var bits := PackedByteArray()
		bits.resize(8)
		bits.encode_double(0, v)
		return {_FLOAT_KEY: bits.hex_encode()}
	if v is Dictionary:
		var out := {}
		for key: Variant in v:
			out[key] = _encode(v[key])
		return out
	if v is Array:
		return (v as Array).map(_encode)
	return v


static func _decode(v: Variant) -> Variant:
	if v is Dictionary:
		var d: Dictionary = v
		if d.size() == 1 and d.has(_FLOAT_KEY):
			return String(d[_FLOAT_KEY]).hex_decode().decode_double(0)
		var out := {}
		for key: Variant in d:
			out[key] = _decode(d[key])
		return out
	if v is Array:
		return (v as Array).map(_decode)
	return v


## "Thu Dec 10 21:18:56 2026", the form the original's Save and Load screens show, in local time.
static func format_time(unix: int) -> String:
	var t := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%s %s %d %02d:%02d:%02d %d" % [
		["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][t["weekday"]],
		["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][int(t["month"]) - 1],
		t["day"], t["hour"], t["minute"], t["second"], t["year"]]


## The info box text under `heading` ("Saved Game Info:" or "Load Game Info:").
static func info_text(heading: String, info: Dictionary) -> String:
	return "%s\n%s\nDay %d\n%s\nStudents: %d" % [heading, format_time(int(info["saved_at"])), int(info["day"]),
			Ledger.format_money(int(info["money"])), int(info["students"])]


## A random generator's seed and state as strings: both are 64-bit and JSON numbers hold only 53 bits.
static func rng_to_dict(rng: RandomNumberGenerator) -> Dictionary:
	return {"seed": str(rng.seed), "state": str(rng.state)}


static func rng_from_dict(rng: RandomNumberGenerator, d: Dictionary) -> void:
	rng.seed = int(d["seed"])
	rng.state = int(d["state"])


static func _read(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	# A stray file here would make the compressed reader log an error, so check Godot's magic ("GCPF") first.
	var raw := FileAccess.open(path, FileAccess.READ)
	if raw == null or raw.get_length() < 4 or raw.get_32() != _MAGIC:
		return {}
	raw.close()
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if file == null:
		return {}
	var parsed: Variant = from_text(file.get_as_text())
	if not parsed is Dictionary:
		return {}
	var save: Dictionary = parsed
	if int(save.get("format", 0)) != FORMAT or not save.get("info") is Dictionary \
			or not save.get("state") is Dictionary:
		return {}
	return save
