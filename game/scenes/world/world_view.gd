# gdlint: disable=max-file-lines
extends Control
## World browser tab: lets the user pick a scenario level, renders its terrain, sky, and fog
## inside a SubViewport with a GameCamera, and provides build mode, bulldozer, and a HUD.

## Emitted when the player presses Quit in an in-game dialog (such as bankruptcy loss).
signal quit_requested

const _IMPORT_DIR_ARG := "--import-dir="
const _GHOST_OK_COLOR := Color(0.2, 1.0, 0.2, 0.45)
const _GHOST_BAD_COLOR := Color(1.0, 0.2, 0.2, 0.45)
const _ERASE_KIND := "erase"
const _HUD_SCREEN := "ingameui/hud"
const AUTOSAVE_NAME := "autosave"
const _BuildMenu := preload("res://scenes/world/build_menu.gd")
const _HireMenu := preload("res://scenes/world/hire_menu.gd")
const _ObjectsMenu := preload("res://scenes/world/objects_menu.gd")
const _PathsMenu := preload("res://scenes/world/paths_menu.gd")
const _StatsPanels := preload("res://scenes/world/stats_panels.gd")
const _StatsLists := preload("res://scenes/world/stats_lists.gd")
const _GraphsMenu := preload("res://scenes/world/graphs_menu.gd")
const _INTERIOR_SCENE := preload("res://scenes/interior/interior_view.tscn")
const _REPORT_FIELDS := ["reportcard_percents", "reportcard_grades", "reportcard_total_grade"]
const _BannerHistoryDialog := preload("res://scenes/world/banner_history_dialog.gd")
const _AreYouSureDialog := preload("res://scenes/world/are_you_sure_dialog.gd")
const _BankruptcyDialog := preload("res://scenes/world/bankruptcy_dialog.gd")
const _NEWSPAPER_SCREEN := "ingameui/newspapermenu"
const _EVENT_DESCRIPTION_SCREEN := "ingameui/eventdescription"
## Vertical step of the HUD report card's five rows, from the card art's boxes.
const _HUD_REPORT_CARD_ROW_PITCH := 18
const _HUD_REPORT_CARD_ROWS := 5
const _OptionsMenu := preload("res://scenes/world/options_menu.gd")
const _SaveDialog := preload("res://scenes/world/save_dialog.gd")
const _ObjectivesDialog := preload("res://scenes/world/objectives_dialog.gd")
const _FullscreenViewport := preload("res://scenes/world/fullscreen_viewport.gd")
const _PadMenus := preload("res://scenes/world/pad_menus.gd")
const _PadBadges := preload("res://scenes/world/pad_badges.gd")
## The pad's menu groups (X: the top-left buttons, Y: the top-right ones) and its chords (d-pad down + X / Y).
const _PAD_GROUPS := {
	JOY_BUTTON_X: ["StucturesButton", "ObjectsButton", "LandscapeButton", "PathsButton", "HireStaffButton"],
	JOY_BUTTON_Y: ["StaffStatsButton", "StudentStatsButton", "StructureStatsButton", "GraphsButton", "SaveButton"],
}
const _PAD_CHORDS := {
	JOY_BUTTON_X: [["ObjectivesButton", 0], ["HistoryButton", 0], ["expand", 0]],
	JOY_BUTTON_Y: [["pause", 0], ["radial", 0], ["radial", 1], ["radial", 2], ["newspaper", 0]],
}
const _HUD_SPEEDS: Array[int] = [1, 2, 4]
const _HUD_POPUP_KEYS := {
	"StucturesButton": "Buildings", "ObjectsButton": "Objects", "LandscapeButton": "Landscape",
	"PathsButton": "Paths", "HireStaffButton": "Hire Staff", "StaffStatsButton": "Staff List",
	"StudentStatsButton": "Student List", "StructureStatsButton": "Building List", "GraphsButton": "Graphs",
	"SaveButton": "Options", "pause": "Pause Game", "newspaper": "Newspaper", "expand": "Full Screen",
	"ObjectivesButton": "View Objectives", "HistoryButton": "View Banner History",
}
const _HUD_HIDDEN_ART := [
	"FocusNormal", "FocusHighlight", "FocusDown", "NewspaperNormal", "NewspaperHighlight", "NewspaperDown",
	"ReportCardGreen", "ReportCardRed",
]
## Coupons the Events menu lists: one item per SchoolOffers.slots entry.
const _EVENT_SLOT_COUNT := 4
## How the School window words the staff types the original's data spells otherwise.
const _SCHOOL_JOBS := {"Food": "Lunch", "Maintainance": "Maintenance"}
# What the modern HUD's buttons do, as the original HUD widget that does the same.
# The modern HUD's buttons that open the original's screen. "options" and "staff" open modern windows instead.
const _MODERN_ACTIONS := {
	"newspaper": "newspaper", "finances": "GraphsButton", "objectives": "ObjectivesButton",
	"history": "HistoryButton",
}
## The five school events' names, by SchoolOffers event id, as the ticker and menu show them.
const EVENT_NAMES := {
	SchoolOffers.STAFF_MEETING: "Staff Meeting",
	SchoolOffers.TEACHER_CONFERENCE: "Teacher Conference",
	SchoolOffers.PEP_RALLY: "Pep Rally",
	SchoolOffers.SCIENCE_FAIR: "Science Fair",
	SchoolOffers.SCHOOL_DANCE: "School Dance",
}

## How a drag paints (the Paths menu's mode row): "brush" paints under the pointer as it goes; "line" (a straight
## line along the grid), "box" (a filled rectangle) and "smart" (a route round buildings that reuses paths) show the
## cells while dragging and paint them on release.
const PAINT_MODES: PackedStringArray = ["brush", "line", "box", "smart"]

## Our own line for the pause banner under touch (the original's text names the space bar). Not an imported string.
const _TAP_TO_CONTINUE := "tap to continue"
const _DAY1_MUSIC_DELAY := 20.0  # measured "about 20 s" after the Day 0 -> 1 change (docs/audio.md 2.4)
const _PAD_ICON_PX := 26.0
## Import directory holding terrain/ and scenario/; overridden by --import-dir=PATH when standalone.
var import_dir: String = "user://import"
var paint_mode := "brush"
## Writes the "autosave" save at every day change from Day 2 on (the shell turns it on; tests leave it off).
var autosave := false
## The connected pads' ids; tests replace it to fake a pad.
var connected_pads: Callable = Input.get_connected_joypads
var _level_select: OptionButton = null
var _top_bar: HBoxContainer = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var _rotate_left_button: Button = null
var _rotate_right_button: Button = null
var _status_label: Label = null
var _money_label: Label = null
var _day_label: Label = null
var _students_label: Label = null
var _stars_label: Label = null
var _staff_button: Button = null
var _report_card_button: Button = null
var _havoc_button: Button = null
var _havoc_menu: PopupMenu = null
var _events_button: Button = null
var _events_menu: PopupMenu = null
var _speed_buttons: Dictionary = {}  # speed (int) -> Button
var _speed_group: ButtonGroup = null
var _build_panel: BuildPanel = null
var _right_panel: VBoxContainer = null
var _building_info_panel: PanelContainer = null
var _building_name_label: Label = null
var _building_preview_interior: InteriorView = null
var _building_expand_button: Button = null
var _building_no_peeking_card: PanelContainer = null
var _building_inside_button: Button = null
var _building_close_button: Button = null
var _report_card_panel: ReportCardPanel = null
var _staff_panel: StaffPanel = null
var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _world: World = null
var _camera: GameCamera = null
var _interior_view: InteriorView = null
var _hud: UiScreen = null
var _hud_text: StringTable = null
var _ui_theme := ModernTheme.ORIGINAL
var _ui_theme_set := false
var _modern_hud: ModernHud = null
var _stories: ModStories = null  # the enabled mods' storylines for this school (null when there are none)
var _modern_day := -1  # the clock day _modern_day_money was taken on
var _modern_day_money := 0
var _modern_window_at := 0  # Time.get_ticks_msec() of the last refresh of the modern selection window
# the report window open in the modern HUD: "finances", "newspaper", "objectives", "history", "report" or "school"
var _modern_report := ""
var _modern_school_tab := 0  # the School window's open tab (0 Staff, 1 Students, 2 Buildings) ...
var _modern_school_pages: Array[int] = [0, 0, 0]  # ... and the filter chosen on each
var _modern_school_items: Array = []  # what its rows show, for "row:<i>"
var _modern_report_at := 0  # Time.get_ticks_msec() of the last refresh of that window
var _modern_news_shown := -1  # index in the news archive of the issue the modern newspaper shows
var _modern_news: SchoolNews = null  # the archive whose `issued` the modern newspaper listens to
var _news_texts: StringTable = null  # the newspaper's text tables, loaded when the modern newspaper first opens
var _news_stories: StringTable = null
var _modern_bankrupt := false  # the modern bankruptcy notice is the open dialog (it blocks the world, as the original)
var _school_title := ""
## Building and decoration names ("Portable_Math_Name" -> "Portable Math").
var _name_text: StringTable = null
var _build_screen: UiScreen
var _hire_screen: UiScreen
var _banner_history_screen: UiScreen
var _are_you_sure_screen: UiScreen
var _bankruptcy_screen: UiScreen
var _options_screen: UiScreen
var _save_screen: UiScreen
var _objectives_screen: UiScreen
var _fullscreen_screen: UiScreen
var _build_menu: _BuildMenu
var _hire_menu: _HireMenu
var _objects_screen: UiScreen
var _paths_screen: UiScreen
var _objects_menu: _ObjectsMenu
var _paths_menu: _PathsMenu
var _stats_panels: _StatsPanels
var _stats_lists: _StatsLists
var _world_sounds: WorldSounds
var _graphs_menu: _GraphsMenu
var _stats_preview: InteriorView
var _stats_preview_room := 0
var _follow_viewport: SubViewport
var _follow_camera: Camera3D
var _banner_history_dialog: _BannerHistoryDialog
var _are_you_sure_dialog: _AreYouSureDialog
var _bankruptcy_dialog: _BankruptcyDialog
var _options_menu: _OptionsMenu
var _save_dialog: _SaveDialog
var _objectives_dialog: _ObjectivesDialog
var _fullscreen_viewport: _FullscreenViewport
var _hud_hover: UiWidget = null
var _pad_menus: _PadMenus = null
var _pad_original_groups := {}  # the original HUD's pad groups and chords (PadMenus.groups / chords while it shows)
var _pad_original_chords := {}
var _hud_hover_seconds := 0.0
var _touch_bar: TouchBuildBar = null
var _touch_on_world := false  # the finger down began on the view, not on a HUD control
var _touch_press: InputEventMouseButton = null  # a touch's press, acted on when the finger lifts as a tap

var _touch_tip := false  # a long press asked for the HUD tooltip under the finger
var _focus_held := false  # the mouse is down on the lit Focus arrow
var _hud_report_card: Dictionary = {}
var _newspaper: NewspaperView = null
var _newspaper_resume_speed := 1

var _resume_speed := 1
var _hud_zoom_level := -1
var _bound := false
var _dir_set := false
var _resolved_import_dir := ""
var _levels: Array[Dictionary] = []
var _hovered := false
var _session: BuildSession = null
var _sim: SchoolSim = null
var _nav: NavGrid = null
var _crowd: Crowd = null
var _events_view: EventView = null
var _grounds_view: GroundsView = null
var _placing_def: BuildingDef = null
var _ghost: Node3D = null
var _ghost_mat: StandardMaterial3D = null  # decorations only: a building's ghost looks like the building
var _brackets: SelectionBrackets = null  # around the selected building or the building ghost
var _ghost_rot := 0
var _ghost_cell := Vector2i.ZERO
var _has_ghost_point := false
var _last_ground_point := Vector3.ZERO
var _hiring_candidate: Person = null
var _moving_staff: Person
var _moving_building := 0
var _hire_ghost: Node3D = null
var _hire_ghost_mat: StandardMaterial3D = null
var _bulldozing := false
var _paint_kind := ""
var _paint_style := 0
var _painting_stroke := false
var _has_last_paint_cell := false
var _last_paint_cell := Vector2i.ZERO
var _stroke_tiles := 0
var _stroke_cost := 0
var _stroke_refusal := ""
var _stroke_anchor := Vector2i.ZERO
var _stroke_to := Vector2i.ZERO
var _stroke_preview: Array[Vector2i] = []
var _last_day := -1
var _last_students := -1
var _last_stars_text := ""
var _selected_building_id := 0
var _interior_building_id := 0
var _level_name := ""  # unique name of the loaded level, which a save records
var _challenge: ChallengeRun = null
var _result_pause := false  # the game is paused for the challenge's result panel
var _music_emergency := false  # the emergency theme was asked for and nothing has called it off yet
var _pad_painting := false  # A is held while painting
var _pad_reticle: PadReticle = null
var _pad_panel: PadControlsPanel = null  # the original UI's controls panel, a child of the HUD
var _pad_popup_hidden := false  # B hid the controls popup; it comes back at the next pause
var _pad_popup: ModernWindow = null  # the modern UI's controls window, while it is up


var _pad_subtitle_icon: TextureRect = null  # the View icon in the pause banner's subtitle


func _ready() -> void:
	_bind()
	PadCursor.claims = _pad_menus.claims
	if not _ui_theme_set:  # a caller that chose a theme before the view entered the tree keeps it
		set_ui_theme(ModernTheme.setting(), ModernTheme.accent_setting())
	if not _dir_set:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with(_IMPORT_DIR_ARG):
				var val := arg.substr(_IMPORT_DIR_ARG.length())
				if not val.is_empty():
					import_dir = val
		set_import_dir(import_dir)


func _exit_tree() -> void:
	PadCursor.suspended = false  # the pad's pointer is the next screen's


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clear_hire_ghost()
		if _building_preview_interior != null and is_instance_valid(_building_preview_interior):
			_building_preview_interior.clear()
		if is_instance_valid(_stats_preview):
			_stats_preview.clear()
		if _interior_view != null and is_instance_valid(_interior_view):
			_interior_view.clear()
		if _crowd != null and is_instance_valid(_crowd):
			_crowd.clear()
		if _events_view != null and is_instance_valid(_events_view):
			_events_view.clear()
		if _grounds_view != null and is_instance_valid(_grounds_view):
			_grounds_view.clear()


func _process(delta: float) -> void:
	if _camera != null:
		_camera.pan_input_active = \
				not is_interior_open() and is_visible_in_tree() and _is_view_hovered() and not _is_text_focused()
		# a mouse parked at an edge would scroll a pad game
		_camera.edge_pan_active = not TouchInput.active and not PadGlyphs.active()
		_camera.pad_input_active = _pad_camera_active()
	_pad_follow_centre()
	step(delta)
	_sync_touch_bar()
	if _hud != null and _hud.is_visible_in_tree():
		_update_hud_tooltip(delta)


## Advances the clock, SchoolSim, Crowd, and HUD by `real_delta` real seconds (scaled by speed).
func step(real_delta: float) -> void:
	_bind()
	if _session == null:
		return
	var prev_total := _session.clock.total_seconds
	var prev_day := _session.clock.day
	var prev_time_of_day := _session.clock.time_of_day
	var waiting := not _session.clock.started
	_session.clock.advance(real_delta)
	_sync_music(prev_day, prev_time_of_day)
	var game_dt := _session.clock.total_seconds - prev_total
	if waiting:
		# The calendar waits for the first building, but banners and decorations still go on.
		game_dt = maxf(real_delta, 0.0) * _session.clock.speed
	if game_dt > 0.0:
		if _sim != null:
			_sim.advance(game_dt)
		if _crowd != null:
			_crowd.advance(game_dt)
		if _challenge != null and _challenge.tick(_sim):
			_on_challenge_finished()
	if _events_view != null:
		_events_view.advance(game_dt)
	if _grounds_view != null:
		_grounds_view.advance(game_dt)
	if is_interior_open():
		_interior_view.sync_occupants(game_dt)
	else:
		_sync_stats_preview()
		_sync_preview_occupants(game_dt)
	_refresh_hud()


# docs/audio.md 2.3-2.4: day 0 makes no calls. Day 1 is shifted: out at the change, in 20 s later, out after a
# break's length (30 s). From day 2 each day fades in at the change and out 30 s later. A disaster, a fire or food
# poisoning plays the emergency theme; the map's music comes back once all are over (fires and food poisoning end
# at the day end, when the burnt buildings and the sick are gone).
func _sync_music(prev_day: int, prev_time_of_day: float) -> void:
	var clock := _session.clock
	if clock.day >= 1:
		var since := -1.0 if clock.day != prev_day else prev_time_of_day
		var opens := _DAY1_MUSIC_DELAY if clock.day == 1 else 0.0
		var closes := opens + clock.break_length
		if clock.day == 1 and since < 0.0:
			Music.volume_fade_out()
		if since < opens and clock.time_of_day >= opens:
			Music.volume_fade_in()
		if since < closes and clock.time_of_day >= closes:
			Music.volume_fade_out()
	if _sim == null:
		return
	var emergency := not _sim.events.kind.is_empty() or not _sim.events.burning.is_empty() or _sim.health.outbreak()
	if emergency != _music_emergency:
		_music_emergency = emergency
		if emergency:
			Music.ff_music()
		else:
			Music.map_music(String(_world.get_settings().get("music", "")))


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _is_text_focused():
		return
	if handle_key_input(event):
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_touch_tip = false
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		if handle_pad_input(event):
			get_viewport().set_input_as_handled()
	# Take Space before a focused panel button can treat it as ui_accept.
	if event is InputEventKey and _is_space(event) and is_visible_in_tree() and not _is_text_focused():
		if handle_key_input(event):
			get_viewport().set_input_as_handled()


## Hands a pad event to the HUD's pad menus and the camera; View pauses and resumes as Space does.
## A pad event: a pad tool (placing, hiring, painting) takes its buttons first, then the menus. True if used.
func handle_pad_input(event: InputEvent) -> bool:
	_bind()
	if _modern_hud != null:
		_modern_hud.sync_pad_focus()
	var jb := event as InputEventJoypadButton
	var used := jb != null and _pad_button(jb)
	if not used:
		used = _pad_menus.handle(event)
	if used:
		PadCursor.wake()  # this node sees the event before PadCursor, and a used event never reaches it
	if jb != null and jb.button_index == JOY_BUTTON_BACK and is_visible_in_tree() and not _is_text_focused():
		var space := InputEventKey.new()
		space.keycode = KEY_SPACE
		space.pressed = jb.pressed
		handle_key_input(space)
	# The camera tracks pad state always and decides itself whether to act on it (pad_input_active).
	if _camera != null:
		_camera.pad_input_active = _pad_camera_active()
		_camera.handle_input(event)
	return used


func _pad_camera_active() -> bool:
	return not is_interior_open() and is_visible_in_tree() and not _is_text_focused() and not _pad_menus.busy()


