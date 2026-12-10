class_name EventView
extends Node3D
## Renders active SchoolEvents disasters (tornado, earthquake, hurricane) under a World,
## driven by SchoolSim.events and WorldView.step().

const _TORNADO_GLB_REL := "objects/tornado/tornado.glb"
const _TORNADO_NODES_REL := "objects/tornado/tornado.nodes.json"
const _EARTHQUAKE_NODES_REL := "objects/earthquake/earthquake.nodes.json"
const _HURRICANE_GLB_REL := "objects/hurricane/hurricane.glb"
const _HURRICANE_NODES_REL := "objects/hurricane/hurricane.nodes.json"
const _HURRICANE_CLOUD_TEX_REL := "objects/hurricane/hurricane_materials.mob/0.png"
const _WIND_A_GLB_REL := "objects/wind/wind-a.glb"
const _WIND_B_GLB_REL := "objects/wind/wind-b.glb"

const _TORNADO_SPIN_RAD_PER_SEC := 3.2
const _QUAKE_SHAKE_WIDTH_FRAC := 0.0085
const _QUAKE_GRID_DIVS := 4
const _HURRICANE_RAIN_HEIGHT := 34.0
const _HURRICANE_CLOUD_HEIGHT := 26.0
const _HURRICANE_WIND_COUNT := 10
const _HURRICANE_WIND_SPEED := 26.0
const _PREWARM_STEPS := 20
const _PREWARM_DT := 0.05

var _import_dir := ""
var _world: World = null
var _camera: GameCamera = null
var _session: BuildSession = null
var _sim: SchoolSim = null
var _rng := RandomNumberGenerator.new()

var _disaster_root: Node3D = null
var _disaster_kind := ""
var _tornado_model: Node3D = null
var _wind_gusts: Array[Dictionary] = []  # {"node": Node3D, "speed": float, "base_y": float, "phase": float}

var _anim_players: Array[AnimationPlayer] = []
var _emitters: Array[PsysEmitter] = []
var _tex_cache: Dictionary = {}  # path -> Texture2D
var _psys_cache: Dictionary = {}  # json path -> Dictionary (raw parsed settings)
var _elapsed := 0.0
var _shake_offset := Vector2.ZERO


func _ready() -> void:
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()


## Connects to `sim.events` and spawns visuals for any disaster already under way.
func setup(import_dir: String, world: World, camera: GameCamera, session: BuildSession,
		sim: SchoolSim, seed_value: int = 1) -> void:
	clear()
	_import_dir = _resolve_path(import_dir)
	_world = world
	_camera = camera
	_session = session
	_sim = sim
	_rng.seed = seed_value
	_elapsed = 0.0

	if _sim != null:
		_sim.events.started.connect(_on_disaster_started)
		_sim.events.ended.connect(_on_disaster_ended)
		if not _sim.events.kind.is_empty():
			_on_disaster_started(_sim.events.kind)


## Disconnects signals, clears camera shake, and frees all active event visuals and caches.
func clear() -> void:
	if _sim != null:
		if _sim.events.started.is_connected(_on_disaster_started):
			_sim.events.started.disconnect(_on_disaster_started)
		if _sim.events.ended.is_connected(_on_disaster_ended):
			_sim.events.ended.disconnect(_on_disaster_ended)
	_clear_disaster()
	_reset_camera_shake()
	_tex_cache.clear()
	_psys_cache.clear()
	_world = null
	_camera = null
	_session = null
	_sim = null


