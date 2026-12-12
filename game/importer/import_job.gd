class_name ImportJob
extends RefCounted
## Imports School Tycoon assets from a disc image, disc folder, or installed copy into user://import/.
## Runs synchronously in run(), on worker threads of its own for parallel conversion.

const IMPORTER_VERSION := 17
## The original shows terrain textures at no more than 256 px: gameplay videos of Farmland show its
## 1024 px field texture without the 2 px crop rows, matching a 256 px downscale and not a 512 one.
# shortcut: capped for terrain only (the only evidence); extend to buildings/people if videos show it.
const TERRAIN_TEXTURE_MAX := 256

const _COPY_EXTS := {"wav": true, "tga": true, "jpg": true, "ogg": true}
const _KV_EXTS := {"ini": true, "psys": true, "sndt": true}
const _SKIP_REASONS := {
	"spt": "DirectMusic script (M8)",
	"aud": "DirectMusic audiopath (M8)",
	"nvo": "NVIDIA shader fragments",
	"dat": "terrain paths (M5)",
	"dll": "Windows DLL",
}

var total := 0
var done := 0
var current := ""

var _source: String
var _out_dir: String
var _resolved_source: String
var _resolved_out_dir: String
var _temp_dir := ""  # where a deflated disc image from a zip was unpacked, until the run ends

var _mutex := Mutex.new()
var _music_jobs: Array[Dictionary] = []  # {"wav", "path"}: QOA copies to write after pass 1, under _mutex
var _dir_mutex := Mutex.new()
var _ui_bin_mutex := Mutex.new()
var _cancelled := false

var _created_dirs: Dictionary = {}
var _worker_gfs: Array[GameFiles] = []
var _pass_files: Array[Dictionary] = []
var _mesh_batch: Array[Dictionary] = []
var _mesh_prep: Array[Dictionary] = []
var _worker_count := 1

var _imported: Dictionary = {}
var _skipped: Dictionary = {}
var _unsupported: Array[Dictionary] = []
var _errors: Array[Dictionary] = []


func _init(source: String, out_dir: String = "user://import") -> void:
	_source = source
	_out_dir = out_dir
	_resolved_source = _resolve_path(source)
	_resolved_out_dir = _resolve_path(out_dir)


## Requests cancellation. Worker threads stop before starting their next file.
func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


## Returns a thread-safe snapshot of current progress: {done, total, current}.
func get_progress() -> Dictionary:
	_mutex.lock()
	var snap := {"done": done, "total": total, "current": current}
	_mutex.unlock()
	return snap


## Returns true when out_dir/manifest.json exists, has the current importer_version, and lists
## the exact same Data/ paths and byte sizes as source.
static func is_current(source: String, out_dir: String = "user://import") -> bool:
	var manifest := _current_manifest(out_dir)
	if manifest.is_empty():
		return false
	var resolved_src := _resolve_path(source)
	var info := _inspect_source(resolved_src)
	if info.is_empty():
		return false
	var src_files: Dictionary = info["files"]
	var mf_dict: Dictionary = manifest["files"]
	if mf_dict.size() != src_files.size():
		return false
	for key: String in src_files:
		if not mf_dict.has(key):
			return false
		var val: Variant = mf_dict[key]
		if typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT:
			return false
		if int(val) != int(src_files[key]):
			return false
	return true


## Checks for a completed import from this importer version without requiring the disc again.
static func has_current_import(out_dir: String = "user://import") -> bool:
	return not _current_manifest(out_dir).is_empty()


