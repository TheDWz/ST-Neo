extends TestCase
## Synthetic tests for variable-length UI frame/layer decoding and UiLayout emission,
## plus an ST_DATA verification test checking main menu, HUD, and key screen layouts against
## positions measured from 800x600 screenshots of the original game (tolerance: 0 px).

const TOLERANCE_PX := 0


static func _make_unpacked_blob(w: int, h: int, bounds: Array[int]) -> PackedByteArray:
	var pal_size := 2  # 1 RGB555 color
	var total := 33 + pal_size + w * h
	var out := PackedByteArray()
	out.resize(total)
	out[0] = 0x43  # C
	out[1] = 0x44  # D
	out.encode_u32(2, total)
	out.encode_u16(6, w)
	out.encode_u16(8, h)
	out[10] = 0
	out[11] = 1
	out[12] = 0
	out[13] = 15
	out[14] = 0
	out[15] = 0
	out[16] = 3
	out.encode_s32(17, bounds[0])
	out.encode_s32(21, bounds[1])
	out.encode_s32(25, bounds[2])
	out.encode_s32(29, bounds[3])
	out.encode_u16(33, 0x7C00)
	return out


## Builds a synthetic .bin container following the exact retail section layout:
## header (0x58) + offset tables + 8 zero bytes + images + layers + variable-length frames + widgets.
## When gap_between_layers > 0, inserts zero padding between consecutive layers to test non-contiguous offsets.
static func _build_bin(
	container_name: String,
	images: Array[Dictionary],
	widget_defs: Array[Dictionary],
	gap_between_layers: int = 0,
) -> PackedByteArray:
	var nimg := images.size()
	var nrec := widget_defs.size()
	var pos := 0x58 + 4 * (nrec + nimg) + 8

	# 1. Place images
	var img_offs: Array[int] = []
	for img in images:
		img_offs.append(pos)
		pos += 64 + (img["blob"] as PackedByteArray).size()

	# 2. Place layers (with optional gap to prove layer offset table is read per layer)
	var layer_offs_per_frame: Array = []  # [widget_idx][frame_idx] -> Array[int]
	for w in widget_defs:
		var wf_offs: Array = []
		for fr in w["frames"] as Array:
			var l_offs: Array[int] = []
			for _l in (fr as Dictionary)["layers"] as Array:
				l_offs.append(pos)
				pos += 28 + gap_between_layers
			wf_offs.append(l_offs)
		layer_offs_per_frame.append(wf_offs)

	# 3. Place variable-length frames (28 + 4 * L bytes each)
	var frame_offs_per_widget: Array = []
	for wi in nrec:
		var f_offs: Array[int] = []
		var frames: Array = (widget_defs[wi] as Dictionary)["frames"]
		for fi in frames.size():
			f_offs.append(pos)
			var nlayers: int = ((frames[fi] as Dictionary)["layers"] as Array).size()
			pos += 28 + 4 * nlayers
		frame_offs_per_widget.append(f_offs)

	# 4. Place widget records (68 + 4 * nframes bytes each)
	var rec_offs: Array[int] = []
	for wi in nrec:
		rec_offs.append(pos)
		var nframes: int = ((widget_defs[wi] as Dictionary)["frames"] as Array).size()
		pos += 68 + 4 * nframes

	var out := PackedByteArray()
	out.resize(pos)
	out.encode_u32(0, 100)
	var cname_bytes := container_name.to_ascii_buffer()
	for i in mini(cname_bytes.size(), 63):
		out[0x0C + i] = cname_bytes[i]
	out.encode_u32(0x50, nimg)
	out.encode_u32(0x54, nrec)
	for i in nrec:
		out.encode_u32(0x58 + 4 * i, rec_offs[i])
	for i in nimg:
		out.encode_u32(0x58 + 4 * (nrec + i), img_offs[i])

	for i in nimg:
		var o := img_offs[i]
		var nb := String(images[i]["name"]).to_ascii_buffer()
		for j in mini(nb.size(), 63):
			out[o + j] = nb[j]
		var blob: PackedByteArray = images[i]["blob"]
		for j in blob.size():
			out[o + 64 + j] = blob[j]

	for wi in nrec:
		var frames: Array = (widget_defs[wi] as Dictionary)["frames"]
		for fi in frames.size():
			var fr: Dictionary = frames[fi]
			var layers: Array = fr["layers"]
			var l_offs: Array = layer_offs_per_frame[wi][fi]
			for li in layers.size():
				var lay: Dictionary = layers[li]
				var lo: int = l_offs[li]
				var src: Array = lay["src"]
				var dst: Array = lay["dst"]
				out.encode_s32(lo, int(src[0]))
				out.encode_s32(lo + 4, int(src[1]))
				out.encode_s32(lo + 8, int(src[2]))
				out.encode_s32(lo + 12, int(src[3]))
				out.encode_s32(lo + 16, int(dst[0]))
				out.encode_s32(lo + 20, int(dst[1]))
				out.encode_u32(lo + 24, img_offs[int(lay["image"])])
			var f: int = frame_offs_per_widget[wi][fi]
			var rect: Array = fr["rect"]
			out.encode_s32(f, int(rect[0]))
			out.encode_s32(f + 4, int(rect[1]))
			out.encode_s32(f + 8, int(rect[2]))
			out.encode_s32(f + 12, int(rect[3]))
			out.encode_float(f + 16, float(fr["ms"]))
			out.encode_u32(f + 20, layers.size())
			out.encode_u32(f + 24, 0)
			for li in layers.size():
				out.encode_u32(f + 28 + 4 * li, int(l_offs[li]))
		var ro := rec_offs[wi]
		var wnb := String((widget_defs[wi] as Dictionary)["name"]).to_ascii_buffer()
		for j in mini(wnb.size(), 63):
			out[ro + j] = wnb[j]
		out.encode_u32(ro + 64, frames.size())
		var f_offs: Array = frame_offs_per_widget[wi]
		for fi in frames.size():
			out.encode_u32(ro + 68 + 4 * fi, int(f_offs[fi]))

	return out


