class_name UiLayout
## Builds and writes per-screen UI layout JSON files (<import>/ui/<area>/<screen>/layout.json).
## Combines decoded widget records (UiBin.widgets / widgets.json + index.json) with measured
## 800x600 screen origins where the original .bin containers hold only (0, 0) or panel-relative
## coordinates. Format details: docs/formats.md, "UI containers".

const CANVAS_SIZE: Array[int] = [800, 600]

## Builds a per-screen layout dictionary from raw .bin container bytes.
## container_bytes maps relative .bin path (e.g. "main.bin" or "nav_box/nav_box.bin") -> PackedByteArray.
static func build_from_bytes(screen_id: String, container_bytes: Dictionary) -> Dictionary:
	var specs: Array[Dictionary] = []
	var keys := container_bytes.keys()
	keys.sort()
	for rel_bin in keys:
		var rel: String = String(rel_bin)
		var bytes: PackedByteArray = container_bytes[rel_bin]
		var entry_info := UiBin.entries(bytes)
		if entry_info.is_empty():
			return {}
		var wlist := UiBin.widgets(bytes)
		if wlist.is_empty() and bytes.decode_u32(0x54) > 0:
			return {}
		var index_rows: Array = []
		var imgs: Array = entry_info["images"]
		for i in imgs.size():
			var img_entry: Dictionary = imgs[i]
			var blob: PackedByteArray = img_entry["blob"]
			var row := {
				"index": i,
				"name": String(img_entry["name"]),
				"width": blob.decode_u16(6) if blob.size() >= 10 else 0,
				"height": blob.decode_u16(8) if blob.size() >= 10 else 0,
			}
			var bounds := UiBin.image_bounds(blob)
			if bounds.size() == 4:
				row["bounds"] = [bounds[0], bounds[1], bounds[2] - bounds[0] + 1, bounds[3] - bounds[1] + 1]
			index_rows.append(row)
		specs.append({
			"container": rel,
			"name": String(entry_info["name"]),
			"images": index_rows,
			"widgets": wlist,
		})
	return build_screen(screen_id, specs)


## Builds a per-screen layout dictionary from already-unpacked container specs:
## [{"container": "main.bin", "images": index_rows, "widgets": widgets_array}, ...].
static func build_screen(screen_id: String, container_specs: Array[Dictionary]) -> Dictionary:
	var screen_key := screen_id.to_lower()
	var measured_screen: Dictionary = UiMeasurements.POSITIONS.get(screen_key, {})
	var is_fullscreen := UiMeasurements.FULLSCREEN_SCREENS.has(screen_key)
	var default_panel_origin: Array = measured_screen.get("_panel_origin", [])
	var container_origins: Dictionary = measured_screen.get("_container_origins", {})

	var containers: Array[String] = []
	var out_widgets: Array[Dictionary] = []

	for spec in container_specs:
		var rel_bin: String = String(spec["container"])
		containers.append(rel_bin)
		var images: Array = spec.get("images", [])
		var widgets: Array = spec.get("widgets", [])
		var container_origin: Array = container_origins.get(rel_bin, default_panel_origin)

		for w_var in widgets:
			var w: Dictionary = w_var
			var wname: String = String(w["name"])
			var origin_info := _resolve_origin(
				rel_bin, wname, is_fullscreen, measured_screen, container_origin
			)
			var ox: int = origin_info["x"]
			var oy: int = origin_info["y"]
			var pos_source: String = origin_info["source"]
			var instances_raw: Array = origin_info["instances"]

			var built_frames: Array[Dictionary] = []
			var raw_frames: Array = w.get("frames", [])
			for f_var in raw_frames:
				built_frames.append(_build_frame(f_var, rel_bin, images, ox, oy))

			var kind := _classify_widget(built_frames)
			var states := _build_states(built_frames, images, raw_frames)
			var hit_rect := _primary_hit_rect(built_frames)
			var widget_rect := _primary_rect(built_frames, hit_rect, kind, ox, oy)

			var entry := {
				"id": wname,
				"name": wname,
				"container": rel_bin,
				"kind": kind,
				"rect": widget_rect,
				"position_source": pos_source,
				"states": states,
				"frames": built_frames,
			}
			if not hit_rect.is_empty():
				entry["hit_rect"] = hit_rect
			if not instances_raw.is_empty():
				var dx := int(widget_rect[0]) - ox
				var dy := int(widget_rect[1]) - oy
				var inst_rects: Array = []
				for pt in instances_raw:
					var px: int = int(pt[0]) + dx
					var py: int = int(pt[1]) + dy
					inst_rects.append([px, py, widget_rect[2], widget_rect[3]])
				entry["instances"] = inst_rects
			out_widgets.append(entry)

	var out_texts: Array[Dictionary] = []
	for t_var in UiMeasurements.TEXT_FIELDS.get(screen_key, []) as Array:
		var t: Dictionary = t_var
		var tr: Array = t["rect"]
		out_texts.append({
			"name": String(t["name"]),
			"rect": [int(tr[0]), int(tr[1]), int(tr[2]), int(tr[3])],
			"font": String(t["font"]),
			"size": int(t["size"]),
			"color": String(t["color"]),
			"align": String(t["align"]),
		})
		if t.get("bold", false):
			out_texts[-1]["bold"] = true
		if t.has("spacing"):
			out_texts[-1]["spacing"] = int(t["spacing"])

	return {
		"screen": screen_key,
		"canvas": [CANVAS_SIZE[0], CANVAS_SIZE[1]],
		"containers": containers,
		"widgets": out_widgets,
		"texts": out_texts,
	}


