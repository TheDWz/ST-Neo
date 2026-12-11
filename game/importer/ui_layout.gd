class_name UiLayout
## Builds and writes per-screen UI layout JSON files (<import>/ui/<area>/<screen>/layout.json).
## Combines decoded widget records (UiBin.widgets / widgets.json + index.json) with measured
## 800x600 screen origins where the original .bin containers hold only (0, 0) or panel-relative
## coordinates. Format details: docs/formats.md, "UI containers".

const CANVAS_SIZE: Array[int] = [800, 600]

## Screens whose .bin containers already store exact 800x600 screen coordinates in frame.rect and layer.dst.
const _FULLSCREEN_SCREENS := {
	"shell/main": true,
	"shell/playselect": true,
	"shell/loadgame": true,
	"shell/challenge": true,
	"shell/instantaction": true,
	"shell/creditsscreen": true,
	"shell/optionsmenu": true,
	"shell/loadprogress": true,
	"shell/splash": true,
	"shell/tutorial": true,
	"ingameui/savedialog": true,
	"ingameui/fullscreenviewport": true,
}

## Measured 800x600 positions from screenshots of the original game (all verified by masked
## template matching at 90%-100% pixel match within RGB555 rounding).
## Keyed by screen ("<area>/<screen>") and widget name (or "<rel_bin>:<widget>" when a screen
## has multiple .bin containers sharing a widget name).
## Special keys per screen:
##   "_panel_origin": [x, y] — default screen origin added to panel-relative .bin coordinates.
##   "_container_origins": {rel_bin: [x, y]} — panel origin for a specific container in the screen.
## Widget entry forms:
##   [x, y] — measured top-left position on the 800x600 canvas (replaces (0, 0) origin).
##   {"parent": name} — widget's .bin dst/rect is relative to that sibling's measured origin.
##   {"instances": [[x, y], ...]} — widget instanced at several measured 800x600 positions.
const MEASURED_POSITIONS := {
	"ingameui/hud": {
		# Measured on ent1.png, pots.png, tt_pause.png, tt_s2.png, ev10.png (800x600).
		"_container_origins": {
			"nav_box/nav_box.bin": [0, 487],
		},
		"bg_left": [0, 0],
		"bg_center": [323, 0],
		"bg_right": [545, 0],
		"StucturesButton": [7, 5],
		"ObjectsButton": [56, 5],
		"LandscapeButton": [105, 5],
		"PathsButton": [155, 5],
		"HireStaffButton": [204, 5],
		"StaffStatsButton": [556, 5],
		"StudentStatsButton": [605, 5],
		"StructureStatsButton": [654, 5],
		"GraphsButton": [704, 5],
		"SaveButton": [753, 5],
		"startray": [346, 39],
		"stars": [346, 39],
		"star_popup_region": [346, 39],
		"bg_left_bot": [0, 487],
		"bg_center_bot": [137, 528],
		"bg_right_bot": [611, 449],
		"radial": {"instances": [[147, 580], [163, 580], [179, 580]]},
		"pause": [198, 567],
		"newspaper": {"parent": "bg_center_bot"},
		"NewspaperNormal": {"parent": "bg_center_bot"},
		"NewspaperHighlight": {"parent": "bg_center_bot"},
		"NewspaperDown": {"parent": "bg_center_bot"},
		"ObjectivesButton": {"parent": "bg_center_bot"},
		"HistoryButton": {"parent": "bg_center_bot"},
		"FocusInactive": {"parent": "bg_center_bot"},
		"FocusNormal": {"parent": "bg_center_bot"},
		"FocusHighlight": {"parent": "bg_center_bot"},
		"FocusDown": {"parent": "bg_center_bot"},
		"reportcard": {"parent": "bg_right_bot"},
		"ReportCardGreen": {"parent": "bg_right_bot"},
		"ReportCardRed": {"parent": "bg_right_bot"},
		"expand": [780, 580],
		"trash": [698, 347],
	},
	"ingameui/buildmenu": {
		# Measured on ent1.png, b3.png, g2.png (800x600).
		"_container_origins": {
			"_builddialog.bin": [131, 90],
		},
		"academic_button": [5, 49],
		"admin_button": [5, 90],
		"athletic_button": [5, 131],
		"fun_button": [5, 172],
		"food_button": [5, 213],
		"toilet_button": [5, 254],
		"tabup": [3, 295],
		"slidebutton": [46, 172],
		"slidetab": [256, 172],
		"build_small": [88, 91],
		"build_med": [88, 127],
		"build_large": [88, 163],
		"_builddrop.bin:locked": [88, 163],
		"Acad_English": [46, 52],
		"Acad_Math": [88, 52],
		"Acad_Social": [130, 52],
		"Acad_Library": [172, 52],
		"Acad_Biology": [214, 52],
		"Acad_Chemistry": [256, 52],
		"Acad_Computer": [298, 52],
		"Acad_WoodShop": [340, 52],
		"Acad_Art": [382, 52],
		"Acad_Music": [424, 52],
		"Athletic_Gym": [46, 134],
		"Athletic_Grass": [88, 134],
		"Athletic_Tennis": [130, 134],
		"Athletic_Basketball": [172, 134],
		"Athletic_Baseball": [214, 134],
		"Athletic_Football": [256, 134],
		"Fun_Arcade": [46, 175],
		"Fun_HalfPipe": [88, 175],
		"Fun_MiniGolf": [130, 175],
		"Fun_GoCart": [172, 175],
		"Fun_Coaster": [214, 175],
	},
	"ingameui/hiremenu": {
		# Measured on r1.png, r2.png, hire2.png (800x600).
		"_container_origins": {
			"_hiredialog.bin": [243, 90],
		},
		"teacher_button": [202, 49],
		"coach_button": [202, 90],
		"food_button": [202, 131],
		"maintainance_button": [202, 172],
		"janitor_button": [202, 213],
		"landscaper_button": [202, 254],
		"createStudent_button": [202, 295],
		"Havok_Button": [202, 336],
		"_hiremenu.bin:nub": [200, 377],
		"faces": [261, 121],
		"hire": [294, 331],
		"_hiredialog.bin:nub": [291, 218],
	},
	"ingameui/bankrupcywarning": {
		# Measured on q1.png (800x600); centered modal dialog.
		"_panel_origin": [252, 184],
	},
	"ingameui/newspapermenu": {
		# Measured on ev107.png (800x600); centered modal dialog.
		"_panel_origin": [59, 12],
		"Images": [304, 111],
		"EventButton": {"instances": [[149, 455], [468, 455], [149, 498], [468, 498]]},
	},
	"ingameui/eventdescription": {
		# Measured on ev108.png (800x600); centered modal dialog.
		"_panel_origin": [252, 193],
	},
	"ingameui/havokmenu": {
		# Measured on hv1.png (800x600).
		"tornado": [245, 338],
		"earthquake": [287, 338],
		"hurricane": [329, 338],
		"nubright": [370, 336],
	},
	"ingameui/objectsmenu": {
		# Measured on f3.png (800x600).
		"fences": [54, 49],
		"fountains": [54, 90],
		"statues": [54, 131],
		"objects": [54, 172],
		"editSigns": [54, 213],
		"objectsmenu.bin:nub": [52, 254],
		"FenceA": [97, 51],
		"FenceB": [139, 51],
		"FenceC": [181, 51],
		"FenceD": [223, 51],
		"FenceE": [265, 51],
		"Wall_A": [307, 51],
		"Wall_B": [349, 51],
		"Wall_C": [391, 51],
		"_objectsslideout.bin:nubright": [432, 49],
	},
	"ingameui/pathsmenu": {
		# Measured on p1.png (800x600).
		"_panel_origin": [195, 49],
		"paths": [153, 49],
		"terrain": [153, 90],
		"dozer": [153, 131],
		"nub": [151, 172],
		"Path1": [208, 82],
	},
	"ingameui/staffstats": {
		# Measured on b3.png (800x600); docked above bottom-right report card.
		"_panel_origin": [611, 141],
		"tab1": [645, 141],
		"tab2": [696, 141],
	},
	"ingameui/buildingstats": {
		# Measured on ab_hire.png (800x600); docked above bottom-right report card.
		"_panel_origin": [611, 141],
		"tab1": [645, 141],
		"tab2": [696, 141],
	},
	"ingameui/optionsmenu": {
		# Measured on ev1.png (800x600).
		"save": [751, 49],
		"exit": [751, 90],
		"nub": [749, 131],
	},
}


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
	var measured_screen: Dictionary = MEASURED_POSITIONS.get(screen_key, {})
	var is_fullscreen := _FULLSCREEN_SCREENS.has(screen_key)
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
				var inst_rects: Array = []
				for pt in instances_raw:
					var px: int = int(pt[0])
					var py: int = int(pt[1])
					inst_rects.append([px, py, widget_rect[2], widget_rect[3]])
				entry["instances"] = inst_rects
			out_widgets.append(entry)

	return {
		"screen": screen_key,
		"canvas": [CANVAS_SIZE[0], CANVAS_SIZE[1]],
		"containers": containers,
		"widgets": out_widgets,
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
	var has_hit := not (int(raw_rect[0]) == -1 and int(raw_rect[1]) == -1 and int(raw_rect[2]) == -1 and int(raw_rect[3]) == -1)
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
