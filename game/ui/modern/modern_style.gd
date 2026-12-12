# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernStyle
extends StyleBox
## A StyleBoxFlat plus the one extra layer a StyleBoxFlat can't draw: Aero's gel gloss (white fading from 75 % to
## 25 % over the top half, a hard edge at the middle, clear below) or Chunky's darker inner bottom edge.

const GEL := "gel"
const BOTTOM_EDGE := "bottom_edge"
const _ARC_STEPS := 8

# @export so Resource.duplicate() keeps them
@export var base: StyleBoxFlat
@export var kind: String
@export var _scale: float
@export var _edge: float


func _init(the_base: StyleBoxFlat = null, the_kind: String = GEL, the_scale: float = 1.0, edge: float = 0.0) -> void:
	base = the_base if the_base != null else StyleBoxFlat.new()
	kind = the_kind
	_scale = the_scale
	_edge = edge


func _draw(item: RID, rect: Rect2) -> void:
	base.draw(item, rect)
	var inner := rect.grow(-float(base.border_width_top))  # the face inside the border
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var radius := maxf(float(base.corner_radius_top_left) - float(base.border_width_top), 0.0)
	var face := rounded_rect(inner, radius)
	if kind == GEL:
		# The gloss stays inside a 1 px inset, like the CSS (inset 0 0 0 1px) ring.
		var half := Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.5))
		_fill(item, face, half, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.25))
	elif kind == BOTTOM_EDGE:
		var band := _edge * _scale
		_fill(item, face, Rect2(inner.position.x, inner.end.y - band, inner.size.x, band), Color(0, 0, 0, 0.18), Color(0, 0, 0, 0.18))


## The corners of `rect` with rounded corners of `radius` (capped at half the short side) as a polygon.
static func rounded_rect(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	for c: Array in corners:
		for i in _ARC_STEPS + 1:
			var a: float = c[1] + PI * 0.5 * i / _ARC_STEPS
			pts.append((c[0] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return pts


# Fills the part of `face` inside `area` with a vertical gradient from `top` to `bottom` colour over `area`.
func _fill(item: RID, face: PackedVector2Array, area: Rect2, top: Color, bottom: Color) -> void:
	var box := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(face, box):
		var colors := PackedColorArray()
		for p in poly:
			colors.append(top.lerp(bottom, clampf((p.y - area.position.y) / maxf(area.size.y, 1.0), 0.0, 1.0)))
		RenderingServer.canvas_item_add_polygon(item, poly, colors)