## Advances active disaster visuals (tornado tracking/spin, camera shake, particles, animations)
## by `dt` game seconds.
func advance(dt: float) -> void:
	if _sim == null:
		return
	if _disaster_kind != _sim.events.kind:
		if _sim.events.kind.is_empty():
			_clear_disaster()
		else:
			_on_disaster_started(_sim.events.kind)

	if _disaster_root != null and _disaster_kind == "tornado":
		_sync_tornado_position()

	if dt <= 0.0:
		return

	_elapsed += dt
	if _disaster_kind == "tornado" and _tornado_model != null and is_instance_valid(_tornado_model):
		_tornado_model.rotate_y(_TORNADO_SPIN_RAD_PER_SEC * dt)
	elif _disaster_kind == "earthquake":
		_update_earthquake_shake()
	elif _disaster_kind == "hurricane":
		_advance_wind_gusts(dt)

	for ap in _anim_players:
		if is_instance_valid(ap):
			ap.advance(dt)
	for em in _emitters:
		if is_instance_valid(em):
			em.step(dt)


## Returns the active disaster root Node3D, or null when no disaster is under way.
func get_disaster_node() -> Node3D:
	return _disaster_root if is_instance_valid(_disaster_root) else null


## Returns the current camera shake offset (h_offset, v_offset); Vector2.ZERO when not shaking.
func get_camera_shake() -> Vector2:
	return _shake_offset


func _on_disaster_started(kind: String) -> void:
	_clear_disaster()
	if _world == null or _session == null or _sim == null:
		return
	_disaster_kind = kind
	_disaster_root = Node3D.new()
	_disaster_root.name = "Disaster_%s" % kind
	add_child(_disaster_root)

	match kind:
		"tornado":
			_build_tornado()
		"earthquake":
			_build_earthquake()
		"hurricane":
			_build_hurricane()


func _on_disaster_ended(_kind: String) -> void:
	_clear_disaster()


func _clear_disaster() -> void:
	_reset_camera_shake()
	_disaster_kind = ""
	_tornado_model = null
	_wind_gusts.clear()
	_anim_players.clear()
	_emitters.clear()
	if _disaster_root != null:
		if is_instance_valid(_disaster_root):
			if _disaster_root.get_parent() != null:
				_disaster_root.get_parent().remove_child(_disaster_root)
			_disaster_root.free()
		_disaster_root = null


func _build_tornado() -> void:
	_sync_tornado_position()
	var glb_path := _import_dir.path_join(_TORNADO_GLB_REL)
	if FileAccess.file_exists(glb_path):
		var model := MeshBuilder.load_glb(glb_path)
		if model != null:
			model.name = "TornadoModel"
			_hide_lower_lods(model)
			_disable_shadows(model)
			_disaster_root.add_child(model)
			_tornado_model = model
			_register_idle_animation(model)

	# Sidecar particle attachments (TornadoTop at the upper funnel).
	var nodes_path := _import_dir.path_join(_TORNADO_NODES_REL)
	var added_top := false
	if FileAccess.file_exists(nodes_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_path))
		if parsed is Array:
			for entry_var: Variant in parsed as Array:
				if not entry_var is Dictionary:
					continue
				var entry := entry_var as Dictionary
				if String(entry.get("kind", "")) != "particles":
					continue
				var psys_rel := String(entry.get("psys", ""))
				if psys_rel.to_lower().ends_with("tornadotrail.psys"):
					continue  # tornadotrail.json has ParticlesPerSecond=0; base swirl uses tornado.json below
				var world_mat := _parse_matrix(entry.get("world", []))
				var em := _spawn_emitter_from_game_path(psys_rel, _disaster_root, {}, true)
				if em != null:
					if world_mat.size() == 12:
						em.position = MeshBuilder.local_to_transform(world_mat).origin
					if psys_rel.to_lower().ends_with("tornadotop.psys"):
						added_top = true
	if not added_top:
		var top_em := _spawn_emitter("tornadotop", _disaster_root, {}, true)
		if top_em != null:
			top_em.position = Vector3(0.0, 48.0, 0.0)

	# Ground-level swirling dust and debris chunks around the funnel base.
	var base_em := _spawn_emitter("tornado", _disaster_root, {}, true)
	if base_em != null:
		base_em.position = Vector3(0.0, 0.8, 0.0)
	var chunks_em := _spawn_emitter("tornadochunks", _disaster_root, {"range": 0.0}, true)
	if chunks_em != null:
		chunks_em.position = Vector3(0.0, 1.0, 0.0)


