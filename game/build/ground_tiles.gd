class_name GroundTiles
extends Node3D
## Painted ground tiles (paths, grass, flowers) on the lot's 1 m grid: tile bookkeeping plus a
## MultiMeshInstance3D per texture. BuildSession charges for the painting; this only draws it.
##
## Path tiles join their 4-neighbours and pick a 64x64 piece per tile: solo, end (open at the
## image top), corner (open at the image top and right) or full. Mapping a tile quad with u along
## +x and v along +z puts the image top at -z and its right at +x; a quarter turn about the cell
## centre then faces the open sides at their neighbours.

const PATH := "path"
const GRASS := "grass"
const FLOWERS := "flowers"

const _PATH_DIR := "textures/pathtextures"
const _LAWN_DIR := "textures/lawntextures"
const _PATH_STYLES := 16
## Tiles sit just above the terrain so they don't z-fight with it.
const _LIFT := 0.03

var _import_dir := ""
var _grid: LotGrid
var _height := 0.0
var _tiles := {}  # Vector2i -> {"kind": String, "style": int}
var _textures := {}  # file path -> Texture2D, or null when the file is missing
var _materials := {}  # file path -> StandardMaterial3D, or null when the texture is missing
var _dirty := false


## Sets the import directory to read tile textures from, the grid to test cells against, and the
## ground height tiles lie on.
func setup(import_dir: String, grid: LotGrid, height: float) -> void:
	_import_dir = import_dir
	_grid = grid
	_height = height
	_rebuild()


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


## Rebuilds the rendering now if a tile change is still pending (a drag stroke batches its tiles).
func flush() -> void:
	if _dirty:
		_rebuild()


## Removes the tile on `cell`. Returns false if there was none.
func clear_tile(cell: Vector2i) -> bool:
	if not _tiles.has(cell):
		return false
	_tiles.erase(cell)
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
		# The corner is open at the image top (-z) and right (+x); turns move the pair
		# (n, e) -> (w, n) -> (s, w) -> (e, s).
		var rot := 0
		if n and w:
			rot = 1
		elif s and w:
			rot = 2
		elif s and e:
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
		remove_child(child)
		child.free()
	var batches := {}  # texture path -> {"transforms": Array[Transform3D], "cut": bool}
	for cell: Vector2i in _tiles:
		var info := _draw_info(cell, _tiles[cell] as Dictionary)
		var tex_path := String(info["texture"])
		if not batches.has(tex_path):
			batches[tex_path] = {"transforms": [] as Array[Transform3D], "cut": String(_tiles[cell]["kind"]) == PATH}
		(batches[tex_path]["transforms"] as Array[Transform3D]).append(
				_instance_transform(cell, int(info["rot"])))
	for tex_path: String in batches:
		var batch: Dictionary = batches[tex_path]
		_add_batch(tex_path, batch["transforms"] as Array[Transform3D], bool(batch["cut"]))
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


# shortcut: one flat height for every tile; the map's terrain height is not sampled.
func _instance_transform(cell: Vector2i, rot: int) -> Transform3D:
	var centre := _grid.corner_of(cell) + Vector2(0.5, 0.5)
	# A QuadMesh faces +z with its image top at +y: tip it onto the ground so the image top is at
	# -z and its right at +x, then turn it about the cell centre.
	var basis := Basis(Vector3.UP, rot * PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0)
	return Transform3D(basis, Vector3(centre.x, _height + _LIFT, centre.y))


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