func _widget_by_name(layout: Dictionary, wname: String, container: String = "") -> Dictionary:
	for w_var in layout.get("widgets", []) as Array:
		var w: Dictionary = w_var
		if String(w.get("name", "")) == wname:
			if container.is_empty() or String(w.get("container", "")) == container:
				return w
	return {}


func _check_rect_near(actual: Array, expected: Array, label: String) -> void:
	check_eq(actual.size(), 4, label + ": rect has 4 elements")
	if actual.size() != 4:
		return
	for i in 4:
		var exp_i := int(expected[i])
		var diff := absi(int(actual[i]) - exp_i)
		check(diff <= TOLERANCE_PX, "%s[%d]: expected %d (+/-%d), got %d" % [label, i, exp_i, TOLERANCE_PX, int(actual[i])])


func test_synthetic_variable_frames_and_layout() -> void:
	var img0 := _make_unpacked_blob(20, 10, [1, 2, 18, 8])
	var img1 := _make_unpacked_blob(12, 8, [0, 0, 11, 7])
	var img2 := _make_unpacked_blob(6, 4, [0, 0, 5, 3])
	check_eq(UiBin.image_bounds(img0), [1, 2, 18, 8], "image_bounds decodes header offset 17..32")

	var bin_bytes := _build_bin(
		"SynthScreen",
		[
			{"name": "BtnHghlt", "blob": img0},
			{"name": "BtnDown", "blob": img1},
			{"name": "TabUp", "blob": img2},
		],
		[
			# 3-frame button: frame 0 has 0 layers (28-byte frame!), frame 1 has 1 cropped layer,
			# frame 2 has 2 NON-CONTIGUOUS layers (36-byte frame with 2 layer offsets).
			{
				"name": "ActionBtn",
				"frames": [
					{"rect": [100, 50, 119, 59], "ms": 66.0, "layers": []},
					{"rect": [100, 50, 119, 59], "ms": 66.0, "layers": [
						{"src": [2, 1, 15, 8], "dst": [100, 50], "image": 0},
					]},
					{"rect": [100, 50, 119, 59], "ms": 66.0, "layers": [
						{"src": [0, 0, 11, 7], "dst": [104, 51], "image": 1},
						{"src": [0, 0, 5, 3], "dst": [112, 55], "image": 2},
					]},
				],
			},
			# Inverted 3-frame tab button [Down, Hghlt, Up] -> normal must map to frame 2!
			{
				"name": "Tab1",
				"frames": [
					{"rect": [0, 0, 11, 7], "ms": 66.0, "layers": [
						{"src": [0, 0, 11, 7], "dst": [0, 0], "image": 1},
					]},
					{"rect": [0, 0, 19, 9], "ms": 66.0, "layers": [
						{"src": [0, 0, 19, 9], "dst": [0, 0], "image": 0},
					]},
					{"rect": [0, 0, 5, 3], "ms": 66.0, "layers": [
						{"src": [0, 0, 5, 3], "dst": [0, 0], "image": 2},
					]},
				],
			},
		],
		12  # non-contiguous layers separated by 12 zero bytes!
	)

	var ws := UiBin.widgets(bin_bytes)
	check_eq(ws.size(), 2, "decoded 2 synthetic widgets")
	if ws.size() != 2:
		return
	var f0: Dictionary = (ws[0]["frames"] as Array)[0]
	var f2: Dictionary = (ws[0]["frames"] as Array)[2]
	check_eq((f0["layers"] as Array).size(), 0, "0-layer 28-byte frame decoded")
	check_eq((f2["layers"] as Array).size(), 2, "2-layer non-contiguous frame decoded")
	check_eq(((f2["layers"] as Array)[1] as Dictionary)["image"], 2, "second non-contiguous layer points to img2")

	var layout := UiLayout.build_from_bytes("shell/main", {"main.bin": bin_bytes})
	check_eq(layout.get("screen", ""), "shell/main", "screen id")
	check_eq(layout.get("canvas", []), [800, 600], "canvas size")

	var btn := _widget_by_name(layout, "ActionBtn")
	check_eq(btn.get("kind", ""), "button", "ActionBtn kind")
	check_eq(btn.get("position_source", ""), "bin", "ActionBtn position_source")
	check_eq(btn.get("rect", []), [100, 50, 20, 10], "ActionBtn rect from inclusive hit_rect")
	check_eq(btn.get("hit_rect", []), [100, 50, 20, 10], "ActionBtn hit_rect")
	var btn_states: Dictionary = btn.get("states", {})
	check_eq((btn_states["normal"] as Dictionary)["image"], "", "ActionBtn normal has empty image (baked into bg)")
	check_eq((btn_states["hover"] as Dictionary)["image"], "main.bin/0.png", "ActionBtn hover image path")
	check_eq((btn_states["hover"] as Dictionary)["src"], [2, 1, 14, 8], "ActionBtn hover src crop converted to [x,y,w,h]")
	check_eq((btn_states["hover"] as Dictionary)["rect"], [100, 50, 14, 8], "ActionBtn hover drawn rect")
	check_eq(((btn_states["pressed"] as Dictionary)["layers"] as Array).size(), 2, "ActionBtn pressed preserves both layers")
	check_eq((btn_states["pressed"] as Dictionary)["rect"], [104, 51, 14, 8], "ActionBtn pressed union rect")

	var tab := _widget_by_name(layout, "Tab1")
	var tab_states: Dictionary = tab.get("states", {})
	check_eq((tab_states["normal"] as Dictionary)["image"], "main.bin/2.png", "inverted tab normal maps to Up image")
	check_eq((tab_states["hover"] as Dictionary)["image"], "main.bin/0.png", "inverted tab hover maps to Hghlt image")
	check_eq((tab_states["pressed"] as Dictionary)["image"], "main.bin/1.png", "inverted tab pressed maps to Down image")