func _sync_tornado_position() -> void:
	if _disaster_root == null or _sim == null or _world == null:
		return
	var xz := _sim.events.tornado_xz
	_disaster_root.position = Vector3(xz.x, _world.start_point().y, xz.y)


func _build_earthquake() -> void:
	var lot := _lot_rect()
	var ground_y := _world.start_point().y
	var lot_center := lot.get_center()

	# Place earthquake.json emitters from earthquake.nodes.json (every 3rd point to stay light),
	# shifted so they stay centred on any map's lot (Farmland/City are already 0..200 x -200..0).
	var nodes_path := _import_dir.path_join(_EARTHQUAKE_NODES_REL)
	var placed_from_nodes := false
	if FileAccess.file_exists(nodes_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_path))
		if parsed is Array:
			var raw_points: Array[Vector3] = []
			var pmin := Vector2(INF, INF)
			var pmax := Vector2(-INF, -INF)
			for entry_var: Variant in parsed as Array:
				if not entry_var is Dictionary:
					continue
				var entry := entry_var as Dictionary
				if String(entry.get("kind", "")) != "particles":
					continue
				var world_mat := _parse_matrix(entry.get("world", []))
				if world_mat.size() != 12:
					continue
				var pos := MeshBuilder.local_to_transform(world_mat).origin
				raw_points.append(pos)
				pmin = Vector2(minf(pmin.x, pos.x), minf(pmin.y, pos.z))
				pmax = Vector2(maxf(pmax.x, pos.x), maxf(pmax.y, pos.z))
			if not raw_points.is_empty():
				var src_center := (pmin + pmax) * 0.5
				var shift := lot_center - src_center
				for i in range(0, raw_points.size(), 3):
					var p := raw_points[i]
					var em := _spawn_emitter("earthquake", _disaster_root, {"range": 0.0}, true)
					if em != null:
						em.position = Vector3(p.x + shift.x, ground_y + 0.2, p.z + shift.y)
						placed_from_nodes = true

	# Tile earthquakedust (dark dust clouds) and earthquakecenter (bouncing ground chunks) across the lot.
	var tile_w := lot.size.x / float(_QUAKE_GRID_DIVS)
	var tile_d := lot.size.y / float(_QUAKE_GRID_DIVS)
	var dust_overrides := {
		"range": 0.0,
		"max_particles_high_detail": 70,
		"volume_generator": {
			"particles_per_second": 14.0,
			"emit_offset": Vector3(-tile_w * 0.5, -tile_d * 0.5, 0.0),
			"emit_dimensions": Vector3(tile_w, tile_d, 1.0),
		},
	}
	var chunk_overrides := {
		"range": 0.0,
		"max_particles_high_detail": 80,
		"volume_generator": {
			"particles_per_second": 24.0,
			"emit_offset": Vector3(-tile_w * 0.5, -tile_d * 0.5, 0.0),
			"emit_dimensions": Vector3(tile_w, tile_d, 0.2),
		},
	}
	for gx in _QUAKE_GRID_DIVS:
		for gz in _QUAKE_GRID_DIVS:
			var cx := lot.position.x + (float(gx) + 0.5) * tile_w
			var cz := lot.position.y + (float(gz) + 0.5) * tile_d
			var dust := _spawn_emitter("earthquakedust", _disaster_root, dust_overrides, true)
			if dust != null:
				dust.position = Vector3(cx, ground_y + 0.3, cz)
			var chunks := _spawn_emitter("earthquakecenter", _disaster_root, chunk_overrides, true)
			if chunks != null:
				chunks.position = Vector3(cx, ground_y + 0.2, cz)
			if not placed_from_nodes:
				var quake := _spawn_emitter("earthquake", _disaster_root, {"range": 0.0}, true)
				if quake != null:
					quake.position = Vector3(cx, ground_y + 0.2, cz)

	_update_earthquake_shake()


