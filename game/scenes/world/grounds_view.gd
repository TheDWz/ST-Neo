class_name GroundsView
extends Node3D
## Renders worn path trash decals (via GroundTiles), dirty/filthy decoration states (clips,
## sub-nodes, or weathered tint), and falling dirty/filthy tree leaf particles under World.

const _DIRTY_TINT := Color(0.76, 0.72, 0.60, 1.0)
const _FILTHY_TINT := Color(0.54, 0.48, 0.38, 1.0)
const _MAX_LEAF_EMITTERS_PER_TREE := 2

var _import_dir := ""
var _session: BuildSession = null
var _sim: SchoolSim = null
var _rng := RandomNumberGenerator.new()

var _deco_tier: Dictionary = {}  # building id (int) -> "clean"|"dirty"|"filthy"
var _tinted: Dictionary = {}  # building id (int) -> true (surface overrides applied)
var _leaf_emitters: Dictionary = {}  # building id (int) -> Array[PsysEmitter]
var _nodes_cache: Dictionary = {}  # nodes.json path -> Array


func _ready() -> void:
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()


## Connects to `sim.grounds` and `session` and syncs all existing paths and decorations.
func setup(import_dir: String, session: BuildSession, sim: SchoolSim, seed_value: int = 1) -> void:
	clear()
	_import_dir = _resolve_path(import_dir)
	_session = session
	_sim = sim
	_rng.seed = seed_value

	if _sim != null:
		_sim.grounds.paths_updated.connect(_on_paths_updated)
		_sim.grounds.decoration_changed.connect(_on_decoration_changed)
	if _session != null:
		_session.placed.connect(_on_placed)
		_session.removed.connect(_on_removed)
	sync_all()


## Disconnects signals and frees all active falling-leaf particle emitters.
func clear() -> void:
	if _sim != null:
		if _sim.grounds.paths_updated.is_connected(_on_paths_updated):
			_sim.grounds.paths_updated.disconnect(_on_paths_updated)
		if _sim.grounds.decoration_changed.is_connected(_on_decoration_changed):
			_sim.grounds.decoration_changed.disconnect(_on_decoration_changed)
	if _session != null:
		if _session.placed.is_connected(_on_placed):
			_session.placed.disconnect(_on_placed)
		if _session.removed.is_connected(_on_removed):
			_session.removed.disconnect(_on_removed)
	for id_var: Variant in _leaf_emitters.keys():
		_clear_leaf_emitters(int(id_var))
	_leaf_emitters.clear()
	_deco_tier.clear()
	_tinted.clear()
	_nodes_cache.clear()
	_session = null
	_sim = null


## Advances active falling-leaf particle emitters by `dt` game seconds.
func advance(dt: float) -> void:
	if dt <= 0.0:
		return
	for list_var: Variant in _leaf_emitters.values():
		for em: PsysEmitter in list_var as Array:
			if is_instance_valid(em):
				em.step(dt)


## Reconciles path decals and every placed decoration's visual tier right now.
func sync_all() -> void:
	_on_paths_updated()
	if _sim == null or _session == null:
		return
	for id: int in _sim.grounds.decoration_ids():
		_apply_decoration_state(id, _sim.grounds.decoration_condition(id), true)


## Last visual tier applied to placed decoration `id` ("clean", "dirty", "filthy", or "").
func decoration_tier(id: int) -> String:
	return String(_deco_tier.get(id, ""))


## Number of active dirty/filthy falling-leaf particle emitters on placed decoration `id`.
func leaf_emitter_count(id: int) -> int:
	if not _leaf_emitters.has(id):
		return 0
	return (_leaf_emitters[id] as Array).size()


func _on_paths_updated() -> void:
	if _sim == null or _session == null or _session.ground == null:
		return
	_session.ground.set_path_conditions(_sim.grounds.path_conditions())


func _on_decoration_changed(id: int, cond: float) -> void:
	_apply_decoration_state(id, cond, false)


func _on_placed(id: int) -> void:
	if _sim == null or _session == null:
		return
	var def := _session.def_of(id)
	if def != null and def.is_decoration:
		_apply_decoration_state(id, _sim.grounds.decoration_condition(id), true)


func _on_removed(id: int, _refund: int) -> void:
	_clear_leaf_emitters(id)
	_deco_tier.erase(id)
	_tinted.erase(id)


func _apply_decoration_state(id: int, cond: float, force: bool) -> void:
	if _session == null:
		return
	var tier := GroundsKeeping.tier_for(cond)
	if not force and String(_deco_tier.get(id, "")) == tier:
		return
	var node := _session.node_of(id)
	var def := _session.def_of(id)
	if node == null or def == null:
		return
	_deco_tier[id] = tier

	var used_clip := _pose_tier_clip(node, tier)
	var used_nodes := false
	if not used_clip:
		used_nodes = _toggle_dirty_subnodes(node, tier)
	if not used_clip and not used_nodes:
		_apply_tint(id, node, tier)

	_sync_leaf_particles(id, def, node, tier)


