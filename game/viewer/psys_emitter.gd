class_name PsysEmitter
extends Node3D
## CPU particle system simulator and MultiMeshInstance3D billboard renderer for .psys settings.

var emitting := true
var rng := RandomNumberGenerator.new()

var _initialized := false
var _mmis: Array[MultiMeshInstance3D] = []
var _multimeshes: Array[MultiMesh] = []

var _max_particles := 500
var _default_size := 0.2
var _default_life := 1.0
var _range := 4.0
var _range_sq := 16.0
var _sprite_cells: Array[Rect2] = []
var _cell_count := 1
var _side_drift := 0.0

var _particles_per_second := 0.0
var _emit_count := 1
var _emit_offset := Vector3.ZERO
var _emit_dimensions := Vector3.ZERO
var _emit_variance := 0.0
var _emit_shape := "box"
var _emit_timing: Dictionary = {}

var _vel_offset := Vector3.ZERO
var _vel_dimensions := Vector3.ZERO
var _vel_variance := 0.0
var _vel_shape := "point"

var _size_variance := 0.0
var _life_variance := 0.0
var _color1 := Color.WHITE
var _color2 := Color.WHITE

var _global_velocity := Vector3.ZERO

var _has_accel := false
var _accel_dir := Vector3.ZERO
var _accel_timing_to_life := false
var _accel_timing: Dictionary = {}

var _drag_constant := 0.0

var _has_rotation := false
var _min_rot_vel := 0.0
var _max_rot_vel := 0.0
var _rot_vel_per_speed := 0.0

var _has_growth := false
var _growth_rate := PackedFloat32Array([0.0])

var _alpha_function := PackedFloat32Array([255.0])

var _color_blend_enabled := false
var _color_blend_over_life := false
var _dest_color1 := Color.WHITE
var _dest_color2 := Color.WHITE
var _color_blend_timing := PackedFloat32Array([0.0])

var _elapsed := 0.0
var _emit_accum := 0.0
var _did_initial_burst := false

var _count := 0
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _rot := PackedFloat32Array()
var _rot_vel := PackedFloat32Array()
var _cell := PackedInt32Array()  # sprite-cell index per particle
var _base_color := PackedColorArray()
var _dest_color := PackedColorArray()


## Sets the RNG seed for deterministic simulation.
func set_seed(seed_value: int) -> void:
	rng.seed = seed_value


