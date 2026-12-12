class_name GameFiles
extends RefCounted
## Single entry point for reading game files from a disc image, disc folder, or installed copy.

## Disc volume label in cab mode ("" for folders and installed copies).
var label := ""

var _cab: CabReader
var _zip: ZipArchive  # an installed copy in a zip; _lookup then holds the zip entries
var _paths: PackedStringArray = []
var _lookup: Dictionary = {}  # normalized_path -> int (cab index) or String (disk path)


## Opens a disc image (.iso/.bin/.cue), a disc folder (holding data1.hdr), or an installed copy (holding Data/),
## or a .zip holding a disc image (stored; ImportJob unpacks a deflated one first) or an installed copy.
static func open(path: String) -> GameFiles:
	if path.is_empty():
		push_error("GameFiles: empty path")
		return null
	if DirAccess.dir_exists_absolute(path):
		var disc := DiscSource.open(path)
		if disc == null:
			return null
		if disc.has("data1.hdr"):
			return _open_cab(disc)
		if _has_data_dir(path):
			return _open_folder(path)
		push_error("GameFiles: directory contains neither data1.hdr nor a Data folder: %s" % path)
		return null
	if FileAccess.file_exists(path) and path.get_extension().to_lower() == "zip":
		return _open_zip(path)
	if FileAccess.file_exists(path):
		var disc := DiscSource.open(path)
		if disc == null:
			return null
		return _open_cab(disc)
	push_error("GameFiles: path not found: %s" % path)
	return null


static func _open_cab(disc: DiscSource) -> GameFiles:
	var cab := CabReader.open(disc)
	if cab == null:
		return null
	var gf := GameFiles.new()
	gf.label = disc.label
	gf._cab = cab
	for entry in cab.files():
		var rel: String = entry["path"]
		gf._paths.append(rel)
		gf._lookup[normalize_path(rel)] = entry["index"]
	return gf


static func _open_zip(path: String) -> GameFiles:
	var z := ZipArchive.open(path)
	if z == null:
		return null
	if z.kind == "image":
		var disc := DiscSource.open(path)
		return null if disc == null else _open_cab(disc)
	var gf := GameFiles.new()
	gf._zip = z
	var files := z.folder_files()
	for rel: String in files:
		gf._paths.append(rel)
		gf._lookup[normalize_path(rel)] = files[rel]
	return gf


static func _has_data_dir(path: String) -> bool:
	var dir := DirAccess.open(path)
	if dir == null:
		return false
	for sub in dir.get_directories():
		if sub.to_lower() == "data":
			return true
	return false


static func _open_folder(path: String) -> GameFiles:
	var gf := GameFiles.new()
	if not gf._scan_dir(path, ""):
		return null
	return gf


func _scan_dir(abs_dir: String, rel_prefix: String) -> bool:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		push_error("GameFiles: cannot open directory: %s" % abs_dir)
		return false
	for fname in dir.get_files():
		var rel := fname if rel_prefix.is_empty() else rel_prefix + "/" + fname
		_paths.append(rel)
		_lookup[normalize_path(rel)] = abs_dir.path_join(fname)
	for sub in dir.get_directories():
		var sub_rel := sub if rel_prefix.is_empty() else rel_prefix + "/" + sub
		if not _scan_dir(abs_dir.path_join(sub), sub_rel):
			return false
	return true


## Normalizes a game-relative path for case-insensitive, slash-agnostic lookup.
static func normalize_path(path: String) -> String:
	var p := path.replace("\\", "/")
	while p.contains("//"):
		p = p.replace("//", "/")
	while p.begins_with("./"):
		p = p.substr(2)
	while p.begins_with("/"):
		p = p.substr(1)
	return p.to_lower()


## Returns true if the game-relative path exists (case-insensitive, accepts backslashes).
func has(path: String) -> bool:
	return _lookup.has(normalize_path(path))


## Returns all game-relative paths available from this source.
func list() -> PackedStringArray:
	return _paths.duplicate()


## Reads and returns the full contents of a game-relative file (case-insensitive, accepts backslashes).
func read(path: String) -> PackedByteArray:
	var key := normalize_path(path)
	if not _lookup.has(key):
		push_error("GameFiles: file not found: %s" % path)
		return PackedByteArray()
	if _cab != null:
		return _cab.read(_lookup[key])
	if _zip != null:
		return _zip.read(_lookup[key])
	var full_path: String = _lookup[key]
	var f := FileAccess.open(full_path, FileAccess.READ)
	if f == null:
		push_error("GameFiles: cannot open file: %s" % full_path)
		return PackedByteArray()
	var length := f.get_length()
	if length == 0:
		return PackedByteArray()
	var data := f.get_buffer(length)
	if data.size() != length:
		push_error("GameFiles: short read from %s" % full_path)
		return PackedByteArray()
	return data