## Handles world/interior shortcut keys (Escape, Space, Q/E). Returns true if consumed.
func handle_key_input(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	if (_bankruptcy_dialog != null and _bankruptcy_dialog.is_open()) or _modern_bankrupt_open() \
			or (_objectives_dialog != null and _objectives_dialog.is_forced()):
		return true
	var ke := event as InputEventKey
	# The newspaper is modal: Escape closes it and no other world key gets through.
	if is_newspaper_open():
		if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE):
			close_newspaper()
		return true
	if (_modern_report != "" and ke.pressed and not ke.echo
			and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE)):
		_close_modern_report()
		return true
	if _is_space(ke) and _session != null:
		if ke.pressed and not ke.echo:
			_toggle_pause()
		return true
	if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE):
		if _modern_hud != null and _modern_hud.dialog() != null:
			_modern_hud.close_dialog()
			return true
		if _are_you_sure_dialog != null and _are_you_sure_dialog.is_open():
			_are_you_sure_dialog.close()
			return true
		if _save_dialog != null and _save_dialog.is_open():
			_save_dialog.set_open(false)
			_sync_hud_menu_buttons()
			return true
		if (_options_menu != null and _options_menu.is_open()) \
				or (_objectives_dialog != null and _objectives_dialog.is_open()):
			_close_hud_dialogs()
			_sync_hud_menu_buttons()
			return true
		if _banner_history_dialog != null and _banner_history_dialog.is_open():
			_banner_history_dialog.set_open(false)
			_sync_hud_menu_buttons()
			return true
		if is_interior_open():
			close_interior()
			return true
		if _hiring_candidate != null:
			cancel_hire()
			return true
		if _moving_staff != null or _moving_building != 0:
			cancel_placement()
			return true
		if not _paint_kind.is_empty():
			end_paint()
			return true
		if _ghost != null or _bulldozing:
			cancel_placement()
			return true
		if _modern_active() and _modern_hud.category() != "":
			_modern_hud.close_card()
			return true
		if ([_build_screen, _hire_screen, _objects_screen, _paths_screen].any(
				func(m: UiScreen) -> bool: return m != null and m.visible)):
			_close_imported_menus()
			return true
		if _stats_panels != null and _stats_panels.close_commands():
			return true
		if _selected_building_id > 0 or (_stats_panels != null and _stats_panels.person != null):
			clear_building_selection()
			return true
		if _stats_lists != null and _stats_lists.close():
			return true
		if _graphs_menu != null and _graphs_menu.is_open():
			_graphs_menu.set_open(false)
			return true
		if _session != null and _hud_usable():
			if _modern_active():
				_open_modern_settings()
			else:
				_on_hud_widget_pressed("SaveButton", 0)
			return true
		return false
	if ke.pressed and not ke.echo and (ke.keycode == KEY_H or ke.physical_keycode == KEY_H) \
			and _hud_usable() and (_banner_history_dialog != null or _modern_active()) \
			and (_are_you_sure_dialog == null or not _are_you_sure_dialog.is_open()):
		_toggle_history()
		return true
	if ke.pressed and not ke.echo and (ke.keycode == KEY_L or ke.physical_keycode == KEY_L) and _modern_active() \
			and _modern_hud.dialog() == null and (_are_you_sure_dialog == null or not _are_you_sure_dialog.is_open()) \
			and (_save_dialog == null or not _save_dialog.is_open()):
		_toggle_modern_report("school")  # the modern HUD's School window (the original's lists have no key)
		return true
	if ke.pressed and not ke.echo and (ke.keycode == KEY_O or ke.physical_keycode == KEY_O) \
			and _hud_usable() and _objectives_dialog != null \
			and (_are_you_sure_dialog == null or not _are_you_sure_dialog.is_open()) \
			and (_save_dialog == null or not _save_dialog.is_open()):
		_toggle_objectives()
		return true
	if ke.pressed and not ke.echo and (ke.keycode == KEY_R or ke.physical_keycode == KEY_R) and _modern_active() \
			and _modern_hud.dialog() == null and (_are_you_sure_dialog == null or not _are_you_sure_dialog.is_open()) \
			and (_save_dialog == null or not _save_dialog.is_open()):
		_toggle_modern_report("report")  # the modern HUD's school report (the original has no R key)
		return true
	if ke.pressed and not ke.echo and (ke.keycode == KEY_F or ke.physical_keycode == KEY_F) and _hud_usable() \
			and focus_ticker_location():
		return true
	if is_interior_open():
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_Q or ke.physical_keycode == KEY_Q:
				_interior_view.prev_camera()
				return true
			if ke.keycode == KEY_E or ke.physical_keycode == KEY_E:
				_interior_view.next_camera()
				return true
		return false
	if ke.pressed and not ke.echo and _stats_panels != null:
		if ke.keycode == KEY_M or ke.physical_keycode == KEY_M:
			return _stats_panels.perform_action("move") or _stats_panels.perform_action("pickUp")
		if ke.keycode == KEY_BACKSPACE or ke.physical_keycode == KEY_BACKSPACE:
			return _stats_panels.perform_action("sell") or _stats_panels.perform_action("fire")
	if ke.pressed and not ke.echo and _hud_usable() and _hotkey(ke):
		return true
	if _camera == null or not _is_view_hovered():
		return false
	if ke.pressed and not ke.echo and (ke.keycode == KEY_Q or ke.keycode == KEY_E
			or ke.physical_keycode == KEY_Q or ke.physical_keycode == KEY_E):
		_camera.handle_input(event)
		return true
	return false


# The original's HUD letters: B Buildings, D Objects, T Landscape, P Paths, S Hire Staff, 1/2/3 the speeds. A modern
# HUD has Grounds for D (the decorations) and one Paths card: P opens it on Paths, T on Lawns.
func _hotkey(ke: InputEventKey) -> bool:
	if ((_are_you_sure_dialog != null and _are_you_sure_dialog.is_open())
			or (_save_dialog != null and _save_dialog.is_open())):
		return false
	var code := ke.keycode if ke.keycode != KEY_NONE else ke.physical_keycode
	if code >= KEY_1 and code <= KEY_3:
		_select_speed(_HUD_SPEEDS[code - KEY_1])
		return true
	var original: Dictionary = {KEY_B: "StucturesButton", KEY_D: "ObjectsButton", KEY_T: "LandscapeButton",
			KEY_P: "PathsButton", KEY_S: "HireStaffButton"}
	if not original.has(code):
		return false
	if not _modern_active():
		_on_hud_widget_pressed(original[code], 0)
		return true
	var category := _modern_hud.category()
	if code == KEY_B:  # opens the first building card, or closes the one that is open
		_modern_hud.open_category("academic" if category.is_empty() or category in ["grounds", ModernBuildModel.PATHS] \
				else category)
	elif code == KEY_S:
		_modern_hud.open_category(ModernBuildModel.STAFF)
	elif code == KEY_P or code == KEY_T:
		_modern_hud.open_category(ModernBuildModel.PATHS, 0 if code == KEY_P else 1)
	else:
		_modern_hud.open_category("grounds")
	return true


static func _is_space(key: InputEventKey) -> bool:
	return key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE


## Rescans <path>/terrain/levels.json and repopulates the level selector.
func set_import_dir(path: String) -> void:
	_bind()
	_dir_set = true
	import_dir = path
	_resolved_import_dir = _resolve_path(path)
	_world_sounds.setup(_resolved_import_dir)
	_clear_session()
	_world.clear_scenario()
	_load_imported_hud()
	_load_imported_newspaper()
	_levels = Scenario.levels(_resolved_import_dir)
	_rebuild_level_select()


## Selects and loads the level matching unique_name or display name (case-insensitive).
func select_level(unique_name: String) -> bool:
	_bind()
	var key := unique_name.strip_edges().to_lower()
	for i in _levels.size():
		var lvl := _levels[i]
		if String(lvl["unique_name"]).to_lower() == key or String(lvl["name"]).to_lower() == key:
			_level_select.select(i)
			return _load_level_at(i)
	return false


## Saves the school as `save_name` (SaveGame.dir). Returns OK or the error.
func save_game(save_name: String) -> Error:
	if _session == null or _sim == null or _crowd == null:
		return ERR_UNCONFIGURED
	var state := {"session": _session.to_dict(), "sim": _sim.to_dict(), "crowd": _crowd.to_dict()}
	if _challenge != null:
		state["challenge"] = _challenge.to_dict()
	if _stories != null:
		state["stories"] = _stories.to_dict()
	var mod_states := Mods.save_states()
	if not mod_states.is_empty():
		state["mods"] = mod_states
	return SaveGame.save(save_name, _level_name, _session.clock.day, _session.ledger.money,
			_sim.students.size(), state, "", Mods.loaded_list())


## Starts the level `save` (a SaveGame.load_save() result) was made on and puts the saved school back in it.
## False if the level or a building is missing from this import (a fresh level may then be showing).
## With `challenge` the save is that challenge's starting school: day 0, its StartingCash, its objectives. A saved
## challenge game (a state with "challenge") resumes its challenge from the objective file the save names.
func load_game(save: Dictionary, challenge: ChallengeRun = null) -> bool:
	if not select_level(String(save["info"]["level"])):
		return false
	var state: Dictionary = save["state"]
	if state.has("sts"):  # converted from the original's .sts: its school goes onto the fresh level
		state = StsReader.to_state(state["sts"], _session, _sim, _crowd,
				challenge.starting_cash if challenge != null else -1)
		if state.is_empty():
			return false
	elif state.has("challenge"):
		challenge = ChallengeRun.from_dict(state["challenge"], _resolved_import_dir)
	# A save made with mods that are gone now: the player chose to load it anyway (Shell), so what came from them
	# is left out instead of refusing the save.
	var mods_gone := not Mods.missing_from(save["info"].get("mods", [])).is_empty()
	if not _session.from_dict(state["session"], mods_gone):
		return false
	_nav.refresh()
	_sim.from_dict(state["sim"])
	_crowd.from_dict(state["crowd"])
	if _stories != null:
		_stories.from_dict(state.get("stories", {}))
		for p: Dictionary in _stories.pending_popups():  # popups the save was waiting on
			_on_story_popup(p["story"], p["step"], p["title"], p["text"], p["choices"])
	Mods.load_states(state.get("mods", {}))
	# The archive restarts at every load (docs/newspaper.md): its one issue is dated to the loaded day.
	for issue in _sim.news.issues:
		issue["day"] = maxi(_session.clock.day, 1)
	_session.ground.flush()
	_grounds_view.sync_all()
	_on_money_changed(_session.ledger.money)
	_select_speed(_session.clock.speed)
	_on_staff_changed(null)
	_on_people_changed(null)
	# EventView restarts a saved disaster and its fires on its next advance(); 0 seconds makes that now.
	_events_view.advance(0.0)
	if not _sim.events.kind.is_empty():
		_world_sounds.disaster_started(_sim.events.kind)  # a saved disaster's sound restarts with it (fires: on tick)
	_refresh_havoc_menu()
	_refresh_events_menu()
	if _sim.bankrupt:
		_on_bankruptcy_changed(0)
	_set_challenge(challenge)
	if _session.dropped + _sim.dropped > 0:
		_sim.banners.ticker.show("Left out from missing mods: %d buildings, %d people." % [_session.dropped,
				_sim.dropped])
	return true


## Starts `run` on its own school (the import's converted .sts). False if the school or its level is missing.
func start_challenge(run: ChallengeRun) -> bool:
	_bind()
	var path := _resolved_import_dir.path_join("challenges/games").path_join(run.game + SaveGame.EXTENSION)
	var save := SaveGame.load_file(path)
	return not save.is_empty() and load_game(save, run)


## Opens a modern window over the school in either UI: the modern HUD's dialog, or over the Original UI in the
## player's modern theme (Chunky when none). For mod storylines and code mods (ModGame.open_window).
func open_mod_window(win: ModernWindow) -> void:
	if get_modern_hud() != null:
		_modern_hud.open_dialog(win)
		return
	var dim := ColorRect.new()
	dim.name = "ModWindow"
	dim.color = Color(0, 0, 0, 0.4)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	dim.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.import_dir = _resolved_import_dir
	win.closed.connect(dim.queue_free)
	win.minimum_size_changed.connect(func() -> void: win.size.y = 0.0)
	centre.add_child(win)
	var height := get_viewport_rect().size.y
	var scale := UiMetrics.scale_for(height, get_viewport_rect().size)
	var look := ModernTheme.setting()
	win.theme = ModernTheme.make(ModernTheme.ids[2] if look == ModernTheme.ORIGINAL else look,
			ModernTheme.accent_setting(), scale)
	win.set_compact(height / scale < ModernHud.SHORT_SCREEN_PX)
	win.max_height = height - 32.0 * scale


# The enabled mods' storylines (wiki: Storylines) start with the school: popups open here, newspaper stories go in
# the next issue, unlocks lift a building's prerequisites.
func _start_stories() -> void:
	var stories := ModStories.load_all(ModContent.mod_folders("stories"))
	for line in stories.errors:
		print("Stories: ", line)
	if stories.story_ids().is_empty():
		return
	_stories = stories
	_stories.school_name = _school_title
	_stories.popup_requested.connect(_on_story_popup)
	_stories.news_requested.connect(_sim.news.add_text)
	_session.unlocked_names = _stories.unlocked
	_stories.attach(_sim)


# A story asks the player to choose: a window with its choices, one under the other, and no close button.
func _on_story_popup(story_id: String, step_id: String, title: String, text: String,
		choices: PackedStringArray) -> void:
	var win := ModernWindow.new("Story", title, 420.0)
	win.name = "StoryPopup"
	(win.find_child("Close", true, false) as Control).visible = false
	var message := win.label(&"BodyLabel", text)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win.body.add_child(message)
	var labels := choices if not choices.is_empty() else PackedStringArray(["OK"])
	for i in labels.size():
		var btn := win.primary(labels[i]) if i == 0 else win.button(labels[i])
		btn.pressed.connect(func() -> void:
			win.closed.emit()
			if _stories != null:
				_stories.choose(story_id, step_id, i))
		win.body.add_child(btn)
	open_mod_window(win)


## The modern HUD, or null in the Original UI (for code mods: ModGame.hud()).
func get_modern_hud() -> ModernHud:
	return _modern_hud if _ui_theme != "original" else null


## The challenge being played, or null in Instant Action.
func get_challenge() -> ChallengeRun:
	return _challenge


func _set_challenge(run: ChallengeRun) -> void:
	_challenge = run
	_result_pause = false
	if run != null:
		run.apply_to(_sim)
	if _objectives_dialog != null:
		_objectives_dialog.set_challenge(run, _session.clock)


# The pass or fail panel opens by itself and the game waits for PLAY or QUIT.
func _on_challenge_finished() -> void:
	_close_imported_menus()
	_close_hud_dialogs()
	if _banner_history_dialog != null:
		_banner_history_dialog.set_open(false)
	if _are_you_sure_dialog != null:
		_are_you_sure_dialog.close()
	_close_modern_report()
	_select_speed(0)
	_result_pause = true
	if _objectives_dialog != null:
		_objectives_dialog.show_result()
		_sync_objectives_result()
	_sync_hud_menu_buttons()


func _on_objectives_play() -> void:
	if _result_pause:
		_result_pause = false
		_select_speed(_resume_speed)


## Returns the World node inside the SubViewport.
func get_world() -> World:
	_bind()
	return _world


## Returns the GameCamera node inside the SubViewport.
func get_camera() -> GameCamera:
	_bind()
	return _camera


## Returns the SubViewport rendering the active scenario.
func get_viewport_node() -> SubViewport:
	_bind()
	return _viewport


## Returns the active BuildSession for the loaded level, or null if no level is loaded.
func get_build_session() -> BuildSession:
	_bind()
	return _session


## Returns the active SchoolSim for the loaded level, or null if no level is loaded.
func get_school_sim() -> SchoolSim:
	_bind()
	return _sim


## Returns the active NavGrid for the loaded level, or null if no level is loaded.
func get_nav_grid() -> NavGrid:
	_bind()
	return _nav


## Returns the active Crowd node under World, or null if no level is loaded.
func get_crowd() -> Crowd:
	_bind()
	return _crowd


## Returns the active EventView node under World, or null if no level is loaded.
func get_event_view() -> EventView:
	_bind()
	return _events_view


## Returns the active GroundsView node under World, or null if no level is loaded.
func get_grounds_view() -> GroundsView:
	_bind()
	return _grounds_view


## Returns the InteriorView child used to display building interiors.
func get_interior_view() -> InteriorView:
	_bind()
	return _interior_view


## Returns the compact InteriorView used for the live preview inside the building info panel.
func get_preview_interior_view() -> InteriorView:
	_bind()
	if _stats_panels != null and _stats_panels.wants_preview() and _stats_preview != null:
		return _stats_preview
	return _building_preview_interior


## Returns true while the building info panel's live interior preview is visible and open.
func is_preview_interior_active() -> bool:
	return (_stats_preview != null and _stats_preview.visible) \
			or (_building_info_panel != null and _building_info_panel.visible and _building_preview_interior.visible)


## Returns true while the building info panel is showing the "No peeking" card.
func is_no_peeking_visible() -> bool:
	return _selected_building_id > 0 and _building_info_panel != null and _building_info_panel.visible \
			and _building_no_peeking_card != null and _building_no_peeking_card.visible


## Returns true while a building's interior view is open.
func is_interior_open() -> bool:
	return _interior_building_id > 0 and _interior_view != null and _interior_view.visible


## Returns the placed building id currently open in the interior view, or 0.
func get_interior_building_id() -> int:
	return _interior_building_id if is_interior_open() else 0


## Returns the currently selected placed building id, or 0.
func get_selected_building_id() -> int:
	return _selected_building_id


## Selects placed building `building_id`, showing its info panel and "Inside" button when it has
## an interior. Passing 0 or an unknown id clears the selection and returns false.
func select_building(building_id: int) -> bool:
	_bind()
	if _session == null or building_id <= 0:
		clear_building_selection()
		return false
	var def := _session.def_of(building_id)
	if def == null:
		clear_building_selection()
		return false
	clear_building_selection()
	_selected_building_id = building_id
	if not def.is_decoration:
		_show_brackets(_session.node_of(building_id))
	_world_sounds.building_selected(def)  # a list pick, a world click, a placement or a move alike (audio.md 4.3)
	if _stats_panels != null and _stats_panels.select_building(building_id, def):
		_stats_lists.set_selected(building_id)
		_sync_stats_preview()
		_sync_modern_window(true)
		return true
	_building_name_label.text = _building_display_name(def)
	var can_enter := InteriorView.has_interior(_resolved_import_dir, def)
	var preview_ok := false
	if can_enter:
		preview_ok = _building_preview_interior.open_building(_resolved_import_dir, def, _building_name_label.text)
		if preview_ok and _sim != null:
			_building_preview_interior.bind_sim(_resolved_import_dir, _sim, building_id, _crowd)
	else:
		_building_preview_interior.clear()
	_building_preview_interior.visible = preview_ok
	_building_expand_button.visible = preview_ok
	_building_no_peeking_card.visible = not preview_ok
	_building_inside_button.visible = can_enter
	_building_inside_button.disabled = not can_enter
	_building_info_panel.visible = true
	_sync_right_panel()
	return true


## Selects whatever placed building occupies the grid cell under ground point `p`.
## Returns the selected building id, or 0 if empty.
func select_building_at(p: Vector3) -> int:
	_bind()
	if _session == null:
		clear_building_selection()
		return 0
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	var id := _session.building_at(cell)
	if id <= 0:
		clear_building_selection()
		return 0
	return id if select_building(id) else 0


## Clears the selected building and hides its selection info panel.
func clear_building_selection() -> void:
	_bind()
	_selected_building_id = 0
	if _ghost == null:
		_show_brackets(null)
	if _stats_panels != null:
		_stats_panels.clear()
		_stats_lists.set_selected(null)
		_sync_stats_preview()
		_sync_modern_window(true)
	_building_preview_interior.clear()
	_building_preview_interior.visible = false
	_building_expand_button.visible = false
	_building_no_peeking_card.visible = false
	_building_info_panel.visible = false
	_sync_right_panel()


## Selects an active member of the school when their imported stats panel is available.
func select_person(person: Person) -> bool:
	if person == null or _sim == null or _stats_panels == null or not _stats_panels.has_person_panel(person):
		return false
	if not (person in _sim.staff or person in _sim.students):
		return false
	# A student speaks on a new selection only, not again while they stay selected (audio.md Q13).
	if not person.is_staff and not is_same(person, _stats_panels.person):
		_world_sounds.student_selected(person)
	clear_building_selection()
	_stats_panels.select_person(person)
	_stats_lists.set_selected(person)
	_sync_stats_preview()
	_sync_modern_window(true)
	return true


## Switches from the map viewport to the 3D interior view of placed building `building_id`.
## Returns false if the building does not exist or has no interior. The simulation keeps running.
func open_interior(building_id: int) -> bool:
	_bind()
	if _session == null or building_id <= 0:
		return false
	var def := _session.def_of(building_id)
	if def == null or not InteriorView.has_interior(_resolved_import_dir, def):
		return false
	cancel_placement()
	clear_building_selection()
	var title := _building_display_name(def)
	if not _interior_view.open_building(_resolved_import_dir, def, title):
		return false
	if _sim != null:
		_interior_view.bind_sim(_resolved_import_dir, _sim, building_id, _crowd)
	_interior_building_id = building_id
	_world_sounds.interior_opened(def)
	_build_panel.visible = false
	_viewport_container.visible = false
	_interior_view.visible = true
	if _fullscreen_viewport != null:
		_interior_view.set_top_bar_visible(false)
		_fullscreen_viewport.set_open(true)
	_sync_hud_visibility()
	if _camera != null:
		_camera.pan_input_active = false
		_camera.pad_input_active = false
	return true


## Closes the interior view and returns to the map with the world camera unchanged.
func close_interior() -> void:
	_bind()
	if _interior_building_id == 0 and not _interior_view.visible:
		return
	_interior_building_id = 0
	_world_sounds.interior_closed()
	_interior_view.clear()
	_interior_view.visible = false
	if _fullscreen_viewport != null:
		_interior_view.set_top_bar_visible(true)
		_fullscreen_viewport.set_open(false)
	_viewport_container.visible = true
	_build_panel.visible = _build_screen == null
	_sync_hud_visibility()
	_sync_objectives_result()  # a challenge that ended inside the interior


## Shows or hides the Staff hiring/management panel and syncs its HUD toggle button.
func set_staff_panel_visible(show_panel: bool) -> void:
	_bind()
	_staff_panel.visible = show_panel
	_staff_button.set_pressed_no_signal(show_panel)
	_sync_hud_menu_buttons()
	_sync_right_panel()