func _update_earthquake_shake() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var amp := maxf(0.15, _camera.visible_width() * _QUAKE_SHAKE_WIDTH_FRAC)
	var t := _elapsed
	var sx := (sin(t * 41.0) * 0.6 + sin(t * 67.3 + 1.2) * 0.4) * amp
	var sy := (cos(t * 47.0 + 0.7) * 0.6 + sin(t * 73.1 + 2.5) * 0.4) * amp
	_shake_offset = Vector2(sx, sy)
	_camera.h_offset = sx
	_camera.v_offset = sy


func _reset_camera_shake() -> void:
	_shake_offset = Vector2.ZERO
	if _camera != null and is_instance_valid(_camera):
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func _build_hurricane() -> void:
	var lot := _lot_rect()
	var ground_y := _world.start_point().y
	var lot_center := lot.get_center()

	# Load hurricane.glb: its Idle clip sweeps 6 dummy joints across the lot at y~26.
	# Attach storm-cloud shadow discs and hurricane cloud emitters to those moving joints.
	var glb_path := _import_dir.path_join(_HURRICANE_GLB_REL)
	var attached_clouds := false
	if FileAccess.file_exists(glb_path):
		var model := MeshBuilder.load_glb(glb_path)
		if model != null:
			model.name = "HurricaneModel"
			# Farmland/City lot sits around (100, -100); shift on maps with different lot centers.
			model.position = Vector3(lot_center.x - 100.0, ground_y, lot_center.y + 100.0)
			_disaster_root.add_child(model)
			_register_idle_animation(model)
			var cloud_tex := _load_texture(_import_dir.path_join(_HURRICANE_CLOUD_TEX_REL))
			var dummies := model.find_children("JOINT_Dummy*", "Node3D", true, false)
			for idx in dummies.size():
				var dummy := dummies[idx] as Node3D
				if dummy == null:
					continue
				if cloud_tex != null:
					var cloud_disc := _make_hurricane_cloud_disc(cloud_tex)
					cloud_disc.name = "CloudShadow_%d" % idx
					dummy.add_child(cloud_disc)
				var cloud_em := _spawn_emitter("hurricane", dummy, {
					"range": 0.0,
					"default_particle_size": 12.0,
					"max_particles_high_detail": 40,
					"volume_generator": {
						"particles_per_second": 8.0,
						"emit_offset": Vector3(-30.0, -30.0, -2.0),
						"emit_dimensions": Vector3(60.0, 60.0, 4.0),
					},
				}, true)
				if cloud_em != null:
					attached_clouds = true

	if not attached_clouds:
		var fallback_cloud := _spawn_emitter("hurricane", _disaster_root, {
			"range": 0.0,
			"default_particle_size": 12.0,
			"max_particles_high_detail": 120,
			"volume_generator": {
				"particles_per_second": 24.0,
				"emit_offset": Vector3(-lot.size.x * 0.5, -lot.size.y * 0.5, 0.0),
				"emit_dimensions": Vector3(lot.size.x, lot.size.y, 4.0),
			},
		}, true)
		if fallback_cloud != null:
			fallback_cloud.position = Vector3(lot_center.x, ground_y + _HURRICANE_CLOUD_HEIGHT, lot_center.y)

	# Driving diagonal hurricane rain over the whole lot (from hurricane.nodes.json -> Hurricane_Rain.PSYS).
	var rain_psys_rel := "data/particles/Hurricane_Rain.PSYS"
	var hnodes_path := _import_dir.path_join(_HURRICANE_NODES_REL)
	if FileAccess.file_exists(hnodes_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(hnodes_path))
		if parsed is Array:
			for entry_var: Variant in parsed as Array:
				if entry_var is Dictionary and String((entry_var as Dictionary).get("kind", "")) == "particles":
					var p := String((entry_var as Dictionary).get("psys", ""))
					if not p.is_empty():
						rain_psys_rel = p
						break

	var rain_divs := 3
	var tile_w := lot.size.x / float(rain_divs)
	var tile_d := lot.size.y / float(rain_divs)
	var rain_overrides := {
		"range": 0.0,
		"default_lifespan": 2.4,
		"max_particles_high_detail": 180,
		"volume_generator": {
			"particles_per_second": 28.0,
			"emit_count": 2,
			"emit_offset": Vector3(-tile_w * 0.5, -tile_d * 0.5, 0.0),
			"emit_dimensions": Vector3(tile_w, tile_d, 6.0),
		},
		"initial_variance": {
			"color1": Color(0.55, 0.72, 0.90, 1.0),
			"color2": Color(0.85, 0.94, 1.0, 1.0),
		},
	}
	for gx in rain_divs:
		for gz in rain_divs:
			var cx := lot.position.x + (float(gx) + 0.5) * tile_w
			var cz := lot.position.y + (float(gz) + 0.5) * tile_d
			var rain_em := _spawn_emitter_from_game_path(rain_psys_rel, _disaster_root, rain_overrides, true)
			if rain_em != null:
				rain_em.position = Vector3(cx, ground_y + _HURRICANE_RAIN_HEIGHT, cz)

	# Sweeping wind-gust ribbons (objects/wind/wind-a.glb and wind-b.glb).
	_build_wind_gusts(lot, ground_y)


