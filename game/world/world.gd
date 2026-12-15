class_name World
extends Node3D
## Loads a scenario's terrain meshes, sky dome, fog environment, and sun shadows.

const _SHADOW_PASS := preload("res://world/shadow_pass.gdshader")

## Sun elevation in degrees: node 107 gives the compass direction (its matrix's row 1), but no
## elevation that matches the original, so this was fitted to an oracle frame of Farmland.
# shortcut: one elevation fitted on Farmland only; refit per map if Beach/City shadows look off.
const SUN_ELEVATION_DEG := 45.0
## Shadow darkness when the map has no sun node: node 107's 0.528 in gamma space.
const DEFAULT_SHADOW_LEVEL := 0.2455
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

## The Mobile renderer (Android's) writes colour at half scale, so multiply layers need twice the colour there.
static var _mobile := RenderingServer.get_current_rendering_method() == "mobile"

## The original's "Shadow Maps" setting (its default). The world's lighting is baked into vertex
## colours and lightmaps, so the sun only drives a shadow-only pass (shadow_pass.gdshader).
@export var shadows := true:
	set(value):
		shadows = value
		if _sun != null:
			_sun.shadow_enabled = shadows
var _settings: Dictionary = {}
var _import_dir := ""
var _terrain_root: Node3D = null
var _attachments_root: Node3D = null
var _sky_root: Node3D = null
var _environment_node: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _has_camera_bounds := false
var _start_point = null  # Vector3 of the map's "spawn" point (the school gate), or null
var _ground_height = null  # float once ground_height() has measured it
var _sun_dir = null  # Vector3 the map's sunlight travels along in Godot space, or null
var _shadow_level := DEFAULT_SHADOW_LEVEL
var _camera_bounds := AABB()


func _process(_delta: float) -> void:
	sync_sky()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if _sun != null and cam is GameCamera:
		_sun.directional_shadow_max_distance = (cam as GameCamera).shadow_max_distance()


## Loads terrain .glbs, sky .glb, fog environment, and directional light for unique_name.
## Returns false and leaves the previous scene cleared if loading fails.
func load_scenario(import_dir: String, unique_name: String) -> bool:
	clear_scenario()
	var settings := Scenario.load_settings(import_dir, unique_name)
	if settings.is_empty():
		return false
	_settings = settings
	_import_dir = _resolve_path(import_dir)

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
	_import_dir = ""
	_has_camera_bounds = false
	_camera_bounds = AABB()
	_start_point = null
	_ground_height = null
	_sun_dir = null
	for node in [_terrain_root, _attachments_root, _sky_root, _environment_node, _sun]:
		if node != null:
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_terrain_root = null
	_attachments_root = null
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


## Returns the scenario's camera pan bounds in Godot space from its "camerabounds" area node,
## falling back to terrain_aabb() if the map has none.
func camera_bounds() -> AABB:
	if _has_camera_bounds:
		return _camera_bounds
	return terrain_aabb()


## Where the camera starts: the map's "spawn" point, where students arrive at the school gate.
## Falls back to the centre of camera_bounds().
func start_point() -> Vector3:
	if _start_point != null:
		return _start_point
	return camera_bounds().get_center()


## The height of the school lot's ground: the most common terrain vertex height over the lot's free cells (0.0 on
## all three maps). Buildings, people and painted ground stand on it. The start point is on the raised road (Beach
## 0.6 m, City 0.3 m above the lot), so standing things on its height made them float. Falls back to it.
func ground_height() -> float:
	if _ground_height == null:
		_ground_height = _lot_ground_height()
	return _ground_height


