extends SceneTree
## Dev tool: renders Farmland with the modern HUD (the build card open on Academic) in each theme, as
## world_<theme>_<height>.png; with `window=student|staff|building` it selects one (a student, a teacher, a classroom)
## instead and renders its window, as <window>_<theme>_<height>.png. Needs a GPU renderer, so not --headless;
## `window=finances|finances_history|report|newspaper|objectives|history` opens that report window (a school a few days
## old, with a teacher and a classroom, and two coupons in the paper), and
## `window=school|school_averages|school_thoughts|school_buildings` opens the School window on its tab, `window=grounds`
## opens the Grounds card; `window=settings|mods|save|hire|sure|bankrupt` opens that modal window (Options, Options on
## its Mods tab, Save Game, Staff, Are You Sure, bankruptcy); without a display run it under `gamescope --backend
## headless -W 1920 -H 1080 -- godot --path game --rendering-driver vulkan -s ...`:
##   godot --path game -s res://tools/shot_modern_ui.gd -- <import_dir> <out_dir> <height> [options] [theme ...]
## Options (before the themes): `window=<kind>` as above; `width=<px>` (default height x 16/9; a tablet is 2560x1600);
## `dpi=<n>` renders as a touch device of that DPI (UiMetrics's phone/tablet scale; 420 is a phone, 274 a tablet) and
## names the shot `..._<height>_dpi<n>.png`; `inset=<l,t,r,b>` (px) simulates a camera cutout and rounded corners as the
## safe area. Phone: `2400x1080` with dpi=420; tablet: `2560x1600` with dpi=274 (height is the short side). The shots
## show the player's own game files: keep them out of the repo.

## This file only starts shot_modern_ui_body.gd: a `-s` script compiles before the autoloads (TouchInput) exist, so
## anything that names the game's classes has to be loaded from `_initialize`.


func _initialize() -> void:
	root.add_child.call_deferred(load("res://tools/shot_modern_ui_body.gd").new())