## Emits layout.json for every screen folder under <import_root>/ui/ (shell/*, ingameui/*, global).
## Returns the number of layout.json files written, or -1 on error (after push_error).
static func emit_all(import_root: String) -> int:
	var ui_root := import_root.path_join("ui")
	if not DirAccess.dir_exists_absolute(ui_root):
		return 0
	var screens: Array[Dictionary] = []
	for area in ["shell", "ingameui"]:
		var area_dir := ui_root.path_join(area)
		if not DirAccess.dir_exists_absolute(area_dir):
			continue
		var d := DirAccess.open(area_dir)
		if d == null:
			continue
		var subs := Array(d.get_directories())
		subs.sort()
		for sub in subs:
			screens.append({
				"id": "%s/%s" % [area, String(sub).to_lower()],
				"dir": area_dir.path_join(String(sub)),
			})
	var global_dir := ui_root.path_join("global")
	if DirAccess.dir_exists_absolute(global_dir):
		screens.append({"id": "global", "dir": global_dir})

	var written := 0
	for scr in screens:
		var screen_dir: String = scr["dir"]
		var bin_dirs: Array[String] = []
		_find_bin_dirs(screen_dir, "", bin_dirs)
		bin_dirs.sort()
		if bin_dirs.is_empty():
			continue
		var specs: Array[Dictionary] = []
		for rel_bin in bin_dirs:
			var full := screen_dir.path_join(rel_bin)
			var idx_path := full.path_join("index.json")
			var wid_path := full.path_join("widgets.json")
			if not FileAccess.file_exists(idx_path) or not FileAccess.file_exists(wid_path):
				continue
			var idx_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(idx_path))
			var wid_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(wid_path))
			if typeof(idx_parsed) != TYPE_ARRAY or typeof(wid_parsed) != TYPE_ARRAY:
				push_error("UiLayout: invalid index.json or widgets.json in %s" % full)
				return -1
			specs.append({
				"container": rel_bin,
				"images": idx_parsed,
				"widgets": wid_parsed,
			})
		if specs.is_empty():
			continue
		var layout := build_screen(String(scr["id"]), specs)
		var out_path := screen_dir.path_join("layout.json")
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f == null:
			push_error("UiLayout: failed to write %s" % out_path)
			return -1
		f.store_string(JSON.stringify(layout, "\t"))
		f.close()
		written += 1
	return written


static func _find_bin_dirs(base_dir: String, rel_prefix: String, out: Array[String]) -> void:
	var dir := DirAccess.open(base_dir)
	if dir == null:
		return
	for sub in dir.get_directories():
		var sub_name := String(sub)
		var rel := sub_name if rel_prefix.is_empty() else (rel_prefix + "/" + sub_name)
		var full := base_dir.path_join(sub_name)
		if sub_name.to_lower().ends_with(".bin") and FileAccess.file_exists(full.path_join("widgets.json")):
			out.append(rel)
		else:
			_find_bin_dirs(full, rel, out)


