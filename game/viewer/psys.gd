class_name Psys
extends RefCounted
## Parser, curve helpers and emitter factory for imported .psys particle systems (KvText JSON).

const _PREWARM_STEPS := 20
const _PREWARM_DT := 0.05

static var _settings_cache: Dictionary = {}  # json path -> parsed settings
static var _texture_cache: Dictionary = {}  # texture path -> Texture2D


## Turns a KvText JSON array of [key, value] pairs into typed particle settings.
## Absent modules receive neutral defaults; unused or malformed keys are ignored.
static func parse(rows: Array) -> Dictionary:
	var settings := _default_settings()
	for row_var in rows:
		if not row_var is Array:
			continue
		var row: Array = row_var
		if row.size() < 2 or not row[0] is String:
			continue
		var key := String(row[0]).strip_edges()
		var val: Variant = row[1]
		if val is Array:
			_parse_module(settings, key, val as Array)
		elif val is String:
			_parse_top_level(settings, key, String(val))
	return settings


## Samples evenly spaced keys over t in [0, 1] with linear interpolation.
## A single key is constant; an empty array returns 0.0.
static func sample(keys: PackedFloat32Array, t: float) -> float:
	var n := keys.size()
	if n == 0:
		return 0.0
	if n == 1:
		return keys[0]
	var u := clampf(t, 0.0, 1.0)
	var pos := u * float(n - 1)
	var idx := int(floor(pos))
	if idx >= n - 1:
		return keys[n - 1]
	return lerpf(keys[idx], keys[idx + 1], pos - float(idx))


## Evaluates a parsed timing function (base curve multiplied by optional periodic sine).
static func sample_timing(timing: Dictionary, t: float, time_sec: float) -> float:
	var keys: PackedFloat32Array = timing.get("keys", PackedFloat32Array([1.0]))
	var value := sample(keys, t)
	if bool(timing.get("periodic", false)):
		var period := float(timing.get("period", 0.0))
		if period > 0.0:
			var amp := float(timing.get("amp", 1.0))
			var phase := float(timing.get("phase", 0.0))
			value *= amp * sin(TAU * time_sec / period + phase)
	return value


## Resolves a SourceArt path such as "data/particles/X.tga" to "<import_dir>/particles/x.tga".
## Wildcards such as "Lice*.tga" return the first matching file in sorted order.
static func texture_path(import_dir: String, source_art: String) -> String:
	var rel := source_art.replace("\\", "/").strip_edges().to_lower()
	if rel.begins_with("data/"):
		rel = rel.trim_prefix("data/")
	if rel.is_empty():
		return ""
	if rel.contains("*") or rel.contains("?"):
		var rel_dir := rel.get_base_dir()
		var pattern := rel.get_file()
		var dir_path := import_dir.path_join(rel_dir) if not rel_dir.is_empty() else import_dir
		if not DirAccess.dir_exists_absolute(dir_path):
			return ""
		var dir := DirAccess.open(dir_path)
		if dir == null:
			return ""
		var matches: PackedStringArray = []
		for file_name in dir.get_files():
			if file_name.to_lower().match(pattern):
				matches.append(file_name)
		if matches.is_empty():
			return ""
		matches.sort()
		return dir_path.path_join(matches[0])
	return import_dir.path_join(rel)


## Builds a PsysEmitter from an imported particle definition. `json_or_stem` is either a path to a
## `particles/*.json` sidecar or a bare system stem (e.g. "particle_academics"), resolved under
## `<import_dir>/particles/`. `overrides` replaces top-level values and merges one level into module
## dictionaries, for call sites that retune a retail system. Seeding comes from `rng`; `prewarm`
## advances the emitter before it is parented. The caller owns the returned emitter (not added to
## the scene tree) and steps it. Returns null when the definition is missing or malformed.
static func create_emitter(import_dir: String, json_or_stem: String, overrides: Dictionary,
		prewarm: bool, rng: RandomNumberGenerator) -> PsysEmitter:
	var json_path := json_or_stem if json_or_stem.ends_with(".json") \
			else import_dir.path_join("particles").path_join(json_or_stem.to_lower() + ".json")
	if json_path.is_empty() or not FileAccess.file_exists(json_path):
		return null
	var base := _load_settings(json_path)
	if base.is_empty():
		return null
	var settings := _normalize_settings(base, overrides)
	var texture := _load_texture(texture_path(import_dir, String(settings["source_art"])))
	var em := PsysEmitter.new()
	em.name = json_path.get_file().get_basename()
	if rng != null:
		em.set_seed(rng.randi())
	em.set_process(false)
	em.setup(settings, texture)
	if prewarm:
		for _i in _PREWARM_STEPS:
			em.step(_PREWARM_DT)
	return em


