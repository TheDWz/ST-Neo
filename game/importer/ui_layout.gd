# gdlint: disable=max-file-lines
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
##   {"unused": true} — present in the .bin container but not drawn on the 800x600 retail UI
##       (cut features, higher-resolution alt strips, or legacy panels).
##   {"runtime": true} — genuinely positioned at run time (world-space, cursor, or dynamic rows).
const MEASURED_POSITIONS := {
	"shell/challenge": {
		# Verified on uiref/shell/challenge.png, challenge_tab_9-16_item3.png, challenge_tab_17-24.png.
		# hilite steps +36 px/row from (399, 154) in .bin.
		"nub": [773, 212],
		"Check": {"runtime": true},
	},
	"shell/loadgame": {
		# Verified on uiref/shell/loadgame.png, loadgame_uiref_selected.png.
		# hilite steps +36 px/row from (399, 154) in .bin.
		"nub": [773, 212],
	},
	"shell/optionsmenu": {
		# Verified on uiref/shell/optionsmenu_settings.png, optionsmenu_done_hover.png,
		# optionsmenu_radio_hover_low.png.
		# 10 radio buttons: Detail (LOW/MED/HIGH), Color (HIGH/TRUE), Res (800/1024/1280),
		# Shadows (Vertex/Shadow Maps).
		"radial": {"instances": [
			[36, 108], [123, 108], [208, 108],
			[589, 108], [702, 108],
			[387, 201], [387, 295], [387, 388],
			[645, 326], [645, 424],
		]},
		"soundeffectfill": [35, 299],
		"musicfill": [35, 370],
		"ambientfill": [35, 441],
		"soundeffectsnub": [237, 291],
		"musicnub": [130, 362],
		"ambientnub": [173, 432],
		"nub": {"unused": true},
	},
	"shell/loadprogress": {
		# Verified on uiref/shell/loadprogress_loading.png, loadprogress_loading_mid.png.
		# Hint banner (500x85) centered horizontally near the bottom.
		"hint": [150, 486],
		"LOADING_PROGRESS_1024": {"unused": true},
		"LOADING_PROGRESS_1280": {"unused": true},
	},
	"shell/splash": {
		# Verified on uiref/shell/splash_4_publisher_logo_gs.png, splash_5_developer_logo_catdaddy.png.
		# Centered on 800x600: globalsplash 302x255 -> (249, 172), catsplash 800x341 -> (0, 129),
		# RPSplash 396x186 -> (202, 207).
		"globalsplash.bin:Opening": [249, 172],
		"catsplash.bin:Background": [0, 129],
		"catsplash.bin:Opening": [0, 129],
		"rpsplash.bin:Opening": [202, 207],
	},
	"shell/tutorial": {
		# Verified on uiref/shell/tutorial_first.png, tutorial_step2..5.png + Tutorial.ini.
		# Dialog default origin (stages [000]..[057]); arrow/hint move per stage via Tutorial.ini.
		"dialog": [253, 358],
		"next": {"parent": "dialog"},
		"prev": {"parent": "dialog"},
		"quit": {"parent": "dialog"},
		"arrow": [26, 99],
		"hint": [523, 346],
	},
	"ingameui/hud": {
		# Measured on ent1.png, pots.png, tt_pause.png, tt_s2.png, ev10.png,
		# and uiref/ingame/hud_paused_reportcard_ticker.png (800x600).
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
		"bg_center_bot2": {"unused": true},
		"bg_center_bot3": {"unused": true},
		"bg_right_bot": [611, 449],
		"radial": {"instances": [[147, 580], [163, 580], [179, 580]]},
		"pause": [198, 567],
		"pause_overlay": [256, 238],
		"ff0": {"unused": true},
		"ff1": {"unused": true},
		"ff2": {"unused": true},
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
		# Measured on ent1.png, b3.png, g2.png and uiref/ingame/buildmenu_g1..g6_*.png (800x600).
		# Group row y = 49 + 41*g; icon col x = 46 + 42*c, y = row_y + 3;
		# card opens at (icon_x + 43, row_y + 41) when multi-size, or (icon_x, row_y + 41) when single-size.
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
		"slidebutton": [45, 49],
		"slidetab": {"instances": [[466, 49], [298, 90], [298, 131], [256, 172], [256, 213], [172, 254]]},
		"build_small": [88, 91],
		"build_med": [88, 127],
		"build_large": [88, 163],
		"dropbutton_top": [87, 90],
		"dropbutton": [87, 126],
		"dropbutton_bottom": [87, 162],
		"_builddrop.bin:locked": [88, 163],
		"_buildslideout.bin:locked": [88, 163],
		# Academic row (y=52, 10 icons)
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
		# Administrative row (y=93, 6 icons)
		"Admin_Janitor": [46, 93],
		"Admin_Maintenance": [88, 93],
		"Admin_Landscape": [130, 93],
		"Admin_Detention": [172, 93],
		"Admin_Nurse": [214, 93],
		"Admin_TeachLounge": [256, 93],
		# Athletic row (y=134, 6 icons)
		"Athletic_Gym": [46, 134],
		"Athletic_Grass": [88, 134],
		"Athletic_Tennis": [130, 134],
		"Athletic_Basketball": [172, 134],
		"Athletic_Baseball": [214, 134],
		"Athletic_Football": [256, 134],
		# Entertainment row (y=175, 5 icons)
		"Fun_Arcade": [46, 175],
		"Fun_HalfPipe": [88, 175],
		"Fun_MiniGolf": [130, 175],
		"Fun_GoCart": [172, 175],
		"Fun_Coaster": [214, 175],
		# Food row (y=216, 5 icons)
		"Food_Candy": [46, 216],
		"Food_Soda": [88, 216],
		"Food_Caffeteria": [130, 216],
		"Food_Pizza": [172, 216],
		"Food_Burger": [214, 216],
		# Restrooms row (y=257, 3 icons)
		"Rest_Small": [46, 257],
		"Rest_Med": [88, 257],
		"Rest_Large": [130, 257],
		# Cut / unused build icons
		"Admin_Principal": {"unused": true},
		"Food_Vending": {"unused": true},
		"Athletic_SmallPool": {"unused": true},
		"Athletic_LargePool": {"unused": true},
		"Athletic_Blacktop": {"unused": true},
		"Athletic_Pool": {"unused": true},
		"blank_button": {"unused": true},
		# Build dialog cards (_builddialog.bin), per group row & icon column
		"English_Portable": [89, 90],
		"English_Small": [89, 90],
		"English_Large": [89, 90],
		"Math_Portable": [131, 90],
		"Math_Small": [131, 90],
		"Math_Large": [131, 90],
		"SocialStudies_Portable": [173, 90],
		"SocialStudies_Small": [173, 90],
		"SocialStudies_Large": [173, 90],
		"Library_Portable": [215, 90],
		"Library_Small": [215, 90],
		"Library_Large": [215, 90],
		"Biology_Portable": [257, 90],
		"Biology_Small": [257, 90],
		"Biology_Large": [257, 90],
		"Chemistry_Portable": [299, 90],
		"Chemistry_Small": [299, 90],
		"Chemistry_Large": [299, 90],
		"Computer_Portable": [341, 90],
		"Computer_Small": [341, 90],
		"Computer_Large": [341, 90],
		"WoodShop_Portable": [383, 90],
		"WoodShop_Small": [383, 90],
		"WoodShop_Large": [383, 90],
		"Art_Portable": [425, 90],
		"Art_Small": [425, 90],
		"Art_Large": [425, 90],
		"Music_Portable": [467, 90],
		"Music_Small": [467, 90],
		"Music_Large": [467, 90],
		"Janitor_Portable": [89, 131],
		"Janitor_Small": [89, 131],
		"Janitor_Large": [89, 131],
		"Maintenance_Small": [131, 131],
		"Maintainence": [131, 131],
		"Landscaper": [130, 131],
		"Detention_Portable": [215, 131],
		"Detention_Small": [215, 131],
		"Detention_Large": [215, 131],
		"Nurse_Portable": [257, 131],
		"Nurse_Small": [257, 131],
		"Nurse_Large": [257, 131],
		"Teachers_Lounge_Small": [299, 131],
		"Teachers_Lounge": [299, 131],
		"Gym": [46, 172],
		"Field": [88, 172],
		"Tennis_Small": [173, 172],
		"Tennis_Large": [173, 172],
		"Basketball": [172, 172],
		"Baseball": [214, 172],
		"Football": [256, 172],
		"Arcade": [46, 213],
		"SkatePark_Small": [131, 213],
		"SkatePark_Large": [131, 213],
		"MiniGolf": [130, 213],
		"GoCart": [172, 213],
		"RollerCoaster": [214, 213],
		"CandyA": [89, 254],
		"CandyB": [89, 254],
		"SodaA": [131, 254],
		"SodaB": [131, 254],
		"Cafe": [130, 254],
		"Pizza": [172, 254],
		"BurgerJoint": [214, 254],
		"Bathroom_Portable": [46, 295],
		"Bathroom_Small": [88, 295],
		"Bathroom_Large": [130, 295],
		"Principals": {"unused": true},
		"Pool": {"unused": true},
		"FoodBooth": {"unused": true},
	},
	"ingameui/hiremenu": {
		# Measured on r1.png, r2.png, hire2.png and uiref/ingame/hiremenu_*.png (800x600).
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
		"principal_button": {"unused": true},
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
		# Measured on ev107.png and uiref/ingame/newspapermenu.png (800x600); centered modal dialog.
		"_panel_origin": [59, 12],
		"Images": [304, 111],
		"EventButton": {"instances": [[149, 455], [468, 455], [149, 498], [468, 498]]},
	},
	"ingameui/eventdescription": {
		# Measured on ev108.png and uiref/ingame/eventdescription_*.png (800x600); centered modal dialog.
		"_panel_origin": [252, 193],
	},
	"ingameui/havokmenu": {
		# Measured on hv1.png and uiref/ingame/havokmenu_submenu.png (800x600).
		"button_caddy": {"instances": [[244, 336], [286, 336], [328, 336]]},
		"tornado": [245, 338],
		"earthquake": [287, 338],
		"hurricane": [329, 338],
		"nubright": [370, 336],
		"nubleft": {"unused": true},
	},
	"ingameui/objectsmenu": {
		# Measured on f3.png and uiref/ingame/objectsmenu_g1..g5_*.png, landscapemenu_g1..g2_*.png (800x600).
		# Objects dropdown column (x=54) + Landscape dropdown column (x=103) share objectsmenu.bin.
		"fences": [54, 49],
		"fountains": [54, 90],
		"statues": [54, 131],
		"objects": [54, 172],
		"editSigns": [54, 213],
		"trees": [103, 49],
		"bushes": [103, 90],
		"flowers": {"unused": true},
		"objectsmenu.bin:nub": {"instances": [[52, 254], [101, 131]]},
		# Objects slideout (_objectsslideout.bin): x = 97 + 42*c, y = 51 + 41*g
		"_objectsslideout.bin:button_caddy": [96, 49],
		"_objectsslideout.bin:nubright": {"instances": [[432, 49], [348, 90], [348, 131], [516, 172], [222, 213]]},
		"_objectsslideout.bin:nubleft": {"unused": true},
		"_objectsslideout.bin:dropbutton_top": {"unused": true},
		"_objectsslideout.bin:dropbutton": {"unused": true},
		"_objectsslideout.bin:dropbutton_bottom": {"unused": true},
		# Group 1: Fences (y=51)
		"FenceA": [97, 51],
		"FenceB": [139, 51],
		"FenceC": [181, 51],
		"FenceD": [223, 51],
		"FenceE": [265, 51],
		"Wall_A": [307, 51],
		"Wall_B": [349, 51],
		"Wall_C": [391, 51],
		# Group 2: Fountains (y=92)
		"Fountain_one": [97, 92],
		"Fountain_Six": [139, 92],
		"Fountain_Five": [181, 92],
		"Fountain_Two": [223, 92],
		"Fountain_Three": [265, 92],
		"Fountain_Four": [307, 92],
		# Group 3: Statues (y=133)
		"StatueA": [97, 133],
		"StatueB": [139, 133],
		"StatueF": [181, 133],
		"StatueC": [223, 133],
		"StatueE": [265, 133],
		"StatueD": [307, 133],
		# Group 4: Other objects (y=174)
		"SchoolMap": [97, 174],
		"Lamp": [139, 174],
		"TrashB": [181, 174],
		"TrashA": [223, 174],
		"TableC": [265, 174],
		"TableB": [307, 174],
		"TableABlue": [349, 174],
		"TableA": [391, 174],
		"BenchA": [433, 174],
		"BenchB": [475, 174],
		# Group 5: Editable Signs (y=215)
		"SignSmall": [97, 215],
		"SignMedium": [139, 215],
		"SignLarge": [181, 215],
		# Unused objects
		"CandyMachine": {"unused": true},
		"LampB": {"unused": true},
		"Wall_A_corner": {"unused": true},
		"Wall_B_corner": {"unused": true},
		# Landscape slideout (_plantsslideout.bin): Trees row (y=51, x=146+42*c) + Bushes row (y=92, x=146+42*c),
		# with size/variant dropdowns dropping below each column at y = row_y + 42 + 36*k.
		"_plantsslideout.bin:button_caddy": [145, 49],
		"_plantsslideout.bin:nubright": {"instances": [[523, 49], [397, 90]]},
		"_plantsslideout.bin:dropbutton_top": [145, 90],
		"_plantsslideout.bin:dropbutton": [145, 126],
		"_plantsslideout.bin:dropbutton_bottom": [145, 234],
		"_plantsslideout.bin:nubleft": {"unused": true},
		"lame_button": {"unused": true},
		# Trees row + dropdown variants (9 columns: x=146..482)
		"OakGreenMed": [146, 51],
		"OakGreenLrg": [146, 91],
		"OakGreenSmall": [146, 199],
		"MapleRedMed": [188, 51],
		"MapleRedLrg": [188, 91],
		"MapleRedSmall": [188, 199],
		"OakYellowMed": [230, 51],
		"OakYellowLrg": [230, 91],
		"OakYellowSmall": [230, 199],
		"OakOrangeMed": [272, 51],
		"OakOrangeLrg": [272, 91],
		"OakOrangeSmall": [272, 199],
		"PineGreenMed": [314, 51],
		"PineGreenLrg": [314, 91],
		"PineGreenSmall": [314, 199],
		"PineBlueGrnMed": [356, 51],
		"PineBlueGrnLrg": [356, 91],
		"PineBlueGrnSmall": [356, 199],
		"AspenYellowMed": [398, 51],
		"AspenYellowLrg": [398, 91],
		"AspenYellowSmall": [398, 163],
		"AspenRedMed": [440, 51],
		"AspenRedLrg": [440, 91],
		"AspenRedSmall": [440, 163],
		"PalmMedium": [482, 51],
		"PalmLarge": [482, 91],
		"PalmSmall": [482, 163],
		# Bushes row + dropdown variants (6 columns: x=146..356)
		"FlowerShrubOrangeLrg": [146, 92],
		"FlowerBushOrange": [146, 132],
		"FlowerShrubOrangeSmall": [146, 204],
		"FlowerBedRed": [188, 92],
		"FlowerBedOrange": [188, 132],
		"FlowerBedPurple": [188, 168],
		"FlowerBedYellow": [188, 240],
		"FlowerShrubPurpleLrg": [230, 92],
		"FlowerBushPurple": [230, 132],
		"FlowerShrubPurpSmall": [230, 204],
		"FlowerShrubRedLrg": [272, 92],
		"FlowerBushRed": [272, 132],
		"FlowerShrubRedSmall": [272, 204],
		"FlowerShrubYellowLrg": [314, 92],
		"FlowerBushYellow": [314, 132],
		"FlowerShrubYellowSmall": [314, 204],
		"PlanterA": [356, 92],
		"PlanterB": [356, 168],
		"PlanterC": [356, 204],
		"PlanterD": [356, 240],
		# Unused PurpYellow flower variants
		"FlowerBedPurpYellow": {"unused": true},
		"FlowerBushPurpYellow": {"unused": true},
		"FlowerShrubPurpYellowLrg": {"unused": true},
		"FlowerShrubPurpYellowSmall": {"unused": true},
	},
	"ingameui/pathsmenu": {
		# Measured on p1.png and uiref/ingame/pathsmenu_paths_panel.png, pathsmenu_terrain_panel.png (800x600).
		# Paths panel opens at (195, 49); Lawns/Terrain panel opens at (195, 85).
		"_panel_origin": [195, 49],
		"paths": [153, 49],
		"terrain": [153, 90],
		"dozer": [153, 131],
		"nub": [151, 172],
		"LawnBackground": [195, 85],
		"Path1": {"instances": [
			[208, 82], [246, 82], [284, 82], [322, 82],
			[208, 120], [246, 120], [284, 120], [322, 120],
			[208, 158], [246, 158], [284, 158], [322, 158],
			[208, 196], [246, 196], [284, 196], [322, 196],
		]},
	},
	"ingameui/staffstats": {
		# Measured on b3.png and uiref/ingame/staffstats_from_list_with_pip_viewport.png (800x600);
		# docked above bottom-right report card.
		"_panel_origin": [611, 141],
		"tab1": [645, 141],
		"tab2": [696, 141],
		"tabstrip": [624, 176],
		"graph": {"instances": [[715, 227], [715, 265], [715, 303]]},
	},
	"ingameui/buildingstats": {
		# Measured on ab_hire.png and uiref/ingame/buildingstats_from_list.png (800x600);
		# docked above bottom-right report card.
		"_panel_origin": [611, 141],
		"tab1": [645, 141],
		"tab2": [696, 141],
		"tabstrip": [624, 176],
		"graph": [715, 303],
	},
	"ingameui/studentstats": {
		# Measured on uiref/ingame/studentstats_from_list.png, studentstats_tab2.png, studentstats_tab3.png (800x600);
		# docked above bottom-right report card.
		# Tab 1 bars: Academics (227), Fitness (284), Obedience (322), Happiness (360);
		# Tab 2 bars: Athletics (227), IQ (265), Friendly (303), Looks (341), Rowdy (379), Clumsy (417).
		"_panel_origin": [611, 141],
		"tab1": [645, 141],
		"tab2": [696, 141],
		"tab3": [747, 141],
		"tabstrip": [624, 176],
		"graph": {"instances": [[715, 227], [715, 284], [715, 322], [715, 360]]},
	},
	"ingameui/decorationstats": {
		# Measured on uiref/ingame/decorationstats_fountain.png (800x600); docked above bottom-right report card.
		"_panel_origin": [611, 141],
		"graph": [715, 303],
	},
	"ingameui/allstaffmenu": {
		# Measured on uiref/ingame/allstaffmenu_column_open.png, allstaffmenu_allstaff_list.png,
		# staffstats_from_list_with_pip_viewport.png (800x600).
		# Notepad panel docks flush left of dropdown at (365, 49); highlight is row 0 (+17 px/row).
		"_panel_origin": [365, 49],
		"list": [554, 49],
		"principals": [554, 90],
		"teachers": [554, 131],
		"coaches": [554, 172],
		"janitors": [554, 213],
		"cafeteria": [554, 254],
		"maintainence": [554, 295],
		"landscapers": [554, 336],
		"nub": [552, 377],
		"highlight": [402, 91],
	},
	"ingameui/allstudentsmenu": {
		# Measured on uiref/ingame/allstudentsmenu_open.png, allstudentsmenu_list1.png,
		# allstudentsmenu_recent_thoughts.png, allstudentsmenu_personalities.png, studentstats_from_list.png (800x600).
		# Notepad panel docks flush left of dropdown at (414, 49); highlight is row 0 (+17 px/row).
		"_panel_origin": [414, 49],
		"list": [603, 49],
		"thoughts": [603, 90],
		"averages": [603, 131],
		"nub": [601, 172],
		"highlight": [451, 91],
		"graph": {"instances": [
			[518, 90], [518, 128], [518, 166], [518, 204], [518, 242], [518, 280],
		]},
	},
	"ingameui/buildinglistmenu": {
		# Measured on uiref/ingame/buildinglistmenu_open.png, allbuildingsmenu_list.png,
		# buildinglistmenu_academic.png (800x600).
		"full_list": [652, 49],
		"academic_list": [652, 90],
		"athletic_list": [652, 131],
		"entertainment_list": [652, 172],
		"other_list": [652, 213],
		"nub": [650, 254],
	},
	"ingameui/allbuildingsmenu": {
		# Measured on uiref/ingame/allbuildingsmenu_list.png, buildinglistmenu_academic.png,
		# buildingstats_from_list.png (800x600).
		# Notepad panel docks flush left of buildinglistmenu at (463, 49); highlight is row 0 (+17 px/row).
		# Note: ALLBUILDINGSMENU/ also ships an unused duplicate allstudentsmenu.bin.
		"_container_origins": {
			"allbuildingsmenu.bin": [463, 49],
		},
		"allbuildingsmenu.bin:nub": {"unused": true},
		"allbuildingsmenu.bin:highlight": [500, 91],
		"allstudentsmenu.bin:nub": {"unused": true},
		"allstudentsmenu.bin:thoughts": {"unused": true},
		"allstudentsmenu.bin:list": {"unused": true},
		"allstudentsmenu.bin:averages": {"unused": true},
		"allstudentsmenu.bin:dialog_background": {"unused": true},
		"allstudentsmenu.bin:graph": {"unused": true},
		"allstudentsmenu.bin:up": {"unused": true},
		"allstudentsmenu.bin:down": {"unused": true},
		"allstudentsmenu.bin:close": {"unused": true},
		"allstudentsmenu.bin:highlight": {"unused": true},
	},
	"ingameui/commandstudentmenu": {
		# Measured on uiref/ingame/commandstudentmenu.png (800x600).
		# Four command rows at y = 234, 255, 276, 297 (selectable/unSelectable have dst=[142, 32]).
		"_panel_origin": [440, 203],
		"selectable": {"instances": [[440, 202], [440, 223], [440, 244], [440, 265]]},
		"unSelectable": {"instances": [[440, 202], [440, 223], [440, 244], [440, 265]]},
	},
	"ingameui/spawnstudentmenu": {
		# Measured on uiref/ingame/spawnstudentmenu.png, spawnstudentmenu_bodytype_next.png,
		# spawnstudentmenu_page2.png (800x600).
		"_panel_origin": [243, 90],
		"faces": [281, 153],
		"AthleticsFill": [353, 140],
		"IQFill": [353, 178],
		"FriendlyFill": [353, 216],
		"LooksFill": [353, 254],
		"RowdyFill": [353, 292],
		"ClumsyFill": [353, 330],
	},
	"ingameui/optionsmenu": {
		# Measured on ev1.png and uiref/ingame/optionsmenu_dropdown.png (800x600).
		"save": [751, 49],
		"exit": [751, 90],
		"nub": [749, 131],
		"settings": {"unused": true},
	},
	"ingameui/graphsmenu": {
		# Measured on uiref/ingame/graphsmenu_open.png, financesmenu_summary.png,
		# graphsdialog_finance_history.png, graphsdialog_academics.png (800x600).
		# Dropdown column at x=702 (y=49..295); finance summary/history panels dock left at (352, 49).
		# Legacy small-bar widgets (*_graph, report_card, graph_button, graphbar, reportcard.bin) are unused.
		"_container_origins": {
			"graphsmenu.bin": [352, 49],
		},
		"Summary": [702, 49],
		"History": [702, 90],
		"academic_button": [702, 131],
		"athletic_button": [702, 172],
		"morale_button": [702, 213],
		"obedience_button": [702, 254],
		"condition_button": [702, 295],
		"nub": [700, 336],
		"academic_graph": {"unused": true},
		"morale_graph": {"unused": true},
		"athletic_graph": {"unused": true},
		"condition_graph": {"unused": true},
		"obedience_graph": {"unused": true},
		"report_card": {"unused": true},
		"graph_button": {"unused": true},
		"graphbar": {"unused": true},
		"reportcard.bin:background": {"unused": true},
	},
	"ingameui/graphsdialog": {
		# Measured on uiref/ingame/graphsdialog_{academics,athletics,morale,discipline,condition}.png (800x600);
		# docked flush left of graphsmenu dropdown at (352, 49).
		"_panel_origin": [352, 49],
	},
	"ingameui/financesmenu": {
		# Measured on uiref/ingame/financesmenu_summary.png, graphsdialog_finance_history.png (800x600);
		# shares panel origin (352, 49) and button column x=702 with graphsmenu.
		"_panel_origin": [352, 49],
		"summary": [702, 49],
		"history": [702, 90],
		"nub": [700, 131],
	},
	"ingameui/bannerhistorymenu": {
		# Measured on uiref/ingame/bannerhistorymenu.png (800x600); centered dialog at (225, 88).
		"_panel_origin": [225, 88],
		"nub": [549, 136],
		"HistoryButton": [530, 567],
	},
	"ingameui/objectives": {
		# Measured on uiref/ingame/objectives_challenge_mode.png, objectives_instant_action.png (800x600).
		# Challenge dialogs (296x225) centered at (252, 187); Instant Action (296x176) centered at (252, 212).
		"_panel_origin": [252, 187],
		"backgroundInstantAction": [252, 212],
		"ObjectivesButton": [472, 567],
	},
	"ingameui/areyousurescreen": {
		# Measured on uiref/ingame/areyousure.png, areyousure_yes_hover.png, areyousure_no_hover.png (800x600).
		"_panel_origin": [252, 236],
	},
	"ingameui/savedialog": {
		# Verified on uiref/ingame/savedialog*.png (800x600).
		# hilite steps +36 px/row from (399, 190) in .bin; cursor starts at (401, 118) and advances with text.
		"nub": [773, 232],
		"cursor": [401, 118],
	},
	"ingameui/fullscreenviewport": {
		# Verified on uiref/ingame/fullscreenviewport_*.png (800x600).
		"expand": [780, 580],
		"camera": [6, 543],
		"1024x768": {"unused": true},
		"1280x960": {"unused": true},
	},
	# Genuinely runtime-positioned screens (left as "bin_relative"):
	#   - "global" (mousecursor.bin:mousecursor): follows OS mouse pointer; .bin dst is the cursor hotspot.
	#   - "ingameui/emoticons" (emoticons.bin:happy/learning/training/behaving): projected in world space
	#     above people's heads (verified on uiref/ingame/emoticon_over_person_hud.png).
}


