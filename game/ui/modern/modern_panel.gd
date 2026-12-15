# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernPanel
extends PanelContainer
## The modern UI's panel (and, with `ticker`, the ticker pill). Flat themes use the stylebox in the Theme as it
## is; Notebook adds its ruled lines behind the content; the glass themes (Glass, Aero) draw nothing in
## the stylebox and instead put a quad behind the content that blurs what is behind the panel (glass_panel.gdshader).

const _SHADER := preload("res://ui/modern/glass_panel.gdshader")

## The tallest the panel may be (px); with `scroll_content`, a taller content scrolls instead.
var max_height := INF:
	set(value):
		max_height = value
		refit()
var _fx := _Fx.new()
var _material := ShaderMaterial.new()
var _padding := Vector2(-1.0, -1.0)  # px at scale 1; negative keeps the theme's own margins
var _bottom := -1.0  # the bottom margin when it differs from the vertical one (px at scale 1)
var _applying := false
var _fit_scroll: ScrollContainer
var _fit_content: Control


## Draws the glass or ruled layer for its ModernPanel.
class _Fx extends Control:
	var panel: ModernPanel

	func _draw() -> void:
		panel._draw_fx(self)


## Draws the pad's focus ring over the ticker pill (a panel has no focus drawing of its own).
class _Ring extends Control:
	var panel: ModernPanel

	func _draw() -> void:
		if panel.has_focus():
			draw_style_box(panel.get_theme_stylebox("focus"), Rect2(-position, panel.size))


func _init(ticker: bool = false) -> void:
	theme_type_variation = &"ModernTicker" if ticker else &"ModernPanel"
	_material.shader = _SHADER
	_fx.panel = self
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx, false, Node.INTERNAL_MODE_FRONT)  # first child, so it draws behind the content
	if ticker:
		var ring := _Ring.new()
		ring.panel = self
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ring, false, Node.INTERNAL_MODE_BACK)  # last, so over the content
		focus_entered.connect(ring.queue_redraw)
		focus_exited.connect(ring.queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
		var info := ModernTheme.info_of(self)
		var glass := not info.is_empty() and ModernTheme.is_glass(ModernTheme.tokens(info["id"]), _is_ticker())
		_fx.material = _material if glass else null
		_fx.queue_redraw()
		_apply_padding(info)
	elif what == NOTIFICATION_RESIZED:
		_fx.queue_redraw()


## Pads the content by `horizontal` x `vertical` px (at UI scale 1) instead of the theme's margins;
## `bottom` (when not negative) replaces the vertical padding under the content.
func set_padding(horizontal: float, vertical: float, bottom: float = -1.0) -> void:
	_padding = Vector2(horizontal, vertical)
	_bottom = bottom
	_apply_padding(ModernTheme.info_of(self))


## Puts `content` (already a child, or not yet) in a vertical scroll container that is as tall as the content, or
## shorter so the panel is at most `max_height` high; returns it for the caller to add where the content was.
func scroll_content(content: Control) -> ScrollContainer:
	_fit_scroll = TouchScroll.new()
	_fit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fit_content = content
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The bar is drawn over the right edge of the content: while it shows, a margin keeps values clear of it.
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)
	_fit_scroll.add_child(margin)
	_fit_scroll.get_v_scroll_bar().visibility_changed.connect(func() -> void:
		margin.add_theme_constant_override("margin_right",
				roundi(8.0 * float(ModernTheme.info_of(self).get("scale", 1.0))) if _fit_scroll.get_v_scroll_bar().visible else 0))
	content.minimum_size_changed.connect(refit)
	return _fit_scroll


func refit() -> void:
	if _fit_scroll == null or not is_inside_tree():
		return
	var want := _fit_content.get_combined_minimum_size().y
	_fit_scroll.custom_minimum_size.y = want
	var chrome := get_combined_minimum_size().y - want  # padding and whatever is outside the scroll
	_fit_scroll.custom_minimum_size.y = clampf(max_height - chrome, minf(want, 64.0), want)


func _apply_padding(info: Dictionary) -> void:
	if _padding.x < 0.0 or _applying or info.is_empty():
		return
	_applying = true  # the overrides below send NOTIFICATION_THEME_CHANGED themselves
	remove_theme_stylebox_override("panel")
	var box := get_theme_stylebox("panel").duplicate() as StyleBox
	box.content_margin_left = roundf(_padding.x * float(info["scale"]))
	box.content_margin_right = box.content_margin_left
	box.content_margin_top = roundf(_padding.y * float(info["scale"]))
	box.content_margin_bottom = box.content_margin_top if _bottom < 0.0 else roundf(_bottom * float(info["scale"]))
	add_theme_stylebox_override("panel", box)
	_applying = false


func _is_ticker() -> bool:
	return theme_type_variation == &"ModernTicker"


func _draw_fx(fx: Control) -> void:
	var info := ModernTheme.info_of(self)
	if info.is_empty():
		return
	var t: Dictionary = ModernTheme.tokens(info["id"])
	var scale: float = info["scale"]
	var ticker := _is_ticker()
	# The container lays the fx out inside the padding; the panel's own rectangle is relative to that.
	var rect := Rect2(-fx.position, size)
	if ModernTheme.is_glass(t, ticker):
		_draw_glass(fx, t, scale, ticker, rect)
	elif t.has("ruled") and not ticker:
		var pitch := float(t["ruled_pitch"]) * scale
		var line_w := maxf(1.0, scale)
		var left := float(t["margin_w"]) * scale
		var y := pitch - line_w
		while y < rect.size.y:
			fx.draw_rect(Rect2(rect.position.x + left, rect.position.y + y, rect.size.x - left, line_w), t["ruled"])
			y += pitch


func _draw_glass(fx: Control, t: Dictionary, scale: float, ticker: bool, rect: Rect2) -> void:
	var m := _material
	var sheen: Array = t["sheen"]
	var radius := minf(float(t["ticker_radius"] if ticker and t.has("ticker_radius")
			else (999 if ticker else t["panel_radius"])) * scale,
			minf(rect.size.x, rect.size.y) * 0.5)
	var off: Vector2 = t["shadow_off"]
	m.set_shader_parameter("rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("blur_px", float(t["blur"]) * scale)
	m.set_shader_parameter("saturation", float(t["saturate"]))
	m.set_shader_parameter("brightness", float(t["brightness"]))
	m.set_shader_parameter("fill", t["ticker_fill"] if ticker else t["panel_fill"])
	m.set_shader_parameter("sheen_angle", float(t["sheen_angle"]))
	m.set_shader_parameter("sheen_mid", float(t["sheen_mid"]))
	for i in 3:
		m.set_shader_parameter("sheen_" + "abc"[i], Color(sheen[i], 0.0) if ticker else sheen[i])
	for key in ["rim", "hi1", "hi2", "glow", "shadow"]:
		m.set_shader_parameter(key, t[key])
	m.set_shader_parameter("hi1_off", t["hi1_off"])
	m.set_shader_parameter("hi2_off", t["hi2_off"])
	m.set_shader_parameter("glow_px", float(t["glow_px"]) * scale)
	m.set_shader_parameter("shadow_off", off * scale)
	m.set_shader_parameter("shadow_blur", float(t["shadow_blur"]) * scale)
	var reach := (float(t["shadow_blur"]) * 0.5 + maxf(absf(off.x), absf(off.y))) * scale + 2.0
	fx.draw_rect(rect.grow(reach), Color.WHITE)
