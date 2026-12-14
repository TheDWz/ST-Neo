class_name AudioCatalog
extends RefCounted
## Lists the imported WAV and OGG files and turns each one into an AudioStream.
## Music WAVs are MS-ADPCM, which Godot's WAV importer cannot read, so they are decoded with MsAdpcm.

const _RIFF := 0x46464952  # "RIFF"
const _WAVE := 0x45564157  # "WAVE"
const _FMT := 0x20746d66   # "fmt "
const _FORMAT_ADPCM := 2


## A looping copy of a WAV stream, so the stream cached for other sources stays unlooped. Null when
## `source` is not a WAV. The loop ends a frame short: the mixer also reads the frame after the one it
## plays, so a loop ending on the last frame reads past the data, which crashed Android (1.2.1).
static func looped(source: AudioStream) -> AudioStreamWAV:
	if not source is AudioStreamWAV:
		return null
	var wav := source.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = maxi(floori(wav.get_length() * float(wav.mix_rate)) - 1, 0)
	return wav


## Every .wav and .ogg under import_dir/sounds, recursively, sorted by path. Each entry has
## "path" (absolute), "group" (folder relative to sounds/), "name" (without extension) and
## "kind" ("music" under sounds/music, otherwise "sound").
static func scan(import_dir: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var root := import_dir.path_join("sounds")
	if DirAccess.dir_exists_absolute(root):
		_collect(root, root, entries)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["path"]) < String(b["path"]))
	return entries


static func _collect(root: String, dir_path: String, entries: Array[Dictionary]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file in dir.get_files():
		var lower := file.to_lower()
		if not (lower.ends_with(".wav") or lower.ends_with(".ogg")):
			continue
		var group := dir_path.trim_prefix(root).trim_prefix("/")
		entries.append({
			"path": dir_path.path_join(file),
			"group": group,
			"name": file.get_basename(),
			"kind": "music" if group == "music" or group.begins_with("music/") else "sound",
		})
	for sub in dir.get_directories():
		_collect(root, dir_path.path_join(sub), entries)


## The file to play for [param path] at a Detail level (UserSettings.audio_detail()): Medium and High take
## the stereo `<name>_hi` file beside it when the import has one. The game adds the suffix itself (docs/audio.md 1).
static func path_for_detail(path: String, detail: int) -> String:
	if detail < 1:
		return path
	var hi := path.get_base_dir().path_join(path.get_file().get_basename() + "_hi." + path.get_extension())
	return hi if FileAccess.file_exists(hi) else path


## Loads an entry from scan(). Returns null and prints an error when the file cannot be read
## or has an unsupported format.
static func load_stream(entry: Dictionary) -> AudioStream:
	var path := String(entry.get("path", ""))
	var lower := path.to_lower()
	if lower.ends_with(".ogg"):
		var ogg := AudioStreamOggVorbis.load_from_file(path)
		if ogg == null:
			push_error("AudioCatalog: cannot load %s" % path)
		return ogg
	if not lower.ends_with(".wav"):
		push_error("AudioCatalog: not an audio file: %s" % path)
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_error("AudioCatalog: cannot read %s" % path)
		return null
	# Detect ADPCM from the file itself, so a music WAV moved out of sounds/music still plays.
	if _wav_format_tag(bytes) == _FORMAT_ADPCM:
		var adpcm := MsAdpcm.decode(bytes)
		if adpcm == null:
			push_error("AudioCatalog: cannot decode %s" % path)
		return adpcm
	var wav := AudioStreamWAV.load_from_file(path)
	if wav == null:
		push_error("AudioCatalog: cannot load %s" % path)
	return wav


## Format tag of the first fmt chunk, or -1 when the bytes are not a usable RIFF WAVE file.
static func _wav_format_tag(wav: PackedByteArray) -> int:
	if wav.size() < 12 or wav.decode_u32(0) != _RIFF or wav.decode_u32(8) != _WAVE:
		return -1
	var pos := 12
	while pos + 8 <= wav.size():
		var id := wav.decode_u32(pos)
		var size := wav.decode_u32(pos + 4)
		if id == _FMT:
			if size < 2 or pos + 10 > wav.size():
				return -1
			return wav.decode_u16(pos + 8)
		if pos + 8 + size > wav.size():
			return -1
		pos += 8 + size + (size & 1)
	return -1
