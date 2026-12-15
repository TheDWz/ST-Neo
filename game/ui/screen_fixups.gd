# SPDX-License-Identifier: GPL-3.0-or-later
class_name ScreenFixups
extends RefCounted
## Everything screen-specific about the original's screens, kept out of UiScreen: layout-entry fixes,
## draw order, text styling, and where each anchored screen pins to the window. UiScreen calls these
## hooks with the screen key and never names a screen itself.

enum Anchor { LETTERBOX, TOP_LEFT, TOP_RIGHT, BOTTOM_RIGHT, BANDS }

const _SHELL_ROW_HEIGHT := 36
## Selectable rows of each notebook list: Instant Action's three maps, and the saved games that fit.
const _HIGHLIGHT_ROWS := {"shell/instantaction": 3, "shell/loadgame": 8, "ingameui/savedialog": 7,
		"shell/challenge": 8}
## Where the Challenge screen's check marks sit in a row: at its right end (the original's spot isn't measured).
const _CHECK_AT := Vector2(721, 156)
const STATS_LIST_ROWS := 10
const _STATS_ROW_HEIGHT := 17
const _STATS_LIST_SCREENS := [
	"ingameui/allbuildingsmenu", "ingameui/allstaffmenu", "ingameui/allstudentsmenu",
]
const _BOTTOM_RIGHT_SCREENS := [
	"ingameui/buildingstats", "ingameui/decorationstats", "ingameui/staffstats",
	"ingameui/studentstats", "ingameui/commandstudentmenu",
]
const _GRAPHS_SCREENS := ["ingameui/graphsmenu", "ingameui/financesmenu", "ingameui/graphsdialog"]
const _TOP_LEFT_SCREENS := [
	"ingameui/buildmenu", "ingameui/hiremenu", "ingameui/havokmenu", "ingameui/spawnstudentmenu",
	"ingameui/objectsmenu", "ingameui/pathsmenu",
]
## Screens pinned by band (the rest of the anchored ones), and where their pieces split into left,
## centre and right (canvas x of the centre piece's left and right edges, for the top and the bottom
## half). From the HUD's measured bars.
const _BAND_SCREENS := ["ingameui/hud", "ingameui/optionsmenu", "ingameui/fullscreenviewport"]
const ANCHOR_BANDS := {
	"ingameui/hud": {"top": [323, 545], "bottom": [137, 611]},
	"ingameui/fullscreenviewport": {"top": [400, 400], "bottom": [400, 400]},  # left and right corners only
}
## The full-screen interior frame's art and the margins (left, top, right, bottom; measured on the art) that keep
## their size while the border stretches along the window's edges. The camera button sits in the corner block.
const _FRAME_ART := "800x600"
const _FRAME_MARGINS := Vector4(74, 19, 8, 63)
## The HUD's bottom bar art, narrowest first. The original ships the two wider ones for 1024- and
## 1280-wide windows (they fill the gap between the side pieces exactly) but its layout never places them.
const _BOTTOM_BARS := ["bg_center_bot", "bg_center_bot2", "bg_center_bot3"]
## The HUD bar's text fields (ticker, day, students) and how much wider than the layout's box each is made: the
## students count overruns its box from 3 digits and the label clips, so it gets room.
const _HUD_BAR_TEXT_EXTRA_WIDTH := {"ticker": 0, "day": 0, "students": 8}
## Their font size: with 1 px letter spacing these match the original's ink width and height (the layout's 18 and 16
## drew the text 2 px taller and tighter than the original's).
const _HUD_BAR_TEXT_SIZE := {"ticker": 16, "day": 14, "students": 14}
## How far up each moves from the layout's y so its capitals start on the original's row.
const _HUD_BAR_TEXT_RAISE := {"ticker": 3, "day": 2, "students": 2}
const _HUD_ZOOM_IMAGES := {
	"zoom_in_z1": [9, 10], "zoom_in_z2": [7, 8],
	"zoom_out_z0": [0, 6], "zoom_out_z1": [4, 5],
}