func test_synthetic_import_job_emits_layout_json() -> void:
	var src_dir := TestCase.tmp_dir().path_join("ui_layout_src")
	var out_dir := TestCase.tmp_dir().path_join("ui_layout_out")
	ImportJob.remove_dir_recursive(src_dir)
	ImportJob.remove_dir_recursive(out_dir)

	var bg_blob := _make_unpacked_blob(296, 232, [0, 0, 295, 231])
	var quit_blob := _make_unpacked_blob(51, 31, [0, 0, 50, 30])
	var bank_bin := _build_bin(
		"Bankruptcy",
		[
			{"name": "BankruptcyFailed", "blob": bg_blob},
			{"name": "ObjectivesB_quitH", "blob": quit_blob},
		],
		[
			{
				"name": "Background0",
				"frames": [{"rect": [-1, -1, -1, -1], "ms": 66.7, "layers": [
					{"src": [0, 0, 295, 231], "dst": [0, 0], "image": 0},
				]}],
			},
			{
				"name": "Quit",
				"frames": [
					{"rect": [4, 197, 54, 227], "ms": 66.7, "layers": []},
					{"rect": [4, 197, 54, 227], "ms": 66.7, "layers": [
						{"src": [0, 0, 50, 30], "dst": [4, 197], "image": 1},
					]},
					{"rect": [4, 197, 54, 227], "ms": 66.7, "layers": [
						{"src": [0, 0, 50, 30], "dst": [4, 197], "image": 1},
					]},
				],
			},
		]
	)
	var bank_path := src_dir.path_join("Data/UI/INGAMEUI/BANKRUPCYWARNING/bankrupcywarning.bin")
	check_eq(DirAccess.make_dir_recursive_absolute(bank_path.get_base_dir()), OK, "mkdir fake bankrupcywarning")
	var f := FileAccess.open(bank_path, FileAccess.WRITE)
	check(f != null, "open fake bankrupcywarning.bin")
	if f != null:
		f.store_buffer(bank_bin)
		f.close()

	var job := ImportJob.new(src_dir, out_dir)
	var report := job.run()
	check_eq((report["errors"] as Array).size(), 0, "ImportJob 0 errors on synthetic UI .bin")

	var layout_path := out_dir.path_join("ui/ingameui/bankrupcywarning/layout.json")
	check(FileAccess.file_exists(layout_path), "layout.json emitted by ImportJob")
	if FileAccess.file_exists(layout_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(layout_path))
		check(typeof(parsed) == TYPE_DICTIONARY, "layout.json parses as Dictionary")
		if typeof(parsed) == TYPE_DICTIONARY:
			var layout: Dictionary = parsed
			var bg := _widget_by_name(layout, "Background0")
			var quit := _widget_by_name(layout, "Quit")
			_check_rect_near(bg.get("rect", []), [252, 184, 296, 232], "bankrupcywarning Background0")
			_check_rect_near(quit.get("rect", []), [256, 381, 51, 31], "bankrupcywarning Quit")
			check_eq(quit.get("position_source", ""), "measured_panel+bin", "Quit combines panel origin + bin offset")
			check_eq(((quit["states"] as Dictionary)["hover"] as Dictionary)["image"], "bankrupcywarning.bin/1.png", "Quit hover PNG path")

	ImportJob.remove_dir_recursive(src_dir)
	ImportJob.remove_dir_recursive(out_dir)