static func _resolve_origin(
	rel_bin: String,
	wname: String,
	is_fullscreen: bool,
	measured_screen: Dictionary,
	container_origin: Array,
) -> Dictionary:
	var scoped_key := "%s:%s" % [rel_bin, wname]
	var spec: Variant = null
	if measured_screen.has(scoped_key):
		spec = measured_screen[scoped_key]
	elif measured_screen.has(wname):
		spec = measured_screen[wname]

	if spec != null:
		if typeof(spec) == TYPE_ARRAY:
			var arr: Array = spec
			return {"x": int(arr[0]), "y": int(arr[1]), "source": "measured", "instances": []}
		if typeof(spec) == TYPE_DICTIONARY:
			var d: Dictionary = spec
			if d.get("unused", false):
				return {"x": 0, "y": 0, "source": "unused", "instances": []}
			if d.get("runtime", false):
				return {"x": 0, "y": 0, "source": "bin_relative", "instances": []}
			if d.has("parent"):
				var parent_name := String(d["parent"])
				var ppos: Array = measured_screen.get(parent_name, [0, 0])
				return {"x": int(ppos[0]), "y": int(ppos[1]), "source": "measured_panel+bin", "instances": []}
			if d.has("instances"):
				var insts: Array = d["instances"]
				var first: Array = insts[0]
				return {"x": int(first[0]), "y": int(first[1]), "source": "measured", "instances": insts}

	if not container_origin.is_empty():
		return {
			"x": int(container_origin[0]),
			"y": int(container_origin[1]),
			"source": "measured_panel+bin",
			"instances": [],
		}
	if is_fullscreen:
		return {"x": 0, "y": 0, "source": "bin", "instances": []}
	return {"x": 0, "y": 0, "source": "bin_relative", "instances": []}


static func _build_frame(fr: Dictionary, rel_bin: String, images: Array, ox: int, oy: int) -> Dictionary:
	var raw_rect: Array = fr.get("rect", [-1, -1, -1, -1])
	var has_hit := \
			not (int(raw_rect[0]) == -1 and int(raw_rect[1]) == -1 and int(raw_rect[2]) == -1 and int(raw_rect[3]) == -1)
	var hit_rect: Array = []
	if has_hit:
		var rx0 := int(raw_rect[0])
		var ry0 := int(raw_rect[1])
		var rx1 := int(raw_rect[2])
		var ry1 := int(raw_rect[3])
		hit_rect = [ox + rx0, oy + ry0, rx1 - rx0 + 1, ry1 - ry0 + 1]

	var built_layers: Array[Dictionary] = []
	var min_x := 0
	var min_y := 0
	var max_x := 0
	var max_y := 0
	var has_bounds := false

	for lay_var in fr.get("layers", []):
		var lay: Dictionary = lay_var
		var img_idx := int(lay["image"])
		var img_w := 0
		var img_h := 0
		var img_name := ""
		var unsupported := false
		if img_idx >= 0 and img_idx < images.size():
			var row: Dictionary = images[img_idx]
			img_name = String(row.get("name", ""))
			if row.has("unsupported"):
				unsupported = true
			else:
				img_w = int(row.get("width", 0))
				img_h = int(row.get("height", 0))

		var raw_src: Array = lay["src"]
		var sx0 := maxi(0, int(raw_src[0]))
		var sy0 := maxi(0, int(raw_src[1]))
		var sx1 := int(raw_src[2])
		var sy1 := int(raw_src[3])
		if img_w > 0:
			sx1 = mini(sx1, img_w - 1)
		if img_h > 0:
			sy1 = mini(sy1, img_h - 1)
		var sw := maxi(0, sx1 - sx0 + 1)
		var sh := maxi(0, sy1 - sy0 + 1)

		var dst: Array = lay["dst"]
		var lx := ox + int(dst[0])
		var ly := oy + int(dst[1])
		var img_file := "" if unsupported else "%s/%d.png" % [rel_bin, img_idx]

		var layer_dict := {
			"image": img_file,
			"image_index": img_idx,
			"image_name": img_name,
			"rect": [lx, ly, sw, sh],
			"src": [sx0, sy0, sw, sh],
		}
		if img_idx >= 0 and img_idx < images.size():
			var row_b: Dictionary = images[img_idx]
			if row_b.has("bounds"):
				layer_dict["bounds"] = row_b["bounds"]
		built_layers.append(layer_dict)

		if not has_bounds:
			min_x = lx
			min_y = ly
			max_x = lx + sw
			max_y = ly + sh
			has_bounds = true
		else:
			min_x = mini(min_x, lx)
			min_y = mini(min_y, ly)
			max_x = maxi(max_x, lx + sw)
			max_y = maxi(max_y, ly + sh)

	var frame_rect: Array = []
	if has_bounds:
		frame_rect = [min_x, min_y, max_x - min_x, max_y - min_y]
	elif has_hit:
		frame_rect = hit_rect.duplicate()
	else:
		frame_rect = [ox, oy, 0, 0]

	var primary_image := ""
	if not built_layers.is_empty():
		primary_image = String(built_layers[0]["image"])

	var out := {
		"image": primary_image,
		"rect": frame_rect,
		"ms": snappedf(float(fr.get("ms", 0.0)), 0.01),
		"layers": built_layers,
	}
	if has_hit:
		out["hit_rect"] = hit_rect
	return out


