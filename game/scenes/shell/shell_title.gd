# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShellTitle
extends TextureRect
## "ST-Neo" on the original main menu, where the Run Updater button was (ST-Neo has no updater): the button that opens
## the ST-Neo settings page (shell.gd _ROUTES). Drawn at run time
## from the player's imported ComixHeavy font and styled like the menu's own buttons by shell_title.gdshader: nothing
## made from the game's files is shipped.

const FONT := "fonts/comixheavy.res"
const TEXT := "ST-Neo"
const _SCALE := 4  # the atlas glyphs are 38 px; enlarged once so the outline and slant stay smooth
const _PAD := 12  # atlas texels around the word, room for the outline, shadow and slant
const _SHADER := preload("res://scenes/shell/shell_title.gdshader")


## Puts the title on `button` (the main menu's Update widget), or hides the button when the import has no font.
static func dress(button: UiWidget, import_dir: String) -> void:
	var font_path := import_dir.path_join(FONT)
	var font := load(font_path) as FontFile if ResourceLoader.exists(font_path) else null
	var word := word_image(font, TEXT) if font != null else null
	if word == null:
		button.hide()
		return
	button.self_modulate = Color(1, 1, 1, 0)  # the button's own art goes; the title (a child) stays
	var title := ShellTitle.new()
	title.name = "Title"
	title.texture = ImageTexture.create_from_image(word)
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER
	title.material = mat
	var normal: Array = button.current_layers()
	title.size = (normal[0]["rect"] as Rect2).size if not normal.is_empty() else button.size
	button.add_child(title)
	# Brightens under the mouse, as the menu's other buttons swap to brighter art.
	button.mouse_entered.connect(func() -> void: title.modulate = Color(1.25, 1.25, 1.25))
	button.mouse_exited.connect(func() -> void: title.modulate = Color.WHITE)


## `text` set in `font`'s atlas glyphs, enlarged _SCALE times, transparent around it; null when nothing draws.
static func word_image(font: FontFile, text: String) -> Image:
	var sizes := font.get_size_cache_list(0)
	if sizes.is_empty():
		return null
	var cell: Vector2i = sizes[0]
	var atlas := font.get_texture_image(0, cell, 0)
	if atlas == null:
		return null
	if atlas.is_compressed():
		atlas.decompress()
	atlas.convert(Image.FORMAT_RGBA8)
	var width := 0.0
	for c in text:
		width += font.get_glyph_advance(0, cell.x, c.unicode_at(0)).x
	var height := cell.x
	var baseline := _PAD + font.get_cache_ascent(0, cell.x)
	var img := Image.create(ceili(width) + _PAD * 2 + height / 2, height + _PAD * 2, false, Image.FORMAT_RGBA8)
	var x := float(_PAD + height / 4)
	var drew := false
	for c in text:
		var glyph := c.unicode_at(0)
		var uv := font.get_glyph_uv_rect(0, cell, glyph)
		if uv.has_area():
			var offset := font.get_glyph_offset(0, cell, glyph)
			img.blend_rect(atlas, Rect2i(uv), Vector2i(roundi(x + offset.x), roundi(baseline + offset.y)))
			drew = true
		x += font.get_glyph_advance(0, cell.x, glyph).x
	if not drew:
		return null
	img.resize(img.get_width() * _SCALE, img.get_height() * _SCALE, Image.INTERPOLATE_LANCZOS)
	return img
