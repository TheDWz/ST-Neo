class_name ZipArchive
extends RefCounted
## Reads a .zip holding School Tycoon: either an installed copy (its Data/ tree, possibly inside one top
## folder) or a disc image (.iso, .bin + .cue, or a lone raw .bin). Entries are read from the central
## directory; stored entries can be read in place, deflated ones are inflated.
## shortcut: no zip64 (an entry or archive over 4 GiB, or over 65535 entries), no encryption; a CD image fits.

## Why the last open() failed, in words for the player ("" if it didn't).
static var last_error := ""

## "folder" (installed copy), "image" (disc image), set by open().
var kind := ""
## kind "folder": the entry-name prefix before "Data/" ("" or "Top/").
var prefix := ""
## kind "image": the entry holding the disc image (the .cue's .bin, else the .iso or .bin).
var image: Dictionary = {}
## Every file entry: {name (with "/"), method, csize, usize, off (of its local header)}.
var entries: Array[Dictionary] = []

var _file: FileAccess


## Opens the zip and works out what it holds. Returns null (and sets last_error) if it can't be used.
static func open(path: String) -> ZipArchive:
	last_error = ""
	var z := ZipArchive.new()
	z._file = FileAccess.open(path, FileAccess.READ)
	if z._file == null:
		return _fail("Cannot open the zip: %s" % path)
	if not z._read_directory() or not z._classify():
		return null
	return z


static func _fail(message: String) -> ZipArchive:
	last_error = message
	push_error("ZipArchive: " + message)
	return null


func _read_directory() -> bool:
	var length := _file.get_length()
	var tail_len := mini(length, 22 + 0xFFFF)
	_file.seek(length - tail_len)
	var tail := _file.get_buffer(tail_len)
	var eocd := -1
	for i in range(tail.size() - 22, -1, -1):
		if tail.decode_u32(i) == 0x06054b50:
			eocd = i
			break
	if eocd < 0:
		_fail("This is not a usable zip (damaged, or not a zip at all).")
		return false
	var count := tail.decode_u16(eocd + 10)
	var cd_size := tail.decode_u32(eocd + 12)
	var cd_off := tail.decode_u32(eocd + 16)
	if count == 0xFFFF or cd_size == 0xFFFFFFFF or cd_off == 0xFFFFFFFF:
		_fail("This zip is too large (zip64 isn't supported); a game disc or install fits in a normal zip.")
		return false
	if cd_off + cd_size > length:
		_fail("The zip is damaged (its directory runs past the end of the file).")
		return false
	_file.seek(cd_off)
	var cd := _file.get_buffer(cd_size)
	var pos := 0
	for i in count:
		if pos + 46 > cd.size() or cd.decode_u32(pos) != 0x02014b50:
			_fail("The zip is damaged (bad directory entry).")
			return false
		var flags := cd.decode_u16(pos + 8)
		var name_len := cd.decode_u16(pos + 28)
		var skip := name_len + cd.decode_u16(pos + 30) + cd.decode_u16(pos + 32)
		if pos + 46 + skip > cd.size():
			_fail("The zip is damaged (bad directory entry).")
			return false
		var e := {
			"name": cd.slice(pos + 46, pos + 46 + name_len).get_string_from_utf8().replace("\\", "/"),
			"method": cd.decode_u16(pos + 10),
			"csize": cd.decode_u32(pos + 20),
			"usize": cd.decode_u32(pos + 24),
			"off": cd.decode_u32(pos + 42),
		}
		pos += 46 + skip
		if (e["name"] as String).ends_with("/"):
			continue
		if flags & 1:
			_fail("This zip is encrypted; unzip it with its password first.")
			return false
		if e["csize"] == 0xFFFFFFFF or e["usize"] == 0xFFFFFFFF or e["off"] == 0xFFFFFFFF:
			_fail("This zip holds a file over 4 GiB (zip64 isn't supported).")
			return false
		entries.append(e)
	return true


func _classify() -> bool:
	for e in entries:
		var parts := (e["name"] as String).split("/")
		if parts[0] == "__MACOSX":
			continue
		for depth in mini(2, parts.size() - 1):
			if parts[depth].to_lower() == "data":
				kind = "folder"
				prefix = "/".join(parts.slice(0, depth)) + "/" if depth > 0 else ""
				return true
	var by_ext := {}
	for e in entries:
		var ext := (e["name"] as String).get_extension().to_lower()
		if not by_ext.has(ext):
			by_ext[ext] = e
	if by_ext.has("cue"):
		var text := read(by_ext["cue"]).get_string_from_utf8()
		var target := DiscSource.cue_target(text)
		for e in entries:
			if not target.is_empty() and (e["name"] as String).get_file().to_lower() == target.get_file().to_lower():
				image = e
		if image.is_empty():
			_fail("The .cue in the zip names \"%s\", which isn't in the zip." % target)
			return false
	elif by_ext.has("iso"):
		image = by_ext["iso"]
	elif by_ext.has("bin"):
		image = by_ext["bin"]
	else:
		_fail(("There is no School Tycoon game in this zip: it needs a disc image (.iso, or .bin with .cue) or the "
				+ "installed Data folder."))
		return false
	kind = "image"
	return true


## The entries of an installed-copy zip as {path relative to the install folder ("Data/..."): entry}.
func folder_files() -> Dictionary:
	var out := {}
	for e in entries:
		var rel: String = (e["name"] as String).substr(prefix.length())
		if (e["name"] as String).begins_with(prefix) and rel.to_lower().begins_with("data/"):
			out[rel] = e
	return out


## Where the entry's bytes start in the zip file (after its local header), or -1 if the zip is damaged.
func data_offset(e: Dictionary) -> int:
	_file.seek(e["off"])
	var h := _file.get_buffer(30)
	if h.size() < 30 or h.decode_u32(0) != 0x04034b50:
		return -1
	var start: int = e["off"] + 30 + h.decode_u16(26) + h.decode_u16(28)
	return start if start + int(e["csize"]) <= _file.get_length() else -1


## The entry's contents, or an empty array (with an error pushed) if it can't be read.
func read(e: Dictionary) -> PackedByteArray:
	var start := data_offset(e)
	if start < 0 or (e["method"] != 0 and e["method"] != 8):
		push_error("ZipArchive: cannot read %s (damaged or unsupported compression)" % e["name"])
		return PackedByteArray()
	_file.seek(start)
	var raw := _file.get_buffer(e["csize"])
	var out := raw if e["method"] == 0 else RawInflate.inflate(raw, e["usize"])
	if out.size() != int(e["usize"]) or raw.size() != int(e["csize"]):
		push_error("ZipArchive: %s is damaged" % e["name"])
		return PackedByteArray()
	return out


## Unpacks one entry to dest_path. on_progress(bytes_written) returns false to cancel.
## Returns "" on success (or cancel; the caller knows), else what went wrong, for the player.
func extract(e: Dictionary, dest_path: String, on_progress: Callable) -> String:
	var start := data_offset(e)
	var out := FileAccess.open(dest_path, FileAccess.WRITE)
	if out == null:
		return "Cannot write %s" % dest_path
	if start < 0 or e["method"] != 8:
		return "The zip is damaged (cannot read %s)." % e["name"]
	_file.seek(start)
	var written := RawInflate.inflate_stream(_file, e["csize"], out, on_progress)
	out.close()
	if written == -2:
		return ""
	return "" if written == int(e["usize"]) else "The zip is damaged (%s doesn't unpack)." % e["name"]