## Drops cached particle settings and textures. Cached textures stay alive until this runs.
static func clear_cache() -> void:
	_settings_cache.clear()
	_texture_cache.clear()


static func _load_settings(json_path: String) -> Dictionary:
	if _settings_cache.has(json_path):
		return _settings_cache[json_path] as Dictionary
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not parsed is Array:
		return {}
	var settings := parse(parsed as Array)
	_settings_cache[json_path] = settings
	return settings


static func _normalize_settings(base: Dictionary, overrides: Dictionary) -> Dictionary:
	var s := base.duplicate(true)
	# Retail .psys files often write LifeVariance as a percentage (e.g. 10.0 for 10%) while
	# PsysEmitter treats it as a fraction (1.0 +/- variance).
	var ivar: Dictionary = s["initial_variance"]
	var lv := float(ivar.get("life_variance", 0.0))
	if lv >= 1.0:
		ivar["life_variance"] = clampf(lv / 100.0, 0.0, 0.8)

	# If the spawn volume exceeds Range, disable the range kill so particles aren't culled on spawn.
	var vg: Dictionary = s["volume_generator"]
	var dims := vg.get("emit_dimensions", Vector3.ZERO) as Vector3
	var rng_dist := float(s.get("range", 0.0))
	if rng_dist > 0.0 and dims.length() * 0.5 > rng_dist:
		s["range"] = 0.0

	for key in overrides:
		var val: Variant = overrides[key]
		if val is Dictionary and s.has(key) and s[key] is Dictionary:
			var sub := (s[key] as Dictionary).duplicate(true)
			for sub_key in (val as Dictionary):
				sub[sub_key] = (val as Dictionary)[sub_key]
			s[key] = sub
		else:
			s[key] = val
	return s


static func _load_texture(tex_path: String) -> Texture2D:
	if tex_path.is_empty() or not FileAccess.file_exists(tex_path):
		return null
	if _texture_cache.has(tex_path):
		return _texture_cache[tex_path] as Texture2D
	var img := Image.load_from_file(tex_path)
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_texture_cache[tex_path] = tex
	return tex


static func _default_settings() -> Dictionary:
	return {
		"name": "",
		"source_art": "",
		"additive_textures": false,
		"animate_textures": false,
		"vis_check_on_creation": false,
		"light_on_creation": false,
		"num_texture_animation_loops": 0,
		"min_pixels": 1.0,
		"max_pixels": 10.0,
		"max_particles_low_detail": 300,
		"max_particles_high_detail": 500,
		"default_particle_size": 0.2,
		"default_lifespan": 1.0,
		"range": 4.0,
		"emit_scalar_reference": 4.0,
		"particle_size_multiplier": 1.0,
		"side_drift": 0.0,
		"sprite_cells": [],  # UV Rect2s of texture-atlas cells a particle picks from; empty = whole texture
		"volume_generator": {
			"particles_per_second": 0.0,
			"emit_count": 1,
			"emit_offset": Vector3.ZERO,
			"emit_dimensions": Vector3.ZERO,
			"boundary_variance": 0.0,
			"geometry_type": "box",
			"timing": _default_timing(1.0),
		},
		"initial_velocity": {
			"boundary_offset": Vector3.ZERO,
			"boundary_dimensions": Vector3.ZERO,
			"boundary_variance": 0.0,
			"geometry_type": "point",
			"relative_emit_direction": false,
			"relative_emit_velocity": false,
		},
		"initial_variance": {
			"size_variance": 0.0,
			"life_variance": 0.0,
			"color1": Color.WHITE,
			"color2": Color.WHITE,
		},
		"position_updater": {
			"global_velocity": Vector3.ZERO,
		},
		"planar_acceleration": {
			"direction": Vector3.ZERO,
			"relative_to_emitter": false,
			"function_timing_to_life": false,
			"timing_function": _default_timing(1.0),
		},
		"linear_drag": {
			"drag_constant": 0.0,
		},
		"rotation_2d": {
			"min_initial_rotational_velocity": 0.0,
			"max_initial_rotational_velocity": 0.0,
			"rotational_velocity_per_speed": 0.0,
		},
		"growth_rate": PackedFloat32Array([0.0]),
		"alpha_function": PackedFloat32Array([255.0]),
		"color_blend": {
			"enabled": false,
			"blend_over_particle_life": false,
			"dest_color1": Color.WHITE,
			"dest_color2": Color.WHITE,
			"timing": PackedFloat32Array([0.0]),
		},
	}