## Configures the emitter from parsed Psys settings and an optional particle texture.
func setup(settings: Dictionary, texture: Texture2D) -> void:
	_max_particles = maxi(1, int(settings.get("max_particles_high_detail", 500)))
	var size_multiplier := maxf(0.0, float(settings.get("particle_size_multiplier", 1.0)))
	_default_size = maxf(0.001, float(settings.get("default_particle_size", 0.2)) * size_multiplier)
	_default_life = maxf(0.05, float(settings.get("default_lifespan", 1.0)))
	_range = maxf(0.0, float(settings.get("range", 4.0)))
	_range_sq = _range * _range
	_side_drift = maxf(0.0, float(settings.get("side_drift", 0.0)))

	# Atlas cells: each particle draws one UV rect picked at random. Empty means the whole texture.
	# Retail .psys files declare no atlas grid, so callers that know the texture is an atlas pass cells.
	_sprite_cells.clear()
	var cells_var: Variant = settings.get("sprite_cells", [])
	if cells_var is Array:
		for cell_var: Variant in cells_var as Array:
			if cell_var is Rect2:
				_sprite_cells.append(cell_var as Rect2)
	_cell_count = maxi(1, _sprite_cells.size())

	var vg: Dictionary = settings.get("volume_generator", {})
	_particles_per_second = maxf(0.0, float(vg.get("particles_per_second", 0.0)))
	_emit_count = maxi(0, int(vg.get("emit_count", 1)))
	_emit_offset = vg.get("emit_offset", Vector3.ZERO) as Vector3
	_emit_dimensions = vg.get("emit_dimensions", Vector3.ZERO) as Vector3
	_emit_variance = maxf(0.0, float(vg.get("boundary_variance", 0.0)))
	_emit_shape = String(vg.get("geometry_type", "box")).strip_edges().to_lower()
	_emit_timing = vg.get("timing", {"keys": PackedFloat32Array([1.0]), "periodic": false})

	var iv: Dictionary = settings.get("initial_velocity", {})
	_vel_offset = iv.get("boundary_offset", Vector3.ZERO) as Vector3
	_vel_dimensions = iv.get("boundary_dimensions", Vector3.ZERO) as Vector3
	_vel_variance = maxf(0.0, float(iv.get("boundary_variance", 0.0)))
	_vel_shape = String(iv.get("geometry_type", "point")).strip_edges().to_lower()

	var ivar: Dictionary = settings.get("initial_variance", {})
	_size_variance = maxf(0.0, float(ivar.get("size_variance", 0.0)))
	_life_variance = maxf(0.0, float(ivar.get("life_variance", 0.0)))
	_color1 = ivar.get("color1", Color.WHITE) as Color
	_color2 = ivar.get("color2", Color.WHITE) as Color

	var pu: Dictionary = settings.get("position_updater", {})
	_global_velocity = _to_godot(pu.get("global_velocity", Vector3.ZERO) as Vector3)

	var pa: Dictionary = settings.get("planar_acceleration", {})
	_accel_dir = _to_godot(pa.get("direction", Vector3.ZERO) as Vector3)
	_has_accel = _accel_dir.length_squared() > 0.0
	_accel_timing_to_life = bool(pa.get("function_timing_to_life", false))
	_accel_timing = pa.get("timing_function", {"keys": PackedFloat32Array([1.0]), "periodic": false})

	var ld: Dictionary = settings.get("linear_drag", {})
	_drag_constant = float(ld.get("drag_constant", 0.0))

	var rot: Dictionary = settings.get("rotation_2d", {})
	var min_r := float(rot.get("min_initial_rotational_velocity", 0.0))
	var max_r := float(rot.get("max_initial_rotational_velocity", 0.0))
	_min_rot_vel = minf(min_r, max_r)
	_max_rot_vel = maxf(min_r, max_r)
	_rot_vel_per_speed = float(rot.get("rotational_velocity_per_speed", 0.0))
	_has_rotation = _min_rot_vel != 0.0 or _max_rot_vel != 0.0 or _rot_vel_per_speed != 0.0

	_growth_rate = settings.get("growth_rate", PackedFloat32Array([0.0])) as PackedFloat32Array
	_has_growth = false
	for g in _growth_rate:
		if g != 0.0:
			_has_growth = true
			break

	_alpha_function = settings.get("alpha_function", PackedFloat32Array([255.0])) as PackedFloat32Array

	var cb: Dictionary = settings.get("color_blend", {})
	_color_blend_enabled = bool(cb.get("enabled", false))
	_color_blend_over_life = bool(cb.get("blend_over_particle_life", false))
	_dest_color1 = cb.get("dest_color1", Color.WHITE) as Color
	_dest_color2 = cb.get("dest_color2", Color.WHITE) as Color
	_color_blend_timing = cb.get("timing", PackedFloat32Array([0.0])) as PackedFloat32Array

	_pos.resize(_max_particles)
	_vel.resize(_max_particles)
	_age.resize(_max_particles)
	_life.resize(_max_particles)
	_size.resize(_max_particles)
	_rot.resize(_max_particles)
	_rot_vel.resize(_max_particles)
	_cell.resize(_max_particles)
	_base_color.resize(_max_particles)
	_dest_color.resize(_max_particles)

	_count = 0
	_elapsed = 0.0
	_emit_accum = 0.0
	_did_initial_burst = false

	_build_renderer(bool(settings.get("additive_textures", false)), texture)
	_initialized = true


func _process(delta: float) -> void:
	if _initialized:
		step(delta)


