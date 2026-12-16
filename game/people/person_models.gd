# SPDX-License-Identifier: GPL-3.0-or-later
class_name PersonModels
extends RefCounted
## Each person type's character model, loaded once from its .glb and copied for every person shown. Crowd keeps one
## for the lot; an interior opened without a Crowd (tests) keeps its own. Its owner calls clear() to free them.

var _import_dir := ""
var _world: World = null  # given each model's shadow pass when it loads; null in an interior's own cache
var _by_glb: Dictionary = {}  # glb path -> Node3D template (not in the tree), or null when the file is missing


func _init(import_dir := "", world: World = null) -> void:
	_import_dir = import_dir
	_world = world


## A new copy of `type`'s model, or null when it has none or the import lacks it.
func copy_for(type: PersonType) -> Node3D:
	if type == null or _import_dir.is_empty():
		return null
	var glb := PeopleCatalog.glb_path(_import_dir, type)
	if glb.is_empty():
		return null
	if not _by_glb.has(glb):
		var loaded: Node3D = MeshBuilder.load_glb(glb) if FileAccess.file_exists(glb) else null
		if loaded != null and _world != null:
			_world.add_shadow_pass(loaded)
		_by_glb[glb] = loaded
	var tmpl := _by_glb[glb] as Node3D
	return tmpl.duplicate() as Node3D if tmpl != null else null


## Frees the loaded models.
func clear() -> void:
	for tmpl: Variant in _by_glb.values():
		if tmpl is Node and is_instance_valid(tmpl):
			(tmpl as Node).free()
	_by_glb.clear()
