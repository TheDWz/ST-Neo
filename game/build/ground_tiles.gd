class_name GroundTiles
extends Node3D
## Painted ground tiles (paths, grass, flowers) on the lot's 1 m grid: tile bookkeeping plus a
## MultiMeshInstance3D per texture. BuildSession charges for the painting; this only draws it.
##
## Path tiles join their 4-neighbours and pick a 64x64 piece per tile: solo, end (open at the
## image top), corner (open at the image top and left) or full. Mapping a tile quad with u along
## +x and v along +z puts the image top at -z and its right at +x; a quarter turn about the cell
## centre then faces the open sides at their neighbours.

const PATH := "path"
const GRASS := "grass"
const FLOWERS := "flowers"

const _PATH_DIR := "textures/pathtextures"
const _LAWN_DIR := "textures/lawntextures"
const _TRASH_DIR := "textures/trash_textures"
const _TRASH_VARIANTS: PackedStringArray = ["", "b", "c"]
const _PATH_STYLES := 16
## Tiles sit just above the terrain so they don't z-fight with it.
const _LIFT := 0.03
## Trash decals sit just above painted path quads.
const _TRASH_LIFT := 0.008

var _import_dir := ""
var _grid: LotGrid
var _height := 0.0
var _tiles := {}  # Vector2i -> {"kind": String, "style": int}
var _aprons := {}  # Vector2i -> true: buildings' white aprons, drawn as walkway 0 (BuildSession.apron_cells)
var _path_conds := {}  # Vector2i -> float (0.0..1.0)
var _textures := {}  # file path -> Texture2D, or null when the file is missing
var _materials := {}  # file path -> StandardMaterial3D, or null when the texture is missing
var _trash_materials := {}  # file path -> StandardMaterial3D (alpha-blended)
var _dirty := false
var _preview: MultiMeshInstance3D = null  # the cells a line, area or smart stroke will paint (set_preview)


## Sets the import directory to read tile textures from, the grid to test cells against, and the
## ground height tiles lie on.
func setup(import_dir: String, grid: LotGrid, height: float) -> void:
	_import_dir = import_dir
	_grid = grid
	_height = height
	_rebuild()


## Draws `cells` (Vector2i -> true) as the first walkway style: the aprons under buildings. They are not tiles:
## nothing paints, erases or saves them, and they go when their building does.
func set_aprons(cells: Dictionary) -> void:
	_aprons = cells
	_mark_dirty()


## Paints `cell` as `kind`. Returns false for an off-grid or non-free cell (blocked, or under a
## building) and for an unknown kind or path style.
func set_tile(cell: Vector2i, kind: String, style: int = 0) -> bool:
	if _grid == null or _grid.state(cell) != LotGrid.FREE:
		return false
	if kind != PATH and kind != GRASS and kind != FLOWERS:
		return false
	if kind == PATH and (style < 0 or style >= _PATH_STYLES):
		return false
	_tiles[cell] = {"kind": kind, "style": style if kind == PATH else 0}
	_mark_dirty()
	return true


func to_dict() -> Dictionary:
	var tiles := []
	for cell: Vector2i in _tiles:
		tiles.append([cell.x, cell.y, _tiles[cell]["kind"], _tiles[cell]["style"]])
	var conds := []
	for cell: Vector2i in _path_conds:
		conds.append([cell.x, cell.y, _path_conds[cell]])
	return {"tiles": tiles, "conds": conds}


func from_dict(d: Dictionary) -> void:
	_tiles.clear()
	_path_conds.clear()
	for t: Array in d["tiles"]:
		_tiles[Vector2i(int(t[0]), int(t[1]))] = {"kind": String(t[2]), "style": int(t[3])}
	for c: Array in d["conds"]:
		_path_conds[Vector2i(int(c[0]), int(c[1]))] = float(c[2])
	_mark_dirty()


## Rebuilds the rendering now if a tile change is still pending (a drag stroke batches its tiles).
func flush() -> void:
	if _dirty:
		_rebuild()


## Removes the tile on `cell`. Returns false if there was none.
func clear_tile(cell: Vector2i) -> bool:
	if not _tiles.has(cell):
		return false
	_tiles.erase(cell)
	_path_conds.erase(cell)
	_mark_dirty()
	return true


## The tile on `cell`: {"kind": String, "style": int}, or {} when it has none.
func tile_at(cell: Vector2i) -> Dictionary:
	return (_tiles[cell] as Dictionary).duplicate() if _tiles.has(cell) else {}


## Number of painted tiles.
func count() -> int:
	return _tiles.size()


## All currently painted path cells (kind == PATH).
func path_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _tiles:
		if String((_tiles[cell] as Dictionary)["kind"]) == PATH:
			out.append(cell)
	return out


