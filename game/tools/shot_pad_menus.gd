extends SceneTree
## Dev tool: renders the modern HUD with a pad: the HUD with its badges, a rail category open with a focused card, a
## top-bar window with focus, and a chord highlight. Needs a window (not --headless):
##   godot --path game -s res://tools/shot_pad_menus.gd -- <import_dir> <out_dir> <width> <height> <theme> <xbox|deck>
## Writes pad_menus_<what>_<theme>_<set>_<width>x<height>.png.

## This file only starts shot_pad_menus_body.gd: a `-s` script compiles before the autoloads exist.


func _initialize() -> void:
	root.add_child.call_deferred(load("res://tools/shot_pad_menus_body.gd").new())
