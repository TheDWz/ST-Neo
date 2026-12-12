class_name RawInflate
## Inflates a raw deflate stream (no zlib/gzip wrapper), as stored in InstallShield cab chunks.
## Godot has no raw-inflate API, so we prepend a zlib header and never send the Adler-32 trailer:
## zlib emits all output before it would check the trailer.


## Returns the inflated bytes, or an empty array if the stream is broken or, when expected_size >= 0,
## the output isn't exactly that long.
static func inflate(raw: PackedByteArray, expected_size := -1) -> PackedByteArray:
	var gz := StreamPeerGZIP.new()
	if gz.start_decompression(true, 1 << 16) != OK:
		return PackedByteArray()
	var input := PackedByteArray([0x78, 0x9C]) + raw
	var out := PackedByteArray()
	var pos := 0
	while true:
		# Input is only accepted while the output buffer has room, so drain it between feeds.
		var put: Array = gz.put_partial_data(input.slice(pos))
		if put[0] != OK:
			return PackedByteArray()
		pos += put[1]
		var avail := gz.get_available_bytes()
		if avail > 0:
			out.append_array(gz.get_data(avail)[1])
		elif pos >= input.size() or put[1] == 0:
			break
	return out if expected_size < 0 or out.size() == expected_size else PackedByteArray()


## Inflates `size` bytes of raw deflate from src (at its current position) into dst, in chunks, so a disc
## image never sits in memory. on_progress(bytes_written) returns false to cancel.
## Returns the bytes written, -1 if the stream is broken, -2 if cancelled.
static func inflate_stream(src: FileAccess, size: int, dst: FileAccess, on_progress := Callable()) -> int:
	var gz := StreamPeerGZIP.new()
	if gz.start_decompression(true, 1 << 16) != OK:
		return -1
	var input := PackedByteArray([0x78, 0x9C])
	var pos := 0
	var left := size
	var written := 0
	while true:
		if pos >= input.size() and left > 0:
			input = src.get_buffer(mini(left, 1 << 20))
			left -= input.size()
			pos = 0
			if input.is_empty():
				return -1
		var put: Array = gz.put_partial_data(input.slice(pos))
		if put[0] != OK:
			return -1
		pos += put[1]
		var avail := gz.get_available_bytes()
		if avail > 0:
			dst.store_buffer(gz.get_data(avail)[1])
			written += avail
			if on_progress.is_valid() and not on_progress.call(written):
				return -2
		elif put[1] == 0 or (pos >= input.size() and left == 0):
			break
	return written