## Updates path tile conditions (Vector2i -> 0.0..1.0) and schedules a rebuild only when a tile's
## visible trash decal level changes.
func set_path_conditions(conds: Dictionary) -> void:
	var changed := false
	for cell: Vector2i in _tiles:
		if String((_tiles[cell] as Dictionary)["kind"]) != PATH:
			continue
		var old_c := float(_path_conds.get(cell, 1.0))
		var new_c := clampf(float(conds.get(cell, 1.0)), 0.0, 1.0)
		if GroundsKeeping.trash_level_for(old_c) != GroundsKeeping.trash_level_for(new_c):
			changed = true
		_path_conds[cell] = new_c
	for cell: Vector2i in _path_conds.keys():
		if not _tiles.has(cell):
			_path_conds.erase(cell)
			changed = true
	if changed:
		_mark_dirty()


## Number of painted path tiles currently showing a trash/dirt decal overlay.
func trash_decal_count() -> int:
	var n := 0
	for cell: Vector2i in _tiles:
		if String((_tiles[cell] as Dictionary)["kind"]) == PATH \
				and GroundsKeeping.trash_level_for(float(_path_conds.get(cell, 1.0))) >= 3:
			n += 1
	return n


## The piece and quarter-turn for a path tile with the given neighbours (n = -z, e = +x,
## s = +z, w = -x). Returns {"piece": "solo"/"end"/"corner"/"full", "rot": 0..3}.
static func path_piece(n: bool, e: bool, s: bool, w: bool) -> Dictionary:
	var neighbours := int(n) + int(e) + int(s) + int(w)
	if neighbours == 0:
		return {"piece": "solo", "rot": 0}
	if neighbours == 1:
		# The end piece is open at the image top (-z); each quarter turn moves that opening
		# n -> w -> s -> e.
		return {"piece": "end", "rot": 0 if n else (3 if e else (2 if s else 1))}
	if neighbours == 2 and not ((n and s) or (e and w)):
		# The corner is open at the image top (-z) and left (-x): its rounded corner is the bottom right. Turns move
		# the pair as they move the end's opening: (n, w) -> (w, s) -> (s, e) -> (e, n).
		var rot := 0
		if s and w:
			rot = 1
		elif s and e:
			rot = 2
		elif n and e:
			rot = 3
		return {"piece": "corner", "rot": rot}
	return {"piece": "full", "rot": 0}


## Schedules one rebuild for the end of the frame, however many tiles change before then.
func _mark_dirty() -> void:
	if _dirty:
		return
	_dirty = true
	flush.call_deferred()


## Rebuilds all rendering: groups tiles by texture and makes one MultiMeshInstance3D per texture,
## each instance carrying its own turn.
# shortcut: every rebuild redraws everything; fine for a lot's tile count, batch if it grows.
func _rebuild() -> void:
	_dirty = false
	for child in get_children():
		if child == _preview:
			continue
		remove_child(child)
		child.free()
	var batches := {}  # texture path -> {"transforms": Array[Transform3D], "cut": bool}
	var trash_batches := {}  # texture path -> Array[Transform3D]
	var drawn := _tiles.duplicate()
	for cell: Vector2i in _aprons:
		if not drawn.has(cell):
			drawn[cell] = {"kind": PATH, "style": 0}
	for cell: Vector2i in drawn:
		var tile := drawn[cell] as Dictionary
		var info := _draw_info(cell, tile)
		var tex_path := String(info["texture"])
		if not batches.has(tex_path):
			batches[tex_path] = {"transforms": [] as Array[Transform3D], "cut": String(tile["kind"]) == PATH}
		(batches[tex_path]["transforms"] as Array[Transform3D]).append(
				_instance_transform(cell, int(info["rot"])))
		if String(tile["kind"]) == PATH:
			var level := GroundsKeeping.trash_level_for(float(_path_conds.get(cell, 1.0)))
			if level >= 3:
				var trash_path := _trash_texture_path(cell, level)
				if not trash_batches.has(trash_path):
					trash_batches[trash_path] = [] as Array[Transform3D]
				var trot := posmod(cell.x * 13 + cell.y * 7, 4)
				(trash_batches[trash_path] as Array[Transform3D]).append(
						_instance_transform(cell, trot, _TRASH_LIFT))
	for tex_path: String in batches:
		var batch: Dictionary = batches[tex_path]
		_add_batch(tex_path, batch["transforms"] as Array[Transform3D], bool(batch["cut"]))
	for trash_path: String in trash_batches:
		_add_trash_batch(trash_path, trash_batches[trash_path] as Array[Transform3D])
	var parent := get_parent()
	if parent is World:
		(parent as World).add_shadow_pass(self)


func _add_batch(tex_path: String, transforms: Array[Transform3D], cut: bool) -> void:
	var material := _material_for(tex_path, cut)
	if material == null or transforms.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)


