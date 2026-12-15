class_name DiscSource
extends RefCounted
## Random-access reader for the root files of a game disc: folder, .iso, raw .bin, .cue, or a .zip holding one.

const _SECTOR_SIZE := 2048
const _RAW_SECTOR_SIZE := 2352
const _PVD_SECTOR := 16
const _DIR_FLAG := 0x02
const _SYNC_BYTES := [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]

## ISO9660 volume label (trimmed), or "" for folders.
var label := ""

var _is_dir := false
var _is_raw := false
var _dir_path := ""
var _file: FileAccess
var _base := 0  # where the image starts in _file, and how long it is
var _len := 0
var _dir_files: Dictionary = {}  # lower_name -> FileAccess
var _entries: Dictionary = {}  # lower_name -> {name, size, lba} (lba unused in folder mode)
var _names: PackedStringArray = []


## Opens a disc folder, .iso (2048-byte sectors), raw .bin (2352-byte sectors), or .cue sheet.
static func open(path: String) -> DiscSource:
	if path.is_empty():
		push_error("DiscSource: empty path")
		return null
	if DirAccess.dir_exists_absolute(path):
		return _open_dir(path)
	if not FileAccess.file_exists(path):
		push_error("DiscSource: path not found: %s" % path)
		return null
	var ext := path.get_extension().to_lower()
	if ext == "cue":
		return _open_cue(path)
	if ext == "zip":
		return _open_zip(path)
	if ext == "iso":
		return _open_image(path, false)
	if ext == "bin":
		return _open_image(path, true)
	push_error("DiscSource: unsupported disc format '%s': %s" % [ext, path])
	return null


static func _open_dir(path: String) -> DiscSource:
	var dir := DirAccess.open(path)
	if dir == null:
		push_error("DiscSource: cannot open directory: %s" % path)
		return null
	var src := DiscSource.new()
	src._is_dir = true
	src._dir_path = path
	for fname in dir.get_files():
		var full := path.path_join(fname)
		var f := FileAccess.open(full, FileAccess.READ)
		if f == null:
			push_error("DiscSource: cannot open file: %s" % full)
			return null
		var key := fname.to_lower()
		src._entries[key] = {"name": fname, "size": f.get_length(), "lba": 0}
		src._names.append(fname)
	return src


static func _open_cue(path: String) -> DiscSource:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DiscSource: cannot open cue file: %s" % path)
		return null
	var bin_name := cue_target(f.get_as_text())
	if bin_name.is_empty():
		push_error("DiscSource: no usable FILE entry in cue sheet: %s" % path)
		return null
	return open(bin_name if bin_name.is_absolute_path() else path.get_base_dir().path_join(bin_name))


## The file name of the first FILE line of a cue sheet ("/" separators), or "" if there isn't a usable one.
static func cue_target(text: String) -> String:
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		var upper := line.to_upper()
		if not (upper.begins_with("FILE ") or upper.begins_with("FILE\t")):
			continue
		var rest := line.substr(4).strip_edges()
		var bin_name := ""
		if rest.begins_with("\""):
			var end_quote := rest.find("\"", 1)
			if end_quote < 0:
				return ""
			bin_name = rest.substr(1, end_quote - 1)
		else:
			bin_name = rest.get_slice(" ", 0)
		return bin_name.replace("\\", "/")
	return ""


## A zip holding a stored (uncompressed) disc image is read in place; ImportJob unpacks a deflated one first.
static func _open_zip(path: String) -> DiscSource:
	var z := ZipArchive.open(path)
	if z == null:
		return null
	if z.kind != "image" or z.image["method"] != 0:
		push_error("DiscSource: the zip holds no stored disc image (unpack it first): %s" % path)
		return null
	var start := z.data_offset(z.image)
	if start < 0:
		push_error("DiscSource: the zip is damaged: %s" % path)
		return null
	return _open_image(path, (z.image["name"] as String).get_extension().to_lower() == "bin", start, z.image["usize"])


## base/length: where the image sits in the file (a stored zip entry); the whole file by default.
static func _open_image(path: String, is_raw: bool, base := 0, length := -1) -> DiscSource:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("DiscSource: cannot open image: %s" % path)
		return null
	f.seek(base)
	if is_raw:
		var sync := f.get_buffer(12)
		if sync.size() < 12 or not _has_sync(sync):
			push_error("DiscSource: not a raw 2352-byte sector image: %s" % path)
			return null
	var src := DiscSource.new()
	src._is_raw = is_raw
	src._file = f
	src._base = base
	src._len = length if length >= 0 else f.get_length()
	if not src._parse_iso9660():
		return null
	return src


static func _has_sync(bytes: PackedByteArray) -> bool:
	for i in 12:
		if bytes[i] != _SYNC_BYTES[i]:
			return false
	return true


