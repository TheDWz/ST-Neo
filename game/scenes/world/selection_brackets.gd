class_name SelectionBrackets
extends Node3D
## The original's corner brackets around the selected building and the placement ghost: its SelectionBox
## (one corner: three quads each drawing an L of GreenLine.tga) at the 8 corners of the building's box.
## Green, or red over a spot the building can't go. Arms keep their own length whatever the box size, and draw
## through the building, as in the original.

const GLB_REL := "objects/selectionbox/selectionbox.glb"
## The art's arms are 5 m; the original's are about 2 m on every building (oracle, December 2026: a Portable English
## and a Generic Gym ghost at one zoom had arms of the same length, about a seventh of the portable's 14 m lot).
const ARM_SCALE := 0.4

var _green: StandardMaterial3D = null
var _red: StandardMaterial3D = null
var _corners: Array[MeshInstance3D] = []


## Brackets from the import's SelectionBox, or null when the import has none (then nothing is drawn).
static func create(import_dir: String) -> SelectionBrackets:
	var path := import_dir.path_join(GLB_REL)
	var src := MeshBuilder.load_glb(path) if FileAccess.file_exists(path) else null
	if src == null:
		return null
	var found := src.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	var art := mesh.surface_get_material(0) as BaseMaterial3D if mesh != null else null
	src.free()
	if art == null or art.albedo_texture == null:
		return null
	var b := SelectionBrackets.new()
	b.name = "SelectionBrackets"
	b._green = _material(art.albedo_texture)
	var img := art.albedo_texture.get_image()
	img.decompress()
	var mipmapped := img.has_mipmaps()
	img.clear_mipmaps()  # recolour the full image, then rebuild the smaller ones: left green, far brackets stayed green
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.g, c.r, c.b, c.a))  # the green line, red
	if mipmapped:
		img.generate_mipmaps()
	b._red = _material(ImageTexture.create_from_image(img))
	for i in 8:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(mi)
		b._corners.append(mi)
	b.visible = false
	return b


static func _material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 1
	return m


## Brackets the meshes under `target` (in world space), red when `ok` is false. A null target hides them.
## The box stands on the target's ground: foundations below it don't count, as in the original.
func show_around(target: Node3D, ok := true) -> void:
	var box := _bounds(target) if target != null else AABB()
	if box.has_volume() and box.position.y < target.position.y:
		box.size.y -= target.position.y - box.position.y
		box.position.y = target.position.y
	visible = box.has_volume()
	if not visible:
		return
	var mat := _green if ok else _red
	# The art's corner sits at its origin with arms along +X, -Y and -Z: mirror it into each corner.
	for i in 8:
		var hi := Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		var corner := box.position + box.size * hi
		var flip := Vector3(-1.0 if hi.x > 0 else 1.0, 1.0 if hi.y > 0 else -1.0, 1.0 if hi.z > 0 else -1.0)
		_corners[i].transform = Transform3D(Basis.from_scale(flip * ARM_SCALE), corner)
		_corners[i].material_override = mat


## True while drawn in red (a spot the building can't go).
func is_red() -> bool:
	return visible and not _corners.is_empty() and _corners[0].material_override == _red


# The box around `target`'s meshes in our parent's space (the World). Walks the transforms itself: the view may
# be out of the tree (tests), where global transforms aren't available.
func _bounds(target: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in target.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != get_parent():
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var b := xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