## The widgets a pad highlight moves through on each menu (PadMenus), so it skips the decorative art. A name ending in
## "*" stands for every button whose name starts with the rest ("*" alone: every button).
const PAD_ITEMS := {
	"ingameui/buildmenu": ["academic_button", "admin_button", "athletic_button", "fun_button", "food_button",
			"toilet_button", "Acad_*", "Admin_*", "Athletic_*", "Fun_*", "Food_*", "Rest_*", "locked_icon",
			"build_small", "build_med", "build_large", "locked_size", "build_button"],
	"ingameui/hiremenu": ["teacher_button", "coach_button", "food_button", "maintainance_button", "janitor_button",
			"landscaper_button", "scroll_left", "scroll_right", "hire", "close"],
	"ingameui/objectsmenu": ["fences", "fountains", "statues", "objects", "editSigns", "trees", "bushes", "*"],
	"ingameui/pathsmenu": ["Path1", "paths", "terrain", "dozer", "mode_box", "mode_brush", "mode_line", "mode_smart"],
	"ingameui/allstaffmenu": ["list", "principals", "teachers", "coaches", "janitors", "cafeteria", "maintainence",
			"landscapers", "highlight", "up", "down", "close"],
	"ingameui/allstudentsmenu": ["list", "averages", "thoughts", "highlight", "up", "down", "close"],
	"ingameui/buildinglistmenu": ["full_list", "academic_list", "athletic_list", "entertainment_list", "other_list"],
	"ingameui/allbuildingsmenu": ["highlight", "up", "down", "close"],
	"ingameui/graphsmenu": ["Summary", "History", "academic_button", "athletic_button", "morale_button",
			"obedience_button", "condition_button"],
	"ingameui/financesmenu": ["summary_close", "time_close"],
	"ingameui/graphsdialog": ["Close"],
	"ingameui/optionsmenu": ["save", "exit"],
	"ingameui/savedialog": ["save", "back", "hilite"],
}


## How `key` is placed in the window (LETTERBOX: scaled whole into it).
static func anchor(key: String) -> Anchor:
	if key in _TOP_LEFT_SCREENS:
		return Anchor.TOP_LEFT
	if key in _STATS_LIST_SCREENS or key in _GRAPHS_SCREENS or key == "ingameui/buildinglistmenu":
		return Anchor.TOP_RIGHT
	if key in _BOTTOM_RIGHT_SCREENS:
		return Anchor.BOTTOM_RIGHT
	return Anchor.BANDS if key in _BAND_SCREENS else Anchor.LETTERBOX


## The [left, right] canvas x of the centre band for a BANDS screen, or [] for the even thirds.
static func bands(key: String, bottom: bool) -> Array:
	return ANCHOR_BANDS.get(key, {}).get("bottom" if bottom else "top", [])


## True for layout art the retail game never places but ST-Neo still builds (UiScreen skips the rest).
static func keep_unused(key: String, wname: String) -> bool:
	return key == "ingameui/hud" and wname in _BOTTOM_BARS


## The name of the narrowest bottom-bar art that covers the HUD's bottom centre gap in `screen`'s window (the widest
## when none does; "" off the HUD). The art is wood around the original bar, so the overhang hides under
## the side pieces.
static func bottom_bar_art(screen) -> String:
	var bands := bands("ingameui/hud", true)
	if screen.screen_key != "ingameui/hud" or bands.is_empty() or screen.widget(_BOTTOM_BARS[0]) == null:
		return ""
	var gap: float = screen.visible_canvas_width() - UiScreen.CANVAS.x + float(bands[1]) - float(bands[0])
	var chosen := ""
	for n: String in _BOTTOM_BARS:
		var w: UiWidget = screen.widget(n)
		if w != null:
			chosen = n
			if w.size.x + 0.5 >= gap:
				break
	return chosen