func _add_trash_batch(tex_path: String, transforms: Array[Transform3D]) -> void:
	var material := _trash_material_for(tex_path)
	if material == null or transforms.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.multimesh = mm
	add_child(mmi)


## Highlights the cells a line, area or smart stroke will paint: `cells` maps Vector2i -> true (paints there) or
## false (refused: built on, off the lot). An empty dictionary hides the preview.
func set_preview(cells: Dictionary) -> void:
	if _preview == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		var quad := QuadMesh.new()
		quad.size = Vector2(0.9, 0.9)
		quad.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		_preview = MultiMeshInstance3D.new()
		_preview.name = "PaintPreview"
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview.multimesh = mm
		add_child(_preview)
	var mm := _preview.multimesh
	mm.instance_count = cells.size()
	var i := 0
	for cell: Vector2i in cells:
		mm.set_instance_transform(i, _instance_transform(cell, 0, _TRASH_LIFT * 2.0))
		mm.set_instance_color(i, Color(1, 1, 1, 0.5) if cells[cell] else Color(1, 0.2, 0.15, 0.55))
		i += 1
	_preview.visible = not cells.is_empty()


## How many cells the preview shows (0 when hidden).
func preview_count() -> int:
	return _preview.multimesh.instance_count if _preview != null and _preview.visible else 0


# shortcut: one flat height for every tile; the map's terrain height is not sampled.
func _instance_transform(cell: Vector2i, rot: int, extra_lift: float = 0.0) -> Transform3D:
	var centre := _grid.corner_of(cell) + Vector2(0.5, 0.5)
	# A QuadMesh faces +z with its image top at +y: tip it onto the ground so the image top is at
	# -z and its right at +x, then turn it about the cell centre.
	var basis := Basis(Vector3.UP, rot * PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0)
	return Transform3D(basis, Vector3(centre.x, _height + _LIFT + extra_lift, centre.y))


func _trash_texture_path(cell: Vector2i, level: int) -> String:
	var variant := _TRASH_VARIANTS[posmod(cell.x * 31 + cell.y * 17, _TRASH_VARIANTS.size())]
	return _import_dir.path_join(_TRASH_DIR).path_join("trash_0%d%s.png" % [level, variant])


func _trash_material_for(tex_path: String) -> StandardMaterial3D:
	if not _trash_materials.has(tex_path):
		var texture := _texture_for(tex_path)
		if texture == null:
			_trash_materials[tex_path] = null
		else:
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_texture = texture
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			_trash_materials[tex_path] = material
	return _trash_materials[tex_path] as StandardMaterial3D


## Texture file and quarter-turn for one tile, with path pieces chosen from its neighbours.
func _draw_info(cell: Vector2i, tile: Dictionary) -> Dictionary:
	if tile["kind"] == PATH:
		var piece := path_piece(
				_path_at(cell + Vector2i(0, -1)),
				_path_at(cell + Vector2i(1, 0)),
				_path_at(cell + Vector2i(0, 1)),
				_path_at(cell + Vector2i(-1, 0)))
		var suffix := ""
		match String(piece["piece"]):
			"end":
				suffix = "_end"
			"corner":
				suffix = "_corner"
			"solo":
				suffix = "_solo"
		return {
			"texture": _import_dir.path_join(_PATH_DIR).path_join(
					"walkway_%02d%s.png" % [int(tile["style"]), suffix]),
			"rot": int(piece["rot"]),
		}
	var name := "grass1.png" if tile["kind"] == GRASS else "flowers01.png"
	return {"texture": _import_dir.path_join(_LAWN_DIR).path_join(name), "rot": 0}


func _path_at(cell: Vector2i) -> bool:
	if _aprons.has(cell):
		return true
	var tile: Dictionary = _tiles.get(cell, {}) as Dictionary
	return not tile.is_empty() and String(tile["kind"]) == PATH


func _material_for(tex_path: String, cut: bool) -> StandardMaterial3D:
	if not _materials.has(tex_path):
		_materials[tex_path] = _build_material(tex_path, cut)
	return _materials[tex_path] as StandardMaterial3D


func _build_material(tex_path: String, cut: bool) -> StandardMaterial3D:
	var texture := _texture_for(tex_path)
	if texture == null:
		return null
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if cut:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
	return material


func _texture_for(tex_path: String) -> Texture2D:
	if _textures.has(tex_path):
		return _textures[tex_path] as Texture2D
	var texture: Texture2D = null
	if not _import_dir.is_empty() and FileAccess.file_exists(tex_path):
		var image := Image.load_from_file(tex_path)
		if image != null:
			image.generate_mipmaps()
			texture = ImageTexture.create_from_image(image)
	_textures[tex_path] = texture
	return texture
