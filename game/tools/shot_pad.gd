extends SceneTree
## Dev tool: renders the pad's placing view (a ghost under the reticle) and the paused view with the controls popup,
## in one UI at one size, with one icon set. Needs a window (not --headless):
##   godot --path game -s res://tools/shot_pad.gd -- <import_dir> <out_dir> <width> <height> <theme> <xbox|deck>
## Writes pad_<what>_<theme>_<set>_<width>x<height>.png.

## This file only starts shot_pad_body.gd: a `-s` script compiles before the autoloads exist.


func _initialize() -> void:
	root.add_child.call_deferred(load("res://tools/shot_pad_body.gd").new())