## Before each placement: show the chosen bottom bar, centred on the original one (the gap's centre).
static func before_place(screen) -> void:
	if screen.screen_key == "ingameui/fullscreenviewport" and screen.widget(_FRAME_ART) != null:
		var frame: UiWidget = screen.widget(_FRAME_ART)
		frame.size = screen.size / screen._scale()
		frame.nine_margins = _FRAME_MARGINS
	var chosen := bottom_bar_art(screen)
	if chosen.is_empty():
		return
	var ref: UiWidget = screen.widget(_BOTTOM_BARS[0])
	for n: String in _BOTTOM_BARS:
		var w: UiWidget = screen.widget(n)
		if w != null:
			w.visible = n == chosen
			w.canvas_offset = Vector2(ref.canvas_origin.x + (ref.size.x - w.size.x) / 2.0, ref.canvas_origin.y) - w.canvas_origin


## True for the widget that covers the whole window (the full-screen interior's frame), from its top-left corner.
static func fills_window(key: String, name: String) -> bool:
	return key == "ingameui/fullscreenviewport" and name == _FRAME_ART


## True for a widget or text field that stays letterboxed on a wide, anchored screen.
static func letterboxed(name: String) -> bool:
	return name in ["pause_overlay", "pause_subtitle"]


## The layout entry `wname` of `key` as the original draws it. May rename it (via entry["name"]);
## `widgets` is the screen's whole widget list.
static func fix_entry(key: String, wname: String, e: Dictionary, widgets: Array) -> Dictionary:
	if key == "ingameui/hud":
		return _hud_entry(e, wname)
	if wname == "hilite" and key in _HIGHLIGHT_ROWS:
		return _list_highlights(e, _HIGHLIGHT_ROWS[key])
	if key == "shell/challenge" and wname == "Check":
		e = e.duplicate()
		var rows: Array = []
		for i in _HIGHLIGHT_ROWS[key]:
			rows.append([_CHECK_AT.x, _CHECK_AT.y + i * _SHELL_ROW_HEIGHT])
		e["instances"] = rows
		return e
	if key == "ingameui/buildmenu":
		if wname == "slidebutton":
			return _build_slideout(e, widgets)
		if wname == "build_small":
			return _repeat_menu_entry(e, wname, 2)  # A/B vending machines share the small icon.
		if wname == "locked":
			match e["container"]:
				"_builddrop.bin":
					return _repeat_menu_entry(e, "locked_size", 3)
				"_buildslideout.bin":
					return _repeat_menu_entry(e, "locked_icon", 10)
	elif key == "ingameui/objectsmenu":
		if String(e.get("container", "")) == "_plantsslideout.bin":
			if wname in ["button_caddy", "nubright"]:
				wname = "plant_" + wname  # The objects slideout uses the same names.
				e = e.duplicate()
				e["name"] = wname
			if wname == "plant_button_caddy":
				e = _repeat_menu_entry(e, wname, 9)
			elif wname == "dropbutton":
				e = _repeat_menu_entry(e, wname, 3)
			elif e.get("kind") == "button":
				e = _repeat_menu_entry(e, wname, 2)  # A family's row icon reappears in its dropdown.
		elif wname == "button_caddy":
			e = _repeat_menu_entry(e, wname, 10)
	elif key == "ingameui/hiremenu" and String(e.get("container", "")) == "_hiredialog.bin":
		if wname == "faces":
			e = e.duplicate()
			e["kind"] = "variants"  # UIFaceID indexes these frames in record order.
		elif wname == "nub":
			e = e.duplicate()
			e["name"] = "candidate_nub"
	elif key in _STATS_LIST_SCREENS and wname == "highlight":
		return _stats_list_highlights(e)
	elif (key == "ingameui/studentstats" and wname == "background") \
			or (key == "ingameui/allstudentsmenu" and wname == "dialog_background"):
		e = e.duplicate()
		e["kind"] = "variants"
	elif key == "ingameui/studentstats" and wname == "graph":
		e = e.duplicate()
		# Four stat bars followed by the six bars on the personality page.
		var rows: Array = e["instances"].duplicate()
		var rect: Array = e["rect"]
		for i in 6:
			rows.append([rect[0], int(rect[1]) + 38 * i, rect[2], rect[3]])
		e["instances"] = rows
	return e


