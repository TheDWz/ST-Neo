extends SceneTree
## Dev tool: renders Farmland with the original's HUD at a phone or tablet size, with touch on, and clicks widgets:
##   godot --path game --rendering-driver opengl3 -s res://tools/shot_original_ui.gd -- <import_dir> <out_png>
##   <width>x<height> <dpi> [[tap=]<screen>:<widget>[:<instance>] ...]
## Needs a window (not --headless). The shot shows the player's own game files: keep it out of the repo.

## This file only starts shot_original_ui_body.gd: a `-s` script compiles before the autoloads (TouchInput) exist.


func _initialize() -> void:
	root.add_child.call_deferred(load("res://tools/shot_original_ui_body.gd").new())
