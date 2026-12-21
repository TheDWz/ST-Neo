# SPDX-License-Identifier: GPL-3.0-or-later
class_name GroundPainter
extends RefCounted
## Painting the ground with paths, grass and flowers, or erasing them (WorldView's paint tools): what is being painted,
## how a drag paints (brush, line, box or smart route) and the stroke in progress. WorldView feeds it cells from the
## mouse, fingers and pad, and shows status() on its status line. Painting goes through the BuildSession, so it costs
## money and refuses blocked cells as the original does.

## Cells were painted or refused: status() has changed.
signal stroke_changed

const ERASE := "erase"
## How a drag paints: "brush" paints every cell the pointer crosses; "line", "box" and "smart" (a route round
## buildings) preview cells while dragging and paint them on release.
const MODES: PackedStringArray = ["brush", "line", "box", "smart"]

## The session painted on, and the nav grid told about changed cells: WorldView sets both with each level, and
## clears them between levels.
var session: BuildSession
var nav: NavGrid
## Plays a UI sound by name (WorldView._ui_sound): the bulldozer once per drag that erases something.
var sound := Callable()
## Does a player action (WorldView._act: "paint" [cell, kind, style] or "unpaint" [cell]); unset, painting is done here.
var act := Callable()
## What is being painted: GroundTiles.PATH, GRASS, FLOWERS or ERASE; "" when not painting.
var kind := ""
## The path style (0 for anything but paths).
var style := 0
## One of MODES.
var mode := "brush"
## A drag is in progress.
var stroking := false
## The cells a line, area or smart drag would paint now (empty while none is in progress).
var preview: Array[Vector2i] = []

var _has_last_cell := false
var _last_cell := Vector2i.ZERO
var _tiles := 0  # cells painted by this stroke
var _cost := 0
var _refusal := ""  # why the last refused cell was refused
var _anchor := Vector2i.ZERO
var _to := Vector2i.ZERO


## The tool's name on the status line.
static func label(k: String) -> String:
	match k:
		GroundTiles.PATH:
			return "Path"
		GroundTiles.GRASS:
			return "Grass"
		GroundTiles.FLOWERS:
			return "Flowers"
		ERASE:
			return "Erase"
	return k.capitalize()


## The grid cells on the line from `a` to `b`, both included, each a grid step from the last.
static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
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


## Starts painting `k` (a GroundTiles kind or ERASE) in path style `s`. Returns false, and stops painting, for anything
## else or with no session.
func begin(k: String, s: int) -> bool:
	if session == null or not k in [GroundTiles.PATH, GroundTiles.GRASS, GroundTiles.FLOWERS, ERASE]:
		clear()
		return false
	kind = k
	style = s if k == GroundTiles.PATH else 0
	reset_stroke()
	return true


## Stops painting.
func clear() -> void:
	kind = ""
	style = 0
	reset_stroke()


## Drops the stroke in progress and its preview.
func reset_stroke() -> void:
	_set_preview([])
	stroking = false
	_has_last_cell = false
	_last_cell = Vector2i.ZERO
	_tiles = 0
	_cost = 0
	_refusal = ""


## Sets how a drag paints: one of MODES (anything else is "brush"). A stroke in progress is dropped.
func set_mode(m: String) -> void:
	mode = m if m in MODES else "brush"
	if session != null:
		reset_stroke()


## Paints `cell` on its own, as a click does. Returns true when it is painted (or already was).
func paint_cell(cell: Vector2i) -> bool:
	_tiles = 0
	_cost = 0
	_refusal = ""
	var ok := _apply(cell)
	stroke_changed.emit()
	return ok


## A drag starts on `cell` (mouse, finger or the pad's A).
func stroke_begin(cell: Vector2i) -> void:
	reset_stroke()
	stroking = true
	if mode == "brush":
		brush_to(cell)
	else:
		_anchor = cell
		_to = cell
		_set_preview(_stroke_cells(cell, cell))


## The drag moves over `cell`.
func stroke_move(cell: Vector2i) -> void:
	if not stroking:
		return
	if mode == "brush":
		brush_to(cell)
	elif cell != _to:  # a smart route is a search: only when the pointer reaches another cell
		_to = cell
		_set_preview(_stroke_cells(_anchor, cell))