## The text fields that stand for layout text `t` on `key` (the original packs two lists into one).
static func fix_text(key: String, t: Dictionary) -> Array[Dictionary]:
	if key == "ingameui/newspapermenu" and t["name"] in ["headline_col1", "headline_col3", "article_col1", "article_col3"]:
		return _newspaper_text(t)
	if key == "shell/tutorial" and t["name"] == "dialog_text":
		# The Hint box's text: the layout has no field for it, so it sits in the box's green panel (measured
		# on the Hint art, not on a reference shot).
		var hint: Dictionary = t.duplicate()
		hint["name"] = "hint_text"
		hint["rect"] = [585, 370, 178, 48]
		hint["size"] = 13
		hint["color"] = "#0000cc"
		return [t, hint]
	if key == "ingameui/hud" and t["name"] in _HUD_BAR_TEXT_EXTRA_WIDTH:
		# The layout's 20 px boxes grow to a Label's 23 px minimum, which put the text below the original's baseline
		# (measured on the HUD's ink); the text also starts 1 px right of the original's.
		var bar: Dictionary = t.duplicate()
		var r: Array = t["rect"]
		bar["rect"] = [int(r[0]) - 1, int(r[1]) - int(_HUD_BAR_TEXT_RAISE[t["name"]]),
				int(r[2]) + int(_HUD_BAR_TEXT_EXTRA_WIDTH[t["name"]]), 23]
		bar["size"] = _HUD_BAR_TEXT_SIZE[t["name"]]
		bar["spacing"] = 1
		return [bar]
	if key != "ingameui/buildingstats" or t["name"] != "occupants":
		return [t]
	var students: Dictionary = t.duplicate()
	students["name"] = "student_occupants"
	var rect: Array = t["rect"]
	students["rect"] = [rect[0], int(rect[1]) + 77, rect[2], 116]
	t = t.duplicate()
	t["rect"] = [rect[0], int(rect[1]) + 3, rect[2], 54]
	return [students, t]


# The paper's side columns hold two stories each (the second headline's capitals start at y 184 on the
# left and 254 on the right, measured; its article 22 px lower), the layout only one: the first story's
# article stops above the rule over the second headline.
static func _newspaper_text(t: Dictionary) -> Array[Dictionary]:
	var caps_y := 184 if String(t["name"]).ends_with("col1") else 254
	var rect: Array = t["rect"]
	var second := t.duplicate()
	second["name"] = String(t["name"]) + "b"
	var first := t.duplicate()
	if String(t["name"]).begins_with("headline"):
		second["rect"] = [rect[0], caps_y - 7, rect[2], rect[3]]
	else:
		first["rect"] = [rect[0], rect[1], rect[2], caps_y - 8 - int(rect[1])]
		second["rect"] = [rect[0], caps_y + 22, rect[2], int(rect[1]) + int(rect[3]) - caps_y - 22]
	return [first, second]


## Per-field label styling, once the label has its font.
static func style_text(key: String, field: String, label: Label) -> void:
	if field in ["save_list_rows", "challenge_list_rows"] or (key == "shell/instantaction" and field == "map_list_rows"):
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var font_height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
		label.add_theme_constant_override("line_spacing", _SHELL_ROW_HEIGHT - roundi(font_height))
	if key == "shell/creditsscreen" and field == "credits_scroll":
		label.add_theme_color_override("font_outline_color", Color("#87432a"))
		label.add_theme_constant_override("outline_size", 3)
	if key == "ingameui/hud" and field in ["reportcard_percents", "reportcard_grades"]:
		label.add_theme_constant_override("line_spacing", 16 - roundi(label.get_theme_font("font").get_height(16)))
	if key == "ingameui/hud" and field == "tooltip":
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 2)
	if key in _STATS_LIST_SCREENS and field == "list_rows":
		_text_row_pitch(label, _STATS_ROW_HEIGHT)
	if key in _STATS_LIST_SCREENS and field == "thoughts_rows":
		# The original wraps long thoughts onto a second line at a tighter pitch.
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_text_row_pitch(label, 14)
	if key == "ingameui/staffstats" and field == "comments":
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Measured line pitches of the original's wrapped small text.
	if key == "ingameui/newspapermenu" and field.begins_with("article_col"):
		_text_row_pitch(label, 14)
	if (key == "ingameui/objectives" and field.begins_with("description")) or field == "card_description":
		_text_row_pitch(label, 11)
	if key == "ingameui/commandstudentmenu" and field == "command_rows":
		_text_row_pitch(label, 21)
	if key == "ingameui/financesmenu" and (field.ends_with("_labels") or field.ends_with("_values")):
		_text_row_pitch(label, 13)
	if field in ["occupants", "student_occupants"]:
		_text_row_pitch(label, 16)
	if key == "shell/tutorial" and field == "dialog_text":
		_text_row_pitch(label, 13)


