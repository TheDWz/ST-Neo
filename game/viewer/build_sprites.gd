class_name BuildSprites
extends RefCounted
## Finds the original game's pre-rendered build-menu picture for a building
## (the INI's SpriteNameOfRender) among the imported `_builddialog.bin` images.

const DIALOG_DIR := "ui/ingameui/buildmenu/_builddialog.bin"


## Returns the sprite's texture, or null if the name is unknown or not imported.
static func texture_for(import_dir: String, sprite_name: String) -> Texture2D:
	var dir := import_dir.path_join(DIALOG_DIR)
	var index_path := dir.path_join("index.json")
	if sprite_name.is_empty() or not FileAccess.file_exists(index_path):
		return null
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	if not rows is Array:
		return null
	# shortcut: matches image names directly; most INI names (Art_Large) differ from the
	# image names (L_ART). Replaced by the widget-record mapping in M2 phase A.
	for row: Dictionary in rows:
		if String(row["name"]).nocasecmp_to(sprite_name) == 0 and row.has("width"):
			var img := Image.load_from_file(dir.path_join("%d.png" % int(row["index"])))
			return ImageTexture.create_from_image(img) if img != null else null
	return null