## The drag ends: a line, area or smart stroke paints the cells it showed.
func stroke_end() -> void:
	if stroking and mode != "brush" and session != null:
		var cells := preview.duplicate()
		_set_preview([])
		_tiles = 0
		_cost = 0
		_refusal = ""
		for c in cells:
			_apply(c)
		stroke_changed.emit()
	_set_preview([])
	stroking = false
	_has_last_cell = false


## The brush moves to `cell`: paints it and every cell on the way from the last one.
func brush_to(cell: Vector2i) -> void:
	if not _has_last_cell:
		_has_last_cell = true
		_last_cell = cell
		_apply(cell)
		stroke_changed.emit()
		return
	if cell == _last_cell:
		return
	var cells := line_cells(_last_cell, cell)
	for i in range(1, cells.size()):
		_apply(cells[i])
	_last_cell = cell
	stroke_changed.emit()


## The status line for what this stroke did ("Path: 3 tiles, $30", or why a cell was refused), or "" for nothing yet.
func status() -> String:
	if _tiles > 0:
		var unit := "tile" if _tiles == 1 else "tiles"
		if kind == ERASE:
			return "Erase: %d %s" % [_tiles, unit]
		return "%s: %d %s, $%d" % [label(kind), _tiles, unit, _cost]
	if not _refusal.is_empty():
		return BuildSession.refusal_text(_refusal)
	return ""


func _set_preview(cells: Array[Vector2i]) -> void:
	preview = cells
	if session == null or session.ground == null:
		return
	var shown := {}
	for c in cells:
		shown[c] = kind == ERASE or session.check_paint(c, kind, style) != "blocked"
	session.ground.set_preview(shown)


# The cells a `mode` stroke from `a` to `b` covers, in painting order.
func _stroke_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	match mode:
		"line":  # along whichever grid axis the drag mostly follows
			return line_cells(a, Vector2i(b.x, a.y) if absi(b.x - a.x) >= absi(b.y - a.y) else Vector2i(a.x, b.y))
		"box":
			var out: Array[Vector2i] = []
			for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
				for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
					out.append(Vector2i(x, y))
			return out
		"smart":
			return _smart_route(a, b)
	return line_cells(a, b)


# Smart paths: the shortest route from `a` to `b` in grid steps that goes round buildings and anything else the ground
# can't take, preferring cells that already have this path (so it joins the paths there). Erasing, or no route inside
# the search area, gives the straight line.
func _smart_route(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	if a == b or kind == ERASE:
		return line_cells(a, b)
	var margin := 12
	var region := Rect2i(Vector2i(mini(a.x, b.x), mini(a.y, b.y)) - Vector2i(margin, margin),
			(b - a).abs() + Vector2i(2 * margin + 1, 2 * margin + 1))
	if region.get_area() > 22500:  # shortcut: a 150x150 search at most per move; a longer drag goes straight
		return line_cells(a, b)
	var astar := AStarGrid2D.new()
	astar.region = region
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var c := Vector2i(x, y)
			var reason := session.check_paint(c, kind, style)
			if reason == "blocked":
				astar.set_point_solid(c)
			elif reason == "same":
				astar.set_point_weight_scale(c, 0.5)
	if astar.is_point_solid(a) or astar.is_point_solid(b):
		return line_cells(a, b)
	var route := astar.get_id_path(a, b)
	return route if not route.is_empty() else line_cells(a, b)


func _apply(cell: Vector2i) -> bool:
	if kind == ERASE:
		if session.ground.tile_at(cell).is_empty():
			return false
		if act.call("unpaint", [cell]) if act.is_valid() else session.unpaint(cell):
			if nav != null:
				nav.refresh_cell(cell)
			if _tiles == 0 and sound.is_valid():
				sound.call("bulldozer")  # once per drag that clears something
			_tiles += 1
			return true
		return false
	var reason := session.check_paint(cell, kind, style)
	if reason == "same":
		return true
	if not reason.is_empty():
		_refusal = reason
		return false
	var money_before := session.ledger.money
	if not (act.call("paint", [cell, kind, style]) if act.is_valid() else session.paint(cell, kind, style)):
		_refusal = "blocked"
		return false
	if nav != null:
		nav.refresh_cell(cell)
	_tiles += 1
	_cost += money_before - session.ledger.money
	return true