## Shows or hides the Report Card panel and syncs its HUD toggle button.
func set_report_card_visible(show_panel: bool) -> void:
	_bind()
	_report_card_panel.visible = show_panel
	_report_card_button.set_pressed_no_signal(show_panel)
	if show_panel and _sim != null:
		_report_card_panel.update_from_sim(_sim)
	_sync_right_panel()


## Starts a Create Havoc disaster of `kind` ("tornado", "earthquake" or "hurricane"). False for an
## unknown kind, while another disaster is under way, or when no level is loaded.
func create_havoc(kind: String) -> bool:
	_bind()
	if _sim == null:
		return false
	var kind_name := kind.strip_edges().to_lower()
	var ok := _sim.events.start(kind_name)
	_refresh_havoc_menu()
	return ok


## Returns the banners shown this session, newest first.
func get_ticker_history() -> PackedStringArray:
	return _sim.banners.ticker.history if _sim != null else PackedStringArray()


## The banner on the ticker now, "" when it is blank.
func get_ticker_text() -> String:
	return _sim.banners.ticker.current if _sim != null else ""


## Buys the coupon in `slot` for its price. On success the ticker names the event and the ledger's
## change signal refreshes the HUD money; a refused purchase (not enough money) leaves the coupon and
## says so. False for an empty slot or when nothing was bought.
func buy_event(slot: int) -> bool:
	_bind()
	if _sim == null or slot < 0 or slot >= _sim.offers.slots.size():
		return false
	var event_id := _sim.offers.slots[slot]
	if event_id == 0:
		_refresh_events_menu()
		_refresh_newspaper()
		return false
	var ok := _sim.offers.buy(slot)
	_refresh_events_menu()
	_refresh_newspaper()
	if not ok:
		_set_status("Not enough money.")
		return false
	_set_status("%s!" % String(EVENT_NAMES[event_id]))
	return true


## Opens the original's newspaper over the HUD and pauses the game, as the original does. False
## while no level is loaded or the newspaper layouts are missing.
func open_newspaper() -> bool:
	_bind()
	var modern := _modern_active()
	if (_newspaper == null and not modern) or _session == null:
		return false
	if is_newspaper_open():
		return true
	_newspaper_resume_speed = _session.clock.speed
	if _session.clock.speed != 0:
		_resume_speed = _session.clock.speed
	_session.clock.speed = 0
	if modern:  # under a modern theme the paper is a window of the modern HUD
		_modern_news_shown = _sim.news.issues.size() - 1 if _sim != null else -1
		_open_modern_report("newspaper")
	else:
		_newspaper.open(_sim.news if _sim != null else null, _sim.offers if _sim != null else null)
	_refresh_hud_speed(0)
	return true


## Closes the newspaper and resumes the speed the game ran at when it opened.
func close_newspaper() -> void:
	_bind()
	if _modern_report == "newspaper":
		_close_modern_report()  # resumes the game as it closes
		return
	if _newspaper == null or not _newspaper.is_open():
		return
	_newspaper.close()
	_resume_after_newspaper()


func _resume_after_newspaper() -> void:
	if _session != null:
		_session.clock.speed = _newspaper_resume_speed
		_refresh_hud_speed(_newspaper_resume_speed)
	_refresh_hud(true)


func is_newspaper_open() -> bool:
	return _modern_report == "newspaper" or (_newspaper != null and _newspaper.is_open())


## Returns the newspaper view, or null when the import has no newspaper layouts.
func get_newspaper() -> NewspaperView:
	return _newspaper


## Enters drop-to-hire mode for `candidate`, adding a translucent ghost under the World.
func begin_hire(candidate: Person) -> bool:
	_bind()
	if _session == null or _sim == null or _crowd == null or candidate == null or candidate.type == null:
		return false
	close_interior()
	clear_building_selection()
	_clear_ghost()
	_clear_paint()
	_clear_hire_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)
	_build_panel.clear_selection()

	var ghost := _crowd.duplicate_model_for(candidate.type)
	if ghost == null:
		ghost = Node3D.new()
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.6
		mi.mesh = cap
		mi.position = Vector3(0.0, 0.8, 0.0)
		ghost.add_child(mi)
	else:
		_pose_ghost_idle(ghost)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = _GHOST_OK_COLOR
	_apply_ghost_material(ghost, mat)

	ghost.name = "HireGhost"
	_world.add_child(ghost)
	_hiring_candidate = candidate
	_hire_ghost = ghost
	_hire_ghost_mat = mat

	var mid := _session.grid.corner_of(_session.grid.size / 2)
	var start := Vector3(mid.x, _world.ground_height(), mid.y)
	if _modern_theme_on():  # the lot's middle can be off screen: start under the view's centre
		var centre: Variant = _ground_point_at(_viewport.get_visible_rect().size * 0.5)
		if centre is Vector3 and _session.grid.in_bounds(_session.grid.cell_at(Vector2(centre.x, centre.z))):
			start = centre as Vector3
	set_hire_ground_point(start)
	var label_name := candidate.name if not candidate.name.is_empty() else candidate.type.type
	_status_label.text = "Drop %s (right-click to cancel)" % label_name
	return true


## Snaps the active hire ghost to the cell under `p` and tints it green/red by walkability.
func set_hire_ground_point(p: Vector3) -> void:
	_bind()
	if _session == null or _hiring_candidate == null or _hire_ghost == null:
		return
	if _modern_theme_on() and _status_label.text in ["blocked", BuildSession.refusal_text("blocked")]:
		_status_label.text = ""  # the bar's refusal goes once the ghost moves on
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	var centre := _session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	_hire_ghost.position = Vector3(centre.x, _world.ground_height(), centre.y)
	var walkable := _session.grid.in_bounds(cell) and _session.walkable(cell)
	if _hire_ghost_mat != null:
		_hire_ghost_mat.albedo_color = _GHOST_OK_COLOR if walkable else _GHOST_BAD_COLOR


## Drops the active hire candidate on `p` if its cell is walkable. Returns true on success.
func confirm_hire_at(p: Vector3) -> bool:
	_bind()
	if _session == null or _sim == null or _crowd == null or _hiring_candidate == null:
		return false
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	if not _session.grid.in_bounds(cell) or not _session.walkable(cell):
		_status_label.text = BuildSession.refusal_text("blocked")
		return false
	var candidate := _hiring_candidate
	var centre := _session.grid.corner_of(cell) + Vector2(0.5, 0.5)
	_crowd.set_next_hire_position(centre)
	_clear_hire_ghost()
	if not _sim.hire(candidate):
		return false  # the sim has put its refusal on the ticker
	var label_name := \
			candidate.name if not candidate.name.is_empty() else (candidate.type.type if candidate.type != null else "Staff")
	_set_status("Hired %s" % label_name)
	return true


## Cancels drop-to-hire mode and frees the hire ghost.
func cancel_hire() -> void:
	_bind()
	_clear_hire_ghost()
	_status_label.text = ""


## Fires `member` from SchoolSim and removes their on-screen node.
func fire_staff(member: Person) -> bool:
	_bind()
	if _sim == null or member == null or not _sim.staff.has(member):
		return false
	var label_name := member.name if not member.name.is_empty() else (member.type.type if member.type != null else "Staff")
	_sim.fire(member)
	_set_status("Fired %s" % label_name)
	return true


## Asks for confirmation (via the imported Are You Sure dialog when present) before firing `member`.
func request_fire_staff(member: Person) -> bool:
	_bind()
	if _sim == null or member == null or not _sim.staff.has(member):
		return false
	if _are_you_sure_dialog != null or _modern_theme_on():
		_ask_sure(fire_staff.bind(member))
		return true
	return fire_staff(member)


## Starts placing `def_id`, adding a translucent tinted ghost under the World.
func begin_placement(def_id: String) -> bool:
	_bind()
	if _session == null:
		return false
	var def := _session.catalog.get_def(def_id)
	if def == null or (_session.unlocks_enforced and not _session.missing_prerequisites(def).is_empty()):
		return false
	var glb := BuildingCatalog.glb_path(_resolved_import_dir, def.mesh_exterior)
	if glb.is_empty() or not FileAccess.file_exists(glb):
		return false
	var ghost := MeshBuilder.load_glb(glb)
	if ghost == null:
		return false

	close_interior()
	clear_building_selection()
	_clear_ghost()
	_clear_paint()
	_clear_hire_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)
	_build_panel.hide_path_styles()

	# The original draws a building's ghost as the building, with red or green corner brackets; decorations
	# get no brackets, so theirs keeps the tint.
	var mat: StandardMaterial3D = null
	if def.is_decoration:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = _GHOST_OK_COLOR
		_apply_ghost_material(ghost, mat)

	ghost.name = "PlacementGhost"
	_world.add_child(ghost)
	_ghost = ghost
	_ghost_mat = mat
	_placing_def = def
	_ghost_rot = 0

	var mid := _session.grid.corner_of(_session.grid.size / 2)
	set_ghost_ground_point(Vector3(mid.x, _world.ground_height(), mid.y))
	return true


## Snaps the active ghost's footprint centre to ground point `p`, tints it, and updates the status.
func set_ghost_ground_point(p: Vector3) -> void:
	_bind()
	if _session == null or _placing_def == null or _ghost == null:
		return
	_last_ground_point = p
	_has_ghost_point = true
	var fp := _session.footprint(_placing_def)
	var cell := _session.grid.cell_at(Vector2(p.x, p.z)) - fp.cell_size(_ghost_rot) / 2
	_ghost_cell = cell
	var planned := _session.plan(_placing_def, cell, _ghost_rot)
	_ghost.transform = planned["transform"] as Transform3D
	var reason := _session.check(_placing_def, cell, _ghost_rot, _moving_building)
	if _ghost_mat != null:
		_ghost_mat.albedo_color = _GHOST_OK_COLOR if reason.is_empty() else _GHOST_BAD_COLOR
	else:
		_show_brackets(_ghost, reason.is_empty())
	_status_label.text = BuildSession.refusal_text(reason)


## Rotates the active placement ghost 90 degrees and re-applies the last ground point.
func rotate_ghost() -> void:
	_bind()
	if _placing_def == null or _ghost == null:
		return
	_ghost_rot = (_ghost_rot + 1) % 4
	if _has_ghost_point:
		set_ghost_ground_point(_last_ground_point)


## Places the active building at the ghost's current cell. Returns its id, or 0 on failure.
func confirm_placement(keep_tool: bool) -> int:
	_bind()
	if _session == null or _placing_def == null or _ghost == null or not _has_ghost_point:
		return 0
	var reason := _session.check(_placing_def, _ghost_cell, _ghost_rot, _moving_building)
	if not reason.is_empty():
		_status_label.text = BuildSession.refusal_text(reason)
		_ui_sound("cannot_do")
		return 0
	if _moving_building != 0:
		var moved := _moving_building
		if not _session.relocate(moved, _ghost_cell, _ghost_rot):
			return 0
		_ui_sound("place_building")
		cancel_placement()
		select_building(moved)
		return moved
	var id := _session.place(_placing_def, _ghost_cell, _ghost_rot)
	if id <= 0:
		return 0
	_ui_sound("place_building")  # buildings and decorations alike (docs/audio.md Q7, measured)
	_world_sounds.building_selected(_placing_def)  # the original auto-selects a placed building (audio.md Q7)
	if keep_tool:
		set_ghost_ground_point(_last_ground_point)
	else:
		cancel_placement()
	return id


## Ends any active placement, hire, bulldoze, or ground-painting mode and frees the ghost.
func cancel_placement() -> void:
	_bind()
	_clear_ghost()
	_clear_paint()
	_clear_hire_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)
	_build_panel.clear_selection()
	_status_label.text = ""


## Activates bulldoze mode (cancelling any active placement ghost, hire, or ground painting).
func begin_bulldoze() -> void:
	_bind()
	close_interior()
	clear_building_selection()
	_clear_ghost()
	_clear_paint()
	_clear_hire_ghost()
	if _session == null:
		_bulldozing = false
		_build_panel.set_bulldoze_pressed(false)
		return
	_bulldozing = true
	_build_panel.clear_selection()
	_build_panel.set_bulldoze_pressed(true)
	_status_label.text = "Bulldoze"


## Sells whatever placed building occupies the grid cell under `p`. Returns the refund, or -1.
func bulldoze_at(p: Vector3) -> int:
	_bind()
	if _session == null:
		return -1
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	return _sell_building(_session.building_at(cell))


## Asks for confirmation (via the imported Are You Sure dialog when present) before selling building `building_id`.
func request_sell_building(building_id: int) -> bool:
	_bind()
	if _session == null or building_id <= 0 or _session.def_of(building_id) == null:
		return false
	if _are_you_sure_dialog != null or _modern_theme_on():
		_ask_sure(_sell_building.bind(building_id))
		return true
	return _sell_building(building_id) >= 0


## Asks for confirmation before selling whatever placed building occupies the grid cell under `p`.
func request_bulldoze_at(p: Vector3) -> bool:
	_bind()
	if _session == null:
		return false
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	return request_sell_building(_session.building_at(cell))


func _sell_building(building_id: int) -> int:
	if _session == null or building_id <= 0:
		return -1
	var refund := _session.remove(building_id)
	if refund >= 0:
		_set_status("Sold for $%d" % refund)
	return refund


## Starts ground painting (`GroundTiles.PATH`, `GRASS`, `FLOWERS`) or erasing (`"erase"`),
## ending any active placement ghost or bulldoze mode.
func begin_paint(kind: String, style: int = 0) -> void:
	_bind()
	close_interior()
	clear_building_selection()
	_clear_ghost()
	_clear_hire_ghost()
	_bulldozing = false
	_build_panel.set_bulldoze_pressed(false)
	var normalized := kind.strip_edges().to_lower()
	if _session == null or (normalized != GroundTiles.PATH and normalized != GroundTiles.GRASS
			and normalized != GroundTiles.FLOWERS and normalized != _ERASE_KIND):
		_clear_paint()
		return
	_paint_kind = normalized
	_paint_style = style if normalized == GroundTiles.PATH else 0
	_reset_paint_stroke()
	_status_label.text = _paint_label(_paint_kind)


## Ends ground-painting mode and clears panel selection and status text.
func end_paint() -> void:
	_bind()
	_clear_paint()
	_build_panel.clear_selection()
	if _paths_menu != null:
		_paths_menu.clear_selection()
	_status_label.text = ""


## Paints or erases the ground cell under ground point `p`. Returns true on success.
func paint_at(p: Vector3) -> bool:
	_bind()
	if _session == null or _paint_kind.is_empty():
		return false
	var cell := _session.grid.cell_at(Vector2(p.x, p.z))
	_stroke_tiles = 0
	_stroke_cost = 0
	_stroke_refusal = ""
	var ok := _apply_paint_cell(cell)
	_update_paint_status()
	return ok


func _bind() -> void:
	if _bound:
		return
	_bound = true
	_world_sounds = WorldSounds.new()
	_world_sounds.name = "WorldSounds"
	add_child(_world_sounds)
	_top_bar = $MarginContainer/VBoxContainer/TopBar
	_level_select = $MarginContainer/VBoxContainer/TopBar/LevelSelect
	_zoom_in_button = $MarginContainer/VBoxContainer/TopBar/ZoomInButton
	_zoom_out_button = $MarginContainer/VBoxContainer/TopBar/ZoomOutButton
	_rotate_left_button = $MarginContainer/VBoxContainer/TopBar/RotateLeftButton
	_rotate_right_button = $MarginContainer/VBoxContainer/TopBar/RotateRightButton
	_status_label = $MarginContainer/VBoxContainer/TopBar/StatusLabel

	_money_label = $MarginContainer/VBoxContainer/HudBar/MoneyLabel
	_day_label = $MarginContainer/VBoxContainer/HudBar/DayLabel
	_students_label = $MarginContainer/VBoxContainer/HudBar/StudentsLabel
	_stars_label = $MarginContainer/VBoxContainer/HudBar/StarsLabel
	_staff_button = $MarginContainer/VBoxContainer/HudBar/StaffButton
	_report_card_button = $MarginContainer/VBoxContainer/HudBar/ReportCardButton
	_havoc_button = $MarginContainer/VBoxContainer/HudBar/HavocButton
	_havoc_menu = $MarginContainer/VBoxContainer/HudBar/HavocMenu
	for kind: String in SchoolEvents.KINDS:
		_havoc_menu.add_item("Create %s" % kind.capitalize())
	_events_button = $MarginContainer/VBoxContainer/HudBar/EventsButton
	_events_menu = $MarginContainer/VBoxContainer/HudBar/EventsMenu
	for _i in _EVENT_SLOT_COUNT:
		_events_menu.add_item("No Coupon Available.")
	_speed_group = ButtonGroup.new()
	var speed_nodes: Dictionary = {
		0: $MarginContainer/VBoxContainer/HudBar/SpeedPauseButton,
		1: $MarginContainer/VBoxContainer/HudBar/Speed1xButton,
		2: $MarginContainer/VBoxContainer/HudBar/Speed2xButton,
		4: $MarginContainer/VBoxContainer/HudBar/Speed4xButton,
	}
	for speed: int in speed_nodes:
		var btn: Button = speed_nodes[speed]
		btn.button_group = _speed_group
		btn.pressed.connect(_on_speed_pressed.bind(speed))
		_speed_buttons[speed] = btn

	_build_panel = $MarginContainer/VBoxContainer/Content/BuildPanel
	_right_panel = $MarginContainer/VBoxContainer/Content/RightPanel
	_building_info_panel = $MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel
	_building_name_label = $MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/NameLabel
	_building_preview_interior = \
			$MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/PreviewFrame/PreviewInterior
	_building_expand_button = \
			$MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/PreviewFrame/ExpandButton
	_building_no_peeking_card = \
			$MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/PreviewFrame/NoPeekingCard
	_building_inside_button = $MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/Buttons/InsideButton
	_building_close_button = $MarginContainer/VBoxContainer/Content/RightPanel/BuildingInfoPanel/VBox/Buttons/CloseButton
	_report_card_panel = $MarginContainer/VBoxContainer/Content/RightPanel/ReportCardPanel
	_staff_panel = $MarginContainer/VBoxContainer/Content/RightPanel/StaffPanel
	_viewport_container = $MarginContainer/VBoxContainer/Content/ViewportContainer
	_viewport = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport
	_world = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport/World
	_camera = $MarginContainer/VBoxContainer/Content/ViewportContainer/Viewport/GameCamera
	_interior_view = $MarginContainer/VBoxContainer/Content/InteriorView

	_camera.accept_unhandled_keys = false
	_camera.pan_input_active = false
	_building_preview_interior.set_compact_mode(true)

	_level_select.item_selected.connect(_on_level_selected)
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	_rotate_left_button.pressed.connect(_on_rotate_left_pressed)
	_rotate_right_button.pressed.connect(_on_rotate_right_pressed)
	_staff_button.toggled.connect(set_staff_panel_visible)
	_report_card_button.toggled.connect(set_report_card_visible)
	_havoc_button.pressed.connect(_on_havoc_pressed)
	_havoc_menu.id_pressed.connect(_on_havoc_menu_id_pressed)
	_events_button.pressed.connect(_on_events_pressed)
	_events_menu.id_pressed.connect(_on_events_menu_id_pressed)
	_build_panel.building_selected.connect(_on_build_panel_selected)
	_build_panel.paint_selected.connect(_on_build_panel_paint_selected)
	_build_panel.bulldoze_toggled.connect(_on_build_panel_bulldoze_toggled)
	_staff_panel.hire_requested.connect(_on_staff_hire_requested)
	_staff_panel.fire_requested.connect(_on_staff_fire_requested)
	_viewport_container.mouse_entered.connect(_on_viewport_mouse_entered)
	_viewport_container.mouse_exited.connect(_on_viewport_mouse_exited)
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	_touch_bar = TouchBuildBar.new()
	_touch_bar.rotate_pressed.connect(rotate_ghost)
	_touch_bar.place_pressed.connect(func() -> void: confirm_placement(_touch_bar.keep_placing))
	_touch_bar.cancel_pressed.connect(cancel_placement)
	_viewport_container.add_child(_touch_bar)
	_pad_reticle = PadReticle.new()
	_viewport_container.add_child(_pad_reticle)
	_pad_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	TouchInput.pan.connect(_on_touch_pan)
	TouchInput.pinch.connect(_on_touch_pinch)
	TouchInput.twist.connect(_on_touch_twist)
	TouchInput.long_pressed.connect(_on_touch_long_pressed)
	TouchInput.ended.connect(_on_touch_ended)
	_building_expand_button.pressed.connect(_on_building_inside_pressed)
	_building_inside_button.pressed.connect(_on_building_inside_pressed)
	_building_close_button.pressed.connect(clear_building_selection)
	_interior_view.closed.connect(close_interior)
	_pad_menus = _PadMenus.new()
	_pad_menus.name = "PadMenus"
	_pad_menus.is_open = func(opener: Control) -> bool:
		return (opener as UiWidget).selected if opener is UiWidget else _modern_hud.pad_is_open(opener)
	_pad_menus.items = _pad_items
	_pad_menus.back = _pad_back
	_pad_menus.closer = func(_opener: Control) -> void: _pad_close_modern()
	_pad_menus.close_all = _pad_close_all
	_pad_menus.enabled = _pad_menus_usable
	add_child(_pad_menus)