static func _current_manifest(out_dir: String) -> Dictionary:
	var path := _resolve_path(out_dir).path_join("manifest.json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {}
	var manifest: Dictionary = parsed
	if int(manifest.get("importer_version", 0)) != IMPORTER_VERSION or not manifest.get("files") is Dictionary:
		return {}
	return manifest


## Recursively removes a directory and all its contents if it exists.
static func remove_dir_recursive(path: String) -> void:
	var resolved := _resolve_path(path)
	if not DirAccess.dir_exists_absolute(resolved):
		return
	var dir := DirAccess.open(resolved)
	if dir == null:
		return
	for fname in dir.get_files():
		dir.remove(fname)
	for sub in dir.get_directories():
		remove_dir_recursive(resolved.path_join(sub))
	DirAccess.remove_absolute(resolved)


## Runs the full import synchronously (on worker threads of its own) and returns the report.
## Returns the stored report immediately if is_current() is already true.
func run() -> Dictionary:
	var report := _run()
	if not _temp_dir.is_empty():
		remove_dir_recursive(_temp_dir)  # the unpacked disc image, whether the import finished, failed or was cancelled
	return report


func _run() -> Dictionary:
	if is_current(_source, _out_dir):
		var cached := _load_report(_resolved_out_dir.path_join("report.json"))
		if not cached.is_empty():
			return cached

	var started := Time.get_datetime_string_from_system(true) + "Z"
	var t0 := Time.get_ticks_usec()

	_mutex.lock()
	done = 0
	total = 0
	current = ""
	_imported = {}
	_skipped = {}
	_unsupported = []
	_errors = []
	_music_jobs = []
	_mutex.unlock()
	_created_dirs = {}
	ZipArchive.last_error = ""

	var unpack_error := _unpack_zip_image()
	if unpack_error.is_empty() and _is_cancelled():
		return _build_report("", started, t0, true)
	var info := {} if not unpack_error.is_empty() else _inspect_source(_resolved_source)
	if info.is_empty():
		var report := _build_report("", started, t0, false)
		var message := unpack_error if not unpack_error.is_empty() else ZipArchive.last_error
		(report["errors"] as Array).append({"path": _source, "error": message if not message.is_empty() else "Failed to open source"})
		return report

	var label: String = info["label"]
	var manifest_files: Dictionary = info["files"]
	var raw_paths: PackedStringArray = info["raw_paths"]

	var pass1: Array[Dictionary] = []
	var pass2: Array[Dictionary] = []
	var saves: Array[Dictionary] = []

	for orig_path in raw_paths:
		var norm := GameFiles.normalize_path(orig_path)
		if not norm.begins_with("data/"):
			continue
		var rel := norm.substr(5)
		var ext := rel.get_extension()
		var item := {"path": orig_path, "rel": rel, "ext": ext}

		if _COPY_EXTS.has(ext) or _KV_EXTS.has(ext) or ext == "tex" or ext == "mob" \
				or ext == "eng" or ext == "sgt":
			pass1.append(item)
		elif ext == "mesh":
			pass2.append(item)
		elif ext == "sts":
			saves.append(item)
		elif ext == "cdf" and rel.begins_with("fonts/"):
			pass1.append(item)
		elif ext == "bin":
			if rel.begins_with("ui/") or rel == "main.bin":
				pass1.append(item)
			elif rel.begins_with("catcore/"):
				_record_skipped("bin", "compiled D3D shaders")
			else:
				_record_skipped("bin", "unknown type")
		elif _SKIP_REASONS.has(ext):
			_record_skipped(ext, _SKIP_REASONS[ext])
		else:
			var skip_ext := ext if not ext.is_empty() else "(none)"
			_record_skipped(skip_ext, "unknown type")

	pass1.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["rel"]) < String(b["rel"]))
	pass2.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["rel"]) < String(b["rel"]))

	_mutex.lock()
	total = pass1.size() + pass2.size() + saves.size()
	_mutex.unlock()

	_ensure_dir(_resolved_out_dir)
	# The files below are about to change: an older manifest must not vouch for a half import if the app is
	# killed or paused for good before the new manifest is written at the end.
	DirAccess.remove_absolute(_resolved_out_dir.path_join("manifest.json"))

	_worker_count = clampi(OS.get_processor_count() - 1, 1, 8)
	_worker_gfs = []
	_worker_gfs.resize(_worker_count)

	if not pass1.is_empty() and not _is_cancelled():
		_pass_files = pass1
		_run_workers(_worker_run)

	if not _is_cancelled():
		if UiLayout.emit_all(_resolved_out_dir) < 0:
			_record_error("ui", "UiLayout.emit_all failed")

	# Music conversion is the slowest CPU work (~1.5 s a minute of music); it runs beside the mesh pass, on
	# threads of its own for the reason _run_workers gives.
	var music_threads: Array[Thread] = []
	for i in mini(_worker_count, _music_jobs.size()):
		var t := Thread.new()
		t.start(_music_worker.bind(i, mini(_worker_count, _music_jobs.size())))
		music_threads.append(t)

	if not pass2.is_empty() and not _is_cancelled():
		_run_mesh_pass(pass2)

	if not saves.is_empty() and not _is_cancelled():
		_convert_saves(saves)
	for t in music_threads:
		t.wait_to_finish()
	_music_jobs = []

	_pass_files = []
	_mesh_batch = []
	_mesh_prep = []
	_worker_gfs.clear()

	var was_cancelled := _is_cancelled()
	var report := _build_report(label, started, t0, was_cancelled)

	var report_path := _resolved_out_dir.path_join("report.json")
	_write_text(report_path, JSON.stringify(report, "\t"))

	if (report["errors"] as Array).is_empty() and not was_cancelled:
		var manifest := {
			"importer_version": IMPORTER_VERSION,
			"source_label": label,
			"files": manifest_files,
		}
		var manifest_path := _resolved_out_dir.path_join("manifest.json")
		_write_text(manifest_path, JSON.stringify(manifest, "\t", true))

	return report


