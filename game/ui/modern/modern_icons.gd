# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernIcons
extends RefCounted
## ST-Neo's own stroke icons for the modern UI: 24 px grid, 2 px stroke, round caps and joins. Drawn white so a
## Button's icon colours tint them; rasterised from SVG at the size asked for, so they stay sharp at any scale.

const _HEAD := ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
		+ 'stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">')

# name -> the shapes inside the 24x24 box
const SHAPES := {
	"pause": '<path d="M8 5v14M16 5v14"/>',
	"play": '<path d="M7 5l12 7-12 7z"/>',
	"fast": '<path d="M3 6l8 6-8 6zM12 6l8 6-8 6z"/>',
	"faster": '<path d="M2 7l6 5-6 5zM9 7l6 5-6 5zM16 7l6 5-6 5z"/>',
	"newspaper": '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 8h6M7 12h10M7 16h10"/>',
	"finances": ('<circle cx="12" cy="12" r="9"/><path d="M12 6.5v11M15 9.2c-.6-1-1.7-1.5-3-1.5-1.7 0-3 .8-3 2.1s1.3 '
			+ '1.8 3 2.1 3 .8 3 2.1-1.3 2.1-3 2.1c-1.3 0-2.4-.5-3-1.5"/>'),
	"objectives": '<path d="M5 21V4M5 4h12l-2.5 4 2.5 4H5"/>',
	"options": '<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="2.5"/><circle cx="8" cy="17" r="2.5"/>',
	"academic": '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11.5V16c0 1.6 2.7 3 6 3s6-1.4 6-3v-4.5M22 9v6"/>',
	"admin": '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M3 13h18"/>',
	"athletic": '<path d="M8 4h8v6a4 4 0 0 1-8 0zM8 6H4v1a3 3 0 0 0 4 3M16 6h4v1a3 3 0 0 1-4 3M12 14v4M8 20h8"/>',
	"fun": '<circle cx="12" cy="12" r="9"/><path d="M8.5 14c.8 1.5 2 2.3 3.5 2.3s2.7-.8 3.5-2.3M9 9.5v.5M15 9.5v.5"/>',
	"food": '<path d="M7 3v7M4 3v4a3 3 0 0 0 6 0V3M7 10v11M17 21V3c-2 1-3.5 3.5-3.5 7 0 2 1 3 3.5 3"/>',
	"restrooms": '<path d="M12 3c3.5 4 6 7 6 10.5a6 6 0 0 1-12 0C6 10 8.5 7 12 3z"/>',
	"grounds": '<path d="M12 21v-6M12 3c-3.5 2-6 4.5-6 7.5 0 2.5 2.5 4.5 6 4.5s6-2 6-4.5C18 7.5 15.5 5 12 3z"/>',
	"paths": '<path d="M8 21l2-18M16 21l-2-18M12 5v2M12 10v3M12 16v3"/>',
	"lawns": '<path d="M3 21h18M7 21c0-4-.5-7-3-9.5M12 21V6M17 21c0-4 .5-7 3-9.5"/>',
	"pin": '<path d="M12 21s7-6 7-11a7 7 0 0 0-14 0c0 5 7 11 7 11z"/><circle cx="12" cy="10" r="2.5"/>',
	"staff": ('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.5 3-6 6.5-6s6.5 2.5 6.5 6M16 4.7a3.5 3.5 0 0 1 '
			+ '0 6.6M18.5 14.5c1.8.8 3 2.7 3 5.5"/>'),
	"info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>',
	"close": '<path d="M6 6l12 12M18 6L6 18"/>',
	"up": '<path d="M6 15l6-6 6 6"/>',
	"down": '<path d="M6 9l6 6 6-6"/>',
	"gear": ('<circle cx="12" cy="12" r="3"/><circle cx="12" cy="12" r="6.5"/><path d="M12 2.5v3M12 18.5v3M2.5 '
			+ '12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/>'),
	"star": '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
	"school": '<path d="M2 21h20M4 21v-9h16v9M9 12V8l3-3 3 3v4M10 21v-4h4v4"/><circle cx="12" cy="9" r="1"/>',
	"build": '<path d="M4 20h16M6 20V9l6-5 6 5v11M10 20v-5h4v5"/>',
}

static var _cache: Dictionary = {}


## The SVG text of icon `icon_name`.
static func svg(icon_name: String) -> String:
	return _HEAD + String(SHAPES[icon_name]) + "</svg>"


## The icon as a `px` x `px` texture (white strokes on clear), cached per size.
static func texture(icon_name: String, px: int) -> Texture2D:
	var key := "%s@%d" % [icon_name, px]
	if not _cache.has(key):
		var img := Image.new()
		var err := img.load_svg_from_string(svg(icon_name), float(px) / 24.0)
		assert(err == OK, "icon %s does not render" % icon_name)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]