func _lot_ground_height() -> float:
	if _terrain_root == null:
		return start_point().y
	var grid := LotGrid.for_world(self)
	var counts := {}  # height in 5 cm steps -> vertices
	var stack: Array = [[_terrain_root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh := (node as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				for v: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var g := xf * v
					if grid.state(grid.cell_at(Vector2(g.x, g.z))) == LotGrid.FREE:
						var key := roundi(g.y * 20.0)
						counts[key] = int(counts.get(key, 0)) + 1
		for child in node.get_children():
			stack.append([child, xf])
	if counts.is_empty():
		return start_point().y
	var best: int = counts.keys()[0]
	for key: int in counts:
		if int(counts[key]) > int(counts[best]):
			best = key
	return best / 20.0


## Direction the map's sunlight travels in Godot space (it only casts shadows), or a generic
## downward default if the map has no sun node.
func sun_direction() -> Vector3:
	if _sun_dir != null:
		return _sun_dir
	return Vector3(0.5, -0.707, -0.5).normalized()


## How much a shadow darkens what is under it, in linear light (1 = no darkening).
func shadow_level() -> float:
	return _shadow_level


## Populates scenario attachments (xrefs, particles, ambient sounds) and reads camera bounds
## from each terrain .glb's .nodes.json sidecar.
func add_attachments() -> void:
	if _attachments_root != null:
		if _attachments_root.get_parent() != null:
			_attachments_root.get_parent().remove_child(_attachments_root)
		_attachments_root.free()
		_attachments_root = null
	_has_camera_bounds = false
	_camera_bounds = AABB()
	_start_point = null
	_ground_height = null
	_sun_dir = null
	_shadow_level = DEFAULT_SHADOW_LEVEL
	if _settings.is_empty():
		return

	_attachments_root = Node3D.new()
	_attachments_root.name = "Attachments"
	add_child(_attachments_root)

	var glb_cache: Dictionary = {}
	var tex_cache: Dictionary = {}
	var terrain_paths: PackedStringArray = _settings["terrain_meshes"]
	for glb_path in terrain_paths:
		var nodes_path := glb_path.get_basename() + ".nodes.json"
		if not FileAccess.file_exists(nodes_path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_path))
		if not parsed is Array:
			push_warning("World: invalid nodes sidecar %s" % nodes_path)
			continue
		var folder := glb_path.get_base_dir()
		for entry_var: Variant in parsed as Array:
			if not entry_var is Dictionary:
				continue
			var entry: Dictionary = entry_var
			var world_mat := _parse_matrix(entry.get("world", []))
			if world_mat.size() != 12:
				continue
			match String(entry.get("kind", "")):
				"xref":
					_add_xref(entry, folder, world_mat, glb_cache)
				"particles":
					_add_particles(entry, world_mat, tex_cache)
				"sound":
					_add_sound(entry, world_mat)
				"sun":
					_set_sun(entry, world_mat)
				"area":
					if String(entry.get("name", "")).to_lower() == "camerabounds":
						_set_camera_bounds(entry, world_mat)
				"point":
					if String(entry.get("text", "")).to_lower() == "spawn":
						_start_point = MeshBuilder.local_to_transform(world_mat).origin

	for key in glb_cache:
		var tmpl: Variant = glb_cache[key]
		if tmpl is Node:
			(tmpl as Node).free()
	glb_cache.clear()
	if _sun_dir == null and _sun != null:
		_sun.basis = Basis.looking_at(sun_direction(), Vector3.UP)
	if _terrain_root != null:
		add_shadow_pass(_terrain_root)
	add_shadow_pass(_attachments_root)


func _add_xref(entry: Dictionary, folder: String, world_mat: PackedFloat32Array, glb_cache: Dictionary) -> void:
	var raw_file := String(entry.get("file", "")).replace("\\", "/").get_file().to_lower()
	if raw_file.is_empty():
		return
	var glb_name := raw_file
	if glb_name.ends_with(".mesh"):
		glb_name = glb_name.left(glb_name.length() - 5) + ".glb"
	elif not glb_name.ends_with(".glb"):
		glb_name = glb_name + ".glb"
	var xref_path := folder.path_join(glb_name)

	var template: Node3D = null
	if glb_cache.has(xref_path):
		template = glb_cache[xref_path] as Node3D
	else:
		if not FileAccess.file_exists(xref_path):
			push_warning("World: missing xref glb %s" % xref_path)
			return
		if _is_empty_glb(xref_path):
			template = Node3D.new()
			template.name = glb_name.get_basename()
		else:
			template = MeshBuilder.load_glb(xref_path)
		if template == null:
			push_warning("World: failed to load xref glb %s" % xref_path)
			return
		glb_cache[xref_path] = template

	var inst := template.duplicate() as Node3D
	if inst == null:
		return
	var xref_name := String(entry.get("name", ""))
	inst.name = xref_name if not xref_name.is_empty() else glb_name.get_basename()
	inst.transform = MeshBuilder.local_to_transform(world_mat)
	_attachments_root.add_child(inst)
	pose_attachment(inst)


## Poses an animated terrain attachment after loading. Decorative trees store their full-grown
## clean canopy at the end of the "Clean" clip (frame 0 is a sapling with hidden leaves); terrain
## props such as City cars and Beach waves loop their "Idle" clip.
static func pose_attachment(node: Node) -> bool:
	var ap := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return false
	var list := ap.get_animation_list()
	if list.is_empty():
		return false
	var clean_name := ""
	var idle_name := ""
	for cname in list:
		var lower := String(cname).to_lower()
		if lower == "clean" and clean_name.is_empty():
			clean_name = String(cname)
		elif lower == "idle" and idle_name.is_empty():
			idle_name = String(cname)
	if not clean_name.is_empty():
		var anim := ap.get_animation(clean_name)
		ap.play(clean_name)
		ap.seek(anim.length if anim != null else 0.0, true)
		ap.pause()
		return true
	if not idle_name.is_empty():
		ap.play(idle_name)
		ap.seek(0.0, true)
		return true
	ap.play(list[0])
	ap.seek(0.0, true)
	ap.pause()
	return true


func _add_particles(entry: Dictionary, world_mat: PackedFloat32Array, tex_cache: Dictionary) -> void:
	var game_path := String(entry.get("psys", ""))
	var psys_path := Scenario.map_game_path(_import_dir, game_path, ".json")
	if psys_path.is_empty() or not FileAccess.file_exists(psys_path):
		push_warning("World: missing particle system %s" % psys_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(psys_path))
	if not parsed is Array:
		push_warning("World: invalid particle JSON %s" % psys_path)
		return
	var psys_settings := Psys.parse(parsed as Array)
	var tex_path := Psys.texture_path(_import_dir, String(psys_settings["source_art"]))
	var texture: Texture2D = null
	if not tex_path.is_empty() and FileAccess.file_exists(tex_path):
		if tex_cache.has(tex_path):
			texture = tex_cache[tex_path] as Texture2D
		else:
			var img := Image.load_from_file(tex_path)
			if img != null:
				texture = ImageTexture.create_from_image(img)
				tex_cache[tex_path] = texture
	var emitter := PsysEmitter.new()
	emitter.name = psys_path.get_file().get_basename()
	emitter.setup(psys_settings, texture)
	emitter.transform = MeshBuilder.local_to_transform(world_mat)
	_attachments_root.add_child(emitter)


func _add_sound(entry: Dictionary, world_mat: PackedFloat32Array) -> void:
	var raw_entries: Variant = entry.get("entries", [])
	if not raw_entries is Array or (raw_entries as Array).is_empty():
		return
	var wavs: Array[Dictionary] = []
	var has_delay := false
	var min_delay := 0.0
	var max_delay := 0.0
	for item_var: Variant in raw_entries as Array:
		if not item_var is Dictionary:
			continue
		var item: Dictionary = item_var
		var delay := float(item.get("delay", 0.0))
		if not has_delay:
			min_delay = delay
			max_delay = delay
			has_delay = true
		else:
			min_delay = minf(min_delay, delay)
			max_delay = maxf(max_delay, delay)
		wavs.append({
			"path": String(item.get("wav", "")),
			"weight": float(item.get("weight", 1.0)),
			"volume": 1.0,
		})
	var xform := MeshBuilder.local_to_transform(world_mat)
	var desc := {
		"position": xform.origin,
		"mode": String(entry.get("mode", "loop")),
		"radius": float(entry.get("max_distance", 0.0)),
		"min_delay": min_delay,
		"max_delay": max_delay,
		"wavs": wavs,
	}
	var ambient := AmbientSound.new()
	ambient.name = "AmbientSound"
	if ambient.setup(desc, _import_dir):
		_attachments_root.add_child(ambient)
	else:
		ambient.free()


func _set_camera_bounds(entry: Dictionary, world_mat: PackedFloat32Array) -> void:
	var bmin_var: Variant = entry.get("min", [])
	var bmax_var: Variant = entry.get("max", [])
	if not (bmin_var is Array and bmax_var is Array):
		return
	var bmin := bmin_var as Array
	var bmax := bmax_var as Array
	if bmin.size() != 3 or bmax.size() != 3:
		return
	var fmin := Vector3(
		float(bmin[0]) + world_mat[9],
		float(bmin[1]) + world_mat[10],
		float(bmin[2]) + world_mat[11],
	)
	var fmax := Vector3(
		float(bmax[0]) + world_mat[9],
		float(bmax[1]) + world_mat[10],
		float(bmax[2]) + world_mat[11],
	)
	var gmin := Vector3(minf(fmin.x, fmax.x), minf(fmin.z, fmax.z), -maxf(fmin.y, fmax.y))
	var gmax := Vector3(maxf(fmin.x, fmax.x), maxf(fmin.z, fmax.z), -minf(fmin.y, fmax.y))
	_camera_bounds = AABB(gmin, gmax - gmin)
	_has_camera_bounds = true


static func _parse_matrix(raw: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not raw is Array or (raw as Array).size() != 12:
		return out
	var arr := raw as Array
	out.resize(12)
	for i in 12:
		out[i] = float(arr[i])
	return out


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p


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
	_sun.light_specular = 0.0
	_sun.shadow_enabled = shadows
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL  # GameCamera keeps the range to a thin slice
	_sun.directional_shadow_fade_start = 1.0  # the default fades shadows out before mid-screen
	_sun.basis = Basis.looking_at(sun_direction(), Vector3.UP)
	add_child(_sun)


func _set_sun(entry: Dictionary, world_mat: PackedFloat32Array) -> void:
	var flat := -MeshBuilder.local_to_transform(world_mat).basis.z  # file-space +Y (matrix row 1)
	flat.y = 0.0
	if flat.length() < 0.001:
		return
	var e := deg_to_rad(SUN_ELEVATION_DEG)
	_sun_dir = (flat.normalized() * cos(e) + Vector3.DOWN * sin(e)).normalized()
	var params: Array = entry.get("params", [])
	if params.size() > 1 and float(params[1]) > 0.0:
		_shadow_level = pow(clampf(float(params[1]), 0.0, 1.0), 2.2)  # the original darkens in gamma space
	if _sun != null:
		_sun.basis = Basis.looking_at(_sun_dir, Vector3.UP)


## Gives every opaque or cut-out material under root a shadow-only next pass (one per alpha
## texture). Called for the map itself; call it for anything added later, such as placed buildings.
func add_shadow_pass(root: Node) -> void:
	var passes := {}
	var nodes := root.find_children("*", "MeshInstance3D", true, false)
	nodes.append_array(root.find_children("*", "MultiMeshInstance3D", true, false))  # painted ground tiles
	for mi in nodes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh if mi is MeshInstance3D \
				else ((mi as MultiMeshInstance3D).multimesh.mesh if (mi as MultiMeshInstance3D).multimesh != null else null)
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := ((mi as MeshInstance3D).get_active_material(s) if mi is MeshInstance3D
					else mesh.surface_get_material(s)) as BaseMaterial3D
			if mat != null and mat.blend_mode == BaseMaterial3D.BLEND_MODE_MUL and _mobile:
				mat.albedo_color = Color(2, 2, 2).linear_to_srgb()  # the Mobile renderer halves a multiply layer
			if mat == null or mat.blend_mode != BaseMaterial3D.BLEND_MODE_MIX \
					or mat.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
				continue
			var cut := mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			var key: Variant = mat.albedo_texture if cut else null
			if not passes.has(key):
				var p := ShaderMaterial.new()
				p.shader = _SHADOW_PASS
				p.set_shader_parameter("shadow_level", _shadow_level)
				p.set_shader_parameter("use_alpha", cut)
				p.set_shader_parameter("out_scale", 2.0 if _mobile else 1.0)
				if cut:
					p.set_shader_parameter("alpha_tex", mat.albedo_texture)
				passes[key] = p
			mat.next_pass = passes[key]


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
	var scene := MeshBuilder.load_glb(path)
	if scene == null:
		push_error("World: failed to load glb %s" % path)
	return scene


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
		# the dome sits nearer than GameCamera's near plane; the shader pins it to the far plane
		mi.extra_cull_margin = 16384.0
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