## A zip holding a deflated disc image can't be read in place: unpack the image once to a temporary file
## (the workers each open _resolved_source) and import from that. Returns what went wrong, or "".
func _unpack_zip_image() -> String:
	if _resolved_source.get_extension().to_lower() != "zip" or not FileAccess.file_exists(_resolved_source):
		return ""
	var z := ZipArchive.open(_resolved_source)
	if z == null:
		return ZipArchive.last_error
	if z.kind != "image" or z.image["method"] == 0:
		return ""
	var size: int = z.image["usize"]
	_temp_dir = _resolve_path("user://import_tmp")
	remove_dir_recursive(_temp_dir)  # left over from a crash
	if _ensure_dir(_temp_dir) != OK:
		return "Cannot make room to unpack the disc image from the zip."
	var free := DirAccess.open(_temp_dir).get_space_left()
	if free < size + (64 << 20):
		return "Not enough free space to unpack the disc image from the zip: it needs %d MB and %d MB are free." % [
				(size + (64 << 20)) >> 20, free >> 20]
	_mutex.lock()
	current = "Unpacking the disc image from the zip..."
	total = size
	_mutex.unlock()
	var dest := _temp_dir.path_join("image." + (z.image["name"] as String).get_extension())
	var error := z.extract(z.image, dest, _on_unpack_progress)
	_mutex.lock()
	done = 0
	total = 0
	_mutex.unlock()
	if error.is_empty():
		_resolved_source = dest
	return error


func _on_unpack_progress(written: int) -> bool:
	_mutex.lock()
	done = written
	_mutex.unlock()
	return not _is_cancelled()


# Each worker on a thread of its own, not on WorkerThreadPool: the engine's own work inside them (image and
# resource code) needs pool threads too, and with a pool of 1-2 threads (2-core machines, CI) a pool full of
# our workers deadlocks.
func _run_workers(fn: Callable) -> void:
	var threads: Array[Thread] = []
	for i in _worker_count:
		var t := Thread.new()
		t.start(fn.bind(i))
		threads.append(t)
	for t in threads:
		t.wait_to_finish()


func _run_mesh_pass(mesh_items: Array[Dictionary]) -> void:
	# Pure CPU work (reading, MeshDecoder, PNG loading) runs in parallel across N workers.
	# MeshBuilder/GLTFDocument touches RenderingServer (not multi-thread safe in Godot 4.7),
	# so each prepared batch is exported sequentially on the thread running run().
	var batch_size := _worker_count * 2
	var offset := 0
	while offset < mesh_items.size() and not _is_cancelled():
		var end := mini(offset + batch_size, mesh_items.size())
		_mesh_batch = mesh_items.slice(offset, end)
		_mesh_prep = []
		_mesh_prep.resize(_mesh_batch.size())
		_run_workers(_mesh_prep_worker)

		for i in _mesh_batch.size():
			if _is_cancelled():
				break
			var item: Dictionary = _mesh_batch[i]
			var orig_path: String = item["path"]
			var rel: String = item["rel"]
			_mutex.lock()
			current = orig_path
			_mutex.unlock()

			var prep: Dictionary = _mesh_prep[i]
			var err_msg := _finish_mesh(prep, _resolved_out_dir.path_join(_replace_ext(rel, "glb")))
			if err_msg.is_empty():
				_record_imported("mesh")
			else:
				_record_error(orig_path, err_msg)

			_mutex.lock()
			done += 1
			_mutex.unlock()

		_mesh_batch = []
		_mesh_prep = []
		offset = end


# The challenges' starting schools (.sts) become our own saves beside where they lay, e.g.
# challenges/games/e001.stsave, which Load Game's reader opens. They need terrain/levels.json from pass 1.
func _convert_saves(items: Array[Dictionary]) -> void:
	var gf := GameFiles.open(_resolved_source)
	if gf == null:
		_record_error(_source, "Failed to open source for saved games")
		return
	for item in items:
		if _is_cancelled():
			break
		var orig_path: String = item["path"]
		var rel: String = item["rel"]
		_mutex.lock()
		current = orig_path
		_mutex.unlock()
		var sts := StsReader.read(gf.read(orig_path))
		if sts.is_empty():
			_record_error(orig_path, "StsReader failed")
		else:
			var err := StsReader.save_as(sts, rel.get_file().get_basename(), _resolved_out_dir,
					_resolved_out_dir.path_join(rel.get_base_dir()))
			if err == OK:
				_record_imported("sts")
			else:
				_record_error(orig_path, "Saving the converted school failed: %s" % error_string(err))
		_mutex.lock()
		done += 1
		_mutex.unlock()


