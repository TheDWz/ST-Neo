class_name BuildSprites
extends RefCounted
## Finds the original game's pre-rendered build-menu picture for a building
## (the INI's SpriteNameOfRender) among the imported `_builddialog.bin` images.

const DIALOG_DIR := "ui/ingameui/buildmenu/_builddialog.bin"


## Returns the sprite's texture, or null if the name is unknown or not imported.
## Names match case-insensitively, as in the original (the INIs say Woodshop_Large, the file WoodShop_Large).
static func texture_for(import_dir: String, sprite_name: String) -> Texture2D:
	var dir := import_dir.path_join(DIALOG_DIR)
	var widgets_path := dir.path_join("widgets.json")
	if sprite_name.is_empty() or not FileAccess.file_exists(widgets_path):
		return null
	var widgets: Variant = JSON.parse_string(FileAccess.get_file_as_string(widgets_path))
	if not widgets is Array:
		return null
	for w: Dictionary in widgets:
		var frames: Array = w["frames"]
		if String(w["name"]).nocasecmp_to(sprite_name) != 0 or frames.is_empty():
			continue
		var layers: Array = frames[0]["layers"]
		if layers.is_empty():
			return null
		var img := Image.load_from_file(dir.path_join("%d.png" % int(layers[0]["image"])))
		return ImageTexture.create_from_image(img) if img != null else null
	return null