const FONT_UI := "fonts/comixheavy_1.res"

## Dynamic text fields measured from 800x600 screenshots of the original game (not stored in .bin).
## Keyed by screen ("<area>/<screen>"); each entry has:
##   name  — semantic field name
##   rect  — [x, y, w, h] text box on the 800x600 canvas (origin [0, 0] for cursor-attached tooltips)
##   font  — imported FontFile path under <import>/ (fonts/comixheavy_1.res sans-serif;
##           fonts/comixheavy.res comic display face is not used for dynamic runtime UI fields)
##   size  — line height in px on the 800x600 canvas
##   color — "#rrggbb" hex ink colour
##   align — "left", "center", or "right"
##   bold  — optional; true where the original's small text looks heavy (drawn with a 1 px offset copy)
##   spacing — optional; extra px between glyphs (the original's small text sits further apart than our font)
##   A one-line field centred in a box under 23 px tall grows to 23 (a Label's minimum height), so give those 23.
const TEXT_FIELDS := {
	"shell/challenge": [
		# 8 visible rows at y=160..448, 36 px row step (matches hilite at y=154 + 36*row).
		{"name": "challenge_list_rows", "rect": [420, 160, 340, 288], "font": FONT_UI, "size": 24, "color": "#000000",
				"align": "left"},
		{"name": "description", "rect": [38, 250, 278, 210], "font": FONT_UI, "size": 15, "color": "#000000", "bold": true,
				"align": "left"},
	],
	"shell/instantaction": [
		# Map rows at y=160 + 36*row (Farmland, Beach, City).
		{"name": "map_list_rows", "rect": [420, 160, 340, 288], "font": FONT_UI, "size": 24, "color": "#000000",
				"align": "left"},
		{"name": "description", "rect": [35, 250, 278, 210], "font": FONT_UI, "size": 24, "color": "#000000",
				"align": "left"},
	],
	"shell/loadgame": [
		# Save rows at y=160 + 36*row; info box shows "Load Game Info:" + timestamp.
		{"name": "save_list_rows", "rect": [420, 160, 340, 288], "font": FONT_UI, "size": 24, "color": "#000000",
				"align": "left"},
		{"name": "save_info", "rect": [35, 250, 278, 210], "font": FONT_UI, "size": 16, "color": "#000000", "bold": true,
				"align": "left"},
	],
	"shell/creditsscreen": [
		# Scrolling credits text inside translucent panel, centered on x=400.
		{"name": "credits_scroll", "rect": [120, 74, 560, 402], "font": FONT_UI, "size": 24, "color": "#ffe373",
				"align": "center"},
	],
	"shell/loadprogress": [
		# Hint text inside the green HINT! bar (panel at [150, 486], text right of lightbulb).
		{"name": "hint_text", "rect": [234, 498, 398, 62], "font": FONT_UI, "size": 13, "color": "#0000cc", "align": "left"},
	],
	"shell/tutorial": [
		# Multi-line blue tutorial text inside dialog (default origin [253, 358]; rel [10, 10, 222, 130], 13 px step).
		# 208 wide so lines break at the original's words (it is Arial-like, ours a little wider per size).
		{"name": "dialog_text", "rect": [263, 368, 208, 130], "font": FONT_UI, "size": 13, "color": "#1818de",
				"align": "left"},
	],
	"ingameui/hud": [
		# Top-centre cash box, bottom ticker/day/students, report card (5 rows, 16 px step),
		# pause subtitle, and cursor-attached tooltip / placement hint (origin [0, 0] = cursor-relative).
		{"name": "money", "rect": [331, 7, 136, 24], "font": FONT_UI, "size": 16, "color": "#2d1b8a", "bold": true,
				"align": "center"},
		{"name": "ticker", "rect": [153, 540, 444, 20], "font": FONT_UI, "size": 18, "color": "#f1f6a9", "bold": true,
				"align": "left"},
		{"name": "day", "rect": [308, 572, 64, 20], "font": FONT_UI, "size": 16, "color": "#f1f6a9", "bold": true,
				"align": "left"},
		{"name": "students", "rect": [386, 572, 80, 20], "font": FONT_UI, "size": 16, "color": "#f1f6a9", "bold": true,
				"align": "left"},
		{"name": "reportcard_percents", "rect": [715, 483, 28, 80], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "reportcard_grades", "rect": [763, 483, 20, 80], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "reportcard_total_grade", "rect": [740, 574, 24, 20], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "pause_subtitle", "rect": [256, 326, 287, 18], "font": FONT_UI, "size": 14, "color": "#f4f87f",
				"align": "center"},
		{"name": "tooltip", "rect": [0, 0, 220, 18], "font": FONT_UI, "size": 16, "color": "#f7f06f", "align": "left"},
		{"name": "placement_hint", "rect": [0, 0, 280, 18], "font": FONT_UI, "size": 15, "color": "#f7f06f", "align": "left"},
	],
	"ingameui/buildmenu": [
		# Anchored to default _builddialog.bin origin [131, 90] (rel offsets: title [91, 5],
		# description [147, 31], cost [70, 128]); shift by (card_x - 131, card_y - 90) per card.
		{"name": "card_title", "rect": [222, 95, 165, 18], "font": FONT_UI, "size": 13, "color": "#f1f6a9", "bold": true,
				"align": "left"},
		{"name": "card_description", "rect": [278, 124, 133, 114], "font": FONT_UI, "size": 9, "spacing": 1,
				"color": "#000000", "align": "left"},
		{"name": "card_cost", "rect": [201, 215, 66, 18], "font": FONT_UI, "size": 16, "color": "#2d1b8a", "bold": true,
				"align": "left"},
	],
	"ingameui/hiremenu": [
		# Candidate stats inside _hiredialog.bin (origin [243, 90]): Fun, Strictness, Skill, Salary (19 px step).
		{"name": "candidate_stats", "rect": [263, 246, 112, 76], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
	],
	"ingameui/staffstats": [
		{"name": "name", "rect": [649, 186, 140, 23], "font": FONT_UI, "size": 13, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "salary", "rect": [722, 338, 66, 23], "font": FONT_UI, "size": 13, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "comments", "rect": [649, 227, 142, 168], "font": FONT_UI, "size": 13, "color": "#000000", "align": "left"},
	],
	"ingameui/studentstats": [
		{"name": "name", "rect": [648, 185, 140, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "status", "rect": [715, 392, 76, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "comments", "rect": [649, 227, 142, 168], "font": FONT_UI, "size": 12, "color": "#000000", "align": "left"},
	],
	"ingameui/buildingstats": [
		{"name": "name", "rect": [648, 185, 140, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "capacity", "rect": [722, 223, 66, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "value", "rect": [722, 260, 66, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "occupants", "rect": [649, 227, 142, 168], "font": FONT_UI, "size": 13, "color": "#000000", "align": "left"},
	],
	"ingameui/decorationstats": [
		{"name": "name", "rect": [649, 186, 140, 23], "font": FONT_UI, "size": 13, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "value", "rect": [722, 262, 66, 23], "font": FONT_UI, "size": 13, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
	],
	"ingameui/allstaffmenu": [
		# 10 rows per page, 17 px vertical spacing.
		{"name": "list_rows", "rect": [403, 91, 142, 170], "font": FONT_UI, "size": 14, "color": "#000000", "align": "left"},
	],
	"ingameui/allstudentsmenu": [
		# 10 student rows (17 px step); 12 thought rows (14 px step).
		{"name": "list_rows", "rect": [451, 91, 142, 170], "font": FONT_UI, "size": 14, "color": "#000000", "align": "left"},
		{"name": "thoughts_rows", "rect": [450, 92, 148, 168], "font": FONT_UI, "size": 9, "spacing": 1, "color": "#000000",
				"align": "left"},
	],
	"ingameui/allbuildingsmenu": [
		# 10 rows per page, 17 px vertical spacing.
		{"name": "list_rows", "rect": [501, 91, 142, 170], "font": FONT_UI, "size": 14, "color": "#000000", "align": "left"},
	],
	"ingameui/commandstudentmenu": [
		# 4 command labels at y=237, 258, 279, 300 (21 px step).
		{"name": "command_rows", "rect": [456, 235, 122, 84], "font": FONT_UI, "size": 14, "color": "#000000",
				"align": "left"},
	],
	"ingameui/spawnstudentmenu": [
		{"name": "student_name", "rect": [285, 124, 140, 18], "font": FONT_UI, "size": 14, "color": "#000000",
				"align": "left"},
	],
	"ingameui/pathsmenu": [
		{"name": "paths_title", "rect": [199, 54, 134, 20], "font": FONT_UI, "size": 13, "color": "#f1f6a9", "bold": true,
				"align": "center"},
		{"name": "lawns_title", "rect": [199, 90, 134, 20], "font": FONT_UI, "size": 13, "color": "#f1f6a9", "bold": true,
				"align": "center"},
	],
	"ingameui/financesmenu": [
		# Summary panel (origin [352, 49]): two expense columns (6 rows, 13 px step), totals, profit box.
		{"name": "staff_expenses_header", "rect": [370, 76, 132, 18], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "staff_expenses_labels", "rect": [371, 98, 66, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "staff_expenses_values", "rect": [440, 98, 56, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_header", "rect": [513, 76, 150, 18], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_labels", "rect": [513, 98, 82, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_values", "rect": [598, 98, 66, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "total_expenses", "rect": [370, 208, 142, 18], "font": FONT_UI, "size": 15, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "total_income", "rect": [513, 208, 154, 18], "font": FONT_UI, "size": 15, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "profit_total", "rect": [534, 238, 128, 22], "font": FONT_UI, "size": 18, "color": "#000000", "bold": true,
				"align": "left"},
		# History graph panel (origin [352, 49]).
		{"name": "history_y_axis", "rect": [369, 78, 44, 156], "font": FONT_UI, "size": 12, "color": "#000000",
				"align": "left"},
		{"name": "history_x_axis", "rect": [361, 244, 329, 12], "font": FONT_UI, "size": 12, "color": "#000000",
				"align": "left"},
		{"name": "history_legend_income", "rect": [470, 78, 72, 12], "font": FONT_UI, "size": 12, "color": "#00ff00",
				"align": "left"},
		{"name": "history_legend_expense", "rect": [470, 89, 72, 12], "font": FONT_UI, "size": 12, "color": "#ff0000",
				"align": "left"},
	],
	"ingameui/graphsmenu": [
		# Embeds the same finance summary and finance history panels at [352, 49].
		{"name": "staff_expenses_header", "rect": [370, 76, 132, 18], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "staff_expenses_labels", "rect": [371, 98, 66, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "staff_expenses_values", "rect": [440, 98, 56, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_header", "rect": [513, 76, 150, 18], "font": FONT_UI, "size": 16, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_labels", "rect": [513, 98, 82, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "building_expenses_values", "rect": [598, 98, 66, 84], "font": FONT_UI, "size": 12, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "total_expenses", "rect": [370, 208, 142, 18], "font": FONT_UI, "size": 15, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "total_income", "rect": [513, 208, 154, 18], "font": FONT_UI, "size": 15, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "profit_total", "rect": [534, 238, 128, 22], "font": FONT_UI, "size": 18, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "history_y_axis", "rect": [369, 78, 44, 156], "font": FONT_UI, "size": 12, "color": "#000000",
				"align": "left"},
		{"name": "history_x_axis", "rect": [361, 244, 329, 12], "font": FONT_UI, "size": 12, "color": "#000000",
				"align": "left"},
		{"name": "history_legend_income", "rect": [470, 78, 72, 12], "font": FONT_UI, "size": 12, "color": "#00ff00",
				"align": "left"},
		{"name": "history_legend_expense", "rect": [470, 89, 72, 12], "font": FONT_UI, "size": 12, "color": "#ff0000",
				"align": "left"},
	],
	"ingameui/graphsdialog": [
		# Panel title bar ("Academic Rating", "Athletic Rating", etc.).
		{"name": "title", "rect": [368, 56, 290, 18], "font": FONT_UI, "size": 16, "color": "#f1f6a9", "align": "left"},
	],
	"ingameui/newspapermenu": [
		{"name": "school_day", "rect": [159, 54, 40, 14], "font": FONT_UI, "size": 13, "color": "#000000", "align": "left"},
		{"name": "headline_col1", "rect": [83, 75, 195, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "headline_col2", "rect": [302, 75, 195, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "headline_col3", "rect": [511, 75, 206, 23], "font": FONT_UI, "size": 11, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "article_col1", "rect": [83, 104, 206, 325], "font": FONT_UI, "size": 9, "spacing": 1, "color": "#000000",
				"align": "left"},
		{"name": "article_col2", "rect": [302, 307, 186, 122], "font": FONT_UI, "size": 9, "spacing": 1, "color": "#000000",
				"align": "left"},
		{"name": "article_col3", "rect": [511, 104, 209, 325], "font": FONT_UI, "size": 9, "spacing": 1, "color": "#000000",
				"align": "left"},
		{"name": "event_button_1", "rect": [156, 454, 178, 23], "font": FONT_UI, "size": 12, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "event_button_2", "rect": [475, 454, 178, 23], "font": FONT_UI, "size": 12, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "event_button_3", "rect": [156, 497, 178, 23], "font": FONT_UI, "size": 12, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "event_button_4", "rect": [475, 497, 178, 23], "font": FONT_UI, "size": 12, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
	],
	"ingameui/eventdescription": [
		{"name": "description", "rect": [266, 225, 268, 54], "font": FONT_UI, "size": 14, "color": "#000000", "bold": true,
				"align": "left"},
		{"name": "cost", "rect": [266, 280, 268, 18], "font": FONT_UI, "size": 16, "color": "#000000", "bold": true,
				"align": "left"},
	],
	"ingameui/bankrupcywarning": [
		# Body message inside the blue box (same frame geometry as ObjectivesA, origin [252, 184]).
		{"name": "message", "rect": [269, 222, 262, 146], "font": FONT_UI, "size": 14, "color": "#000000", "align": "left"},
	],
	"ingameui/bannerhistorymenu": [
		# Scrollable message history rows, 14 px line spacing.
		{"name": "messages", "rect": [245, 118, 298, 362], "font": FONT_UI, "size": 11, "color": "#000000", "align": "left"},
	],
	"ingameui/objectives": [
		# Challenge mode (origin [252, 187]) and Instant Action (origin [252, 212]).
		{"name": "description", "rect": [269, 223, 268, 134], "font": FONT_UI, "size": 12, "spacing": 1, "color": "#000000",
				"bold": true, "align": "left"},
		{"name": "description_instant_action", "rect": [269, 248, 268, 130], "font": FONT_UI, "size": 12, "spacing": 1,
				"color": "#000000", "bold": true, "align": "left"},
		{"name": "time_limit", "rect": [268, 385, 80, 16], "font": FONT_UI, "size": 15, "color": "#f1f6a9", "align": "left"},
		{"name": "time_left", "rect": [362, 385, 80, 16], "font": FONT_UI, "size": 15, "color": "#f1f6a9", "align": "left"},
		{"name": "best_time", "rect": [456, 385, 80, 16], "font": FONT_UI, "size": 15, "color": "#f1f6a9", "align": "left"},
	],
	"ingameui/savedialog": [
		# Editable save name at top, lined-paper save list (36 px row step), and green info box.
		{"name": "save_name", "rect": [401, 118, 358, 30], "font": FONT_UI, "size": 25, "color": "#000000", "align": "left"},
		{"name": "save_list_rows", "rect": [400, 198, 360, 270], "font": FONT_UI, "size": 24, "color": "#000000",
				"align": "left"},
		{"name": "save_info", "rect": [34, 250, 278, 210], "font": FONT_UI, "size": 20, "color": "#000000", "align": "left"},
	],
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
	for t_var in TEXT_FIELDS.get(screen_key, []) as Array:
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
