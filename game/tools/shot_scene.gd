extends SceneTree
## Dev tool: renders the shell main menu and the Farmland world view (map plus HUD, then with the
## finance summary, finance history and academic graphs open after a few days) at 1920x1080 and
## saves one PNG each. Needs a window (not --headless):
##   godot --path game -s res://tools/shot_scene.gd -- <import_dir> <out_dir> [<screen>:<widget>[:<instance>] ...]
## Each optional step clicks (or, with a leading ~, hovers) a widget of a UiScreen node such as
## ingameui_hud:ObjectsButton before the world shot, which is then saved as world_farmland_menu_*.png.
## With SHOT_SAVE=<a .stsave file> (e.g. <import>/challenges/games/e0010.stsave) the world shots show that save.

## This file only starts shot_scene_body.gd: a `-s` script compiles before the autoloads (TouchInput) exist.


func _initialize() -> void:
	root.add_child.call_deferred(load("res://tools/shot_scene_body.gd").new())