## Draw order fixes once all widgets exist.
static func after_build(screen) -> void:  # untyped: UiScreen refers to this class, so no cycle
	var key: String = screen.screen_key
	if key == "ingameui/decorationstats" and screen.widget("background") != null:
		screen.move_child(screen.widget("background"), 0)
	if key == "ingameui/pathsmenu":
		for panel in ["LawnBackground", "PathBackground"]:
			if screen.widget(panel) != null:
				screen.move_child(screen.widget(panel), 0)
	if key == "ingameui/hud" and screen.widget("stars") != null and screen.widget("startray") != null:
		screen.move_child(screen.widget("startray"), screen.widget("stars").get_index())
	if key == "ingameui/hud" and screen.widget(_BOTTOM_BARS[0]) != null:
		# The wider bars are layout-last, so they'd cover the bar's buttons; they're background art, drawn under the
		# side pieces (a bar wider than the gap tucks its wood under them).
		for n: String in _BOTTOM_BARS.slice(1):
			var bar: Control = screen.widget(n)
			if bar != null:
				var left: Control = screen.widget("bg_left_bot")
				screen.move_child(bar, left.get_index() if left != null else screen.widget(_BOTTOM_BARS[0]).get_index() + 1)
				bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if key.begins_with("shell/"):
		_order_shell_art(screen)


static func _text_row_pitch(label: Label, pitch: int) -> void:
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var height := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	label.add_theme_constant_override("line_spacing", pitch - roundi(height))


static func _order_shell_art(screen) -> void:
	var background: Control = screen.widget("Background")
	if background == null:
		background = screen.widget("background")
	if background != null:
		screen.move_child(background, 0)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if screen.screen_key == "shell/tutorial":
		# Moving to the end in this order keeps the layout order of the overlays (drop-downs and the
		# building card stay above the slideout) and puts the arrow and hint above all of them.
		for wname: String in ["arrow", "hint", "dialog", "next", "prev", "quit"]:
			if screen.widget(wname) != null:
				screen.move_child(screen.widget(wname), -1)
		var dialog: Control = screen.widget("dialog")
		if dialog != null:
			dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE


# Importer 9 supplies alternating highlight/normal trays, each with all or no stars filled.
# Derive ten half-star fill levels from the normal gold tray over the empty tray.
static func _hud_entry(entry: Dictionary, wname: String) -> Dictionary:
	if wname == "stars" and entry.get("frames", []).size() == 10:
		var fill: Dictionary = entry["frames"][1]
		var frames: Array[Dictionary] = []
		for i in 10:
			var frame: Dictionary = fill.duplicate(true)
			for layer: Dictionary in frame["layers"]:
				for field in ["rect", "src"]:
					layer[field][2] = roundi(float(layer[field][2]) * (i + 1) / 10.0)
			frames.append(frame)
		entry = entry.duplicate()
		entry["frames"] = frames
	elif wname == "background":
		entry = entry.duplicate()
		entry["kind"] = "variants"
	elif wname == "reportcard":
		entry = entry.duplicate()
		entry["kind"] = "button"  # The card itself is the alpha-tested hit area.
		entry.erase("states")
	elif wname.begins_with("rotate_") and wname.ends_with("_over"):
		entry = entry.duplicate(true)
		entry["states"]["normal"] = {}  # All three source frames are highlights.
	elif _HUD_ZOOM_IMAGES.has(wname):
		entry = entry.duplicate(true)
		var images: Array = _HUD_ZOOM_IMAGES[wname]
		var states := ["hover", "pressed"]
		for i in states.size():
			for layer: Dictionary in entry["states"][states[i]]["layers"]:
				layer["image"] = String(layer["image"]).get_base_dir().path_join("%d.png" % images[i])
	return entry


