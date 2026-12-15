# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernStyle
extends StyleBox
## A StyleBoxFlat plus the one extra layer a StyleBoxFlat can't draw: Aero's gel gloss (white fading from 75 % to 25 %
## over the top half, a hard edge at the middle, clear below) or Chunky's darker inner bottom edge. It is also the pad's
## focus ring (`ring`): the theme's accent band between two thin edges of a contrasting colour, so it reads on the panel
## and on a selected button of the same colour alike. And the helper that makes the modern kit's buttons focusable while
## a pad is in use.

const GEL := "gel"
const BOTTOM_EDGE := "bottom_edge"
const RING := "ring"
const _ARC_STEPS := 8

# @export so Resource.duplicate() keeps them
@export var base: StyleBoxFlat
@export var kind: String
@export var _scale: float
@export var _edge: float
@export var edge_color: Color
var _outline: StyleBoxFlat


func _init(the_base: StyleBoxFlat = null, the_kind: String = GEL, the_scale: float = 1.0, edge: float = 0.0) -> void:
	base = the_base if the_base != null else StyleBoxFlat.new()
	kind = the_kind
	_scale = the_scale
	_edge = edge


## A focus ring `band` px (at scale 1) wide in the accent `accent_color`, between edges of `edge` colour, for a control
## with corner `radius` px (at scale 1).
static func ring(accent_color: Color, edge: Color, radius: int, scale: float, band := 3.0) -> ModernStyle:
	var flat := StyleBoxFlat.new()
	flat.draw_center = false
	flat.anti_aliasing = true
	flat.set_corner_radius_all(roundi(radius * scale))
	flat.set_border_width_all(maxi(2, roundi(band * scale)))
	flat.border_color = accent_color
	var box := ModernStyle.new(flat, RING, scale, 1.5)
	box.edge_color = edge
	return box


func _draw(item: RID, rect: Rect2) -> void:
	if kind == RING:
		_draw_ring(item, rect)
		return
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
		_fill(item, face, Rect2(inner.position.x, inner.end.y - band, inner.size.x, band), Color(0, 0, 0, 0.18),
				Color(0, 0, 0, 0.18))


func _draw_ring(item: RID, rect: Rect2) -> void:
	if _outline == null:
		_outline = StyleBoxFlat.new()
		_outline.draw_center = false
		_outline.anti_aliasing = true
	var e := maxf(1.0, roundf(_edge * _scale))
	var band := float(base.border_width_top)
	var radius := base.corner_radius_top_left
	_outline.border_color = edge_color
	_outline.set_border_width_all(roundi(e))
	_outline.set_corner_radius_all(radius)
	_outline.draw(item, rect)
	base.draw(item, rect.grow(-e))
	_outline.set_corner_radius_all(maxi(0, radius - roundi(e + band)))
	_outline.draw(item, rect.grow(-e - band))


## Makes the buttons under `root` (and `root` itself) take Godot focus (`on`: while a pad is in use) or not (the mouse
## and touch: their buttons are never focus targets, so a click leaves no ring). Controls that press with the pad
## through a "pad_press" meta (the ticker) count as buttons.
static func set_pad_focus(root: Node, on: bool) -> void:
	set_one_pad_focus(root, on)
	for c: Node in root.find_children("*", "Control", true, false):
		set_one_pad_focus(c, on)


static func set_one_pad_focus(c: Node, on: bool) -> void:
	if not (c is BaseButton or c.has_meta("pad_press")):
		return
	var control := c as Control
	control.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
	if not on and control.has_focus():
		control.release_focus()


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
	var box := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
			Vector2(area.position.x, area.end.y)])
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(face, box):
		var colors := PackedColorArray()
		for p in poly:
			colors.append(top.lerp(bottom, clampf((p.y - area.position.y) / maxf(area.size.y, 1.0), 0.0, 1.0)))
		RenderingServer.canvas_item_add_polygon(item, poly, colors)
