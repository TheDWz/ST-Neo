class_name SgtExtract
## Extracts the complete RIFF WAVE files embedded in a DirectMusic .sgt segment.
## A segment is a RIFF tree (RIFF/LIST containers) in which some RIFF chunks have the form "WAVE";
## those chunks are whole .wav files, so each is returned as-is instead of being decoded further.

const _RIFF := 0x46464952  # "RIFF"
const _LIST := 0x5453494C  # "LIST"
const _WAVE := 0x45564157  # "WAVE"
const _INFO := 0x4F464E49  # "INFO"
const _INAM := 0x4D414E49  # "INAM"


## Returns one {"name": String, "wav": PackedByteArray} per embedded wave, in file order.
## "wav" holds the wave's RIFF chunk header and body, so it is a standalone .wav file.
## An empty array means the chunk tree was malformed (an error is printed) or held no waves.
static func extract(bytes: PackedByteArray) -> Array[Dictionary]:
	var waves: Array[Dictionary] = []
	if not _walk(bytes, 0, bytes.size(), waves):
		return []
	return waves


## Recurses through the chunks in bytes[start..end). Returns false if a chunk overruns its parent.
static func _walk(bytes: PackedByteArray, start: int, end: int, waves: Array[Dictionary]) -> bool:
	var pos := start
	while pos + 8 <= end:
		var id := bytes.decode_u32(pos)
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		var body_end := body + size
		if body_end > end:
			push_error("SgtExtract: chunk at %d (size %d) runs past its parent of %d bytes" % [pos, size, end])
			return false
		if id == _RIFF or id == _LIST:
			if size < 4:
				push_error("SgtExtract: container chunk at %d is too short for a form type" % pos)
				return false
			if id == _RIFF and bytes.decode_u32(body) == _WAVE:
				var name := _wave_name(bytes, body + 4, body_end)
				if name.is_empty():
					name = "wave_%d" % waves.size()
				waves.append({"name": name, "wav": bytes.slice(pos, body_end)})
			elif not _walk(bytes, body + 4, body_end, waves):
				return false
		pos = body_end + (size & 1)
	if pos != end:
		push_error("SgtExtract: %d stray byte(s) before offset %d" % [end - pos, end])
		return false
	return true


## Looks for a LIST "INFO" chunk inside a wave and returns its INAM text with trailing NULs removed.
static func _wave_name(bytes: PackedByteArray, start: int, end: int) -> String:
	var pos := start
	while pos + 8 <= end:
		var id := bytes.decode_u32(pos)
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		var body_end := body + size
		if body_end > end:
			return ""
		if id == _LIST and size >= 4 and bytes.decode_u32(body) == _INFO:
			var child := body + 4
			while child + 8 <= body_end:
				var child_id := bytes.decode_u32(child)
				var child_size := bytes.decode_u32(child + 4)
				var child_end := child + 8 + child_size
				if child_end > body_end:
					return ""
				if child_id == _INAM:
					var text_end := child_end
					while text_end > child + 8 and bytes[text_end - 1] == 0:
						text_end -= 1
					return bytes.slice(child + 8, text_end).get_string_from_ascii()
				child = child_end + (child_size & 1)
		pos = body_end + (size & 1)
	return ""