func _load_imported_hud() -> void:
	_hud_hover = null
	_hud_text = null
	_pad_menus.release()
	_pad_menus.groups = {}
	_pad_menus.chords = {}
	_pad_original_groups = {}
	_pad_original_chords = {}
	if _stats_panels != null:
		_stats_panels.dispose()
		_stats_panels.free()
		_stats_lists.dispose()
		_stats_lists.free()
		_stats_panels = null
		_stats_lists = null
	if _graphs_menu != null:
		_graphs_menu.dispose()
		_graphs_menu.free()
		_graphs_menu = null
	_stats_preview = null
	_follow_viewport = null
	_follow_camera = null
	for screen: UiScreen in [_build_screen, _hire_screen, _objects_screen, _paths_screen, _banner_history_screen,
			_are_you_sure_screen, _bankruptcy_screen, _options_screen, _save_screen, _objectives_screen,
			_fullscreen_screen]:
		if screen != null:
			screen.free()
	_build_screen = null
	_hire_screen = null
	_objects_screen = null
	_paths_screen = null
	_banner_history_screen = null
	_are_you_sure_screen = null
	_bankruptcy_screen = null
	_options_screen = null
	_save_screen = null
	_objectives_screen = null
	_fullscreen_screen = null
	_options_menu = null
	_save_dialog = null
	_objectives_dialog = null
	_fullscreen_viewport = null
	_build_menu = null
	_hire_menu = null
	_objects_menu = null
	_paths_menu = null
	_banner_history_dialog = null
	_are_you_sure_dialog = null
	_bankruptcy_dialog = null
	_hud_zoom_level = -1
	if _hud != null:
		_hud.free()
		_hud = null
		_pad_panel = null
		_pad_subtitle_icon = null
	_hud = _load_world_screen(_HUD_SCREEN)
	if _hud != null:
		_pad_panel = PadControlsPanel.new()
		_pad_panel.setup(load(_resolved_import_dir.path_join("fonts/comixheavy_1.res")) as Font \
				if FileAccess.file_exists(_resolved_import_dir.path_join("fonts/comixheavy_1.res")) else null)
		_hud.add_child(_pad_panel)
		_pad_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# The original's screens are full-bleed; the 8 px inset only frames the placeholder layout.
		for side: String in ["left", "top", "right", "bottom"]:
			$MarginContainer.add_theme_constant_override("margin_" + side, 0)
		_hud.widget_pressed.connect(_on_hud_widget_pressed)
		for widget_name: String in _HUD_HIDDEN_ART:
			_hud.widget(widget_name).visible = false
		# The lit Focus arrow is the blinking FocusNormal; its hover and down art sit on it without taking the mouse.
		_hud.widget("FocusNormal").gui_input.connect(_on_focus_gui_input)
		for widget_name: String in ["FocusHighlight", "FocusDown"]:
			_hud.widget(widget_name).mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The Full Screen icon sits on the report card's corner; the original draws it on top.
		_hud.move_child(_hud.widget("expand"), _hud.widget("reportcard").get_index())
		_hud.widget("startray").frame = 1
		_hud_text = StringTable.load_from(_resolved_import_dir, [
			"ui/random_text.json", "ui/slidedownmenu_popup_text.json",
			"ui/banner_messages_text.json", "ui/random_dialog_pupup_text.json",
		])
		for widget_name: String in _HUD_POPUP_KEYS:
			_hud.widget(widget_name).popup_text = _hud_text.lookup(_HUD_POPUP_KEYS[widget_name])
		_hud.widget("FocusNormal").popup_text = _hud_text.lookup("Focus")  # "Focus (F)", only while lit
		for i in _HUD_SPEEDS.size():
			var key := "Game Speed %d (%d)" % [i + 1, i + 1]
			_hud.widget("radial", i).popup_text = _hud_text.lookup(key)
		_hud.text_label("tooltip").z_index = 10
		_load_imported_menus()
		_stats_panels = _StatsPanels.new()
		_hud.add_child(_stats_panels)
		_stats_panels.setup(_load_world_screen, _resolved_import_dir, _building_display_name)
		_stats_panels.action_requested.connect(_on_stats_action)
		_stats_panels.set_screens_visible(_ui_theme == ModernTheme.ORIGINAL)
		_stats_lists = _StatsLists.new()
		_hud.add_child(_stats_lists)
		_stats_lists.setup(_load_world_screen, _hud, _resolved_import_dir, _building_display_name)
		_stats_lists.item_selected.connect(_on_stats_item_selected)
		_graphs_menu = _GraphsMenu.new()
		_graphs_menu.name = "GraphsMenu"
		_hud.add_child(_graphs_menu)
		if not _graphs_menu.setup(_load_world_screen, _hud, _resolved_import_dir):
			_graphs_menu.free()
			_graphs_menu = null
		_stats_panels.raise_screens()
		_stats_preview = _INTERIOR_SCENE.instantiate() as InteriorView
		_hud.add_child(_stats_preview)
		_stats_preview.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_stats_preview.set_compact_mode(true)
		_stats_preview.hide()
		_hud.move_child(_stats_preview, _hud.widget("expand").get_index())
		_follow_viewport = SubViewport.new()
		_follow_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_hud.add_child(_follow_viewport)
		_follow_camera = Camera3D.new()
		_follow_viewport.add_child(_follow_camera)
		_follow_camera.current = true
		# Follow the card itself: the HUD's resized signal comes before UiScreen has moved it.
		_hud.widget("reportcard").item_rect_changed.connect(_layout_stats_preview)
		_layout_stats_preview()
		_fix_hud_report_card_rows()
		_setup_pad_menus()
	$MarginContainer/VBoxContainer/HudBar.visible = _hud == null
	_build_panel.visible = _hud == null
	_sync_hud_visibility()


# The card art's five rows are 18 px apart; the measured text rects fit only four at 16 px, so the
# Facilities row fell off the bottom. Give both rows' labels the art's pitch and a fifth row.
func _fix_hud_report_card_rows() -> void:
	for field in ["reportcard_percents", "reportcard_grades"]:
		var label := _hud.text_label(field)
		if label == null:
			continue
		var font_size := label.get_theme_font_size("font_size")
		var font_height := roundi(label.get_theme_font("font").get_height(font_size))
		label.add_theme_constant_override("line_spacing", _HUD_REPORT_CARD_ROW_PITCH - font_height)
		label.size.y = _HUD_REPORT_CARD_ROW_PITCH * _HUD_REPORT_CARD_ROWS


func _load_imported_newspaper() -> void:
	if _newspaper != null:
		_newspaper.free()
		_newspaper = null
	var newspaper_dir := _resolved_import_dir.path_join("ui/" + _NEWSPAPER_SCREEN)
	var description_dir := _resolved_import_dir.path_join("ui/" + _EVENT_DESCRIPTION_SCREEN)
	if not FileAccess.file_exists(newspaper_dir.path_join("layout.json")) \
			or not FileAccess.file_exists(description_dir.path_join("layout.json")):
		return
	var paper := NewspaperView.new()
	paper.name = "Newspaper"
	add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not paper.setup(_resolved_import_dir):
		paper.free()
		return
	paper.closed.connect(close_newspaper)
	paper.purchase_requested.connect(_on_newspaper_purchase)
	_newspaper = paper


func _sync_hud_visibility() -> void:
	var show_hud := _hud != null and _session != null and not is_interior_open()
	var modern := _ui_theme != ModernTheme.ORIGINAL
	if _modern_hud != null:
		_modern_hud.visible = modern and _session != null and not is_interior_open()
	if _hud != null:
		# The modern HUD takes the original's place; the original stays loaded under it, so its menus still work.
		_hud.visible = show_hud and not modern
		if not show_hud:
			_close_imported_menus()
			if _banner_history_dialog != null:
				_banner_history_dialog.set_open(false)
			if _are_you_sure_dialog != null:
				_are_you_sure_dialog.close()
			_close_hud_dialogs()
			_hud_hover = null
			_hud.set_text("tooltip", "")
	_sync_hud_menu_buttons()
	# The original HUD brings its own bars; the debug level picker's strip is placeholder-only.
	_top_bar.visible = not show_hud and not (is_interior_open() and _fullscreen_viewport != null)
	for control: Control in [_zoom_in_button, _zoom_out_button, _rotate_left_button, _rotate_right_button, _status_label]:
		control.visible = not show_hud


func _load_world_screen(key: String, parent: Control = null) -> UiScreen:
	if not FileAccess.file_exists(_resolved_import_dir.path_join("ui").path_join(key).path_join("layout.json")):
		return null
	var screen := UiScreen.load_screen(_resolved_import_dir, key)
	if screen != null:
		(parent if parent != null else _viewport_container).add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return screen


func _load_imported_menus() -> void:
	_build_screen = _load_world_screen("ingameui/buildmenu")
	if _build_screen != null:
		_build_menu = _BuildMenu.new()
		_build_screen.add_child(_build_menu)
		_build_menu.setup(_build_screen, _resolved_import_dir)
		_build_menu.build_requested.connect(_on_menu_build_requested)
	_hire_screen = _load_world_screen("ingameui/hiremenu")
	if _hire_screen != null:
		_hire_menu = _HireMenu.new()
		_hire_screen.add_child(_hire_menu)
		_hire_menu.setup(_hire_screen, _resolved_import_dir, _staff_panel)
		_hire_menu.hire_requested.connect(_on_menu_hire_requested)
		_hire_menu.hire_refused.connect(_on_menu_hire_refused)
		_hire_menu.havoc_requested.connect(_on_menu_havoc_requested)
		_hire_menu.havoc_fallback_requested.connect(_on_havoc_pressed)
	_objects_screen = _load_world_screen("ingameui/objectsmenu")
	if _objects_screen != null:
		_objects_menu = _ObjectsMenu.new()
		_objects_screen.add_child(_objects_menu)
		_objects_menu.setup(_objects_screen, _resolved_import_dir)
		_objects_menu.build_requested.connect(_on_menu_build_requested)
	_paths_screen = _load_world_screen("ingameui/pathsmenu")
	if _paths_screen != null:
		_paths_menu = _PathsMenu.new()
		_paths_screen.add_child(_paths_menu)
		_paths_menu.setup(_paths_screen, _resolved_import_dir)
		_paths_menu.paint_requested.connect(_on_paths_paint)
		_paths_menu.mode_requested.connect(set_paint_mode)
	_banner_history_screen = _load_world_screen("ingameui/bannerhistorymenu")
	if _banner_history_screen != null:
		_banner_history_dialog = _BannerHistoryDialog.new()
		_banner_history_screen.add_child(_banner_history_dialog)
		_banner_history_dialog.setup(_banner_history_screen)
		_banner_history_dialog.set_messages(get_ticker_history())
		_banner_history_dialog.closed.connect(_sync_hud_menu_buttons)
	_are_you_sure_screen = _load_world_screen("ingameui/areyousurescreen")
	if _are_you_sure_screen != null:
		_are_you_sure_dialog = _AreYouSureDialog.new()
		_are_you_sure_screen.add_child(_are_you_sure_dialog)
		_are_you_sure_dialog.setup(_are_you_sure_screen)
		_are_you_sure_screen.visibility_changed.connect(func() -> void:
			if _session != null:
				_refresh_hud_speed(_session.clock.speed))
	_bankruptcy_screen = _load_world_screen("ingameui/bankrupcywarning")
	if _bankruptcy_screen != null:
		_bankruptcy_dialog = _BankruptcyDialog.new()
		_bankruptcy_screen.add_child(_bankruptcy_dialog)
		_bankruptcy_dialog.setup(_bankruptcy_screen, _resolved_import_dir)
		_bankruptcy_dialog.continued.connect(_on_bankruptcy_continued)
		_bankruptcy_dialog.quit_requested.connect(_on_bankruptcy_quit)
	_options_screen = _load_world_screen("ingameui/optionsmenu")
	if _options_screen != null:
		_options_menu = _OptionsMenu.new()
		_options_screen.add_child(_options_menu)
		_options_menu.setup(_options_screen, _hud_text)
		_options_menu.save_requested.connect(_on_save_requested)
		_options_menu.exit_requested.connect(_on_exit_requested)
	_save_screen = _load_world_screen("ingameui/savedialog")
	if _save_screen != null:
		_save_dialog = _SaveDialog.new()
		_save_screen.add_child(_save_dialog)
		_save_dialog.setup(_save_screen, StringTable.load_from(_resolved_import_dir, ["ui/shell_text.json"]))
		_save_dialog.closed.connect(_sync_hud_menu_buttons)
		_save_dialog.save_requested.connect(_on_save_chosen)
	_objectives_screen = _load_world_screen("ingameui/objectives")
	if _objectives_screen != null:
		_objectives_dialog = _ObjectivesDialog.new()
		_objectives_screen.add_child(_objectives_dialog)
		_objectives_dialog.setup(_objectives_screen, _hud_text)
		_objectives_dialog.closed.connect(_sync_hud_menu_buttons)
		_objectives_dialog.play_pressed.connect(_on_objectives_play)
		_objectives_dialog.quit_requested.connect(_on_bankruptcy_quit)
	_fullscreen_screen = _load_world_screen("ingameui/fullscreenviewport", _interior_view)
	if _fullscreen_screen != null:
		_fullscreen_viewport = _FullscreenViewport.new()
		_fullscreen_screen.add_child(_fullscreen_viewport)
		_fullscreen_viewport.setup(_fullscreen_screen, _interior_view)
		_fullscreen_viewport.shrink_requested.connect(close_interior)


# The pad's groups and chords on the original HUD, and its button icons.
func _setup_pad_menus() -> void:
	for button: int in _PAD_GROUPS:
		_pad_original_groups[button] = _PAD_GROUPS[button].map(func(n: String) -> UiWidget: return _hud.widget(n))
	for button: int in _PAD_CHORDS:
		_pad_original_chords[button] = func() -> Array:
			var shown: Array = []
			for entry: Array in _PAD_CHORDS[button]:
				var w := _hud.widget(entry[0], entry[1])
				if w != null and w.visible and (entry[0] != "expand" or (_stats_preview != null and _stats_preview.visible)):
					shown.append(w)
			return shown
	var badges := _PadBadges.new()
	badges.name = "PadBadges"
	badges.setup(_hud, _pad_menus, _PAD_GROUPS)
	_hud.add_child(badges)
	_apply_pad_groups()


# Gives the pad menus the groups and chords of the HUD that is showing: the original's, or the modern one's.
func _apply_pad_groups() -> void:
	_pad_menus.release()
	if _modern_theme_on():
		_pad_menus.groups = _modern_hud.pad_groups(_PadMenus.WINDOW)
		_pad_menus.chords = _modern_hud.pad_chords()
	else:
		_pad_menus.groups = _pad_original_groups
		_pad_menus.chords = _pad_original_chords


# The modern card and windows, closed before another menu opens and by the pad's B.
func _pad_close_modern() -> void:
	if _modern_hud != null:
		_close_modern_report()
		_modern_hud.pad_close_all()


func _pad_close_all() -> void:
	_close_imported_menus()
	if _save_dialog != null:
		_save_dialog.set_open(false)
	_pad_close_modern()


# The widgets the pad highlight moves through on `opener`'s menu.
func _pad_items(opener: Control) -> Array:
	if not opener is UiWidget:
		return _modern_hud.pad_items()
	var screens: Array = []
	match String(opener.name):
		"StucturesButton":
			screens = [_build_screen]
		"ObjectsButton", "LandscapeButton":
			screens = [_objects_screen]
		"PathsButton":
			screens = [_paths_screen]
		"HireStaffButton":
			screens = [_hire_screen]
		"StaffStatsButton", "StudentStatsButton", "StructureStatsButton":
			screens = _stats_lists.screens() if _stats_lists != null else []
		"GraphsButton":
			screens = _graphs_menu.screens() if _graphs_menu != null else []
		"SaveButton":
			screens = [_options_screen, _save_screen]  # the Save Game dialog takes the pad over from the dropdown
	var out: Array = []
	for screen: UiScreen in screens:
		if screen != null:
			out.append_array(ScreenFixups.pad_items(screen))
	return out


# A pad's B on `opener`'s menu closes its drop-down first: a building's sizes, a landscape family.
func _pad_back(opener: Control) -> bool:
	if not opener is UiWidget:
		return false  # the modern UI's B closes the card or window outright
	match String(opener.name):
		"StucturesButton":
			return _build_menu != null and _build_menu.close_dropdown()
		"ObjectsButton", "LandscapeButton":
			return _objects_menu != null and _objects_menu.close_dropdown()
		"SaveButton":  # B cancels the Save Game dialog
			if _save_dialog != null and _save_dialog.is_open():
				_save_dialog.set_open(false)
				_sync_hud_menu_buttons()
				return true
	return false


func _pad_menus_usable() -> bool:
	if _modern_theme_on():  # its windows are the groups' menus; only a forced or confirming dialog keeps the pad out
		return _modern_active() and not _modern_bankrupt_open() \
				and not (_are_you_sure_dialog != null and _are_you_sure_dialog.is_open()) \
				and not (_bankruptcy_dialog != null and _bankruptcy_dialog.is_open()) \
				and not (_objectives_dialog != null and _objectives_dialog.is_forced())
	return _session != null and _hud != null and _hud.visible and not is_newspaper_open() \
			and not (_are_you_sure_dialog != null and _are_you_sure_dialog.is_open()) \
			and not (_bankruptcy_dialog != null and _bankruptcy_dialog.is_open()) \
			and not (_objectives_dialog != null and _objectives_dialog.is_forced())


## Closes the Options dropdown, Save Game and Objectives dialogs.
func _close_hud_dialogs() -> void:
	if _options_menu != null:
		_options_menu.set_open(false)
	if _save_dialog != null:
		_save_dialog.set_open(false)
	if _objectives_dialog != null:
		_objectives_dialog.set_open(false)


func _close_imported_menus() -> void:
	if _build_menu != null:
		_build_menu.set_open(false)
	if _hire_menu != null:
		_hire_menu.set_open(false)
	_close_tool_menus()
	if _stats_lists != null:
		_stats_lists.close()
	if _graphs_menu != null:
		_graphs_menu.set_open(false)
	if _options_menu != null:
		_options_menu.set_open(false)
	_sync_hud_menu_buttons()


func _close_tool_menus() -> void:
	if _objects_menu != null:
		_objects_menu.set_open("")
	if _paths_menu != null:
		_paths_menu.set_open(false)


func _sync_hud_menu_buttons() -> void:
	if _hud == null:
		return
	_hud.widget("StucturesButton").selected = _build_screen.visible if _build_screen != null else _build_panel.visible
	_hud.widget("HireStaffButton").selected = _hire_screen.visible if _hire_screen != null else _staff_panel.visible
	var objects_mode := _objects_menu.open_mode() if _objects_menu != null else ""
	_hud.widget("ObjectsButton").selected = objects_mode == _ObjectsMenu.OBJECTS
	_hud.widget("LandscapeButton").selected = objects_mode == _ObjectsMenu.LANDSCAPE
	_hud.widget("PathsButton").selected = _paths_screen != null and _paths_screen.visible
	var history_open := _banner_history_dialog != null and _banner_history_dialog.is_open()
	var history_btn := _hud.widget("HistoryButton")
	history_btn.selected = history_open
	history_btn.popup_text = _hud_text.lookup("Hide Banner History" if history_open else "View Banner History")
	var objectives_open := _objectives_dialog != null and _objectives_dialog.is_open()
	var objectives_btn := _hud.widget("ObjectivesButton")
	objectives_btn.selected = objectives_open
	objectives_btn.popup_text = _hud_text.lookup("Hide Objectives" if objectives_open else "View Objectives")
	_hud.widget("SaveButton").selected = (_options_menu != null and _options_menu.is_open()) \
			or (_save_dialog != null and _save_dialog.is_open())


func _on_menu_build_requested(def_id: String) -> void:
	if begin_placement(def_id):
		_close_imported_menus()


func _on_menu_hire_requested(candidate: Person) -> void:
	if begin_hire(candidate):
		_close_imported_menus()