## Advances the simulation by delta seconds and updates the MultiMesh instances.
func step(delta: float) -> void:
	if not _initialized or delta <= 0.0:
		return
	_elapsed += delta

	var i := _count - 1
	while i >= 0:
		var age := _age[i] + delta
		var life := _life[i]
		if age >= life:
			_remove_at(i)
			i -= 1
			continue
		_age[i] = age
		var t := clampf(age / life, 0.0, 1.0)

		var vel := _vel[i]
		if _has_accel:
			var time_arg := age if _accel_timing_to_life else _elapsed
			var accel_scale := Psys.sample_timing(_accel_timing, t, time_arg)
			vel += _accel_dir * (accel_scale * delta)
		if _drag_constant != 0.0:
			vel *= exp(clampf(_drag_constant * delta, -20.0, 20.0))
		_vel[i] = vel

		var pos := _pos[i] + (vel + _global_velocity) * delta
		if _range > 0.0 and pos.length_squared() > _range_sq:
			_remove_at(i)
			i -= 1
			continue
		_pos[i] = pos

		if _has_growth:
			var g := Psys.sample(_growth_rate, t)
			if g != 0.0:
				_size[i] = maxf(0.001, _size[i] * maxf(0.0, 1.0 + g * delta))
		if _has_rotation:
			_rot[i] += (_rot_vel[i] + _rot_vel_per_speed * vel.length()) * delta
		i -= 1

	if emitting:
		if _particles_per_second > 0.0:
			var rate_scale := maxf(0.0, Psys.sample_timing(_emit_timing, 0.0, _elapsed))
			_emit_accum += _particles_per_second * rate_scale * delta
			while _emit_accum >= 1.0:
				_emit_accum -= 1.0
				for _j in _emit_count:
					_spawn_particle()
		elif not _did_initial_burst and _emit_count > 0:
			_did_initial_burst = true
			for _j in _emit_count:
				_spawn_particle()

	_sync_multimesh()


## Returns the number of currently alive particles.
func get_particle_count() -> int:
	return _count


## Returns the Godot-space positions of all currently alive particles.
func get_particle_positions() -> PackedVector3Array:
	return _pos.slice(0, _count)


## Returns the rendered RGBA colours of all currently alive particles.
func get_particle_colors() -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(_count)
	for i in _count:
		out[i] = _compute_color(i)
	return out


## Returns the ages (in seconds) of all currently alive particles.
func get_particle_ages() -> PackedFloat32Array:
	return _age.slice(0, _count)


## Returns the lifespans (in seconds) of all currently alive particles.
func get_particle_lifespans() -> PackedFloat32Array:
	return _life.slice(0, _count)


## Returns the first MultiMesh used to render particles (one per texture sprite cell).
func get_multimesh() -> MultiMesh:
	return _multimeshes[0] if not _multimeshes.is_empty() else null


func _build_renderer(additive: bool, texture: Texture2D) -> void:
	for mmi_var: Variant in _mmis:
		var old := mmi_var as MultiMeshInstance3D
		if old != null and is_instance_valid(old):
			remove_child(old)
			old.free()
	_mmis.clear()
	_multimeshes.clear()

	var cells: Array[Rect2] = _sprite_cells.duplicate()
	if cells.is_empty():
		cells.append(Rect2(0.0, 0.0, 1.0, 1.0))

	for i in cells.size():
		var cell := cells[i]
		var cell_texture := texture
		if texture != null and not _sprite_cells.is_empty():
			var tex_size := Vector2(texture.get_size())
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(cell.position * tex_size, cell.size * tex_size)
			cell_texture = atlas

		var mat := StandardMaterial3D.new()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.particles_anim_h_frames = 1
		mat.particles_anim_v_frames = 1
		mat.particles_anim_loop = false
		mat.vertex_color_use_as_albedo = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if additive:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if cell_texture != null:
			mat.albedo_texture = cell_texture

		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.material = mat

		var mm := MultiMesh.new()
		mm.instance_count = 0
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = _max_particles
		mm.visible_instance_count = 0

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ParticlesMultiMesh" if cells.size() == 1 else "ParticlesMultiMesh%d" % i
		mmi.multimesh = mm
		add_child(mmi)

		_mmis.append(mmi)
		_multimeshes.append(mm)