# The import has one highlight frame. The notebook lists repeat it on selectable rows, which have a 36 px
# pitch on the 800x600 canvas.
static func _list_highlights(entry: Dictionary, count: int) -> Dictionary:
	var button := entry.duplicate()
	var rect: Array = entry["rect"]
	button["kind"] = "toggle"
	button["hit_rect"] = rect
	button["frames"] = [{}, entry["frames"][0]]
	var rows: Array = []
	for i in count:
		rows.append([rect[0], int(rect[1]) + i * _SHELL_ROW_HEIGHT, rect[2], rect[3]])
	button["instances"] = rows
	return button


static func _stats_list_highlights(entry: Dictionary) -> Dictionary:
	var button := entry.duplicate()
	var rect: Array = entry["rect"]
	button["kind"] = "button"
	button["hit_rect"] = rect
	var art: Dictionary = entry["frames"][0]
	button["states"] = {"normal": {}, "hover": art, "pressed": art}
	var rows: Array = []
	for i in STATS_LIST_ROWS:
		rows.append([rect[0], int(rect[1]) + i * _STATS_ROW_HEIGHT, rect[2], rect[3]])
	button["instances"] = rows
	return button


# One caddy per icon. The academic row is the longest and supplies the column positions.
static func _build_slideout(entry: Dictionary, widgets: Array) -> Dictionary:
	var row := entry.duplicate()
	var rect: Array = entry["rect"]
	var columns: Array[int] = []
	for icon: Dictionary in widgets:
		if String(icon["name"]).begins_with("Acad_"):
			columns.append(int(icon["rect"][0]))
	columns.sort()
	var instances: Array = []
	for x in columns:
		instances.append([int(rect[0]) + x - columns[0], rect[1], rect[2], rect[3]])
	if not instances.is_empty():
		row["instances"] = instances
	return row


static func _repeat_menu_entry(entry: Dictionary, wname: String, count: int) -> Dictionary:
	var repeated := entry.duplicate()
	repeated["name"] = wname
	var instances := []
	instances.resize(count)
	instances.fill(entry["rect"])
	repeated["instances"] = instances
	return repeated


## The widgets of `screen` (a UiScreen) the pad highlight can rest on now: its PAD_ITEMS that are shown and enabled,
## every instance, in the list's order.
static func pad_items(screen) -> Array[UiWidget]:
	var out: Array[UiWidget] = []
	if not shown(screen):
		return out
	var seen := {}
	for item: String in PAD_ITEMS.get(screen.screen_key, []):
		var names: Array = [item]
		if item.ends_with("*"):
			var prefix := item.trim_suffix("*")
			names = screen.widget_names().filter(func(n: String) -> bool:
				return n.begins_with(prefix) and screen.widget(n).kind == "button")
		for wname: String in names:
			var i := 0
			var w: UiWidget = screen.widget(wname)
			while w != null:
				if w.visible and not w.disabled and not seen.has(w):
					seen[w] = true
					out.append(w)
				i += 1
				w = screen.widget(wname, i)
	return out


## Visible itself and in every parent (is_visible_in_tree is false outside a tree, as in the tests).
static func shown(item: CanvasItem) -> bool:
	var node: Node = item
	while node is CanvasItem:
		if not (node as CanvasItem).visible:
			return false
		node = node.get_parent()
	return true