func _on_menu_hire_refused() -> void:
	if _sim != null:
		_sim.banners.post(SchoolBanners.CANNOT_HIRE)


func _on_menu_havoc_requested(kind: String) -> void:
	if create_havoc(kind):
		_close_imported_menus()


func _on_hud_widget_pressed(widget_name: String, instance: int) -> void:
	if _session == null:
		return
	match widget_name:
		"radial":
			_select_speed(_HUD_SPEEDS[instance])
		"pause":
			_toggle_pause()
		"StucturesButton":
			if _build_menu == null:
				_build_panel.visible = not _build_panel.visible
			else:
				var open := not _build_screen.visible
				_close_imported_menus()
				_build_panel.hide()
				set_staff_panel_visible(false)
				_build_menu.set_open(open)
			_sync_hud_menu_buttons()
		"HireStaffButton":
			if _hire_menu == null:
				set_staff_panel_visible(not _staff_panel.visible)
			else:
				var open := not _hire_screen.visible
				_close_imported_menus()
				_build_panel.hide()
				set_staff_panel_visible(false)
				_hire_menu.set_open(open)
				_sync_hud_menu_buttons()
		"ObjectsButton", "LandscapeButton":
			if _objects_menu != null:
				var mode := _ObjectsMenu.OBJECTS if widget_name == "ObjectsButton" else _ObjectsMenu.LANDSCAPE
				var open := _objects_menu.open_mode() != mode
				_close_imported_menus()
				_build_panel.hide()
				set_staff_panel_visible(false)
				_objects_menu.set_open(mode if open else "")
				_sync_hud_menu_buttons()
			else:
				_show_build_panel_group(widget_name)
		"PathsButton":
			if _paths_menu != null:
				var open := not _paths_screen.visible
				_close_imported_menus()
				_build_panel.hide()
				set_staff_panel_visible(false)
				_paths_menu.set_open(open)
				if open and PadGlyphs.active():
					_paths_menu.show_paths()  # so the pad's highlight starts on a swatch
				_sync_hud_menu_buttons()
			else:
				_show_build_panel_group(widget_name)
		"StaffStatsButton", "StudentStatsButton", "StructureStatsButton":
			if _stats_lists != null and _stats_lists.toggle(widget_name):
				if _graphs_menu != null:
					_graphs_menu.set_open(false)
				if _build_menu != null:
					_build_menu.set_open(false)
				if _hire_menu != null:
					_hire_menu.set_open(false)
				_close_tool_menus()
				set_staff_panel_visible(false)
				_sync_hud_menu_buttons()
			elif widget_name == "StaffStatsButton":
				_close_imported_menus()
				set_staff_panel_visible(not _staff_panel.visible)
		"GraphsButton":
			if _graphs_menu != null:
				var open := not _graphs_menu.is_open()
				_close_imported_menus()
				set_staff_panel_visible(false)
				_graphs_menu.set_open(open)
		"expand":
			if _stats_preview != null and _stats_preview.visible:
				open_interior(_stats_preview_room)
		"newspaper":
			if _newspaper != null:
				open_newspaper()
			else:
				_on_events_pressed(_hud.widget(widget_name))
		"reportcard":
			if _hud.widget("reportcard").content_texture == null:
				set_report_card_visible(not _report_card_panel.visible)
		"HistoryButton":
			if _banner_history_dialog != null:
				_banner_history_dialog.set_open(not _banner_history_dialog.is_open())
				_sync_hud_menu_buttons()
		"ObjectivesButton":
			_toggle_objectives()
		"SaveButton":
			if _options_menu != null:
				var open := not _options_menu.is_open()
				_close_imported_menus()
				_options_menu.set_open(open)
				_sync_hud_menu_buttons()
		"trash":
			cancel_placement()
		"zoom_in_z0", "zoom_in_z1", "zoom_in_z2":
			_on_zoom_in_pressed()
		"zoom_out_z0", "zoom_out_z1", "zoom_out_z2":
			_on_zoom_out_pressed()
		"rotate_left_z0_over", "rotate_left_z1_over", "rotate_left_z2_over":
			_on_rotate_left_pressed()
		"rotate_right_z0_over", "rotate_right_z1_over", "rotate_right_z2_over":
			_on_rotate_right_pressed()


# Fallback when the imported Objects or Paths screen is missing: the placeholder panel's matching group.
func _show_build_panel_group(widget_name: String) -> void:
	if _build_menu != null:
		_close_imported_menus()
		_build_panel.show()
		var group: String = {"ObjectsButton": "decorative/statues", "LandscapeButton": "decorative/trees",
				"PathsButton": BuildPanel.GROUNDS_GROUP}[widget_name]
		_build_panel.select_group(group)


func _toggle_objectives() -> void:
	if _objectives_dialog == null:
		return
	if _modern_active():
		_toggle_modern_report("objectives")
		return
	_objectives_dialog.set_open(not _objectives_dialog.is_open())
	_sync_hud_menu_buttons()


func _toggle_history() -> void:
	if _modern_active():
		_toggle_modern_report("history")
	elif _banner_history_dialog != null:
		_banner_history_dialog.set_open(not _banner_history_dialog.is_open())
		_sync_hud_menu_buttons()


func _on_save_requested() -> void:
	_save_dialog.set_open(true)
	_sync_hud_menu_buttons()


func _on_save_chosen(save_name: String) -> void:
	var err := save_game(save_name)
	if err != OK:
		_set_status("Could not save: %s" % error_string(err))
		return
	_save_dialog.set_open(false)
	_sync_hud_menu_buttons()


func _on_exit_requested() -> void:
	_sync_hud_menu_buttons()
	_ask_sure(_on_bankruptcy_quit)


func _update_hud_tooltip(delta: float) -> void:
	var hovered := get_viewport().gui_get_hovered_control() as UiWidget
	if TouchInput.active and not _touch_tip:
		hovered = null  # a finger leaves nothing hovering: a tooltip is for a long press
	var pad := _pad_menus.focused
	if pad != null:
		hovered = pad
	if hovered != _hud_hover:
		_hud_hover = hovered
		_hud_hover_seconds = 0.0
		_hud.set_text("tooltip", "")
	if hovered == null:
		return
	_hud_hover_seconds = 1.5 if _touch_tip else _hud_hover_seconds + delta
	if _hud_hover_seconds < 1.5:
		return
	var tip := hovered.popup_text
	if hovered == _hud.widget("star_popup_region"):
		tip = "%.2f / 5.00" % _sim.star_rating()
	if _hud.set_text("tooltip", tip) and not tip.is_empty():
		var label := _hud.text_label("tooltip")
		if pad != null:
			label.position = _pad_tip_position(label, tip, pad)
		else:
			label.position = _hud.get_local_mouse_position() + Vector2(3, -14) * label.scale


# Where the pad highlight's tooltip goes: beside the widget, in the window, off the other widgets the highlight can
# reach. A chord's tip goes above the bottom bar.
func _pad_tip_position(label: Label, tip: String, pad: UiWidget) -> Vector2:
	var font := label.get_theme_font("font")
	var size := Vector2(font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x,
			label.size.y) * label.scale
	var rect := Rect2(pad.position, pad.size * pad.scale)
	var bar := _hud.widget("bg_center_bot")
	var bar_rect := Rect2(bar.position, bar.size * bar.scale)
	var middle := rect.get_center().y - size.y / 2.0
	var above := Vector2(rect.position.x, rect.position.y - size.y)
	var spots: Array[Vector2] = [Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, middle), above,
			Vector2(rect.position.x - size.x, middle)]  # below, right, above, left
	if _pad_menus.chord >= 0 and bar_rect.intersects(rect):
		spots = [Vector2(rect.position.x, bar_rect.position.y - size.y)]
	var window := Rect2(Vector2.ZERO, _hud.size)
	var others: Array = _pad_menus.peers().filter(func(w: UiWidget) -> bool: return w != pad)
	for at in spots:
		var tip_rect := Rect2(at, size)
		if (window.encloses(tip_rect)
				and not others.any(func(w: UiWidget) -> bool: return tip_rect.intersects(Rect2(w.position, w.size * w.scale)))):
			return at
	return Vector2(clampf(above.x, 0.0, maxf(0.0, window.size.x - size.x)), maxf(0.0, above.y))


func _rebuild_level_select() -> void:
	_level_select.clear()
	for i in _levels.size():
		_level_select.add_item(String(_levels[i]["name"]), i)
	_level_select.select(-1)
	if _levels.is_empty():
		_level_select.text = "No levels"
		_status_label.text = "No levels in %s" % import_dir
	else:
		_level_select.text = "Select level..."
		_status_label.text = "%d levels" % _levels.size()


func _load_level_at(index: int) -> bool:
	if index < 0 or index >= _levels.size():
		return false
	_clear_session()
	var lvl := _levels[index]
	var unique_name := String(lvl["unique_name"])
	_level_name = unique_name
	_school_title = String(lvl["name"])
	_modern_day = -1
	if not _world.load_scenario(_resolved_import_dir, unique_name):
		_status_label.text = "Failed to load %s" % unique_name
		return false

	var settings := _world.get_settings()
	_camera.configure_scenario(settings)
	var aabb := _world.camera_bounds()
	_camera.bounds = aabb
	_camera.focus(_world.start_point())
	_world.sync_sky()

	_session = BuildSession.new()
	_session.name = "BuildSession"
	add_child(_session)
	# WorldView.step() advances clock, SchoolSim, and Crowd together in lockstep.
	_session.set_process(false)
	if DirAccess.dir_exists_absolute(_resolved_import_dir.path_join("buildings")):
		_session.setup(_resolved_import_dir, _world)
	else:
		_session.setup(_resolved_import_dir, _world, BuildingCatalog.new())
	_session.clock.set_level(_level_name)

	_nav = NavGrid.new()
	_nav.setup(_session)

	var people_catalog := PeopleCatalog.load_from(_resolved_import_dir) \
			if DirAccess.dir_exists_absolute(_resolved_import_dir.path_join("people")) \
			else PeopleCatalog.new()
	_sim = SchoolSim.new()
	_sim.setup(_session, people_catalog, randi())  # a fresh school each game; a save restores its own dice
	_sim.events.started.connect(_on_disaster_started)
	_sim.events.ended.connect(_on_disaster_ended)
	_world_sounds.camera = _camera
	_world_sounds.fire_position = func(id: int) -> Vector3:
		var node := _session.node_of(id) if _session != null else null
		return node.position if node != null else Vector3.ZERO
	_world_sounds.bind_events(_sim.events)
	_sim.enrolled.connect(_on_people_changed)
	_sim.left.connect(_on_people_changed)
	_sim.hired.connect(_on_staff_changed)
	_sim.fired.connect(_on_staff_changed)
	_sim.bankruptcy_changed.connect(_on_bankruptcy_changed)
	_sim.banners.texts = StringTable.load_from(_resolved_import_dir,
			["ui/banner_messages_text.json", "ui/building_friendly_name_text.json",
			"ui/general_comments_text.json"])
	_name_text = StringTable.load_from(_resolved_import_dir,
			["ui/building_friendly_name_text.json", "ui/decoration_friendly_name_text.json"])
	_sim.banners.ticker.changed.connect(_on_ticker_changed)
	_sim.banners.popup.connect(_ui_sound)

	_crowd = Crowd.new()
	_crowd.name = "People"
	_world.add_child(_crowd)
	_crowd.setup(_resolved_import_dir, _world, _session, _sim, _nav, randi())

	_events_view = EventView.new()
	_events_view.name = "Events"
	_world.add_child(_events_view)
	_events_view.setup(_resolved_import_dir, _world, _camera, _session, _sim)

	_grounds_view = GroundsView.new()
	_grounds_view.name = "Grounds"
	_world.add_child(_grounds_view)
	_grounds_view.setup(_resolved_import_dir, _session, _sim)

	_session.clock.day_ended.connect(_on_day_ended)
	_session.ledger.changed.connect(_on_money_changed)
	_session.placed.connect(_on_buildings_changed)
	_session.removed.connect(_on_buildings_removed)
	_on_money_changed(_session.ledger.money)
	_select_speed(1)
	_build_panel.setup(_resolved_import_dir, _session.catalog, _session.rules)
	_staff_panel.setup(_resolved_import_dir, _sim)
	if _build_menu != null:
		_build_menu.set_session(_session)
	if _hire_menu != null:
		_hire_menu.set_sim(_sim)
	if _objects_menu != null:
		_objects_menu.set_session(_session)
		_paths_menu.set_session(_session)
	if _stats_panels != null:
		_stats_panels.set_sim(_sim)
		_stats_lists.set_sim(_sim)
	if _graphs_menu != null:
		_graphs_menu.set_sim(_sim)
	var desc := String(lvl["description"])
	_status_label.text = desc if not desc.is_empty() else String(lvl["name"])
	_sync_hud_visibility()
	_refresh_hud(true)
	_refresh_havoc_menu()
	_refresh_events_menu()
	_sim.banners.begin()
	_sim.news.begin()
	_sync_modern_model()
	_start_stories()
	Mods.level_loaded(self)
	return true


func _clear_session() -> void:
	if _stories != null:
		_stories.detach()
		_stories = null
	_music_emergency = false
	_challenge = null
	_result_pause = false
	if _objectives_dialog != null:
		_objectives_dialog.set_challenge(null, null)
	_close_modern_report()
	close_newspaper()
	close_interior()
	if _build_menu != null:
		_build_menu.set_session(null)
	if _hire_menu != null:
		_hire_menu.set_sim(null)
	if _objects_menu != null:
		_objects_menu.set_session(null)
	if _paths_menu != null:
		_paths_menu.set_session(null)
	if _banner_history_dialog != null:
		_banner_history_dialog.set_messages(PackedStringArray())
		_banner_history_dialog.set_open(false)
	if _are_you_sure_dialog != null:
		_are_you_sure_dialog.close()
	if _modern_hud != null:
		_modern_hud.close_dialog()
	_modern_bankrupt = false
	_close_hud_dialogs()
	if _bankruptcy_dialog != null:
		_bankruptcy_dialog.set_open(false)
	clear_building_selection()
	if _stats_panels != null:
		_stats_panels.set_sim(null)
		_stats_lists.set_sim(null)
	if _graphs_menu != null:
		_graphs_menu.set_sim(null)
	_clear_ghost()
	_clear_paint()
	_clear_hire_ghost()
	_bulldozing = false
	if _grounds_view != null:
		if is_instance_valid(_grounds_view):
			_grounds_view.clear()
			if _grounds_view.get_parent() != null:
				_grounds_view.get_parent().remove_child(_grounds_view)
			_grounds_view.free()
		_grounds_view = null
	if _events_view != null:
		if is_instance_valid(_events_view):
			_events_view.clear()
			if _events_view.get_parent() != null:
				_events_view.get_parent().remove_child(_events_view)
			_events_view.free()
		_events_view = null
	if _crowd != null:
		if is_instance_valid(_crowd):
			_crowd.clear()
			if _crowd.get_parent() != null:
				_crowd.get_parent().remove_child(_crowd)
			_crowd.free()
		_crowd = null
	if is_instance_valid(_world_sounds):  # also reached from NOTIFICATION_PREDELETE
		_world_sounds.unbind_events()
	if _sim != null:
		if _sim.enrolled.is_connected(_on_people_changed):
			_sim.enrolled.disconnect(_on_people_changed)
		if _sim.left.is_connected(_on_people_changed):
			_sim.left.disconnect(_on_people_changed)
		if _sim.hired.is_connected(_on_staff_changed):
			_sim.hired.disconnect(_on_staff_changed)
		if _sim.fired.is_connected(_on_staff_changed):
			_sim.fired.disconnect(_on_staff_changed)
		if _sim.bankruptcy_changed.is_connected(_on_bankruptcy_changed):
			_sim.bankruptcy_changed.disconnect(_on_bankruptcy_changed)
		if _sim.events.started.is_connected(_on_disaster_started):
			_sim.events.started.disconnect(_on_disaster_started)
		if _sim.events.ended.is_connected(_on_disaster_ended):
			_sim.events.ended.disconnect(_on_disaster_ended)
		if _sim.banners.ticker.changed.is_connected(_on_ticker_changed):
			_sim.banners.ticker.changed.disconnect(_on_ticker_changed)
		if _sim.banners.popup.is_connected(_ui_sound):
			_sim.banners.popup.disconnect(_ui_sound)
		_sim = null
	_nav = null
	if _session != null:
		if _session.ledger.changed.is_connected(_on_money_changed):
			_session.ledger.changed.disconnect(_on_money_changed)
		if _session.placed.is_connected(_on_buildings_changed):
			_session.placed.disconnect(_on_buildings_changed)
		if _session.removed.is_connected(_on_buildings_removed):
			_session.removed.disconnect(_on_buildings_removed)
		if _session.get_parent() != null:
			_session.get_parent().remove_child(_session)
		_session.free()
		_session = null
	_last_day = -1
	_last_students = -1
	_last_stars_text = ""
	_hud_report_card.clear()
	_money_label.text = "$0"
	_day_label.text = "Day 0"
	_students_label.text = "Students: 0"
	_stars_label.text = "Stars 0.00"
	_build_panel.clear()
	_build_panel.visible = _hud == null
	_staff_panel.clear()
	_report_card_panel.clear()
	_sync_modern_model()
	_sync_hud_visibility()
	_refresh_havoc_menu()
	_refresh_events_menu()


func _clear_hire_ghost() -> void:
	_moving_staff = null
	if is_instance_valid(_world_sounds):  # also reached from NOTIFICATION_PREDELETE
		_world_sounds.end_carry()
	if _hire_ghost != null:
		if is_instance_valid(_hire_ghost):
			if _hire_ghost.get_parent() != null:
				_hire_ghost.get_parent().remove_child(_hire_ghost)
			_hire_ghost.free()
		_hire_ghost = null
	_hire_ghost_mat = null
	_hiring_candidate = null


func _clear_ghost() -> void:
	_moving_building = 0
	if _ghost != null:
		if _ghost.get_parent() != null:
			_ghost.get_parent().remove_child(_ghost)
		_ghost.free()
		_ghost = null
		_show_brackets(null)
	_ghost_mat = null
	_placing_def = null
	_has_ghost_point = false


func _clear_paint() -> void:
	_paint_kind = ""
	_paint_style = 0
	_reset_paint_stroke()


func _reset_paint_stroke() -> void:
	_set_stroke_preview([])
	_painting_stroke = false
	_has_last_paint_cell = false
	_last_paint_cell = Vector2i.ZERO
	_stroke_tiles = 0
	_stroke_cost = 0
	_stroke_refusal = ""


## Sets how a drag paints: one of PAINT_MODES (anything else is "brush"). A stroke in progress is dropped.
func set_paint_mode(mode: String) -> void:
	paint_mode = mode if mode in PAINT_MODES else "brush"
	if _session != null:
		_reset_paint_stroke()


# A drag starts on `cell` (mouse, finger or the pad's A).
func _stroke_begin(cell: Vector2i) -> void:
	_reset_paint_stroke()
	_painting_stroke = true
	if paint_mode == "brush":
		_paint_stroke_to(cell)
	else:
		_stroke_anchor = cell
		_stroke_to = cell
		_set_stroke_preview(_stroke_cells(cell, cell))


func _stroke_move(cell: Vector2i) -> void:
	if not _painting_stroke:
		return
	if paint_mode == "brush":
		_paint_stroke_to(cell)
	elif cell != _stroke_to:  # a smart route is a search: only when the pointer reaches another cell
		_stroke_to = cell
		_set_stroke_preview(_stroke_cells(_stroke_anchor, cell))


# The drag ends: a line, area or smart stroke paints the cells it showed.
func _stroke_end() -> void:
	if _painting_stroke and paint_mode != "brush" and _session != null:
		var cells := _stroke_preview.duplicate()
		_set_stroke_preview([])
		_stroke_tiles = 0
		_stroke_cost = 0
		_stroke_refusal = ""
		for c in cells:
			_apply_paint_cell(c)
		_update_paint_status()
	_set_stroke_preview([])
	_painting_stroke = false
	_has_last_paint_cell = false


func _set_stroke_preview(cells: Array[Vector2i]) -> void:
	_stroke_preview = cells
	if _session == null or _session.ground == null:
		return
	var shown := {}
	for c in cells:
		shown[c] = _paint_kind == _ERASE_KIND or _session.check_paint(c, _paint_kind, _paint_style) != "blocked"
	_session.ground.set_preview(shown)


# The cells a `paint_mode` stroke from `a` to `b` covers, in painting order.
func _stroke_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	match paint_mode:
		"line":  # along whichever grid axis the drag mostly follows
			return _line_cells(a, Vector2i(b.x, a.y) if absi(b.x - a.x) >= absi(b.y - a.y) else Vector2i(a.x, b.y))
		"box":
			var out: Array[Vector2i] = []
			for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
				for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
					out.append(Vector2i(x, y))
			return out
		"smart":
			return _smart_route(a, b)
	return _line_cells(a, b)