func _spawn_particle() -> void:
	if _count >= _max_particles:
		return
	var idx := _count
	_count += 1

	var spawn_zup := _sample_shape(_emit_offset, _emit_dimensions, _emit_variance, _emit_shape)
	var vel_zup := _sample_shape(_vel_offset, _vel_dimensions, _vel_variance, _vel_shape)

	_pos[idx] = _to_godot(spawn_zup)
	_vel[idx] = _to_godot(vel_zup)
	if _side_drift > 0.0:
		var drift_angle := rng.randf_range(0.0, TAU)
		_vel[idx] += Vector3(cos(drift_angle), 0.0, sin(drift_angle)) * _side_drift
	_cell[idx] = rng.randi_range(0, _cell_count - 1) if _cell_count > 1 else 0
	_age[idx] = 0.0

	var life_scale := 1.0 + rng.randf_range(-_life_variance, _life_variance)
	_life[idx] = maxf(0.05, _default_life * life_scale)

	var size_scale := 1.0 + rng.randf_range(-_size_variance, _size_variance)
	_size[idx] = maxf(0.001, _default_size * size_scale)

	_rot[idx] = 0.0
	if _has_rotation:
		var mag := rng.randf_range(_min_rot_vel, _max_rot_vel)
		var sign_dir := -1.0 if rng.randf() < 0.5 else 1.0
		_rot_vel[idx] = mag * sign_dir
	else:
		_rot_vel[idx] = 0.0

	_base_color[idx] = _color1.lerp(_color2, rng.randf())
	_dest_color[idx] = _dest_color1.lerp(_dest_color2, rng.randf())


func _remove_at(idx: int) -> void:
	var last := _count - 1
	if idx != last:
		_pos[idx] = _pos[last]
		_vel[idx] = _vel[last]
		_age[idx] = _age[last]
		_life[idx] = _life[last]
		_size[idx] = _size[last]
		_rot[idx] = _rot[last]
		_rot_vel[idx] = _rot_vel[last]
		_cell[idx] = _cell[last]
		_base_color[idx] = _base_color[last]
		_dest_color[idx] = _dest_color[last]
	_count = last


func _compute_color(idx: int) -> Color:
	var t := clampf(_age[idx] / _life[idx], 0.0, 1.0)
	var color := _base_color[idx]
	if _color_blend_enabled:
		var blend_t := t if _color_blend_over_life else fposmod(_elapsed, 1.0)
		var factor := clampf(Psys.sample(_color_blend_timing, blend_t), 0.0, 1.0)
		color = color.lerp(_dest_color[idx], factor)
	color.a = clampf(Psys.sample(_alpha_function, t) / 255.0, 0.0, 1.0)
	return color


func _sync_multimesh() -> void:
	if _multimeshes.is_empty():
		return
	var cell_counts := PackedInt32Array()
	cell_counts.resize(_multimeshes.size())
	for i in _count:
		var c := _cell[i]
		if c < 0 or c >= _multimeshes.size():
			continue
		var idx := cell_counts[c]
		var s := _size[i]
		var xform := Transform3D(Basis.from_scale(Vector3(s, s, s)), _pos[i])
		var mm := _multimeshes[c]
		mm.set_instance_transform(idx, xform)
		mm.set_instance_color(idx, _compute_color(i))
		mm.set_instance_custom_data(idx, Color(_rot[i], 0.0, 0.0, 0.0))
		cell_counts[c] = idx + 1
	for c in _multimeshes.size():
		_multimeshes[c].visible_instance_count = cell_counts[c]


func _sample_shape(offset: Vector3, dims: Vector3, variance: float, shape: String) -> Vector3:
	var p: Vector3
	if shape == "point":
		p = offset
	elif shape == "sphere":
		var center := offset + dims * 0.5
		var half := dims * 0.5
		var u := _random_unit_ball()
		p = center + Vector3(u.x * half.x, u.y * half.y, u.z * half.z)
	else:
		p = Vector3(
			offset.x + rng.randf() * dims.x,
			offset.y + rng.randf() * dims.y,
			offset.z + rng.randf() * dims.z,
		)
	if variance > 0.0:
		p += _random_unit_ball() * variance
	return p


func _random_unit_ball() -> Vector3:
	for _attempt in 16:
		var v := Vector3(
			rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0),
		)
		if v.length_squared() <= 1.0:
			return v
	return Vector3.ZERO


static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)