func _parse_iso9660() -> bool:
	var pvd := _read_logical(_PVD_SECTOR, 0, _SECTOR_SIZE)
	if pvd.size() != _SECTOR_SIZE:
		push_error("DiscSource: failed to read ISO9660 primary volume descriptor")
		return false
	if pvd[0] != 1 or pvd.slice(1, 6).get_string_from_ascii() != "CD001" or pvd[6] != 1:
		push_error("DiscSource: invalid ISO9660 primary volume descriptor")
		return false
	label = pvd.slice(40, 72).get_string_from_ascii().strip_edges()
	var root_rec_len := pvd[156]
	if root_rec_len < 34:
		push_error("DiscSource: invalid ISO9660 root directory record")
		return false
	var root_lba := pvd.decode_u32(156 + 2)
	var root_len := pvd.decode_u32(156 + 10)
	var dir_bytes := _read_logical(root_lba, 0, root_len)
	if dir_bytes.size() != root_len:
		push_error("DiscSource: failed to read ISO9660 root directory")
		return false
	var pos := 0
	while pos < dir_bytes.size():
		var rec_len := dir_bytes[pos]
		if rec_len == 0:
			pos = ((pos >> 11) + 1) << 11
			continue
		if rec_len < 33 or pos + rec_len > dir_bytes.size():
			push_error("DiscSource: malformed ISO9660 directory record at offset %d" % pos)
			return false
		var extent := dir_bytes.decode_u32(pos + 2)
		var data_len := dir_bytes.decode_u32(pos + 10)
		var flags := dir_bytes[pos + 25]
		var name_len := dir_bytes[pos + 32]
		if 33 + name_len > rec_len:
			push_error("DiscSource: ISO9660 name overflows directory record at offset %d" % pos)
			return false
		if (flags & _DIR_FLAG) == 0 and name_len > 0:
			var raw_name := dir_bytes.slice(pos + 33, pos + 33 + name_len).get_string_from_ascii()
			var clean_name := _clean_iso_name(raw_name)
			if not clean_name.is_empty():
				_entries[clean_name.to_lower()] = {"name": clean_name, "size": data_len, "lba": extent}
				_names.append(clean_name)
		pos += rec_len
	return true


static func _clean_iso_name(raw_name: String) -> String:
	var name := raw_name
	var semi := name.rfind(";")
	if semi >= 0:
		name = name.left(semi)
	if name.ends_with("."):
		name = name.left(name.length() - 1)
	return name


func _read_logical(lba: int, offset: int, length: int) -> PackedByteArray:
	if length == 0:
		return PackedByteArray()
	if not _is_raw:
		var byte_pos := lba * _SECTOR_SIZE + offset
		if byte_pos + length > _len:
			push_error("DiscSource: read past end of ISO image")
			return PackedByteArray()
		_file.seek(_base + byte_pos)
		var buf := _file.get_buffer(length)
		if buf.size() != length:
			push_error("DiscSource: short read from ISO image")
			return PackedByteArray()
		return buf
	var first_sec := lba + (offset >> 11)
	var in_sec := offset & (_SECTOR_SIZE - 1)
	var last_sec := lba + ((offset + length - 1) >> 11)
	var sec_count := last_sec - first_sec + 1
	var raw_pos := first_sec * _RAW_SECTOR_SIZE
	var raw_len := sec_count * _RAW_SECTOR_SIZE
	if raw_pos + raw_len > _len:
		push_error("DiscSource: read past end of raw BIN image")
		return PackedByteArray()
	_file.seek(_base + raw_pos)
	var raw := _file.get_buffer(raw_len)
	if raw.size() != raw_len:
		push_error("DiscSource: short read from raw BIN image")
		return PackedByteArray()
	var out := PackedByteArray()
	var remaining := length
	var skip := in_sec
	for i in sec_count:
		var base := i * _RAW_SECTOR_SIZE
		var mode := raw[base + 15]
		if mode != 1 and mode != 2:
			push_error("DiscSource: unsupported sector mode %d at sector %d" % [mode, first_sec + i])
			return PackedByteArray()
		var data_start := base + (16 if mode == 1 else 24)
		var take := mini(_SECTOR_SIZE - skip, remaining)
		out.append_array(raw.slice(data_start + skip, data_start + skip + take))
		remaining -= take
		skip = 0
	return out


## Returns true if a root-level file with this name exists (case-insensitive).
func has(name: String) -> bool:
	return _entries.has(name.to_lower())


## Returns the byte size of a root-level file, or -1 if missing.
func size(name: String) -> int:
	var key := name.to_lower()
	if not _entries.has(key):
		push_error("DiscSource: file not found: %s" % name)
		return -1
	return _entries[key]["size"]


## Reads length bytes starting at offset from a root-level file without loading the whole file.
func read(name: String, offset: int, length: int) -> PackedByteArray:
	var key := name.to_lower()
	if not _entries.has(key):
		push_error("DiscSource: file not found: %s" % name)
		return PackedByteArray()
	var entry: Dictionary = _entries[key]
	var file_size: int = entry["size"]
	if offset < 0 or length < 0 or offset + length > file_size:
		push_error("DiscSource: read out of bounds for %s (offset=%d, length=%d, size=%d)"
				% [name, offset, length, file_size])
		return PackedByteArray()
	if length == 0:
		return PackedByteArray()
	if _is_dir:
		var f: FileAccess = _dir_files.get(key)
		if f == null:
			var full := _dir_path.path_join(entry["name"])
			f = FileAccess.open(full, FileAccess.READ)
			if f == null:
				push_error("DiscSource: cannot open file: %s" % full)
				return PackedByteArray()
			_dir_files[key] = f
		f.seek(offset)
		var data := f.get_buffer(length)
		if data.size() != length:
			push_error("DiscSource: short read from %s" % name)
			return PackedByteArray()
		return data
	return _read_logical(entry["lba"], offset, length)


## Returns all root-level file names.
func list() -> PackedStringArray:
	return _names.duplicate()