## Smart paths: the shortest route from `a` to `b` in grid steps that goes round buildings and anything else the
## ground can't take, preferring cells that already have this path (so it joins the paths there). Erasing, or no
## route inside the search area, gives the straight line.
func _smart_route(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	if a == b or _paint_kind == _ERASE_KIND:
		return _line_cells(a, b)
	var margin := 12
	var region := Rect2i(Vector2i(mini(a.x, b.x), mini(a.y, b.y)) - Vector2i(margin, margin),
			(b - a).abs() + Vector2i(2 * margin + 1, 2 * margin + 1))
	if region.get_area() > 22500:  # shortcut: a 150x150 search at most per move; a longer drag goes straight
		return _line_cells(a, b)
	var astar := AStarGrid2D.new()
	astar.region = region
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var c := Vector2i(x, y)
			var reason := _session.check_paint(c, _paint_kind, _paint_style)
			if reason == "blocked":
				astar.set_point_solid(c)
			elif reason == "same":
				astar.set_point_weight_scale(c, 0.5)
	if astar.is_point_solid(a) or astar.is_point_solid(b):
		return _line_cells(a, b)
	var route := astar.get_id_path(a, b)
	return route if not route.is_empty() else _line_cells(a, b)


## The cells a line, area or smart drag would paint now (empty while none is in progress).
func stroke_preview() -> Array[Vector2i]:
	return _stroke_preview


func _paint_stroke_to(cell: Vector2i) -> void:
	if not _has_last_paint_cell:
		_has_last_paint_cell = true
		_last_paint_cell = cell
		_apply_paint_cell(cell)
		_update_paint_status()
		return
	if cell == _last_paint_cell:
		return
	var cells := _line_cells(_last_paint_cell, cell)
	for i in range(1, cells.size()):
		_apply_paint_cell(cells[i])
	_last_paint_cell = cell
	_update_paint_status()


func _apply_paint_cell(cell: Vector2i) -> bool:
	if _paint_kind == _ERASE_KIND:
		if _session.unpaint(cell):
			if _nav != null:
				_nav.refresh_cell(cell)
			if _stroke_tiles == 0:
				_ui_sound("bulldozer")  # once per drag that clears something
			_stroke_tiles += 1
			return true
		return false
	var reason := _session.check_paint(cell, _paint_kind, _paint_style)
	if reason == "same":
		return true
	if not reason.is_empty():
		_stroke_refusal = reason
		return false
	var money_before := _session.ledger.money
	if not _session.paint(cell, _paint_kind, _paint_style):
		_stroke_refusal = "blocked"
		return false
	if _nav != null:
		_nav.refresh_cell(cell)
	_stroke_tiles += 1
	_stroke_cost += money_before - _session.ledger.money
	return true


func _update_paint_status() -> void:
	if _stroke_tiles > 0:
		var unit := "tile" if _stroke_tiles == 1 else "tiles"
		if _paint_kind == _ERASE_KIND:
			_status_label.text = "Erase: %d %s" % [_stroke_tiles, unit]
		else:
			_status_label.text = "%s: %d %s, $%d" % [_paint_label(_paint_kind), _stroke_tiles, unit, _stroke_cost]
	elif not _stroke_refusal.is_empty():
		_status_label.text = BuildSession.refusal_text(_stroke_refusal)


func _viewport_pos_from_event(local_pos: Vector2) -> Vector2:
	var shrink := maxi(1, _viewport_container.stretch_shrink)
	return local_pos / float(shrink)


func _select_speed(speed: int) -> void:
	if speed > 0 and ((_sim != null and _sim.bankrupt) or (_bankruptcy_dialog != null and _bankruptcy_dialog.is_open())
			or (_objectives_dialog != null and _objectives_dialog.is_forced())):
		speed = 0
	if _speed_buttons.has(speed):
		(_speed_buttons[speed] as Button).set_pressed_no_signal(true)
	if _session != null:
		if speed == 0 and _session.clock.speed > 0:
			_resume_speed = _session.clock.speed
		_session.clock.speed = speed
		_refresh_hud_speed(speed)


func _toggle_pause() -> void:
	_select_speed(_resume_speed if _session.clock.speed == 0 else 0)


func _refresh_hud_speed(speed: int) -> void:
	if _hud == null:
		return
	for i in _HUD_SPEEDS.size():
		var radial := _hud.widget("radial", i)
		var selected := speed == _HUD_SPEEDS[i]
		if radial.selected != selected:
			radial.selected = selected
	var paused := speed == 0 and not is_newspaper_open()
	var pause := _hud.widget("pause")
	if pause.selected != paused:
		pause.selected = paused
	var show_pause := paused and (_bankruptcy_dialog == null or not _bankruptcy_dialog.is_open()) \
			and (_are_you_sure_dialog == null or not _are_you_sure_dialog.is_open())
	var touch := _touch_in_use()
	_hud.widget("pause_overlay").visible = show_pause
	# A finger's tap on the banner goes through to the world, which resumes the game (_tap_resumes).
	_hud.widget("pause_overlay").mouse_filter = Control.MOUSE_FILTER_IGNORE if touch else Control.MOUSE_FILTER_STOP
	var pad := PadGlyphs.active() and not touch
	_hud.set_text("pause_subtitle", ("" if not show_pause else _TAP_TO_CONTINUE if touch \
			else _pad_subtitle() if pad else _hud_text.lookup("press SPACEBAR to continue")))
	_sync_pad_subtitle_icon(show_pause and pad)
	_sync_pad_popup(speed)


## Whether the player is on a touch screen: the last input was touch, or this is a phone or tablet (no space bar).
func _touch_in_use() -> bool:
	return TouchInput.active or OS.has_feature("android")

## A tap on the world while the pause banner is up resumes the game, unless a tool is using the tap.
func _tap_resumes() -> bool:
	if _hud == null or not _hud.widget("pause_overlay").visible or _ghost != null or _bulldozing \
			or not _paint_kind.is_empty() or _hiring_candidate != null or _moving_staff != null:
		return false
	_toggle_pause()
	return true


# --- Pad: placing, hiring and painting under the view's centre, and the controls popup while paused (M12).
# While the pad is in use and a tool is on, the ghost (or hire ghost, or brush) follows the ground point at the
# centre of the view; the sticks and the d-pad move the view under it, A / B / X / Y act on it.


func _pad_centre() -> Vector2:
	return _viewport.get_visible_rect().size * 0.5


## True while a pad drives a placement tool and nothing else (a dialog, the newspaper) has the buttons.
func _pad_owns_view() -> bool:
	return PadGlyphs.active() and _session != null and is_visible_in_tree() and not is_interior_open() \
			and (_ghost != null or _hiring_candidate != null or not _paint_kind.is_empty() or _bulldozing \
			or _moving_staff != null) and not _pad_modal_open() and not (_pad_menus != null and _pad_menus.busy())


## A dialog or report is up (the controls popup itself does not count).
func _pad_modal_open() -> bool:
	return is_newspaper_open() or _modern_report != "" \
			or (_modern_hud != null and _modern_hud.dialog() != null and _modern_hud.dialog() != _pad_popup) \
			or (_are_you_sure_dialog != null and _are_you_sure_dialog.is_open()) \
			or (_save_dialog != null and _save_dialog.is_open()) \
			or (_options_menu != null and _options_menu.is_open()) \
			or (_objectives_dialog != null and _objectives_dialog.is_open()) \
			or (_banner_history_dialog != null and _banner_history_dialog.is_open()) \
			or (_bankruptcy_dialog != null and _bankruptcy_dialog.is_open())


# Every frame: the tool follows the view's centre, the left stick pans the view and leaves the pointer, the reticle
# shows. (The camera moves after this in the frame, so the ghost is one frame behind the view.)
func _pad_follow_centre() -> void:
	var owns := _pad_owns_view()
	PadCursor.suspended = owns
	if _camera != null:
		_camera.pad_left_stick_pans = owns
	if _pad_reticle != null:
		_pad_reticle.visible = owns
	if not owns:
		_pad_painting = false
		return
	var hit: Variant = _ground_point_at(_pad_centre())
	if not hit is Vector3:
		return
	var p := hit as Vector3
	if _hiring_candidate != null:
		set_hire_ground_point(p)
	elif not _paint_kind.is_empty():
		if _pad_painting:
			_stroke_move(_session.grid.cell_at(Vector2(p.x, p.z)))
	elif _ghost != null:
		set_ghost_ground_point(p)


## A pad button. True if it was used here: B hides the controls popup; with a tool on, A places, hires, paints
## (held) or sells, B cancels, Y turns the ghost and X places and keeps placing.
func _pad_button(jb: InputEventJoypadButton) -> bool:
	if jb.button_index == JOY_BUTTON_B and jb.pressed and _session != null \
			and (_pad_popup != null or (_pad_panel != null and _pad_panel.visible)):
		_pad_popup_hidden = true
		_sync_pad_popup(_session.clock.speed)
		return true
	if jb.button_index == JOY_BUTTON_A and not jb.pressed and _pad_painting:
		_pad_painting = false
		_stroke_end()
		return true
	if not jb.pressed or not _pad_owns_view():
		return false
	match jb.button_index:
		JOY_BUTTON_A:
			_pad_confirm()
		JOY_BUTTON_B:
			if _hiring_candidate != null:
				cancel_hire()
			elif not _paint_kind.is_empty():
				end_paint()
			else:
				cancel_placement()
		JOY_BUTTON_X:
			if _ghost == null:
				return false
			confirm_placement(true)
		JOY_BUTTON_Y:
			if _ghost == null:
				return false
			rotate_ghost()
		_:
			return false
	return true


func _pad_confirm() -> void:
	var hit: Variant = _ground_point_at(_pad_centre())
	if not hit is Vector3:
		return
	var p := hit as Vector3
	if _moving_staff != null:  # the drop is the mouse's: a click at the centre
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = _pad_centre() * float(maxi(1, _viewport_container.stretch_shrink))
		_handle_viewport_input(click)
	elif _hiring_candidate != null:
		confirm_hire_at(p)
	elif not _paint_kind.is_empty():
		_pad_painting = true
		_stroke_begin(_session.grid.cell_at(Vector2(p.x, p.z)))
	elif _ghost != null:
		set_ghost_ground_point(p)
		confirm_placement(false)
	elif _bulldozing:
		request_bulldoze_at(p)


## Whether the controls popup is wanted: paused with a pad connected, not hidden by B since the pause began, and not
## when the newspaper, a forced dialog or the like is what paused the game.
func _pad_popup_wanted(speed: int) -> bool:
	return speed == 0 and _session != null and not _pad_popup_hidden and not connected_pads.call().is_empty() \
			and not _result_pause and not (_sim != null and _sim.bankrupt) and not _pad_modal_open()


# Shows or hides the controls popup (the original's panel, or the modern window) to match the pause.
func _sync_pad_popup(speed: int) -> void:
	if speed > 0:
		_pad_popup_hidden = false  # resumed: the next pause shows it again
	if _pad_popup != null and (_modern_hud == null or _modern_hud.dialog() != _pad_popup):
		_pad_popup = null  # Esc, Done or another window closed it
		_pad_popup_hidden = true
	var want := _pad_popup_wanted(speed)
	var modern := _modern_active()
	if _pad_panel != null:
		_pad_panel.visible = want and not modern
	if want and modern and _pad_popup == null and _modern_hud.dialog() == null:
		_pad_popup = ModernPadControlsWindow.new()
		_modern_hud.open_dialog(_pad_popup)
	elif _pad_popup != null and not (want and modern):
		var win := _pad_popup
		_pad_popup = null
		if _modern_hud.dialog() == win:
			_modern_hud.close_dialog()


# "press [View icon] to continue": the banner's own words with the icon where SPACEBAR was (blank spaces
# hold its place).
func _pad_subtitle_parts() -> PackedStringArray:
	var parts := _hud_text.lookup("press SPACEBAR to continue").split("SPACEBAR")
	return parts if parts.size() == 2 else PackedStringArray([parts[0], ""])


func _pad_subtitle() -> String:
	var label := _hud.text_label("pause_subtitle")
	var font := label.get_theme_font("font")
	var space := font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	var parts := _pad_subtitle_parts()
	return parts[0] + " ".repeat(ceili((_PAD_ICON_PX + 4.0) / maxf(space, 1.0))) + parts[1]


func _sync_pad_subtitle_icon(on: bool) -> void:
	var label := _hud.text_label("pause_subtitle")
	if _pad_subtitle_icon == null and on and label != null:
		_pad_subtitle_icon = TextureRect.new()
		_pad_subtitle_icon.name = "PadViewIcon"
		_pad_subtitle_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pad_subtitle_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pad_subtitle_icon.custom_minimum_size = Vector2(_PAD_ICON_PX, _PAD_ICON_PX)
		_pad_subtitle_icon.size = Vector2(_PAD_ICON_PX, _PAD_ICON_PX)
		label.add_child(_pad_subtitle_icon)
	if _pad_subtitle_icon == null:
		return
	_pad_subtitle_icon.visible = on
	if on:
		var font := label.get_theme_font("font")
		var font_size := label.get_theme_font_size("font_size")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var before := font.get_string_size(_pad_subtitle_parts()[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_pad_subtitle_icon.texture = PadGlyphs.texture("view")
		_pad_subtitle_icon.position = \
				Vector2((label.size.x - width) * 0.5 + before + 2.0, (label.size.y - _PAD_ICON_PX) * 0.5)


func _ground_point_at(vp_pos: Vector2) -> Variant:
	if _camera == null or _world == null:
		return null
	var origin := _camera.project_ray_origin(vp_pos)
	var dir := _camera.project_ray_normal(vp_pos)
	if absf(dir.y) < 1e-6:
		return null
	var t := (_world.ground_height() - origin.y) / dir.y
	if t < 0.0:
		return null
	return origin + dir * t


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _session == null:
		return
	if (TouchInput.active and event is InputEventMouseButton
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		var tap := event as InputEventMouseButton
		if tap.pressed:
			_touch_on_world = true
		if not _paint_kind.is_empty():
			_handle_viewport_input(event)  # painting follows the finger from the first touch
			return
		# A finger may be about to pan or press for long, so its click waits until it lifts: only a tap acts.
		if tap.pressed:
			_touch_press = tap
			_viewport_container.accept_event()
			return
		var press := _touch_press
		_touch_press = null
		if press != null and TouchInput.is_tap():
			if _tap_resumes():
				_viewport_container.accept_event()
			else:
				_handle_viewport_input(press)
		else:
			_viewport_container.accept_event()
		return
	_handle_viewport_input(event)


func _handle_viewport_input(event: InputEvent) -> void:
	if _moving_staff != null and event is InputEventMouseButton:
		var drop := event as InputEventMouseButton
		if drop.pressed and drop.button_index == MOUSE_BUTTON_RIGHT:
			cancel_placement()
			_viewport_container.accept_event()
		elif drop.pressed and drop.button_index == MOUSE_BUTTON_LEFT:
			var ground: Variant = _ground_point_at(_viewport_pos_from_event(drop.position))
			if ground is Vector3:
				var cell := _session.grid.cell_at(Vector2(ground.x, ground.z))
				var member := _moving_staff
				if _crowd.relocate_staff(member, cell):
					_ui_sound("place_building")
					cancel_placement()
					select_person(member)
				elif _modern_theme_on():
					_status_label.text = "blocked"  # the modern bar words it
			_viewport_container.accept_event()
		return
	if _ghost == null and _hiring_candidate == null and not _bulldozing and _paint_kind.is_empty():
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var point := _viewport_pos_from_event(mb.position)
				if select_person(_person_at(point)):
					_viewport_container.accept_event()
					return
				var hit: Variant = _ground_point_at(point)
				if hit is Vector3:
					var id := select_building_at(hit as Vector3)
					if mb.double_click and id > 0 \
							and InteriorView.has_interior(_resolved_import_dir, _session.def_of(id)):
						open_interior(id)
				else:
					clear_building_selection()
				_viewport_container.accept_event()
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _paint_kind.is_empty():
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0 \
					and TouchInput.fingers() < 2:  # a second finger pans instead
				var hit: Variant = _ground_point_at(_viewport_pos_from_event(mm.position))
				if hit is Vector3:
					var p := hit as Vector3
					var cell := _session.grid.cell_at(Vector2(p.x, p.z))
					if _painting_stroke:
						_stroke_move(cell)
					else:
						_stroke_begin(cell)
				_viewport_container.accept_event()
			elif _painting_stroke:
				_stroke_end()
		elif _hiring_candidate != null and (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0:
			var hit: Variant = _ground_point_at(_viewport_pos_from_event(mm.position))
			if hit is Vector3:
				set_hire_ground_point(hit as Vector3)
		elif _ghost != null and (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0 and not TouchInput.active:
			var hit: Variant = _ground_point_at(_viewport.get_mouse_position())
			if hit is Vector3:
				set_ghost_ground_point(hit as Vector3)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not _paint_kind.is_empty():
				if mb.pressed:
					var hit: Variant = _ground_point_at(_viewport_pos_from_event(mb.position))
					if hit is Vector3:
						var p := hit as Vector3
						_stroke_begin(_session.grid.cell_at(Vector2(p.x, p.z)))
				else:
					_stroke_end()
				_viewport_container.accept_event()
				return
			if mb.pressed:
				if _hiring_candidate != null:
					var hit: Variant = _ground_point_at(_viewport_pos_from_event(mb.position))
					if hit is Vector3:
						confirm_hire_at(hit as Vector3)
				else:
					var hit: Variant = _ground_point_at(_viewport_pos_from_event(mb.position) if TouchInput.active \
							else _viewport.get_mouse_position())
					if _ghost != null:
						if hit is Vector3:
							set_ghost_ground_point(hit as Vector3)
						if not TouchInput.active:  # a finger only moves the ghost: the bar's Place button places
							confirm_placement(mb.shift_pressed)
					elif _bulldozing and hit is Vector3:
						request_bulldoze_at(hit as Vector3)
			_viewport_container.accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if _hiring_candidate != null:
				if mb.pressed:
					cancel_hire()
				_viewport_container.accept_event()
			elif not _paint_kind.is_empty():
				if mb.pressed:
					end_paint()
				_viewport_container.accept_event()
			elif _ghost != null:
				if mb.pressed:
					rotate_ghost()
				_viewport_container.accept_event()


func _touch_camera() -> GameCamera:
	return _camera if _touch_on_world and not is_interior_open() and is_visible_in_tree() else null


func _on_touch_pan(relative: Vector2, fingers: int) -> void:
	if _touch_camera() != null and (fingers > 1 or _paint_kind.is_empty()):  # one finger paints while painting
		_camera.drag_pan(relative / float(maxi(1, _viewport_container.stretch_shrink)))


func _on_touch_pinch(factor: float) -> void:
	if _touch_camera() != null:
		_camera.touch_pinch(factor)


func _on_touch_twist(direction: int) -> void:
	if _touch_camera() != null:
		_camera.touch_twist(direction)


func _on_touch_long_pressed(_at: Vector2) -> void:
	_touch_tip = true


func _on_touch_ended() -> void:
	_touch_on_world = false
	_touch_press = null


# The bar for a finger: shown while placing a building, only while the last input was touch.
func _sync_touch_bar() -> void:
	if _touch_bar == null:
		return
	var show_bar := TouchInput.active and _ghost != null and is_visible_in_tree()
	if show_bar and not _touch_bar.visible:
		_touch_bar.set_modern_theme(_modern_hud.theme if _modern_active() else null,
				_modern_hud.ui_scale if _modern_active() else UiMetrics.scale_for(
					_viewport_container.size.y, UiMetrics.safe_rect(_viewport_container.size).size))
		_touch_bar.reset_size()
		_touch_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE,
				roundi(_viewport_container.size.y * 0.16))
	_touch_bar.visible = show_bar


func _person_at(point: Vector2) -> Person:
	if _stats_panels == null or _crowd == null or not _camera.is_inside_tree():
		return null
	var nearest: Person
	var depth := INF
	for view: PersonView in _crowd.staff_views() + _crowd.student_views():
		if not view.visible or not _stats_panels.has_person_panel(view.person):
			continue
		var feet := view.global_position
		if _camera.is_position_behind(feet):
			continue
		var foot_pixel := _camera.unproject_position(feet)
		var head_pixel := _camera.unproject_position(feet + Vector3.UP * 2.0)
		var radius := maxf(4.0, foot_pixel.distance_to(head_pixel) * 0.23)
		var bounds := Rect2(foot_pixel, Vector2.ZERO).expand(head_pixel).grow(radius)
		var distance := _camera.global_position.distance_squared_to(feet)
		if bounds.has_point(point) and distance < depth:
			nearest = view.person
			depth = distance
	return nearest


func _on_stats_item_selected(item: Variant) -> void:
	if item is Person:
		if select_person(item):
			var view := _crowd.view_of(item)
			if view != null:
				var room := _person_preview_room(view)
				if room != 0 and _session.node_of(room) != null:
					_camera.focus(_session.node_of(room).position)
				else:
					_camera.focus(view.position)
	elif select_building(item):
		var building := _session.node_of(item)
		if building != null:
			_camera.focus(building.position)


func _on_stats_action(action: String) -> void:
	match action:
		"close":
			clear_building_selection()
		"tab":
			_sync_stats_preview()
		"fire":
			request_fire_staff(_stats_panels.person)
		"sell":
			request_sell_building(_selected_building_id)
		"move":
			var id := _selected_building_id
			var node := _session.node_of(id)
			var rot := _session.rotation_of(id)
			if node != null and begin_placement(_session.def_of(id).id):
				_moving_building = id
				_ghost_rot = rot
				var plan := _session.footprint(_placing_def).placed_rects(node.transform)
				var bounds := plan[0]
				for rect: Rect2 in plan:
					bounds = bounds.merge(rect)
				var center := bounds.get_center()
				set_ghost_ground_point(Vector3(center.x, node.position.y, center.y))
				_close_imported_menus()
		"pickUp":
			var member := _stats_panels.person
			cancel_placement()
			clear_building_selection()
			_close_imported_menus()
			_moving_staff = member
			_world_sounds.begin_carry(member, _crowd.view_of(member))
			_status_label.text = "Choose where to move %s" % member.name


func _person_preview_room(view: PersonView) -> int:
	if view == null:
		return 0
	if view.state == PersonView.State.IN_CLASS:
		return view.target_room_id
	if view.state == PersonView.State.IN_ERRAND:
		return view.errand_building_id
	return 0


func _layout_stats_preview() -> void:
	var card := _hud.widget("reportcard")
	# Size first: a size change moves a Control whose grow direction is "both" (the interior scene's root).
	_stats_preview.size = card.size * card.scale
	_stats_preview.position = card.position
	_follow_viewport.size = Vector2i(_stats_preview.size).max(Vector2i(2, 2))


func _sync_stats_preview() -> void:
	if _stats_preview == null:
		return
	var room := 0
	var follow: PersonView
	if _stats_panels.wants_preview():
		room = _stats_panels.building_id
		if _stats_panels.person != null and _crowd != null:
			follow = _crowd.view_of(_stats_panels.person)
			room = _person_preview_room(follow)
	if room != _stats_preview_room:
		_stats_preview_room = room
		_stats_preview.clear()
		var def := _session.def_of(room) if room > 0 and _session != null else null
		if def != null and InteriorView.has_interior(_resolved_import_dir, def) \
				and _stats_preview.open_building(_resolved_import_dir, def, _building_display_name(def)):
			_stats_preview.bind_sim(_resolved_import_dir, _sim, room, _crowd)
	var inside := room > 0 and _stats_preview.get_building_def() != null
	var outside := not inside and follow != null and follow.visible and _viewport.is_inside_tree()
	_stats_preview.visible = inside
	var card := _hud.widget("reportcard")
	card.visible = not inside
	card.content_texture = _follow_viewport.get_texture() if outside else null
	_follow_viewport.render_target_update_mode = \
			SubViewport.UPDATE_WHEN_VISIBLE if outside else SubViewport.UPDATE_DISABLED
	if outside:
		var scene_world := _viewport.find_world_3d()
		if _follow_viewport.world_3d != scene_world:
			_follow_viewport.world_3d = scene_world
		var target := follow.global_position + Vector3.UP
		_follow_camera.look_at_from_position(target + Vector3(5.0, 5.0, 7.0), target)
	elif _follow_viewport.world_3d != null:
		_follow_viewport.world_3d = null
	for field: String in _REPORT_FIELDS:
		var label := _hud.text_label(field)
		label.visible = not inside and not outside and not label.text.is_empty()


func _sync_preview_occupants(delta: float) -> void:
	if is_preview_interior_active():
		get_preview_interior_view().sync_occupants(delta)


func _is_view_hovered() -> bool:
	if not is_inside_tree():
		return false
	var over := get_viewport().gui_get_hovered_control()
	if _modern_hud != null and over != null and _modern_hud.is_ancestor_of(over):
		return false
	if _hud != null and _hud.is_visible_in_tree():
		var hovered := get_viewport().gui_get_hovered_control() as UiWidget
		if hovered != null and _viewport_container.is_ancestor_of(hovered):
			return false
	if _hovered:
		return true
	if _viewport_container == null or not _viewport_container.is_visible_in_tree():
		return false
	var local_pos := _viewport_container.get_local_mouse_position()
	return Rect2(Vector2.ZERO, _viewport_container.size).has_point(local_pos)


func _is_text_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focused := vp.gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit


func _on_money_changed(money: int) -> void:
	_money_label.text = Ledger.format_money(money)
	if _hud != null:
		_hud.set_text("money", _money_label.text)


func _on_speed_pressed(speed: int) -> void:
	_select_speed(speed)


func _on_build_panel_selected(def_id: String) -> void:
	begin_placement(def_id)


func _on_build_panel_paint_selected(kind: String, style: int) -> void:
	begin_paint(kind, style)


func _on_build_panel_bulldoze_toggled(active: bool) -> void:
	if active:
		begin_bulldoze()
	else:
		cancel_placement()


func _on_staff_hire_requested(candidate: Person) -> void:
	begin_hire(candidate)


func _on_staff_fire_requested(member: Person) -> void:
	request_fire_staff(member)


func _on_people_changed(_student: Person) -> void:
	if _stats_panels != null:
		if _stats_panels.person == _student and not _sim.students.has(_student):
			clear_building_selection()
		_stats_lists.refresh()
	if is_interior_open():
		_interior_view.sync_occupants(0.0)
	else:
		_sync_preview_occupants(0.0)
	_refresh_hud(true)


## A note that isn't a banner (the original shows none): the status line only.
func _set_status(message: String) -> void:
	_status_label.text = message


## Plays interface sound `sound` from the import (a no-op without sound files).
func _ui_sound(sound: String) -> void:
	UiSounds.play(_resolved_import_dir, sound)


## The building the latest ticker message points at (docs/banners.md, rule 5), or 0 when it points nowhere.
func ticker_location() -> int:
	if _sim == null or _session == null:
		return 0
	var id := _sim.banners.ticker.location
	return id if id > 0 and _session.node_of(id) != null else 0


## Centres the camera on the latest ticker message's building (the Focus arrow, or F). False when it has none.
func focus_ticker_location() -> bool:
	var id := ticker_location()
	if id == 0 or _camera == null:
		return false
	var node := _session.node_of(id)
	var at := node.position  # the mesh origin, a corner of the lot: centre on the footprint instead
	var rects := _session.footprint(_session.def_of(id)).placed_rects(node.transform)
	if not rects.is_empty():
		var r: Rect2 = rects[0]
		for x: Rect2 in rects:
			r = r.merge(x)
		at = Vector3(r.get_center().x, at.y, r.get_center().y)
	_camera.focus(at)
	return true


# The Focus arrow: grey while the ticker points nowhere, else the blinking lit art, lighter under the mouse.
func _refresh_hud_focus() -> void:
	var lit := ticker_location() != 0
	var focus := _hud.widget("FocusNormal")
	_hud.widget("FocusInactive").visible = not lit
	focus.visible = lit
	var hovered := lit and is_inside_tree() and get_viewport().gui_get_hovered_control() == focus
	_focus_held = _focus_held and hovered
	_hud.widget("FocusHighlight").visible = hovered and not _focus_held
	_hud.widget("FocusDown").visible = hovered and _focus_held


func _on_focus_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_focus_held = true
	elif _focus_held:
		_focus_held = false
		if not TouchInput.active or TouchInput.is_tap():
			focus_ticker_location()
	_refresh_hud_focus()


## The ticker's banner changed: show it on the HUD and add shown banners to Message History.
func _on_ticker_changed(text: String) -> void:
	if _hud != null:
		_hud.set_text("ticker", text)
	if _banner_history_dialog != null and _sim != null:
		_banner_history_dialog.set_messages(_sim.banners.ticker.history)


func _on_staff_changed(_member: Person) -> void:
	if _stats_panels != null:
		if _stats_panels.person == _member and not _sim.staff.has(_member):
			clear_building_selection()
		if _moving_staff == _member and not _sim.staff.has(_member):
			cancel_placement()
		_stats_lists.refresh()
	_staff_panel.refresh_hired()
	if _hire_menu != null:
		_hire_menu.refresh()
	if is_interior_open():
		_interior_view.sync_occupants(0.0)
	else:
		_sync_preview_occupants(0.0)
	_refresh_hud(true)


func _on_havoc_pressed(anchor: Control = null) -> void:
	_refresh_havoc_menu()
	if anchor == null:
		anchor = _havoc_button
	var at := anchor.get_screen_position() + Vector2(0.0, anchor.size.y * anchor.scale.y)
	_havoc_menu.position = Vector2i(at)
	_havoc_menu.popup()


func _on_havoc_menu_id_pressed(item_id: int) -> void:
	if item_id < 0 or item_id >= SchoolEvents.KINDS.size():
		return
	create_havoc(String(SchoolEvents.KINDS[item_id]))


func _on_events_pressed(anchor: Control = null) -> void:
	_refresh_events_menu()
	var at := _events_button.get_screen_position() + Vector2(0.0, _events_button.size.y)
	if anchor != null:
		at = anchor.get_screen_position()
		at.y -= _events_menu.get_contents_minimum_size().y
	_events_menu.position = Vector2i(at)
	_events_menu.popup()


func _on_events_menu_id_pressed(item_id: int) -> void:
	buy_event(item_id)


func _on_newspaper_purchase(slot: int) -> void:
	if buy_event(slot) and _newspaper != null:
		_newspaper.close_description()


func _refresh_newspaper() -> void:
	if _newspaper != null and _newspaper.is_open():
		_newspaper.refresh()


func _on_disaster_started(_kind: String) -> void:
	_refresh_havoc_menu()


func _on_disaster_ended(_kind: String) -> void:
	_refresh_havoc_menu()


func _on_bankruptcy_changed(days_left: int) -> void:
	if _bankruptcy_dialog != null:
		_close_imported_menus()
		if _banner_history_dialog != null:
			_banner_history_dialog.set_open(false)
			_sync_hud_menu_buttons()
		if _are_you_sure_dialog != null:
			_are_you_sure_dialog.close()
		_select_speed(0)
		if _modern_theme_on():
			_open_modern_bankruptcy(days_left)
		else:
			_bankruptcy_dialog.show_warning(days_left)
	else:
		if days_left <= 0:
			_select_speed(0)
		_set_status("Bankrupt! %d days left" % days_left)


# The original writes autosave.sts at each day change except Day 0 to Day 1.
func _on_day_ended(day: int) -> void:
	print("Day %d ended on %s: %s, %d students" % [day, _level_name, Ledger.format_money(_session.ledger.money),
			_sim.students.size() if _sim != null else 0])
	Mods.day_ended()
	if autosave and day >= 2:
		save_game(AUTOSAVE_NAME)


func _on_bankruptcy_continued() -> void:
	if _sim != null and not _sim.bankrupt:
		_select_speed(_resume_speed)


func _on_bankruptcy_quit() -> void:
	var handled := not quit_requested.get_connections().is_empty()
	quit_requested.emit()
	if not handled:
		_clear_session()


func _on_buildings_changed(_id: int) -> void:
	if _stats_lists != null:
		_stats_lists.refresh()
	if _build_menu != null:
		_build_menu.refresh()
	if _hire_menu != null:
		_hire_menu.refresh()
	if is_interior_open():
		_interior_view.sync_occupants(0.0)
	else:
		_sync_preview_occupants(0.0)
	_refresh_hud(true)


func _on_buildings_removed(id: int, _refund: int) -> void:
	if _moving_building == id:
		cancel_placement()
	if _build_menu != null:
		_build_menu.refresh()
	if _hire_menu != null:
		_hire_menu.refresh()
	if id == _interior_building_id:
		close_interior()
	if id == _selected_building_id:
		clear_building_selection()
	if _stats_lists != null:
		_stats_lists.refresh()
	_refresh_hud(true)


func _on_building_inside_pressed() -> void:
	if _selected_building_id > 0:
		open_interior(_selected_building_id)


func _building_display_name(def: BuildingDef) -> String:
	if not def.friendly_name.is_empty():
		return _name_text.lookup(def.friendly_name) if _name_text != null else def.friendly_name
	if not def.unique_name.is_empty():
		return def.unique_name
	return def.id


func _sync_right_panel() -> void:
	_right_panel.visible = _building_info_panel.visible or _staff_panel.visible or _report_card_panel.visible


func _refresh_havoc_menu() -> void:
	if _havoc_menu == null:
		return
	var available := _sim != null and _sim.events.kind.is_empty()
	if _hire_menu != null:
		_hire_menu.set_havoc_available(available)
	for i in _havoc_menu.item_count:
		_havoc_menu.set_item_disabled(i, not available)


func _refresh_events_menu() -> void:
	if _events_menu == null:
		return
	for i in _events_menu.item_count:
		var event_id := 0
		if _sim != null and i < _sim.offers.slots.size():
			event_id = _sim.offers.slots[i]
		if event_id == 0:
			_events_menu.set_item_text(i, "No Coupon Available.")
			_events_menu.set_item_disabled(i, true)
		else:
			_events_menu.set_item_text(i, "%s = $%d" % [String(EVENT_NAMES[event_id]),
					_sim.offers.price(event_id)])
			_events_menu.set_item_disabled(i, false)


func _refresh_hud(force_card: bool = false) -> void:
	if _session == null:
		return
	_refresh_modern_hud()
	if _stats_panels != null:
		_stats_panels.refresh()
	if _session.clock.day != _last_day:
		_last_day = _session.clock.day
		_day_label.text = "Day %d" % _last_day
		if _hud != null:
			var day_format := _hud_text.lookup("Day %i")
			_hud.set_text("day", day_format.replace("%i", "%d") % _last_day)
	var count := _sim.students.size() if _sim != null else 0
	if count != _last_students:
		_last_students = count
		_students_label.text = "Students: %d" % count
		if _hud != null:
			var student_format := _hud_text.lookup("%i Students")
			_hud.set_text("students", student_format.replace("%i", "%d") % count)
	var stars := _sim.star_rating() if _sim != null else 0.0
	var stars_text := "Stars %.2f" % stars
	if stars_text != _last_stars_text:
		_last_stars_text = stars_text
		_stars_label.text = stars_text
	if _hud != null:
		var fill := _hud.widget("stars")
		var half_stars := mini(floori(stars * 2.0), 10)  # the tray has 10 frames; the rating can pass 5
		fill.visible = half_stars > 0
		if fill.frame != maxi(0, half_stars - 1):
			fill.frame = half_stars - 1
		_hud.widget("trash").visible = _ghost != null or _hire_ghost != null
		_refresh_hud_focus()
		_refresh_hud_speed(_session.clock.speed)
		_refresh_hud_nav()
	if _sim != null and (_hud != null or _report_card_panel.visible or force_card):
		var card := _sim.report_card()
		if _report_card_panel.visible or force_card:
			_report_card_panel.update_card(card)
		if _hud != null and card != _hud_report_card:
			_hud_report_card = card
			_set_hud_report_card(card)
			_sync_stats_preview()


## The modern UI theme in use: one of ModernTheme.ids, or ModernTheme.ORIGINAL for the original's own HUD.
func get_ui_theme() -> String:
	return _ui_theme


## Switches the HUD to modern theme `id` (accent 0-2) or back to the original's (ModernTheme.ORIGINAL). Only the
## HUD changes: the school, the clock and the open menus stay as they are.
func set_ui_theme(id: String, accent: int = 0) -> void:
	_bind()
	_ui_theme_set = true
	_ui_theme = ModernTheme.normalize(id)
	if _ui_theme == ModernTheme.ORIGINAL and _modern_hud != null:
		_modern_hud.close_dialog()  # the modern windows belong to the modern HUD, which is hidden now
	if _ui_theme != ModernTheme.ORIGINAL:
		if _modern_hud == null:
			_modern_hud = ModernHud.new()
			_modern_hud.speed_requested.connect(_select_speed)
			_modern_hud.pause_requested.connect(_on_modern_pause)
			_modern_hud.action_requested.connect(_on_modern_action)
			_modern_hud.place_requested.connect(_on_modern_place)
			_modern_hud.paint_requested.connect(_on_modern_paint)
			_modern_hud.window_action.connect(_on_modern_window_action)
			_modern_hud.window_closed.connect(_on_modern_window_closed)
			_modern_hud.set_pad_menus(_pad_menus)
			# Under the original's screens (the menus not yet built in the modern UI open over it).
			_viewport_container.add_child(_modern_hud)
			_viewport_container.move_child(_modern_hud, _viewport.get_index() + 1)
			_modern_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_modern_hud.import_dir = _resolved_import_dir
		_modern_hud.apply_theme(_ui_theme, accent)
		_sync_modern_model()
	if _stats_panels != null:
		_stats_panels.set_screens_visible(_ui_theme == ModernTheme.ORIGINAL)
	if _ui_theme == ModernTheme.ORIGINAL:
		_close_modern_report()
	_sync_hud_visibility()
	_sync_modern_window(true)
	_refresh_modern_hud()
	_sync_objectives_result()
	_apply_pad_groups()


func _sync_modern_model() -> void:
	if _modern_hud != null:
		_modern_hud.set_model(ModernBuildModel.new(_session, _sim, _resolved_import_dir) if _session != null else null)
		if Mods.game != null and Mods.game.view == self:
			Mods.game.sync_hud()  # code mods' rail buttons, when the HUD came after the school


## Fills the modern UI's selection window (or closes it) from the selected building or person. The window is
## refreshed a few times a second unless `force`d.
func _sync_modern_window(force := false) -> void:
	if _modern_hud == null or not _modern_hud.visible or _modern_report != "":
		return
	var now := Time.get_ticks_msec()
	if not force and now - _modern_window_at < 250:
		return
	_modern_window_at = now
	var state := _stats_panels.window_state() if _stats_panels != null else {}
	if state.is_empty():
		_modern_hud.close_selection()
		return
	if state["kind"] == "student" and _crowd != null:
		state["where"] = _person_whereabouts(_crowd.view_of(_stats_panels.person))
	_modern_hud.show_selection(state)


# Where a student is, in words: the building they are in or heading to, or what they are doing.
func _person_whereabouts(view: PersonView) -> String:
	if view == null:
		return ""
	var room := _person_preview_room(view)
	var def := _session.def_of(room) if room > 0 else null
	if def != null:
		return _building_display_name(def)
	return {PersonView.State.WALKING_TO_CLASS: "Walking to class", PersonView.State.WANDERING: "Wandering",
			PersonView.State.LEAVING: "Leaving", PersonView.State.WALKING_TO_ERRAND: "Walking to an errand",
			PersonView.State.QUEUING_ERRAND: "In a queue"}.get(view.state, "On the grounds")


func _on_modern_window_action(id: String) -> void:
	if _stats_panels == null:
		return
	if id.begins_with("cmd"):
		_stats_panels.run_command(int(id.substr(3)))
	else:
		_stats_panels.perform_action(id)
	_sync_modern_window(true)


func _refresh_modern_hud() -> void:
	if _modern_hud == null or not _modern_hud.visible or _session == null:
		return
	_sync_modern_window()
	_sync_modern_report()
	_sync_modern_hire()
	var place := _place_text()
	var money := _session.ledger.money
	if _session.clock.day != _modern_day:
		_modern_day = _session.clock.day
		_modern_day_money = money
	_modern_hud.show_state({
		"school": _school_title, "stars": _sim.star_rating() if _sim != null else 0.0, "money": money,
		"money_change": money - _modern_day_money, "day": _session.clock.day,
		"students": _sim.students.size() if _sim != null else 0, "capacity": _sim.capacity() if _sim != null else 0,
		"speed": _session.clock.speed, "ticker": get_ticker_text(), "ticker_focus": ticker_location() != 0,
		"paint": _paint_id() if place.is_empty() else "place",
		"paint_text": place if not place.is_empty() else _status_label.text if not _paint_kind.is_empty() else "",
		"paint_button": "Cancel" if not place.is_empty() else "Done",
		"path_cost": _session.rules.path_cost, "grass_cost": _session.rules.grass_cost,
		"flower_cost": _session.rules.flower_cost,
	})


func _on_modern_pause() -> void:
	if _session != null:
		_toggle_pause()


func _on_modern_action(action: String) -> void:
	match action:
		"school":
			_toggle_modern_report("school")
		"newspaper":
			open_newspaper()
		"finances":
			_toggle_modern_report("finances")
		"objectives":
			_toggle_objectives()
		"history":
			_toggle_history()
		"report":
			_toggle_modern_report("report")
		"focus":
			focus_ticker_location()
		"paint_done":
			if _paint_kind.is_empty():
				cancel_placement()  # the Cancel of a hire or a move
			else:
				end_paint()
		"options":
			_open_modern_settings()
		"staff":
			_open_modern_hire()
		_:
			_on_hud_widget_pressed(_MODERN_ACTIONS[action], 0)


## True while the modern HUD is the one showing: the reports (finances, newspaper, objectives, message history)
## then open as its windows instead of as the original's screens.
func _modern_active() -> bool:
	return _modern_hud != null and _modern_hud.visible and _session != null


# Whether a HUD, the original's or the modern one, is up for the H and O keys.
func _hud_usable() -> bool:
	return (_hud != null and _hud.visible) or _modern_active()


func _toggle_modern_report(kind: String) -> void:
	if _modern_report == kind:
		_close_modern_report()
	else:
		_open_modern_report(kind)


## Opens the modern window for report `kind` ("finances", "newspaper", "objectives", "history" or "report"), replacing
## the report open. False when the modern HUD isn't up or the report's data isn't loaded (the original has
## the same gaps).
func _open_modern_report(kind: String) -> bool:
	if not _modern_active() or (kind == "finances" and _graphs_menu == null) \
			or (kind == "objectives" and _objectives_dialog == null) or (kind == "school" and _sim == null):
		return false
	var win: ModernWindow = {"finances": ModernFinancesWindow, "newspaper": ModernNewspaperWindow,
			"objectives": ModernObjectivesWindow, "history": ModernHistoryWindow, "report": ModernReportWindow,
			"school": ModernSchoolWindow}[kind].new()
	_close_imported_menus()
	_close_modern_report()
	_modern_report = kind
	_modern_hud.open_window(win, true)
	win.action_requested.connect(_on_modern_report_action)
	if kind == "newspaper" and _sim != null:
		_modern_news = _sim.news
		_modern_news.issued.connect(_on_modern_news_issued)
	_sync_modern_report(true)
	return true


## A forced pass or fail panel shows in one UI only: the modern window when a modern theme can show it, else the
## original's screen (which would otherwise sit over the modern one and take its clicks).
func _sync_objectives_result() -> void:
	if _objectives_dialog == null or _objectives_screen == null or not _objectives_dialog.is_forced():
		return
	var modern := _modern_active() and (_modern_report == "objectives" or _open_modern_report("objectives"))
	_objectives_screen.visible = not modern


## Closes the open modern report window, if any.
func _close_modern_report() -> void:
	if _modern_report != "" and _modern_hud != null:
		_modern_hud.close_window()
		if _modern_report != "":  # the HUD had already lost the window
			_on_modern_window_closed()


func _on_modern_window_closed() -> void:
	var kind := _modern_report
	if kind.is_empty():
		clear_building_selection()  # the selection window was closed
		return
	_modern_report = ""
	if _modern_news != null and _modern_news.issued.is_connected(_on_modern_news_issued):
		_modern_news.issued.disconnect(_on_modern_news_issued)
	_modern_news = null
	if kind == "newspaper":
		_resume_after_newspaper()


func _on_modern_news_issued(_issue: Dictionary) -> void:
	_modern_news_shown = _modern_news.issues.size() - 1 if _modern_news != null else -1
	_sync_modern_report(true)


# The open report window shows the game as it is now; refreshed a few times a second unless `force`d.
func _sync_modern_report(force := false) -> void:
	if _modern_report.is_empty() or _modern_hud == null or _modern_hud.window() == null:
		return
	var now := Time.get_ticks_msec()
	if not force and now - _modern_report_at < 250:
		return
	_modern_report_at = now
	_modern_hud.window().set_state(_modern_report_state(_modern_report))


# What each report window is told. The data comes from the original screens' own scripts (GraphsMenu,
# NewspaperView, ObjectivesDialog), so both show the same.
func _modern_report_state(kind: String) -> Dictionary:
	match kind:
		"finances":
			var state := _graphs_menu.window_state() if _graphs_menu != null else {}
			if not state.is_empty():
				state["balance"] = Ledger.format_money(_session.ledger.money)
			return state
		"newspaper":
			return _modern_newspaper_state()
		"objectives":
			return _objectives_dialog.panel_state() if _objectives_dialog != null else {}
		"history":
			return {"messages": get_ticker_history()}
		"report":
			return {"school": _school_title, "card": _sim.report_card() if _sim != null else {}}
		"school":
			return _modern_school_state()
	return {}


# The School window's state: the rows of the open tab and filter, from the same rules as the original's lists
# (StatsLists.rows). `_modern_school_items` is what a tap on "row:<i>" selects.
func _modern_school_state() -> Dictionary:
	var tab := _modern_school_tab
	var column: String = ModernSchoolWindow.COLUMNS[tab]
	var page: String = _StatsLists.pages(column)[_modern_school_pages[tab]]
	_modern_school_items = _StatsLists.rows(_sim, column, page)
	var rows := []
	for item: Variant in _modern_school_items:
		if item is Person:
			rows.append({"name": item.name, "detail": _SCHOOL_JOBS.get(item.type.type, item.type.type) if item.is_staff else "",
					"value": item.happiness / 100.0 if item.is_staff else -1.0})
		else:
			rows.append({"name": _building_display_name(_session.def_of(item)), "detail": "Condition",
					"value": _sim.condition(item)})
	return {"school": _school_title, "tab": tab, "pages": _modern_school_pages, "rows": rows,
			"averages": Array(_StatsLists.averages(_sim)), "thoughts": _StatsLists.thoughts(_sim)}


func _modern_newspaper_state() -> Dictionary:
	if _news_texts == null:
		_news_texts = StringTable.load_from(_resolved_import_dir, NewspaperView.TEXT_FILES)
		_news_stories = StringTable.load_from(_resolved_import_dir, NewspaperView.STORY_FILES)
	var count := _sim.news.issues.size() if _sim != null else 0
	_modern_news_shown = clampi(_modern_news_shown, 0, count - 1) if count > 0 else -1
	var issue: Dictionary = _sim.news.issues[_modern_news_shown] if _modern_news_shown >= 0 else {}
	return {
		"day": int(issue["day"]) if not issue.is_empty() else -1, "school": _school_title,
		"stars": _sim.star_rating() if _sim != null else 0.0, "stories": NewspaperView.stories_of(_news_stories, issue),
		"can_prev": _modern_news_shown > 0, "can_next": _modern_news_shown < count - 1,
		"coupons": NewspaperView.coupons(_news_texts, _sim.offers if _sim != null else null),
	}


func _on_modern_report_action(id: String) -> void:
	if _modern_report == "school":
		var parts := id.split(":")
		match parts[0]:
			"tab":
				_modern_school_tab = int(parts[1])
			"page":
				_modern_school_pages[_modern_school_tab] = int(parts[1])
			"row":
				var at := int(parts[1])
				if at < _modern_school_items.size():
					var item: Variant = _modern_school_items[at]
					_close_modern_report()  # the selection window takes the report's place
					_on_stats_item_selected(item)
				return
		_sync_modern_report(true)
		return
	if _modern_report == "newspaper":
		if id == "prev" or id == "next":  # the state clamps the index to the archive
			_modern_news_shown += -1 if id == "prev" else 1
		elif id.begins_with("buy"):
			buy_event(int(id.substr(3)))  # the original's PURCHASE
	elif _modern_report == "objectives" and _objectives_dialog != null:
		if id == "play":
			_objectives_dialog.press_continue()
			_close_modern_report()
		elif id == "quit":
			_objectives_dialog.press_quit()
	_sync_modern_report(true)
# The modern windows (docs/modern_ui.md "Windows"): each does what the original screen it replaces does, through the
# same functions, in the modern HUD's dialog slot.
func _modern_theme_on() -> bool:
	return _ui_theme != ModernTheme.ORIGINAL and _modern_hud != null


func _modern_bankrupt_open() -> bool:
	return _modern_bankrupt and _modern_hud != null and _modern_hud.dialog() != null


## The Options button: the original's Options menu (Save Game, Exit Game) is the Game tab; the rest of the settings
## (display, sound, ST-Neo) are the original options screens' and ST-Neo's, through UserSettings.
func _open_modern_settings() -> void:
	var win := ModernSettingsWindow.new(_ui_theme)
	win.save_requested.connect(_open_modern_save)
	win.exit_requested.connect(func() -> void:
		_modern_hud.close_dialog()
		_ask_sure(_on_bankruptcy_quit))
	win.theme_requested.connect(_on_modern_theme_requested)
	win.reimport_requested.connect(func() -> void:
		_modern_hud.close_dialog()
		_ask_sure(_reimport))
	_modern_hud.open_dialog(win)


func _reimport() -> void:
	ImporterScreen.reimport(get_tree())


func _on_modern_theme_requested(id: String) -> void:
	UserSettings.set_ui_theme(id)
	set_ui_theme(id, ModernTheme.accent_setting())


func _open_modern_save() -> void:
	var texts := StringTable.load_from(_resolved_import_dir, ["ui/shell_text.json"])
	var win := ModernSaveWindow.new(texts.lookup("NewSave", "NewSave"))
	win.set_state({"saves": SaveGame.list(), "heading": texts.lookup("Saved Game Info:", "Saved Game Info:")})
	win.save_requested.connect(_on_modern_save_chosen)
	_modern_hud.open_dialog(win)
	if PadGlyphs.active():
		win.focus_name()  # its focus opens the keyboard


func _on_modern_save_chosen(save_name: String) -> void:
	var err := save_game(save_name)
	if err != OK:
		_set_status("Could not save: %s" % error_string(err))
		return
	_modern_hud.close_dialog()


## The Staff button: the hire menu. Its candidates come from the staff panel, as the original's do.
func _open_modern_hire() -> void:
	if _staff_panel == null:
		return
	var win := ModernHireWindow.new(StaffRoles.extra_jobs(_sim.people if _sim != null else null))
	win.type_requested.connect(_on_modern_hire_type)
	win.candidate_requested.connect(func(index: int) -> void:
		_staff_panel.select_candidate(index)
		_sync_modern_hire())
	win.hire_requested.connect(_on_modern_hire_requested)
	win.menu_requested.connect(_on_modern_hire_menu)
	_modern_hud.open_dialog(win)
	_on_modern_hire_type(_HireMenu.ROLES[_HireMenu.ROLE_BUTTONS[0]])


## Create Student and Havoc have no modern window: they open the original hire menu on that page, as Newspaper and
## Finances open the original screens.
func _on_modern_hire_menu(wname: String) -> void:
	_modern_hud.close_dialog()
	if _hire_menu == null:
		if wname == "Havok_Button":
			_on_havoc_pressed(null)
		return
	_close_imported_menus()
	_build_panel.hide()
	set_staff_panel_visible(false)
	_hire_menu.open_on(wname)
	_sync_hud_menu_buttons()


func _on_modern_hire_type(staff_type: String) -> void:
	_staff_panel.select_staff_type(staff_type)
	_sync_modern_hire()


func _on_modern_hire_requested() -> void:
	var candidate := _staff_panel.current_candidate()
	if candidate != null and begin_hire(candidate):
		_modern_hud.close_dialog()


func _modern_hire_state() -> Dictionary:
	var candidates := _staff_panel.candidates_list()
	var rows: Array = []
	for c: Person in candidates:
		rows.append({"name": c.name, "shows_stats": _HireMenu.shows_stats(c.type.role),
				"stats": [c.fun, c.strictness, c.skill], "wage": "%s / day" % Ledger.format_money(c.salary)})
	var current := _staff_panel.current_candidate()
	var refusal := _staff_panel.hire_refusal()
	return {"type": _staff_panel.current_type(), "candidates": rows, "selected": candidates.find(current),
			"refusal": refusal, "can_hire": current != null and refusal.is_empty()}


func _sync_modern_hire() -> void:
	var win := _modern_hud.dialog() as ModernHireWindow if _modern_hud != null else null
	if win != null:
		win.set_state(_modern_hire_state())


## Asks "Are You Sure?" and runs `on_yes` on Yes: a modern pop-up with a modern theme, else the imported dialog
## (or at once when the import has none).
func _ask_sure(on_yes: Callable) -> void:
	if not _modern_theme_on():
		if _are_you_sure_dialog != null:
			_are_you_sure_dialog.ask(on_yes)
		else:
			on_yes.call()
		return
	var texts := StringTable.load_from(_resolved_import_dir, ["ui/art text/ingame_text.json"])
	var win := ModernPopupWindow.new("", texts.lookup("Are You Sure?", "Are You Sure?"))
	win.set_content("", [
		{"id": "no", "label": "No", "sound": ["ingameui/areyousurescreen", "No"]},
		{"id": "yes", "label": "Yes", "primary": true, "sound": ["ingameui/areyousurescreen", "Yes"]},
	])
	win.action_requested.connect(func(id: String) -> void:
		_modern_hud.close_dialog()
		if id == "yes":
			on_yes.call())
	_modern_hud.open_dialog(win)


## The bankruptcy notice (BankruptcyDialog's text and buttons): Continue while days are left, Quit always.
func _open_modern_bankruptcy(days_left: int) -> void:
	var texts := StringTable.load_from(_resolved_import_dir, ["ui/random_dialog_pupup_text.json"])
	var win := ModernPopupWindow.new("Notice", "Bankruptcy")
	var buttons: Array = [{"id": "quit", "label": "Quit"}]
	if days_left > 0:
		buttons.append({"id": "continue", "label": "Continue", "primary": true})
	else:
		buttons[0]["primary"] = true
	# The original's notice starts with art ("You have N days"); the modern one says the count itself.
	var lead := "You have %d %s left " % [days_left, "day" if days_left == 1 else "days"] if days_left > 0 else ""
	win.set_content(lead + _BankruptcyDialog.message(days_left, texts), buttons)
	win.action_requested.connect(func(id: String) -> void:
		_modern_bankrupt = false
		_modern_hud.close_dialog()
		if id == "continue":
			_on_bankruptcy_continued()
		else:
			_on_bankruptcy_quit())
	# Its close button: with days left it continues, a lost school is shown again (deferred: the close is still
	# running and would close the new window).
	win.closed.connect(func() -> void:
		_modern_bankrupt = false
		if days_left > 0:
			_on_bankruptcy_continued()
		else:
			_open_modern_bankruptcy.call_deferred(0))
	_modern_bankrupt = true
	_modern_hud.open_dialog(win)


# The id of the Paths card swatch painting is using ("path3", "grass", "flowers", "erase"), "" when not painting.
func _paint_id() -> String:
	return "path%d" % _paint_style if _paint_kind == GroundTiles.PATH else _paint_kind


## The modern bar's text while hiring or moving a person or building ("" when not): what to do, or why the last drop
## was refused. A building's own touch bar already cancels its move for a finger.
func _place_text() -> String:
	var who: Person = _hiring_candidate if _hiring_candidate != null else _moving_staff
	if who == null and (_moving_building == 0 or _placing_def == null or _touch_bar.visible):
		return ""
	var noun := "staff" if who != null else "building"
	var reason := _status_label.text
	var ids := ["blocked", "money", "locked", "path", "no footprint"]
	if reason in ids or reason in ids.map(BuildSession.refusal_text):  # the label holds the id or its player text
		return "Not enough money" if reason in ["money", BuildSession.refusal_text("money")] \
				else "Can't place %s there" % noun
	var what := \
			_building_display_name(_placing_def) if who == null else (who.name if not who.name.is_empty() else who.type.type)
	return "%s free ground to place %s" % ["Tap" if _touch_in_use() else "Click", what]


func _on_modern_paint(id: String) -> void:
	if id.begins_with("mode_"):
		set_paint_mode(id.substr(5))
		return
	if id.begins_with("path"):
		begin_paint(GroundTiles.PATH, int(id.substr(4)))
	else:
		begin_paint(id)
	if PadGlyphs.active():  # with a pad the card goes, so the stick pans the view (the mouse keeps it up)
		_modern_hud.close_card()


# A swatch or Clear Area pressed on the original's Paths menu: with a pad the menu goes and the brush stays.
func _on_paths_paint(kind: String, style: int) -> void:
	begin_paint(kind, style)
	if PadGlyphs.active():
		_close_tool_menus()
		_sync_hud_menu_buttons()


func _on_modern_place(def_id: String) -> void:
	if begin_placement(def_id):
		_close_imported_menus()
		_modern_hud.close_card()


func _set_hud_report_card(card: Dictionary) -> void:
	var percents := PackedStringArray()
	var grades := PackedStringArray()
	var total := 0
	for stat: String in ReportCardPanel.STATS:
		var percent := int(card[stat])
		percents.append(str(percent))
		grades.append(ReportCardPanel.grade_for(percent))
		total += percent
	_hud.set_text("reportcard_percents", "\n".join(percents))
	_hud.set_text("reportcard_grades", "\n".join(grades))
	_hud.set_text("reportcard_total_grade", ReportCardPanel.grade_for(roundi(float(total) / percents.size())))


func _refresh_hud_nav() -> void:
	# The camera steps multiplicatively, so use the nearest of three levels in log FOV.
	var level := 0
	if _camera.max_fov > _camera.min_fov:
		level = roundi(2.0 * log(_camera.zoom_fov / _camera.min_fov) / log(_camera.max_fov / _camera.min_fov))
	if level == _hud_zoom_level:
		return
	_hud_zoom_level = level
	_hud.widget("background").frame = level
	for i in 3:
		_hud.widget("zoom_in_z%d" % i).visible = i == level
		_hud.widget("zoom_out_z%d" % i).visible = i == level
		for dir in ["left", "right"]:
			_hud.widget("rotate_%s_z%d_over" % [dir, i]).visible = i == level
			_hud.widget("rotate_%s_z%d_normal" % [dir, i]).visible = false
			_hud.widget("rotate_%s_z%d_select" % [dir, i]).visible = false


static func _pose_ghost_idle(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	var clip := String(list[0])
	for cname in list:
		var lower := String(cname).to_lower()
		if lower == "idle":
			clip = String(cname)
			break
		if lower.begins_with("idle"):
			clip = String(cname)
	ap.play(clip)
	ap.seek(0.0, true)
	ap.pause()


func _on_level_selected(index: int) -> void:
	_load_level_at(index)


func _on_zoom_in_pressed() -> void:
	if is_interior_open():
		_interior_view.zoom_in()
		return
	_camera.zoom_in()


func _on_zoom_out_pressed() -> void:
	if is_interior_open():
		_interior_view.zoom_out()
		return
	_camera.zoom_out()


func _on_rotate_left_pressed() -> void:
	if is_interior_open():
		_interior_view.prev_camera()
		return
	_camera.rotate_left()


func _on_rotate_right_pressed() -> void:
	if is_interior_open():
		_interior_view.next_camera()
		return
	_camera.rotate_right()


func _on_viewport_mouse_entered() -> void:
	_hovered = true


func _on_viewport_mouse_exited() -> void:
	_hovered = false


static func _paint_label(kind: String) -> String:
	match kind:
		GroundTiles.PATH:
			return "Path"
		GroundTiles.GRASS:
			return "Grass"
		GroundTiles.FLOWERS:
			return "Flowers"
		_ERASE_KIND:
			return "Erase"
	return kind.capitalize()


static func _line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [a]
	var x := a.x
	var y := a.y
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var ix := 0
	var iy := 0
	while ix < dx or iy < dy:
		if ix < dx and (iy == dy or (2 * ix + 1) * dy <= (2 * iy + 1) * dx):
			ix += 1
			x += sx
		else:
			iy += 1
			y += sy
		out.append(Vector2i(x, y))
	return out


# Corner brackets around `target` (null hides them), red when `ok` is false. Made on first use from the import.
func _show_brackets(target: Node3D, ok := true) -> void:
	if _brackets != null and (not is_instance_valid(_brackets) or _brackets.get_parent() != _world):
		if is_instance_valid(_brackets):
			_brackets.free()
		_brackets = null
	if _brackets == null:
		if target == null or _world == null:
			return
		_brackets = SelectionBrackets.create(_resolved_import_dir)
		if _brackets == null:
			return
		_world.add_child(_brackets)
	_brackets.show_around(target, ok)


## The corner brackets now drawn (null before the first selection or without the import's art).
func get_selection_brackets() -> SelectionBrackets:
	return _brackets if is_instance_valid(_brackets) and _brackets.visible else null


static func _apply_ghost_material(root: Node, mat: Material) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in root.get_children():
		_apply_ghost_material(child, mat)


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