# Poses Clean / Dirty / Filthy clips at their end frame (matching World.pose_attachment).
# Returns true when the mesh carries a matching clip for `tier` (or has Dirty/Filthy clips at all).
static func _pose_tier_clip(node: Node, tier: String) -> bool:
	var ap := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return false
	var list := ap.get_animation_list()
	if list.is_empty():
		return false
	var by_lower := {}
	for cname in list:
		by_lower[String(cname).to_lower()] = String(cname)
	var has_wear_clips := by_lower.has("dirty") or by_lower.has("filthy")
	if not has_wear_clips:
		return false
	var chosen := ""
	if by_lower.has(tier):
		chosen = String(by_lower[tier])
	elif tier == "filthy" and by_lower.has("dirty"):
		chosen = String(by_lower["dirty"])
	elif by_lower.has("clean"):
		chosen = String(by_lower["clean"])
	if chosen.is_empty():
		return false
	var anim := ap.get_animation(chosen)
	ap.play(chosen)
	ap.seek(anim.length if anim != null else 0.0, true)
	ap.pause()
	return true


# Fallback for meshes without Clean/Dirty/Filthy clips that carry dirty/filth/dead sub-nodes.
static func _toggle_dirty_subnodes(root: Node, tier: String) -> bool:
	var dirty_nodes: Array[Node3D] = []
	var filthy_nodes: Array[Node3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != root and cur is Node3D:
			var lower := cur.name.to_lower()
			if lower.contains("filth") or lower.contains("dead"):
				filthy_nodes.append(cur as Node3D)
			elif lower.contains("dirty"):
				dirty_nodes.append(cur as Node3D)
		for child in cur.get_children():
			stack.append(child)
	if dirty_nodes.is_empty() and filthy_nodes.is_empty():
		return false
	for n in dirty_nodes:
		n.visible = (tier == "dirty") or (tier == "filthy" and filthy_nodes.is_empty())
	for n in filthy_nodes:
		n.visible = (tier == "filthy")
	return true


# Subtle weathered tint for bushes and non-animated decorations (cleared on clean).
func _apply_tint(id: int, root: Node, tier: String) -> void:
	if tier == "clean":
		if _tinted.has(id):
			_clear_surface_overrides(root)
			_tinted.erase(id)
		return
	var tint := _DIRTY_TINT if tier == "dirty" else _FILTHY_TINT
	_tint_meshes(root, tint)
	_tinted[id] = true


static func _clear_surface_overrides(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, null)
	for child in root.get_children():
		_clear_surface_overrides(child)


static func _tint_meshes(root: Node, tint: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(s)
				if base is StandardMaterial3D:
					var dup := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.albedo_color = (base as StandardMaterial3D).albedo_color * tint
					mi.set_surface_override_material(s, dup)
	for child in root.get_children():
		_tint_meshes(child, tint)


func _sync_leaf_particles(id: int, def: BuildingDef, node: Node3D, tier: String) -> void:
	_clear_leaf_emitters(id)
	if tier == "clean" or _import_dir.is_empty() or def.mesh_exterior.is_empty():
		return
	var glb := BuildingCatalog.glb_path(_import_dir, def.mesh_exterior)
	if glb.is_empty():
		return
	var entries := _read_nodes(glb.get_basename() + ".nodes.json")
	if entries.is_empty():
		return
	var emitters: Array[PsysEmitter] = []
	for entry_var: Variant in entries:
		if emitters.size() >= _MAX_LEAF_EMITTERS_PER_TREE:
			break
		if not entry_var is Dictionary:
			continue
		var entry := entry_var as Dictionary
		if String(entry.get("kind", "")) != "particles":
			continue
		var psys_rel := String(entry.get("psys", ""))
		var lower := psys_rel.to_lower()
		var matches := (tier == "dirty" and lower.contains("dirty")) \
				or (tier == "filthy" and (lower.contains("filthy") or lower.contains("dead")))
		if not matches:
			continue
		var json_path := Scenario.map_game_path(_import_dir, psys_rel, ".json")
		if json_path.is_empty() or not FileAccess.file_exists(json_path):
			continue
		var raw: Variant = entry.get("world", [])
		if not raw is Array or (raw as Array).size() != 12:
			continue
		var em := Psys.create_emitter(_import_dir, json_path, {"range": 0.0}, true, _rng)
		if em == null:
			continue
		em.transform = node.transform * MeshBuilder.local_to_transform(PackedFloat32Array(raw as Array))
		add_child(em)
		emitters.append(em)
	if not emitters.is_empty():
		_leaf_emitters[id] = emitters


func _clear_leaf_emitters(id: int) -> void:
	if not _leaf_emitters.has(id):
		return
	for em: PsysEmitter in _leaf_emitters[id] as Array:
		if is_instance_valid(em):
			if em.get_parent() != null:
				em.get_parent().remove_child(em)
			em.free()
	_leaf_emitters.erase(id)


func _read_nodes(nodes_path: String) -> Array:
	if _nodes_cache.has(nodes_path):
		return _nodes_cache[nodes_path] as Array
	var out: Array = []
	if FileAccess.file_exists(nodes_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nodes_path))
		if parsed is Array:
			out = parsed as Array
	_nodes_cache[nodes_path] = out
	return out


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