func _mesh_prep_worker(worker_idx: int) -> void:
	var gf: GameFiles = _worker_gfs[worker_idx]
	if gf == null:
		gf = GameFiles.open(_resolved_source)
		if gf == null:
			_record_error(_source, "Worker %d failed to open source" % worker_idx)
			return
		_worker_gfs[worker_idx] = gf

	var count := _mesh_batch.size()
	var i := worker_idx
	while i < count:
		if _is_cancelled():
			break
		var item: Dictionary = _mesh_batch[i]
		var orig_path: String = item["path"]
		var rel: String = item["rel"]
		var bytes := gf.read(orig_path)
		if bytes.is_empty():
			_mesh_prep[i] = {"error": "Failed to read file"}
		else:
			var meshes := MeshDecoder.parse_all(bytes)
			if meshes.is_empty():
				_mesh_prep[i] = {"error": "MeshDecoder failed"}
			else:
				var out_dir := _resolved_out_dir.path_join(rel).get_base_dir()
				var lib_name := String(meshes[0]["library"]).get_file().to_lower()
				var tex_imgs: Array[Image] = []
				var lm_imgs: Array[Image] = []
				var blends: Array = []
				if not lib_name.is_empty():
					tex_imgs = _load_mob_images(out_dir.path_join(lib_name))
					var blend_path := out_dir.path_join(lib_name).path_join("blend.json")
					if FileAccess.file_exists(blend_path):
						var bj = JSON.parse_string(FileAccess.get_file_as_string(blend_path))
						blends = bj if bj is Array else []
					var suffix_idx := lib_name.rfind("_materials.mob")
					if suffix_idx >= 0:
						var ltmap_name := lib_name.substr(0, suffix_idx) + "_ltmap.mob"
						lm_imgs = _load_mob_images(out_dir.path_join(ltmap_name))
						if lm_imgs.is_empty():  # terrain keeps its lightmap in the scenario's DataFiles folder
							lm_imgs = _load_mob_images(out_dir.path_join("datafiles").path_join(ltmap_name))
				_mesh_prep[i] = {
					"meshes": meshes,
					"nodes": MeshDecoder.decoded_nodes(meshes),
					"tex_imgs": tex_imgs,
					"blends": blends,
					"lm_imgs": lm_imgs,
				}
		i += _worker_count


func _finish_mesh(prep: Dictionary, out_path: String) -> String:
	if prep.is_empty():
		return "Mesh preparation failed"
	if prep.has("error"):
		return String(prep["error"])
	var meshes: Array[Dictionary] = prep["meshes"]
	var tex_imgs: Array[Image] = prep["tex_imgs"]
	var lm_imgs: Array[Image] = prep["lm_imgs"]

	var textures: Array[Texture2D] = []
	textures.resize(tex_imgs.size())
	for i in tex_imgs.size():
		textures[i] = ImageTexture.create_from_image(tex_imgs[i]) if tex_imgs[i] != null else null
		var blends: Array = prep.get("blends", [])
		if textures[i] != null and i < blends.size() and not String(blends[i]).is_empty():
			textures[i].set_meta("blend", blends[i])  # read by MeshBuilder._make_material

	var lightmaps: Array[Texture2D] = []
	lightmaps.resize(lm_imgs.size())
	for i in lm_imgs.size():
		lightmaps[i] = ImageTexture.create_from_image(lm_imgs[i]) if lm_imgs[i] != null else null

	var scene := MeshBuilder.build(meshes, textures, lightmaps)
	if scene == null:
		return "MeshBuilder failed"
	var dir_err := _ensure_dir(out_path.get_base_dir())
	if dir_err != OK:
		scene.free()
		return "Failed to create directory"
	var save_err := MeshBuilder.save_glb(scene, out_path)
	scene.free()
	if save_err != OK:
		return "MeshBuilder.save_glb failed"
	var nodes: Array = prep.get("nodes", [])
	if not nodes.is_empty():
		var nodes_err := _write_text_raw(_replace_ext(out_path, "nodes.json"), JSON.stringify(nodes, "\t"))
		if not nodes_err.is_empty():
			return nodes_err
	return ""


