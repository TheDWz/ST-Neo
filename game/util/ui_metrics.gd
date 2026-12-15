# SPDX-License-Identifier: GPL-3.0-or-later
class_name UiMetrics
extends RefCounted
## Sizes that depend on the screen: the modern UI's scale on a touch device (a standard button at least
## TOUCH_BUTTON_MM high, from the screen's DPI), millimetres to pixels (finger slop, the build bar's buttons) and
## the safe area (camera cutouts, rounded corners). Desktop screens keep today's scale, height / 720.

const BASE_HEIGHT := 720.0
const MM_PER_INCH := 25.4
const TOUCH_BUTTON_MM := 9.0
const SLOP_MM := 1.5
## A standard modern button's height at scale 1 (14 px text, 7 px padding each side).
const BUTTON_PX := 32.0
## What the HUD needs at scale 1 to fit in `usable` px: the top bar's width (measured with long numbers and without
## the extras a touch screen drops: 900 px and the margins) and its height with the first buttons of the build rail
## under it. The rail and the cards scroll and the windows scale down
## on their own, so they do not limit the scale; the top bar does.
const MIN_LOGICAL_WIDTH := 932.0
const MIN_LOGICAL_HEIGHT := 240.0
const _DEFAULT_DPI := 96.0

## Set by tools and tests: the screen's DPI, the touch device flag (-1 = ask the system) and the safe area.
static var dpi_override := 0.0
static var touch_override := -1
static var safe_override := Rect2()


static func is_touch() -> bool:
	if touch_override >= 0:
		return touch_override == 1
	return OS.has_feature("android") or DisplayServer.is_touchscreen_available()


static func dpi() -> float:
	if dpi_override > 0.0:
		return dpi_override
	var d := float(DisplayServer.screen_get_dpi())
	return d if d > 0.0 else _DEFAULT_DPI


static func mm_to_px(mm: float, screen_dpi: float = dpi()) -> float:
	return mm * screen_dpi / MM_PER_INCH


## The UI scale for a window `height` px high: height / 720, and on a touch device at least what makes a standard
## button TOUCH_BUTTON_MM high, capped so the top bar still fits in `usable` px (never below the plain scale).
static func scale_for(height: float, usable := Vector2(INF, INF), touch: bool = is_touch(),
		screen_dpi: float = dpi()) -> float:
	var plain := maxf(height / BASE_HEIGHT, 0.25)
	if not touch:
		return plain
	var wanted := mm_to_px(TOUCH_BUTTON_MM, screen_dpi) / BUTTON_PX
	return maxf(plain, minf(wanted, minf(usable.x / MIN_LOGICAL_WIDTH, usable.y / MIN_LOGICAL_HEIGHT)))


## The part of a window of `window_size` that is safe to draw UI in. `safe` is the display's safe area in
## window pixels (the window fills the screen on a phone); a rect that is empty or off the window gives the
## whole window. Only touch devices use the display's: a desktop's "safe area" excludes its taskbar.
static func safe_rect(window_size: Vector2, safe: Rect2 = _display_safe(), touch: bool = is_touch()) -> Rect2:
	var whole := Rect2(Vector2.ZERO, window_size)
	if not touch or not safe.has_area():
		return whole
	var clipped := whole.intersection(safe)
	return clipped if clipped.has_area() else whole


static func _display_safe() -> Rect2:
	return safe_override if safe_override.has_area() else Rect2(DisplayServer.get_display_safe_area())