static func _default_timing(constant: float) -> Dictionary:
	return {
		"keys": PackedFloat32Array([constant]),
		"periodic": false,
		"period": 0.0,
		"amp": 1.0,
		"phase": 0.0,
	}


static func _parse_top_level(settings: Dictionary, key: String, val: String) -> void:
	match key:
		"Name":
			settings["name"] = val.strip_edges()
		"SourceArt":
			settings["source_art"] = val.strip_edges()
		"AdditiveTextures":
			settings["additive_textures"] = true
		"AnimateTextures":
			settings["animate_textures"] = true
		"VisCheckOnCreation":
			settings["vis_check_on_creation"] = true
		"LightOnCreation":
			settings["light_on_creation"] = true
		"NumTextureAnimationLoops":
			settings["num_texture_animation_loops"] = int(_parse_float(val))
		"MinPixels":
			settings["min_pixels"] = _parse_float(val)
		"MaxPixels":
			settings["max_pixels"] = _parse_float(val)
		"MaxParticlesLowDetail":
			settings["max_particles_low_detail"] = int(_parse_float(val))
		"MaxParticlesHighDetail":
			settings["max_particles_high_detail"] = int(_parse_float(val))
		"DefaultParticleSize":
			settings["default_particle_size"] = _parse_float(val)
		"DefaultLifespan":
			settings["default_lifespan"] = _parse_float(val)
		"Range":
			settings["range"] = _parse_float(val)
		"EmitScalarReference":
			settings["emit_scalar_reference"] = _parse_float(val)


static func _parse_module(settings: Dictionary, module_name: String, rows: Array) -> void:
	match module_name:
		"VolumeGenerator":
			var vg: Dictionary = settings["volume_generator"]
			for pair in _string_pairs(rows):
				match pair[0]:
					"ParticlesPerSecond":
						vg["particles_per_second"] = _parse_float(pair[1])
					"EmitCount":
						vg["emit_count"] = int(_parse_float(pair[1]))
					"EmitOffset":
						vg["emit_offset"] = _parse_vec3(pair[1])
					"EmitDimensions":
						vg["emit_dimensions"] = _parse_vec3(pair[1])
					"BoundaryVariance":
						vg["boundary_variance"] = _parse_float(pair[1])
					"GeometryType":
						vg["geometry_type"] = pair[1].strip_edges().to_lower()
					"Timing":
						vg["timing"] = _parse_timing(pair[1], 1.0)
		"InitialVelocity":
			var iv: Dictionary = settings["initial_velocity"]
			for pair in _string_pairs(rows):
				match pair[0]:
					"BoundaryOffset":
						iv["boundary_offset"] = _parse_vec3(pair[1])
					"BoundaryDimensions":
						iv["boundary_dimensions"] = _parse_vec3(pair[1])
					"BoundaryVariance":
						iv["boundary_variance"] = _parse_float(pair[1])
					"GeometryType":
						iv["geometry_type"] = pair[1].strip_edges().to_lower()
					"RelativeEmitDirection":
						iv["relative_emit_direction"] = true
					"RelativeEmitVelocity":
						iv["relative_emit_velocity"] = true
		"InitialVariance":
			var ivar: Dictionary = settings["initial_variance"]
			for pair in _string_pairs(rows):
				match pair[0]:
					"SizeVariance":
						ivar["size_variance"] = _parse_float(pair[1])
					"LifeVariance":
						ivar["life_variance"] = _parse_float(pair[1])
					"Color1":
						ivar["color1"] = _parse_color(pair[1])
					"Color2":
						ivar["color2"] = _parse_color(pair[1])
		"PositionUpdater":
			var pu: Dictionary = settings["position_updater"]
			for pair in _string_pairs(rows):
				if pair[0] == "GlobalVelocity":
					pu["global_velocity"] = _parse_vec3(pair[1])
		"PlanarAcceleration":
			var pa: Dictionary = settings["planar_acceleration"]
			for pair in _string_pairs(rows):
				match pair[0]:
					"Direction":
						pa["direction"] = _parse_vec3(pair[1])
					"RelativeToEmitter":
						pa["relative_to_emitter"] = true
					"FunctionTimingToLife":
						pa["function_timing_to_life"] = true
					"TimingFunction":
						pa["timing_function"] = _parse_timing(pair[1], 1.0)
		"LinearDrag":
			var ld: Dictionary = settings["linear_drag"]
			for pair in _string_pairs(rows):
				if pair[0] == "DragConstant":
					ld["drag_constant"] = _parse_float(pair[1])
		"2DRotation":
			var rot: Dictionary = settings["rotation_2d"]
			for pair in _string_pairs(rows):
				match pair[0]:
					"MinInitialRotationalVelocity":
						rot["min_initial_rotational_velocity"] = _parse_float(pair[1])
					"MaxInitialRotationalVelocity":
						rot["max_initial_rotational_velocity"] = _parse_float(pair[1])
					"RotationalVelocityPerSpeed":
						rot["rotational_velocity_per_speed"] = _parse_float(pair[1])
		"GrowthRate":
			for pair in _string_pairs(rows):
				if pair[0].begins_with("function("):
					var keys := _parse_function_keys(pair[1])
					if not keys.is_empty():
						settings["growth_rate"] = keys
		"AlphaFunction":
			for pair in _string_pairs(rows):
				if pair[0].begins_with("function("):
					var keys := _parse_function_keys(pair[1])
					if not keys.is_empty():
						settings["alpha_function"] = keys
		"ColorBlendFunction":
			var cb: Dictionary = settings["color_blend"]
			cb["enabled"] = true
			for pair in _string_pairs(rows):
				match pair[0]:
					"BlendOverParticleLife":
						cb["blend_over_particle_life"] = true
					"DestColor1":
						cb["dest_color1"] = _parse_color(pair[1])
					"DestColor2":
						cb["dest_color2"] = _parse_color(pair[1])
					"Timing":
						var t := _parse_timing(pair[1], 0.0)
						cb["timing"] = t["keys"]