func _worker_run(worker_idx: int) -> void:
	var gf: GameFiles = _worker_gfs[worker_idx]
	if gf == null:
		gf = GameFiles.open(_resolved_source)
		if gf == null:
			_record_error(_source, "Worker %d failed to open source" % worker_idx)
			return
		_worker_gfs[worker_idx] = gf

	var count := _pass_files.size()
	var i := worker_idx
	while i < count:
		if _is_cancelled():
			break
		var item: Dictionary = _pass_files[i]
		var orig_path: String = item["path"]
		var rel: String = item["rel"]
		var ext: String = item["ext"]

		_mutex.lock()
		current = orig_path
		_mutex.unlock()

		var err_msg := _process_file(gf, orig_path, rel, ext)
		if err_msg.is_empty():
			_record_imported(ext)
		else:
			_record_error(orig_path, err_msg)

		_mutex.lock()
		done += 1
		_mutex.unlock()
		i += _worker_count


func _process_file(gf: GameFiles, orig_path: String, rel: String, ext: String) -> String:
	var bytes := gf.read(orig_path)
	if bytes.is_empty():
		return "Failed to read file"

	if _COPY_EXTS.has(ext):
		return _write_bytes(_resolved_out_dir.path_join(rel), bytes)

	if ext == "tex":
		return _import_tex(bytes, _resolved_out_dir.path_join(_replace_ext(rel, "png")))

	if ext == "mob":
		return _import_mob(bytes, _resolved_out_dir.path_join(rel))

	if _KV_EXTS.has(ext):
		return _import_kv(bytes, _resolved_out_dir.path_join(_replace_ext(rel, "json")))

	if ext == "eng":
		return _import_eng(bytes, _resolved_out_dir.path_join(_replace_ext(rel, "json")))

	if ext == "sgt":
		return _import_sgt(bytes, _resolved_out_dir.path_join(rel))

	if ext == "cdf":
		var font := CdfFont.decode(bytes)
		if font == null:
			return "CdfFont failed"
		var out_path := _resolved_out_dir.path_join(_replace_ext(rel, "res"))
		if _ensure_dir(out_path.get_base_dir()) != OK:
			return "Failed to create directory"
		var err := ResourceSaver.save(font, out_path, ResourceSaver.FLAG_COMPRESS)
		return "" if err == OK else "Failed to save font: %s" % error_string(err)

	if ext == "bin":
		if rel == "ui/shell/splash/tmovie.bin":
			return _write_bytes(_resolved_out_dir.path_join(rel), bytes)
		return _import_ui_bin(orig_path, bytes, _resolved_out_dir.path_join(rel))

	return "Unsupported extension: %s" % ext


func _import_tex(bytes: PackedByteArray, out_path: String) -> String:
	var img := TexDecoder.decode(bytes)
	if img == null:
		return "TexDecoder failed"
	if img.is_compressed():
		if img.decompress() != OK:
			return "Image.decompress failed"
	var dir_err := _ensure_dir(out_path.get_base_dir())
	if dir_err != OK:
		return "Failed to create directory"
	if img.save_png(out_path) != OK:
		return "Image.save_png failed"
	return ""


func _import_mob(bytes: PackedByteArray, out_dir: String) -> String:
	var entries := MobReader.entries(bytes)
	if entries.is_empty():
		return "MobReader failed"
	var pngs: Array[PackedByteArray] = []
	pngs.resize(entries.size())
	var blends: Array[String] = []
	var is_terrain := out_dir.to_lower().contains("/terrain/")
	for i in entries.size():
		var blob: PackedByteArray = entries[i]["blob"]
		blends.append(TexDecoder.blend_mode(blob))
		var img := TexDecoder.decode(blob)
		if img == null:
			return "TexDecoder failed at entry %d" % i
		if img.is_compressed():
			if img.decompress() != OK:
				return "Image.decompress failed at entry %d" % i
		if is_terrain:
			_cap_size(img)
		var png := img.save_png_to_buffer()
		if png.is_empty():
			return "PNG encode failed at entry %d" % i
		pngs[i] = png
	var dir_err := _ensure_dir(out_dir)
	if dir_err != OK:
		return "Failed to create directory"
	for i in pngs.size():
		var werr := _write_bytes_raw(out_dir.path_join("%d.png" % i), pngs[i])
		if not werr.is_empty():
			return werr
	return _write_bytes_raw(out_dir.path_join("blend.json"), JSON.stringify(blends).to_utf8_buffer())


