# SPDX-License-Identifier: GPL-3.0-or-later
class_name PadReticle
extends Control
## A thin crosshair at the view's centre while a pad places, hires or paints there (both UIs). Made by WorldView.

const _ARM := 22.0
const _GAP := 6.0


func _init() -> void:
	name = "PadReticle"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var k := maxf(size.y / 1080.0, 0.75)
	var c := (size * 0.5).round()
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var from := c + dir * _GAP * k
		var to := c + dir * (_GAP + _ARM) * k
		draw_line(from, to, Color(0, 0, 0, 0.65), 6.0 * k)  # a dark edge so it shows on any ground
		draw_line(from, to, Color(1, 1, 1, 0.95), 3.0 * k)
