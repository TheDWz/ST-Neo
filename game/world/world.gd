class_name World
extends Node3D
## Loads a scenario's terrain meshes, sky dome, fog environment, and optional scene light.

## The terrain carries baked lighting in its vertex colours and lightmaps; keep the scene
## DirectionalLight3D off by default to avoid double-lighting it.
@export var use_scene_light := false:
	set(value):
		use_scene_light = value
		if _sun != null:
			_sun.visible = use_scene_light

const _SKY_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_col : source_color = vec4(1.0);
uniform bool has_tex = false;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Pin sky to the far plane (reverse-Z on Vulkan/Metal vs standard Z on OpenGL) so it
	// always sits behind opaque world geometry while remaining ahead of the cleared background.
	clip.z = (PROJECTION_MATRIX[2][2] > 0.0) ? (1e-6 * clip.w) : (0.99999 * clip.w);
	POSITION = clip;
}

void fragment() {
	vec4 col = albedo_col * COLOR;
	if (has_tex) {
		col *= texture(albedo_tex, UV);
	}
	ALBEDO = col.rgb;
}
"""

var _settings: Dictionary = {}
var _terrain_root: Node3D = null
var _sky_root: Node3D = null
var _environment_node: WorldEnvironment = null
var _sun: DirectionalLight3D = null


func _process(_delta: float) -> void:
	sync_sky()


## Loads terrain .glbs, sky .glb, fog environment, and directional light for unique_name.
## Returns false and leaves the previous scene cleared if loading fails.
func load_scenario(import_dir: String, unique_name: String) -> bool:
	clear_scenario()
	var settings := Scenario.load_settings(import_dir, unique_name)
	if settings.is_empty():
		return false
	_settings = settings

	_terrain_root = Node3D.new()
	_terrain_root.name = "Terrain"
	add_child(_terrain_root)

	var terrain_paths: PackedStringArray = settings["terrain_meshes"]
	for path in terrain_paths:
		var mesh_scene := _load_glb(path)
		if mesh_scene == null:
			clear_scenario()
			return false
		_terrain_root.add_child(mesh_scene)

	_sky_root = Node3D.new()
	_sky_root.name = "Sky"
	add_child(_sky_root)
	var sky_path := String(settings["sky_mesh"])
	if not sky_path.is_empty():
		var sky_scene := _load_glb(sky_path)
		if sky_scene == null:
			clear_scenario()
			return false
		_configure_sky_materials(sky_scene)
		_sky_root.add_child(sky_scene)

	_setup_environment(settings)
	_setup_light(settings)
	sync_sky()
	_apply_far_clip(float(settings["far_clip"]))
	add_attachments()
	return true


## Frees all loaded scenario nodes and resets current settings.
func clear_scenario() -> void:
	_settings = {}
	for node in [_terrain_root, _sky_root, _environment_node, _sun]:
		if node != null:
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_terrain_root = null
	_sky_root = null
	_environment_node = null
	_sun = null


## Returns the parsed settings dictionary for the currently loaded scenario, or {}.
func get_settings() -> Dictionary:
	return _settings


## Returns the combined world-space AABB of all loaded terrain meshes (excluding the sky).
## Serves as the camera pan bounds until a later ticket reads the map's camerabounds node.
func terrain_aabb() -> AABB:
	if _terrain_root == null:
		return AABB()
	var res := _collect_mesh_aabb(_terrain_root, Transform3D.IDENTITY)
	if bool(res["has_aabb"]):
		return res["aabb"] as AABB
	return AABB()


## Populates scenario attachments (xrefs, particles, ambient sounds).
## Filled in by a later ticket once the nodes sidecar format is implemented.
func add_attachments() -> void:
	pass


func _setup_environment(settings: Dictionary) -> void:
	var env := Environment.new()
	var fog_color: Color = settings["fog_color"]
	var light_mult: Color = settings["light_multiplier"]

	env.background_mode = Environment.BG_COLOR
	env.background_color = fog_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = light_mult
	env.ambient_light_energy = 1.0

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = fog_color
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	var zero_vis := maxf(float(settings["fog_zero_visibility_distance"]), 1.0)
	env.fog_density = 1.0 / zero_vis

	var start_elev := float(settings["fog_start_elevation"])
	var end_elev := float(settings["fog_end_elevation"])
	env.fog_height = start_elev
	var span := end_elev - start_elev
	env.fog_height_density = (1.0 / span) if span > 0.0 else 0.0

	_environment_node = WorldEnvironment.new()
	_environment_node.name = "WorldEnvironment"
	_environment_node.environment = env
	add_child(_environment_node)


func _setup_light(settings: Dictionary) -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "DirectionalLight3D"
	_sun.light_color = settings["light_multiplier"]
	_sun.light_energy = 0.85
	_sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	_sun.visible = use_scene_light
	add_child(_sun)


## Snaps the sky dome root to the active viewport camera's global position.
func sync_sky() -> void:
	if _sky_root == null or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam != null:
		_sky_root.global_position = cam.global_position


func _apply_far_clip(far_clip: float) -> void:
	if far_clip <= 0.0 or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	if cam is GameCamera:
		var gcam := cam as GameCamera
		cam.far = maxf(far_clip, gcam.distance + far_clip)
	else:
		cam.far = far_clip


static func _load_glb(path: String) -> Node3D:
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("World: missing glb %s" % path)
		return null
	if _is_empty_glb(path):
		var empty := Node3D.new()
		empty.name = path.get_file().get_basename()
		return empty
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("World: failed to load glb %s (err=%d)" % [path, err])
		return null
	var scene := doc.generate_scene(state)
	if scene == null:
		push_error("World: generate_scene returned null for %s" % path)
		return null
	if scene is Node3D:
		return scene as Node3D
	var wrapper := Node3D.new()
	wrapper.add_child(scene)
	return wrapper


## Returns true for valid mesh-less .glb placeholders (such as sounds.glb) exported with a
## zero-length buffer and no BIN chunk, which Godot's GLTFDocument logs an error on when loading.
static func _is_empty_glb(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var file_len := f.get_length()
	if file_len < 20:
		f.close()
		return false
	var magic := f.get_32()
	var _version := f.get_32()
	var _declared_len := f.get_32()
	var chunk_len := f.get_32()
	var chunk_type := f.get_32()
	if magic != 0x46546C67 or chunk_type != 0x4E4F534A or 20 + chunk_len > file_len:
		f.close()
		return false
	var json_text := f.get_buffer(chunk_len).get_string_from_utf8()
	var has_bin_chunk := (20 + chunk_len) < file_len
	f.close()
	if has_bin_chunk:
		return false
	var parsed: Variant = JSON.parse_string(json_text)
	if not parsed is Dictionary:
		return false
	var doc := parsed as Dictionary
	var meshes: Variant = doc.get("meshes")
	if meshes is Array and not (meshes as Array).is_empty():
		return false
	return true


static func _configure_sky_materials(node: Node, sky_shader: Shader = null) -> void:
	if sky_shader == null:
		sky_shader = Shader.new()
		sky_shader.code = _SKY_SHADER_CODE
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base_mat := mi.get_active_material(s)
				var mat := ShaderMaterial.new()
				mat.shader = sky_shader
				mat.render_priority = -128
				if base_mat is BaseMaterial3D:
					var bmat := base_mat as BaseMaterial3D
					mat.set_shader_parameter("albedo_col", bmat.albedo_color)
					if bmat.albedo_texture != null:
						mat.set_shader_parameter("albedo_tex", bmat.albedo_texture)
						mat.set_shader_parameter("has_tex", true)
				mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_configure_sky_materials(child, sky_shader)


static func _collect_mesh_aabb(node: Node, parent_xform: Transform3D) -> Dictionary:
	var has_aabb := false
	var total := AABB()
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				total = xform * mi.mesh.get_aabb()
				has_aabb = true
	for child in node.get_children():
		var child_res := _collect_mesh_aabb(child, xform)
		if bool(child_res["has_aabb"]):
			var box: AABB = child_res["aabb"]
			total = total.merge(box) if has_aabb else box
			has_aabb = true
	return {"has_aabb": has_aabb, "aabb": total}