static func _string_pairs(rows: Array) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for row_var in rows:
		if not row_var is Array:
			continue
		var row: Array = row_var
		if row.size() < 2 or not (row[0] is String and row[1] is String):
			continue
		out.append(PackedStringArray([String(row[0]).strip_edges(), String(row[1])]))
	return out


static func _parse_float(text: String) -> float:
	var s := text.strip_edges()
	if s.ends_with("f") or s.ends_with("F"):
		s = s.left(s.length() - 1).strip_edges()
	return s.to_float()


static func _parse_vec3(text: String) -> Vector3:
	var parts := text.split(",")
	var x := _parse_float(parts[0]) if parts.size() > 0 else 0.0
	var y := _parse_float(parts[1]) if parts.size() > 1 else 0.0
	var z := _parse_float(parts[2]) if parts.size() > 2 else 0.0
	return Vector3(x, y, z)


static func _parse_color(text: String) -> Color:
	var parts := text.split(",")
	var r := _parse_float(parts[0]) / 255.0 if parts.size() > 0 else 1.0
	var g := _parse_float(parts[1]) / 255.0 if parts.size() > 1 else 1.0
	var b := _parse_float(parts[2]) / 255.0 if parts.size() > 2 else 1.0
	var a := _parse_float(parts[3]) / 255.0 if parts.size() > 3 else 1.0
	return Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0), clampf(a, 0.0, 1.0))


static func _parse_function_keys(text: String) -> PackedFloat32Array:
	var cleaned := text.replace("(", "").replace(")", "").strip_edges()
	var keys := PackedFloat32Array()
	for part in cleaned.split(","):
		var s := part.strip_edges()
		if s.is_empty():
			continue
		keys.append(_parse_float(s))
	return keys


static func _parse_timing(text: String, default_value: float) -> Dictionary:
	var out := _default_timing(default_value)
	var s := text.replace("{", "").replace("}", "").strip_edges()
	var type_idx := s.find("type=")
	if type_idx != -1:
		var open_idx := s.find("(", type_idx)
		var close_idx := s.find(")", open_idx) if open_idx != -1 else -1
		if open_idx != -1 and close_idx != -1:
			var keys := _parse_function_keys(s.substr(open_idx + 1, close_idx - open_idx - 1))
			if not keys.is_empty():
				out["keys"] = keys
			var rest := s.substr(close_idx + 1).replace(")", "").strip_edges()
			for token_raw in rest.split(","):
				var token := token_raw.strip_edges()
				if token.is_empty():
					continue
				if token.to_lower() == "p":
					out["periodic"] = true
					continue
				var eq_idx := token.find("=")
				if eq_idx == -1:
					continue
				var k := token.left(eq_idx).strip_edges().to_lower()
				var v := _parse_float(token.substr(eq_idx + 1))
				match k:
					"period":
						out["periodic"] = true
						out["period"] = v
					"amp":
						out["amp"] = v
					"phase":
						out["phase"] = v
		return out
	var plain := _parse_function_keys(s)
	if not plain.is_empty():
		out["keys"] = plain
	return out
