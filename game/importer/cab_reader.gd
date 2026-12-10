class_name CabReader
extends RefCounted
## Reader for InstallShield v6 cabinets (data1.hdr + dataN.cab), ported from tools/isextract.py.

const _SIGNATURE := 0x28635349  # "ISc(" little-endian
const _DESCRIPTOR_SIZE := 0x57
const _FLAG_SPLIT := 1
const _FLAG_OBFUSCATED := 2
const _FLAG_COMPRESSED := 4
const _FLAG_INVALID := 8
const _LINK_PREV := 1

var _src: DiscSource
var _entries: Array[Dictionary] = []
var _files: Array[Dictionary] = []


## Opens the InstallShield v6 cabinet header (data1.hdr) from a DiscSource.
static func open(src: DiscSource) -> CabReader:
	if src == null or not src.has("data1.hdr"):
		push_error("CabReader: data1.hdr not found in disc source")
		return null
	var hdr_size := src.size("data1.hdr")
	if hdr_size < 20:
		push_error("CabReader: data1.hdr too small (%d bytes)" % hdr_size)
		return null
	var h := src.read("data1.hdr", 0, hdr_size)
	if h.size() != hdr_size:
		return null
	if h.decode_u32(0) != _SIGNATURE:
		push_error("CabReader: invalid signature in data1.hdr")
		return null
	var ver := h.decode_u32(4)
	var major := _major_version(ver)
	if major != 6:
		push_error("CabReader: unsupported InstallShield major version %d (0x%08X)" % [major, ver])
		return null
	var cdo := h.decode_u32(12)
	if cdo + 0x30 > h.size():
		push_error("CabReader: cab descriptor offset out of bounds")
		return null
	var ft_off := h.decode_u32(cdo + 0x0C)
	var dir_count := h.decode_u32(cdo + 0x1C)
	var file_count := h.decode_u32(cdo + 0x28)
	var ft_off2 := h.decode_u32(cdo + 0x2C)
	var ft := cdo + ft_off
	if ft + dir_count * 4 > h.size() or ft + ft_off2 + file_count * _DESCRIPTOR_SIZE > h.size():
		push_error("CabReader: file table out of bounds in data1.hdr")
		return null
	var dirs: PackedStringArray = []
	dirs.resize(dir_count)
	for i in dir_count:
		dirs[i] = _read_cstr(h, ft + h.decode_u32(ft + 4 * i))
	var reader := CabReader.new()
	reader._src = src
	for i in file_count:
		var d := _parse_descriptor(h, ft + ft_off2 + i * _DESCRIPTOR_SIZE)
		if (d["flags"] & _FLAG_INVALID) != 0 or d["name"] == 0 or d["offset"] == 0:
			continue
		var name_off: int = d["name"]
		var dir_idx: int = d["dir"]
		var hops := 0
		while (d["link_flags"] & _LINK_PREV) != 0:
			var prev_idx: int = d["link_prev"]
			if prev_idx >= file_count or hops >= file_count:
				push_error("CabReader: invalid link_prev %d at descriptor %d" % [prev_idx, i])
				return null
			d = _parse_descriptor(h, ft + ft_off2 + prev_idx * _DESCRIPTOR_SIZE)
			hops += 1
		if dir_idx >= dirs.size():
			push_error("CabReader: directory index %d out of range" % dir_idx)
			return null
		var dir_name := dirs[dir_idx].replace("\\", "/")
		var file_name := _read_cstr(h, ft + name_off)
		var rel_path := file_name if dir_name.is_empty() else dir_name.path_join(file_name)
		var idx := reader._entries.size()
		reader._entries.append({
			"path": rel_path,
			"flags": d["flags"],
			"size": d["size"],
			"csize": d["csize"],
			"offset": d["offset"],
			"md5": d["md5"],
			"volume": d["volume"],
		})
		reader._files.append({"path": rel_path, "size": d["size"], "index": idx})
	return reader


static func _major_version(ver: int) -> int:
	var top := ver >> 24
	if top == 1:
		return (ver >> 12) & 0xF
	if top == 2 or top == 4:
		@warning_ignore("integer_division")
		return (ver & 0xFFFF) / 100
	return 0


static func _parse_descriptor(h: PackedByteArray, p: int) -> Dictionary:
	return {
		"flags": h.decode_u16(p),
		"size": h.decode_u64(p + 2),
		"csize": h.decode_u64(p + 10),
		"offset": h.decode_u64(p + 18),
		"md5": h.slice(p + 26, p + 42),
		"name": h.decode_u32(p + 58),
		"dir": h.decode_u16(p + 62),
		"link_prev": h.decode_u32(p + 76),
		"link_flags": h[p + 84],
		"volume": h.decode_u16(p + 85),
	}


static func _read_cstr(buf: PackedByteArray, offset: int) -> String:
	if offset < 0 or offset >= buf.size():
		return ""
	var end := buf.find(0, offset)
	if end < 0:
		end = buf.size()
	return buf.slice(offset, end).get_string_from_ascii()


## Returns metadata for every real file entry: {path, size, index}.
func files() -> Array[Dictionary]:
	return _files.duplicate()


## Reads, inflates (if compressed), and MD5-verifies the file at index.
func read(index: int) -> PackedByteArray:
	if index < 0 or index >= _entries.size():
		push_error("CabReader: file index %d out of range (0..%d)" % [index, _entries.size() - 1])
		return PackedByteArray()
	var entry: Dictionary = _entries[index]
	var flags: int = entry["flags"]
	if (flags & _FLAG_SPLIT) != 0:
		push_error("CabReader: split files are not supported (%s)" % entry["path"])
		return PackedByteArray()
	if (flags & _FLAG_OBFUSCATED) != 0:
		push_error("CabReader: obfuscated files are not supported (%s)" % entry["path"])
		return PackedByteArray()
	var csize: int = entry["csize"]
	var vol_name := "data%d.cab" % entry["volume"]
	var raw := _src.read(vol_name, entry["offset"], csize)
	if raw.size() != csize:
		return PackedByteArray()
	var data: PackedByteArray
	if (flags & _FLAG_COMPRESSED) != 0:
		data = PackedByteArray()
		var pos := 0
		while pos < raw.size():
			if pos + 2 > raw.size():
				push_error("CabReader: truncated chunk header in %s" % entry["path"])
				return PackedByteArray()
			var chunk_len := raw.decode_u16(pos)
			pos += 2
			if pos + chunk_len > raw.size():
				push_error("CabReader: truncated chunk body in %s" % entry["path"])
				return PackedByteArray()
			data.append_array(RawInflate.inflate(raw.slice(pos, pos + chunk_len)))
			pos += chunk_len
	else:
		data = raw
	var expected_size: int = entry["size"]
	if data.size() != expected_size:
		push_error("CabReader: size mismatch for %s (expected %d, got %d)" % [entry["path"], expected_size, data.size()])
		return PackedByteArray()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	if not data.is_empty():
		ctx.update(data)
	if ctx.finish() != entry["md5"]:
		push_error("CabReader: MD5 mismatch for %s" % entry["path"])
		return PackedByteArray()
	return data
