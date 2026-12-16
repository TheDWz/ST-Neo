# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernStarRow
extends Control
## Five stars, `value` (0-5) of them filled (the last one partly), in the accent colour.

var value := 0.0:
	set(v):
		value = v
		queue_redraw()
var star_px := 14.0


func _get_minimum_size() -> Vector2:
	return Vector2(star_px * 5.0 * 1.15, star_px)


func _draw() -> void:
	var accent := get_theme_color("font_color", "AccentLabel")
	var muted := get_theme_color("font_color", "MutedLabel")
	var step := size.x / 5.0
	var r := minf(step, size.y) * 0.5
	for i in 5:
		var star := _star(Vector2(step * (i + 0.5), size.y * 0.5), r)
		draw_polyline(star + PackedVector2Array([star[0]]), Color(muted, 0.7), 1.2, true)
		for poly in fill_polygons(star, step, size.y, i, clampf(value - i, 0.0, 1.0)):
			draw_colored_polygon(poly, accent)


## The pieces of star `i` (its outline `star`, cell width `step`, height `height`) filled to `part` (0-1) of the way.
## shortcut: a sliver under 2% of a cell or under half a pixel of area is dropped, since the engine rejects the
## degenerate polygon it clips to ("triangulation failed"); a cut that small is not visible anyway.
static func fill_polygons(star: PackedVector2Array, step: float, height: float, i: int, part: float) -> Array:
	var out := []
	if part < 0.02:
		return out
	var clip := PackedVector2Array([Vector2(step * i, 0), Vector2(step * (i + part), 0),
			Vector2(step * (i + part), height), Vector2(step * i, height)])
	for poly in Geometry2D.intersect_polygons(star, clip):
		var area := 0.0
		for k in poly.size():
			area += poly[k].cross(poly[(k + 1) % poly.size()])
		if absf(area) * 0.5 >= 0.5:
			out.append(poly)
	return out


static func _star(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + PI * k / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if k % 2 == 0 else r * 0.45))
	return pts