func test_main_menu_and_hud_match_screenshots() -> void:
	var root := TestCase.st_data()
	if root.is_empty():
		skip("ST_DATA is not set")
		return

	# 1. Main menu (verified against q2.png, tolerance 0 px — all positions decoded directly from Main.bin).
	var main_bytes := FileAccess.get_file_as_bytes(root.path_join("Data/UI/SHELL/Main/Main.bin"))
	var main_layout := UiLayout.build_from_bytes("shell/main", {"main.bin": main_bytes})
	var expected_main := {
		"Background": [0, 0, 800, 600],
		"Play": [302, 161, 188, 78],
		"Settings": [237, 240, 332, 93],
		"Update": [164, 328, 470, 98],
		"Credits": [19, 500, 310, 91],
		"Quit": [567, 496, 188, 91],
	}
	for wname: String in expected_main:
		var w := _widget_by_name(main_layout, wname)
		check(not w.is_empty(), "Main.bin widget %s present" % wname)
		if not w.is_empty():
			check_eq(w["position_source"], "bin", "Main.bin %s comes from .bin" % wname)
			_check_rect_near(w["rect"], expected_main[wname], "Main %s" % wname)
	# Also verify hovered Update button position from q2.png (hover art is wider/shifted from normal).
	var update_w := _widget_by_name(main_layout, "Update")
	_check_rect_near(((update_w["states"] as Dictionary)["hover"] as Dictionary)["rect"], [134, 333, 555, 114], "Main Update hover")
	check_eq(((update_w["states"] as Dictionary)["normal"] as Dictionary)["image"], "main.bin/7.png", "Main Update normal image")
	check_eq(((update_w["states"] as Dictionary)["hover"] as Dictionary)["image"], "main.bin/8.png", "Main Update hover image")

	# 2. PlaySelect (verified against play.png, tolerance 0 px — decoded directly from PlaySelect.bin).
	var play_bytes := FileAccess.get_file_as_bytes(root.path_join("Data/UI/SHELL/PlaySelect/PlaySelect.bin"))
	var play_layout := UiLayout.build_from_bytes("shell/playselect", {"playselect.bin": play_bytes})
	_check_rect_near(_widget_by_name(play_layout, "Back")["rect"], [23, 501, 202, 84], "PlaySelect Back")
	_check_rect_near(_widget_by_name(play_layout, "Challenge")["rect"], [122, 175, 549, 78], "PlaySelect Challenge")
	_check_rect_near(_widget_by_name(play_layout, "InstantAction")["rect"], [155, 262, 501, 74], "PlaySelect InstantAction")
	_check_rect_near(_widget_by_name(play_layout, "LoadGame")["rect"], [217, 334, 381, 92], "PlaySelect LoadGame (cropped src)")
	_check_rect_near(_widget_by_name(play_layout, "Tutorial")["rect"], [237, 413, 330, 99], "PlaySelect Tutorial")

	# 3. LoadGame (verified against load.png, tolerance 0 px — decoded directly from LoadGame.bin).
	var load_bytes := FileAccess.get_file_as_bytes(root.path_join("Data/UI/SHELL/LOADGAME/LoadGame.bin"))
	var load_layout := UiLayout.build_from_bytes("shell/loadgame", {"loadgame.bin": load_bytes})
	_check_rect_near(_widget_by_name(load_layout, "Start")["rect"], [530, 500, 247, 88], "LoadGame Start")
	_check_rect_near(_widget_by_name(load_layout, "Back")["rect"], [20, 501, 218, 86], "LoadGame Back")
	_check_rect_near(_widget_by_name(load_layout, "hilite")["rect"], [399, 154, 362, 35], "LoadGame hilite")

	# 4. In-game HUD (verified against ent1.png, pots.png, tt_pause.png, ev10.png, tolerance 0 px).
	var hud_bytes := FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/HUD/hud.bin"))
	var nav_bytes := FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/HUD/NAV_BOX/nav_box.bin"))
	var hud_layout := UiLayout.build_from_bytes("ingameui/hud", {
		"hud.bin": hud_bytes,
		"nav_box/nav_box.bin": nav_bytes,
	})
	var expected_hud := {
		"bg_left": [0, 0, 255, 49],
		"bg_center": [323, 0, 153, 67],
		"bg_right": [545, 0, 255, 49],
		"StucturesButton": [7, 5, 40, 40],
		"ObjectsButton": [56, 5, 40, 40],
		"LandscapeButton": [105, 5, 40, 40],
		"PathsButton": [155, 5, 40, 40],
		"HireStaffButton": [204, 5, 40, 40],
		"StaffStatsButton": [556, 5, 40, 40],
		"StudentStatsButton": [605, 5, 40, 40],
		"StructureStatsButton": [654, 5, 40, 40],
		"GraphsButton": [704, 5, 40, 40],
		"SaveButton": [753, 5, 40, 40],
		"startray": [346, 39, 107, 21],
		"bg_left_bot": [0, 487, 137, 113],
		"bg_center_bot": [137, 528, 474, 72],
		"bg_right_bot": [611, 449, 189, 151],
		"pause": [198, 567, 41, 30],
		"newspaper": [244, 561, 44, 39],
		"ObjectivesButton": [470, 565, 33, 32],
		"HistoryButton": [529, 565, 34, 31],
		"FocusInactive": [565, 566, 34, 31],
		"reportcard": [623, 464, 174, 130],
		"expand": [780, 580, 18, 18],
		"trash": [698, 347, 92, 92],
	}
	for wname: String in expected_hud:
		var w := _widget_by_name(hud_layout, wname, "hud.bin")
		check(not w.is_empty(), "hud.bin widget %s present" % wname)
		if not w.is_empty():
			_check_rect_near(w["rect"], expected_hud[wname], "HUD %s" % wname)
	# Speed radio buttons (1x, 2x, 4x)
	var radial_w := _widget_by_name(hud_layout, "radial", "hud.bin")
	check_eq(radial_w.get("instances", []), [[147, 580, 13, 13], [163, 580, 13, 13], [179, 580, 13, 13]], "HUD 1x/2x/4x speed radials")
	# Nav box background sits on bottom-left corner
	var nav_bg := _widget_by_name(hud_layout, "background", "nav_box/nav_box.bin")
	_check_rect_near(nav_bg["rect"], [0, 487, 137, 113], "HUD nav_box background")

	# 5. Build menu group column & icon row (verified against ent1.png, b3.png, tolerance 0 px).
	var build_layout := UiLayout.build_from_bytes("ingameui/buildmenu", {
		"_buildmenu.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/BUILDMENU/_buildmenu.bin")),
		"_builddialog.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/BUILDMENU/_builddialog.bin")),
		"icons/icons.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/BUILDMENU/ICONS/icons.bin")),
	})
	_check_rect_near(_widget_by_name(build_layout, "academic_button", "_buildmenu.bin")["rect"], [5, 49, 42, 41], "Build academic_button")
	_check_rect_near(_widget_by_name(build_layout, "toilet_button", "_buildmenu.bin")["rect"], [5, 254, 42, 41], "Build toilet_button")
	_check_rect_near(_widget_by_name(build_layout, "Fun_MiniGolf", "icons/icons.bin")["rect"], [130, 175, 42, 35], "Build Fun_MiniGolf")
	_check_rect_near(_widget_by_name(build_layout, "close", "_builddialog.bin")["rect"], [395, 97, 22, 20], "Build dialog close")

	# 6. Staff menu & Hire card (verified against r1.png, r2.png, tolerance 0 px).
	var hire_layout := UiLayout.build_from_bytes("ingameui/hiremenu", {
		"_hiremenu.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/HIREMENU/_hiremenu.bin")),
		"_hiredialog.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/HIREMENU/_hiredialog.bin")),
	})
	_check_rect_near(_widget_by_name(hire_layout, "teacher_button", "_hiremenu.bin")["rect"], [202, 49, 42, 41], "Hire teacher_button")
	_check_rect_near(_widget_by_name(hire_layout, "Havok_Button", "_hiremenu.bin")["rect"], [202, 336, 42, 41], "Hire Havok_Button")
	_check_rect_near(_widget_by_name(hire_layout, "dialog", "_hiredialog.bin")["rect"], [243, 90, 155, 269], "Hire dialog")
	_check_rect_near(_widget_by_name(hire_layout, "close", "_hiredialog.bin")["rect"], [367, 97, 22, 20], "Hire dialog close")
	_check_rect_near(_widget_by_name(hire_layout, "faces", "_hiredialog.bin")["rect"], [261, 121, 117, 89], "Hire dialog faces")
	var hire_btn := _widget_by_name(hire_layout, "hire", "_hiredialog.bin")
	_check_rect_near(hire_btn["rect"], [274, 327, 94, 30], "Hire dialog hire hit rect")
	_check_rect_near(((hire_btn["states"] as Dictionary)["hover"] as Dictionary)["rect"], [294, 331, 54, 22], "Hire dialog hire hover rect")

	# 7. Bankruptcy dialog (verified against q1.png, tolerance 0 px).
	var bank_layout := UiLayout.build_from_bytes("ingameui/bankrupcywarning", {
		"bankrupcywarning.bin": FileAccess.get_file_as_bytes(root.path_join("Data/UI/INGAMEUI/BANKRUPCYWARNING/bankrupcywarning.bin")),
	})
	_check_rect_near(_widget_by_name(bank_layout, "Background0")["rect"], [252, 184, 296, 232], "Bankruptcy Background0")
	_check_rect_near(_widget_by_name(bank_layout, "Quit")["rect"], [256, 381, 51, 31], "Bankruptcy Quit")
	_check_rect_near(_widget_by_name(bank_layout, "Continue")["rect"], [446, 382, 97, 29], "Bankruptcy Continue")