func _build_wind_gusts(lot: Rect2, ground_y: float) -> void:
	var templates: Array[Node3D] = []
	for rel in [_WIND_A_GLB_REL, _WIND_B_GLB_REL]:
		var p := _import_dir.path_join(rel)
		if FileAccess.file_exists(p):
			var t := MeshBuilder.load_glb(p)
			if t != null:
				templates.append(t)
	if templates.is_empty():
		return

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.82, 0.90, 0.98, 0.32)

	for i in _HURRICANE_WIND_COUNT:
		var tmpl := templates[i % templates.size()]
		var gust := tmpl.duplicate() as Node3D
		if gust == null:
			continue
		gust.name = "WindGust_%d" % i
		gust.scale = Vector3(4.5, 1.8, 1.8)
		# Align wind streak with hurricane rain direction (-X, +Z in Godot space).
		gust.rotation = Vector3(0.0, PI * 0.75, 0.0)
		_apply_material_and_no_shadow(gust, mat)
		var gx := _rng.randf_range(lot.position.x, lot.end.x)
		var gz := _rng.randf_range(lot.position.y, lot.end.y)
		var gy := ground_y + _rng.randf_range(3.0, 14.0)
		gust.position = Vector3(gx, gy, gz)
		_disaster_root.add_child(gust)
		_register_idle_animation(gust)
		_wind_gusts.append({
			"node": gust,
			"speed": _HURRICANE_WIND_SPEED * _rng.randf_range(0.75, 1.3),
			"base_y": gy,
			"phase": _rng.randf_range(0.0, TAU),
		})

	for t in templates:
		t.free()


func _advance_wind_gusts(dt: float) -> void:
	if _wind_gusts.is_empty():
		return
	var lot := _lot_rect()
	var dir := Vector2(-1.0, 1.0).normalized()
	for entry in _wind_gusts:
		var gust: Node3D = entry["node"]
		if not is_instance_valid(gust):
			continue
		var spd := float(entry["speed"])
		var pos := gust.position
		pos.x += dir.x * spd * dt
		pos.z += dir.y * spd * dt
		pos.y = float(entry["base_y"]) + sin(_elapsed * 3.0 + float(entry["phase"])) * 0.8
		if pos.x < lot.position.x:
			pos.x += lot.size.x
		elif pos.x > lot.end.x:
			pos.x -= lot.size.x
		if pos.z < lot.position.y:
			pos.z += lot.size.y
		elif pos.z > lot.end.y:
			pos.z -= lot.size.y
		gust.position = pos


