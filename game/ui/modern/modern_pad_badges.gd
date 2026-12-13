# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPadBadges
extends Control
## The pad's button icons on the modern HUD, while a pad is in use (PadGlyphs.active): X by the rail's top and Y at the
## top bar's action buttons; while the pad has a group open its LB and RB next to that button, and A and B beside the
## open card or window at the highlighted item (under or over a chord's highlight). The icons are Xelu's finished
## pictures, so a theme gives them its size and its own drop shadow (a hard navy one in Chunky, an ink one in Notebook).

const _SIZE := 28.0  # px at scale 1; a theme's "badge_px" token replaces it
const _GAP := 4.0
# The bumper icons' outline inside their square (union of both sets): drawn cropped so a bumper stands as tall as the
# round face buttons' circle (_FACE of the square) instead of shrinking to a sliver with unreadable "LB" lettering.
const _BUMPER_SRC := Rect2(0.04, 0.16, 0.92, 0.70)
const _FACE := 0.82

var hud: ModernHud
var menus: Node  # PadMenus


func _init() -> void:
	name = "PadBadges"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## One badge's side (px at scale 1) in theme `theme_id`.
static func badge_px(theme_id: String) -> float:
	return float(ModernTheme.tokens(theme_id).get("badge_px", _SIZE))


## The room the top bar keeps for its three badges (LB, RB, Y) while a pad is in use, in theme `theme_id` at `scale`.
static func slot_width(theme_id: String, scale: float) -> float:
	return (badge_px(theme_id) + 2.0 * _bumper_w(badge_px(theme_id)) + 2.0 * _GAP) * scale


# A bumper badge's width for face badges of side `px`.
static func _bumper_w(px: float) -> float:
	return px * _FACE * _BUMPER_SRC.size.x / _BUMPER_SRC.size.y


func _process(_delta: float) -> void:
	visible = PadGlyphs.active() and hud != null and hud.visible
	if visible:
		queue_redraw()


func _draw() -> void:
	if hud == null or menus == null or not PadGlyphs.active():
		return
	var s := hud.ui_scale
	var px := badge_px(hud.theme_id) * s
	var gap := _GAP * s
	var rail := _local(hud.pad_rail())
	var bw := _bumper_w(px)
	_badge("x", Vector2(rail.end.x + gap, rail.position.y), px)
	if menus.group == JOY_BUTTON_X:  # LB RB side by side under X, clear of the rail
		_bumper("lb", Vector2(rail.end.x + gap, rail.position.y + px + gap), px)
		_bumper("rb", Vector2(rail.end.x + 2.0 * gap + bw, rail.position.y + px + gap), px)
	var slot := _local(hud.pad_badge_slot())
	var y := slot.get_center().y - px * 0.5
	_badge("y", Vector2(slot.end.x - px, y), px)
	if menus.group == JOY_BUTTON_Y:
		_bumper("rb", Vector2(slot.end.x - px - gap - bw, y), px)
		_bumper("lb", Vector2(slot.end.x - px - 2.0 * (gap + bw), y), px)
	var f: Control = menus.focused
	if f == null or not is_instance_valid(f) or not f.is_visible_in_tree():
		return
	var at := _local(f)
	if menus.chord >= 0:  # A and B under the highlighted button (over it, at the bottom of the screen)
		var below := at.get_center().y < size.y * 0.5
		var bar := _local(hud.pad_top())
		var by := (bar.end.y if bar.encloses(at) else at.end.y) + gap if below else at.position.y - gap - px
		_badge("a", Vector2(at.get_center().x - px - gap * 0.5, by), px)
		_badge("b", Vector2(at.get_center().x + gap * 0.5, by), px)
	elif menus.group >= 0:  # A and B astride the open menu's left edge, level with the highlighted item
		var scope := hud.pad_scope()
		if scope != null:
			var x := maxf(gap, _local(scope).position.x - px * 0.5)
			_badge("a", Vector2(x, at.get_center().y - px * 0.5), px)
			_badge("b", Vector2(x, at.get_center().y + px * 0.5 + gap), px)


# `control`'s rectangle in this overlay's coordinates (the overlay fills the HUD).
func _local(control: Control) -> Rect2:
	var r := control.get_global_rect()
	return Rect2(r.position - global_position, r.size)


func _badge(icon: String, pos: Vector2, px: float) -> void:
	_draw_icon(icon, Rect2(pos, Vector2(px, px)), Rect2(0, 0, 1, 1))


# Bumper `icon` with its top-left at `pos`, as tall as a face badge's circle of side `px` and centred on its height.
func _bumper(icon: String, pos: Vector2, px: float) -> void:
	_draw_icon(icon, Rect2(pos + Vector2(0, px * (1.0 - _FACE) * 0.5), Vector2(_bumper_w(px), px * _FACE)), _BUMPER_SRC)


# `src` is the part of the icon to draw, in fractions of its size.
func _draw_icon(icon: String, rect: Rect2, src: Rect2) -> void:
	var tex := PadGlyphs.texture(icon)
	if tex == null:
		return
	var region := Rect2(src.position * tex.get_size(), src.size * tex.get_size())
	# The icons are finished pictures with their own dark rims; each theme's own drop shadow lifts them off the panel.
	var t := ModernTheme.tokens(hud.theme_id)
	var off: Vector2 = t["shadow_off"]
	var shadow: Color = t["shadow"]
	draw_texture_rect_region(tex, Rect2(rect.position + off * hud.ui_scale * 0.25, rect.size), region,
			Color(shadow, maxf(shadow.a, 0.45)))
	draw_texture_rect_region(tex, rect, region)