static func _cap_size(img: Image) -> void:
	var longest := maxi(img.get_width(), img.get_height())
	if longest > TERRAIN_TEXTURE_MAX:
		var s := float(TERRAIN_TEXTURE_MAX) / longest
		img.resize(maxi(1, roundi(img.get_width() * s)), maxi(1, roundi(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)


func _import_kv(bytes: PackedByteArray, out_path: String) -> String:
	if bytes.size() >= 2 and bytes[0] == 0xFF and bytes[1] == 0xFE and (bytes.size() - 2) % 2 != 0:
		return "TextDecode failed"
	var text := TextDecode.game_text(bytes)
	var parsed := KvText.parse(text)
	if parsed.is_empty() and _kv_text_has_statements(text):
		return "KvText failed"
	return _write_text(out_path, JSON.stringify(parsed, "\t"))


func _import_eng(bytes: PackedByteArray, out_path: String) -> String:
	var text := TextDecode.eng(bytes)
	if text.is_empty():
		return "TextDecode failed"
	var parsed := EngText.parse(text)
	if parsed.is_empty():
		return "EngText failed"
	# Unsorted: the file order of the strings matters (e.g. first names before surnames).
	return _write_text(out_path, JSON.stringify(parsed, "\t", false))


func _import_sgt(bytes: PackedByteArray, out_dir: String) -> String:
	var waves := SgtExtract.extract(bytes)
	if waves.is_empty():
		return "SgtExtract failed"
	var dir_err := _ensure_dir(out_dir)
	if dir_err != OK:
		return "Failed to create directory"
	var used_names: Dictionary = {}
	for i in waves.size():
		var wave: Dictionary = waves[i]
		var base := _sanitize_name(String(wave["name"]), "wave_%d" % i)
		if base.to_lower().ends_with(".wav"):
			base = base.substr(0, base.length() - 4)
		var fname := base + ".wav"
		var lower := fname.to_lower()
		if used_names.has(lower):
			fname = "%s_%d.wav" % [base, i]
			lower = fname.to_lower()
		used_names[lower] = true
		var werr := _write_bytes_raw(out_dir.path_join(fname), wave["wav"])
		if not werr.is_empty():
			return werr
		_mutex.lock()
		_music_jobs.append({"wav": wave["wav"], "path": out_dir.path_join(fname.get_basename() + ".res")})
		_mutex.unlock()
	return ""


# The music director plays a QOA copy of each music WAV (MusicDirector._stream); the WAV stays for the audio browser.
func _music_worker(first: int, stride: int) -> void:
	for index in range(first, _music_jobs.size(), stride):
		if _is_cancelled():
			return
		var job: Dictionary = _music_jobs[index]
		var qoa := MsAdpcm.to_qoa(job["wav"])
		if qoa == null or ResourceSaver.save(qoa, job["path"]) != OK:
			_record_error(job["path"], "Music conversion failed")


func _import_ui_bin(orig_path: String, bytes: PackedByteArray, out_dir: String) -> String:
	var container := UiBin.entries(bytes)
	if container.is_empty():
		return "UiBin.entries failed"
	var images: Array = container["images"]
	var blob_cache: Dictionary = {}
	var index_rows: Array[Dictionary] = []
	var png_writes: Array[Dictionary] = []
	var local_unsupported: Array[Dictionary] = []

	for i in images.size():
		var entry: Dictionary = images[i]
		var img_name: String = entry["name"]
		var blob: PackedByteArray = entry["blob"]
		var cache_key := "%d:%s" % [blob.size(), _md5_bytes(blob)]
		var cached: Dictionary
		if blob_cache.has(cache_key):
			cached = blob_cache[cache_key]
		else:
			_ui_bin_mutex.lock()
			var img := UiBin.decode(blob)
			var unsup := UiBin.last_unsupported()
			_ui_bin_mutex.unlock()
			if img != null:
				var png := img.save_png_to_buffer()
				if png.is_empty():
					return "PNG encode failed at image %d" % i
				cached = {
					"ok": true,
					"png": png,
					"width": img.get_width(),
					"height": img.get_height(),
				}
			elif not unsup.is_empty():
				cached = {"ok": false, "unsupported": unsup}
			else:
				return "UiBin.decode failed at image %d" % i
			blob_cache[cache_key] = cached

		if cached["ok"]:
			png_writes.append({"index": i, "png": cached["png"]})
			var idx_row := {
				"index": i,
				"name": img_name,
				"width": cached["width"],
				"height": cached["height"],
			}
			var bounds := UiBin.image_bounds(blob)
			if bounds.size() == 4:
				idx_row["bounds"] = [bounds[0], bounds[1], bounds[2] - bounds[0] + 1, bounds[3] - bounds[1] + 1]
			index_rows.append(idx_row)
		else:
			var reason: String = cached["unsupported"]
			index_rows.append({
				"index": i,
				"name": img_name,
				"unsupported": reason,
			})
			local_unsupported.append({
				"path": orig_path,
				"index": i,
				"reason": reason,
			})

	var dir_err := _ensure_dir(out_dir)
	if dir_err != OK:
		return "Failed to create directory"
	for item in png_writes:
		var werr := _write_bytes_raw(out_dir.path_join("%d.png" % int(item["index"])), item["png"])
		if not werr.is_empty():
			return werr
	var jerr := _write_text_raw(out_dir.path_join("index.json"), JSON.stringify(index_rows, "\t"))
	if not jerr.is_empty():
		return jerr
	var widgets := UiBin.widgets(bytes)
	if widgets.is_empty() and bytes.decode_u32(0x54) > 0:
		return "UiBin.widgets failed"
	var werr2 := _write_text_raw(out_dir.path_join("widgets.json"), JSON.stringify(widgets))
	if not werr2.is_empty():
		return werr2

	if not local_unsupported.is_empty():
		_mutex.lock()
		for u in local_unsupported:
			_unsupported.append(u)
		_mutex.unlock()
	return ""


static func _load_mob_images(mob_dir: String) -> Array[Image]:
	var out: Array[Image] = []
	if not DirAccess.dir_exists_absolute(mob_dir):
		return out
	var i := 0
	while true:
		var png_path := mob_dir.path_join("%d.png" % i)
		if not FileAccess.file_exists(png_path):
			break
		out.append(Image.load_from_file(png_path))
		i += 1
	return out


## Checks whether KvText input has any non-comment statements (used to distinguish
## legitimately comment-only files from KvText.parse() failures that also return []).
static func _kv_text_has_statements(text: String) -> bool:
	var stripped := KvText._strip_comments(text)
	for raw in stripped.split("\n"):
		var line := raw.trim_suffix("\r").strip_edges()
		if line.is_empty() or line.begins_with(";") or line.begins_with("[]") or line == "}":
			continue
		return true
	return false


static func _sanitize_name(raw: String, fallback: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
				or c == 95 or c == 46 or c == 45
		out += raw[i] if ok else "_"
	out = out.lstrip(".")
	return fallback if out.is_empty() else out


static func _md5_bytes(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	if not data.is_empty():
		ctx.update(data)
	return ctx.finish().hex_encode()


static func _replace_ext(rel_path: String, new_ext: String) -> String:
	var dot := rel_path.rfind(".")
	var slash := rel_path.rfind("/")
	if dot > slash:
		return rel_path.substr(0, dot + 1) + new_ext
	return rel_path + "." + new_ext


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p


## Inspects source metadata without inflating cab payloads.
## Returns {"label": String, "files": {norm_data_path: int}, "raw_paths": PackedStringArray}, or {}.
static func _inspect_source(resolved_src: String) -> Dictionary:
	if resolved_src.is_empty():
		return {}
	if DirAccess.dir_exists_absolute(resolved_src):
		var has_hdr := false
		var data_subdir := ""
		var dir := DirAccess.open(resolved_src)
		if dir == null:
			return {}
		for fname in dir.get_files():
			if fname.to_lower() == "data1.hdr":
				has_hdr = true
				break
		if has_hdr:
			return _inspect_cab_source(resolved_src)
		for sub in dir.get_directories():
			if sub.to_lower() == "data":
				data_subdir = sub
				break
		if data_subdir.is_empty():
			return {}
		var files: Dictionary = {}
		var raw_paths := PackedStringArray()
		if not _scan_folder_sizes(resolved_src.path_join(data_subdir), data_subdir, files, raw_paths):
			return {}
		return {"label": "", "files": files, "raw_paths": raw_paths}
	if FileAccess.file_exists(resolved_src):
		if resolved_src.get_extension().to_lower() == "zip":
			return _inspect_zip_source(resolved_src)
		return _inspect_cab_source(resolved_src)
	return {}


static func _inspect_zip_source(resolved_src: String) -> Dictionary:
	var z := ZipArchive.open(resolved_src)
	if z == null:
		return {}
	if z.kind == "image":
		# shortcut: a deflated image can't be listed without unpacking it, so is_current() says no;
		# run() unpacks it first, then inspects the unpacked file. Look at the manifest instead if that hurts.
		return _inspect_cab_source(resolved_src) if z.image["method"] == 0 else {}
	var files: Dictionary = {}
	var raw_paths := PackedStringArray()
	var entries := z.folder_files()
	for rel: String in entries:
		files[GameFiles.normalize_path(rel)] = int(entries[rel]["usize"])
		raw_paths.append(rel)
	return {"label": "", "files": files, "raw_paths": raw_paths}


static func _inspect_cab_source(resolved_src: String) -> Dictionary:
	var disc := DiscSource.open(resolved_src)
	if disc == null:
		return {}
	var cab := CabReader.open(disc)
	if cab == null:
		return {}
	var files: Dictionary = {}
	var raw_paths := PackedStringArray()
	for entry in cab.files():
		var rel: String = entry["path"]
		var norm := GameFiles.normalize_path(rel)
		if not norm.begins_with("data/"):
			continue
		files[norm] = int(entry["size"])
		raw_paths.append(rel)
	return {"label": disc.label, "files": files, "raw_paths": raw_paths}


static func _scan_folder_sizes(abs_dir: String, rel_prefix: String, files: Dictionary,
		raw_paths: PackedStringArray) -> bool:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return false
	for fname in dir.get_files():
		var rel := rel_prefix + "/" + fname
		var full := abs_dir.path_join(fname)
		var f := FileAccess.open(full, FileAccess.READ)
		if f == null:
			return false
		var norm := GameFiles.normalize_path(rel)
		files[norm] = f.get_length()
		raw_paths.append(rel)
	for sub in dir.get_directories():
		if not _scan_folder_sizes(abs_dir.path_join(sub), rel_prefix + "/" + sub, files, raw_paths):
			return false
	return true


static func _load_report(report_path: String) -> Dictionary:
	if not FileAccess.file_exists(report_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(report_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var report: Dictionary = parsed
	if typeof(report.get("imported")) == TYPE_DICTIONARY:
		var imp: Dictionary = report["imported"]
		for k in imp:
			imp[k] = int(imp[k])
	if typeof(report.get("skipped")) == TYPE_DICTIONARY:
		var sk: Dictionary = report["skipped"]
		for k in sk:
			if typeof(sk[k]) == TYPE_DICTIONARY:
				(sk[k] as Dictionary)["count"] = int((sk[k] as Dictionary).get("count", 0))
	if typeof(report.get("unsupported")) == TYPE_ARRAY:
		for u in report["unsupported"] as Array:
			if typeof(u) == TYPE_DICTIONARY:
				(u as Dictionary)["index"] = int((u as Dictionary).get("index", 0))
	return report


func _build_report(label: String, started: String, t0_usec: int, was_cancelled: bool) -> Dictionary:
	var seconds := float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	_unsupported.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := String(a["path"])
		var pb := String(b["path"])
		if pa != pb:
			return pa < pb
		return int(a["index"]) < int(b["index"])
	)
	_errors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["path"]) < String(b["path"])
	)
	return {
		"source": _source,
		"label": label,
		"started": started,
		"seconds": snappedf(seconds, 0.001),
		"cancelled": was_cancelled,
		"imported": _imported.duplicate(),
		"skipped": _skipped.duplicate(true),
		"unsupported": _unsupported.duplicate(true),
		"errors": _errors.duplicate(true),
	}


func _is_cancelled() -> bool:
	_mutex.lock()
	var c := _cancelled
	_mutex.unlock()
	return c


func _record_imported(ext: String) -> void:
	_mutex.lock()
	_imported[ext] = int(_imported.get(ext, 0)) + 1
	_mutex.unlock()


func _record_skipped(ext: String, reason: String) -> void:
	if not _skipped.has(ext):
		_skipped[ext] = {"count": 0, "reason": reason}
	var entry: Dictionary = _skipped[ext]
	entry["count"] = int(entry["count"]) + 1


func _record_error(path: String, message: String) -> void:
	_mutex.lock()
	_errors.append({"path": path, "error": message})
	_mutex.unlock()


func _ensure_dir(dir_path: String) -> Error:
	_dir_mutex.lock()
	if _created_dirs.has(dir_path):
		_dir_mutex.unlock()
		return OK
	var err := DirAccess.make_dir_recursive_absolute(dir_path)
	if err == OK:
		_created_dirs[dir_path] = true
	_dir_mutex.unlock()
	return err


func _write_bytes(path: String, data: PackedByteArray) -> String:
	var dir_err := _ensure_dir(path.get_base_dir())
	if dir_err != OK:
		return "Failed to create directory"
	return _write_bytes_raw(path, data)


func _write_bytes_raw(path: String, data: PackedByteArray) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Failed to open output file"
	f.store_buffer(data)
	f.close()
	return ""


func _write_text(path: String, text: String) -> String:
	var dir_err := _ensure_dir(path.get_base_dir())
	if dir_err != OK:
		return "Failed to create directory"
	return _write_text_raw(path, text)


func _write_text_raw(path: String, text: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Failed to open output file"
	f.store_string(text)
	f.close()
	return ""