func _make_hurricane_cloud_disc(tex: Texture2D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(90.0, 90.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.18, 0.21, 0.26, 0.42)
	quad.material = mat
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _spawn_emitter_from_game_path(game_path: String, parent: Node3D,
		overrides: Dictionary = {}, prewarm: bool = false) -> PsysEmitter:
	var json_path := Scenario.map_game_path(_import_dir, game_path, ".json")
	return _spawn_emitter_at_path(json_path, parent, overrides, prewarm)


func _spawn_emitter(stem: String, parent: Node3D, overrides: Dictionary = {},
		prewarm: bool = false) -> PsysEmitter:
	var json_path := _import_dir.path_join("particles").path_join(stem.to_lower() + ".json")
	return _spawn_emitter_at_path(json_path, parent, overrides, prewarm)


func _spawn_emitter_at_path(json_path: String, parent: Node3D,
		overrides: Dictionary = {}, prewarm: bool = false) -> PsysEmitter:
	if json_path.is_empty() or not FileAccess.file_exists(json_path):
		return null
	var base := _load_psys_settings(json_path)
	if base.is_empty():
		return null
	var settings := _normalize_psys_settings(base, overrides)
	var tex_path := Psys.texture_path(_import_dir, String(settings["source_art"]))
	var texture := _load_texture(tex_path)
	var em := PsysEmitter.new()
	em.name = json_path.get_file().get_basename()
	em.set_seed(_rng.randi())
	em.set_process(false)
	em.setup(settings, texture)
	parent.add_child(em)
	_emitters.append(em)
	if prewarm:
		for _i in _PREWARM_STEPS:
			em.step(_PREWARM_DT)
	return em


func _load_psys_settings(json_path: String) -> Dictionary:
	if _psys_cache.has(json_path):
		return _psys_cache[json_path] as Dictionary
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not parsed is Array:
		return {}
	var settings := Psys.parse(parsed as Array)
	_psys_cache[json_path] = settings
	return settings


func _normalize_psys_settings(base: Dictionary, overrides: Dictionary) -> Dictionary:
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


func _load_texture(tex_path: String) -> Texture2D:
	if tex_path.is_empty() or not FileAccess.file_exists(tex_path):
		return null
	if _tex_cache.has(tex_path):
		return _tex_cache[tex_path] as Texture2D
	var img := Image.load_from_file(tex_path)
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[tex_path] = tex
	return tex


func _register_idle_animation(root: Node) -> void:
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	var clip := String(list[0])
	for cname in list:
		if String(cname).to_lower() == "idle":
			clip = String(cname)
			break
	var anim := ap.get_animation(clip)
	if anim != null and anim.loop_mode == Animation.LOOP_NONE:
		anim.loop_mode = Animation.LOOP_LINEAR
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play(clip)
	ap.seek(0.0, true)
	_anim_players.append(ap)


func _lot_rect() -> Rect2:
	var grid := _session.grid
	var lo := grid.corner_of(Vector2i.ZERO)
	var hi := grid.corner_of(grid.size)
	return Rect2(lo, hi - lo)


static func _hide_lower_lods(node: Node) -> void:
	if node is Node3D and _is_lower_lod(node.name):
		(node as Node3D).visible = false
	for child in node.get_children():
		_hide_lower_lods(child)


static func _is_lower_lod(node_name: String) -> bool:
	var lower := node_name.to_lower()
	var idx := lower.find("lod")
	while idx != -1:
		var next_idx := idx + 3
		if next_idx < lower.length():
			var c := lower.unicode_at(next_idx)
			if c >= 49 and c <= 57:  # '1'..'9'
				return true
		idx = lower.find("lod", idx + 1)
	return false


static func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)


static func _apply_material_and_no_shadow(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_material_and_no_shadow(child, mat)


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