static func _classify_widget(frames: Array[Dictionary]) -> String:
	var n := frames.size()
	if n == 3:
		return "button"
	if n == 1:
		var layers: Array = frames[0]["layers"]
		return "region" if layers.is_empty() else "image"
	if n == 2:
		var ms := float(frames[0]["ms"])
		if ms > 100.0 or ms < 50.0:
			return "animation"
		return "toggle"
	if n > 3:
		var ms := float(frames[0]["ms"])
		if n >= 100 or ms > 100.0:
			return "animation"
		return "variants"
	return "empty"


static func _build_states(frames: Array[Dictionary], images: Array, raw_frames: Array) -> Dictionary:
	if frames.is_empty():
		return {}
	if frames.size() != 3:
		return {"normal": _state_view(frames[0])}

	# Default 3-frame order is [normal, hover, pressed]; detect the known inverted/swapped art sets
	# (e.g. stats tabs [Down, Hght, Up] and objectsmenu flowers [Up, Down, Hghlght]).
	var n0 := _frame_image_name(raw_frames[0], images).to_lower()
	var n1 := _frame_image_name(raw_frames[1], images).to_lower()
	var n2 := _frame_image_name(raw_frames[2], images).to_lower()

	var i_normal := 0
	var i_hover := 1
	var i_pressed := 2
	if n0.ends_with("down") and n2.ends_with("up"):
		i_normal = 2
		i_hover = 1
		i_pressed = 0
	elif n1.ends_with("down") and (n2.contains("hghl") or n2.contains("hglt") or n2.contains("hght")):
		i_normal = 0
		i_hover = 2
		i_pressed = 1

	return {
		"normal": _state_view(frames[i_normal]),
		"hover": _state_view(frames[i_hover]),
		"pressed": _state_view(frames[i_pressed]),
	}


static func _frame_image_name(raw_frame: Dictionary, images: Array) -> String:
	var layers: Array = raw_frame.get("layers", [])
	if layers.is_empty():
		return ""
	var idx := int((layers[0] as Dictionary)["image"])
	if idx >= 0 and idx < images.size():
		return String((images[idx] as Dictionary).get("name", ""))
	return ""


static func _state_view(frame: Dictionary) -> Dictionary:
	var out := {
		"image": frame["image"],
		"rect": frame["rect"],
		"ms": frame["ms"],
		"layers": frame["layers"],
	}
	if not (frame["layers"] as Array).is_empty():
		out["src"] = (frame["layers"][0] as Dictionary)["src"]
	return out


static func _primary_hit_rect(frames: Array[Dictionary]) -> Array:
	for fr in frames:
		if fr.has("hit_rect"):
			return fr["hit_rect"]
	return []


static func _primary_rect(frames: Array[Dictionary], hit_rect: Array, kind: String, ox: int, oy: int) -> Array:
	if not frames.is_empty():
		var f0_layers: Array = frames[0]["layers"]
		if not f0_layers.is_empty():
			# Buttons with auxiliary decoration layers (e.g. HUD top buttons + DropTrayTabUp)
			# report their button hit box when it matches layer 0, keeping the extra layer in layers[].
			if kind == "button" and f0_layers.size() > 1 and not hit_rect.is_empty():
				if (f0_layers[0] as Dictionary)["rect"] == hit_rect:
					return hit_rect
			return frames[0]["rect"]
	if not hit_rect.is_empty():
		return hit_rect
	for fr in frames:
		if not (fr["layers"] as Array).is_empty():
			return fr["rect"]
	return [ox, oy, 0, 0]
