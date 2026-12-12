class_name CpuMesh
extends Mesh
## A mesh that stays in memory as vertex arrays. Unlike ArrayMesh it never goes to the GPU, and
## GLTFDocument reads its arrays back from here instead of from the renderer. For import only:
## it cannot be drawn.

var _arrays: Array[Array] = []
var _materials: Array[Material] = []
var _flags: PackedInt32Array = []


func add_surface(arrays: Array, material: Material, flags: int) -> void:
	# Degenerate faces give zero-length normals; the renderer's round trip used to store (0, 0, -1) for them.
	var normals = arrays[Mesh.ARRAY_NORMAL]
	if normals is PackedVector3Array:
		for i in normals.size():
			if normals[i].length_squared() < 1e-12:
				normals[i] = Vector3(0, 0, -1)
		arrays[Mesh.ARRAY_NORMAL] = normals
	_arrays.append(arrays)
	_materials.append(material)
	_flags.append(flags)


func _get_surface_count() -> int:
	return _arrays.size()


func _surface_get_array_len(index: int) -> int:
	return (_arrays[index][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()


func _surface_get_array_index_len(index: int) -> int:
	return (_arrays[index][Mesh.ARRAY_INDEX] as PackedInt32Array).size()


func _surface_get_arrays(index: int) -> Array:
	return _arrays[index]


func _surface_get_blend_shape_arrays(_index: int) -> Array[Array]:
	return []


func _surface_get_lods(_index: int) -> Dictionary:
	return {}


func _surface_get_format(index: int) -> int:
	return _flags[index]


func _surface_get_primitive_type(_index: int) -> int:
	return Mesh.PRIMITIVE_TRIANGLES


func _surface_set_material(index: int, material: Material) -> void:
	_materials[index] = material


func _surface_get_material(index: int) -> Material:
	return _materials[index]


func _get_blend_shape_count() -> int:
	return 0


func _get_blend_shape_name(_index: int) -> StringName:
	return &""


func _set_blend_shape_name(_index: int, _name: StringName) -> void:
	pass


func _get_aabb() -> AABB:
	return AABB()  # shortcut: nothing culls or draws this mesh; give it a real box if it ever is
