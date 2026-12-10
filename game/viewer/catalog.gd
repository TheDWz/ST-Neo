class_name Catalog
extends RefCounted
## Scans an imported asset directory for .glb models and enriches them with
## building/decoration INI metadata (friendly names, cost, build sprites).

const _FRIENDLY_NAME_FILES: PackedStringArray = [
	"ui/building_friendly_name_text.json",
	"ui/decoration_friendly_name_text.json",
]

const _MESH_KEYS: PackedStringArray = ["meshexterior", "meshinterior", "mesh"]


## Scans import_dir recursively for every .glb file, sorted by path.
## Each entry has keys: glb, group, title, cost, sprite, section.
static func scan(import_dir: String) -> Array[Dictionary]:
	var root := _resolve_path(import_dir)
	var rel_glbs := PackedStringArray()
	if not root.is_empty() and DirAccess.dir_exists_absolute(root):
		_collect_glbs(root, "", rel_glbs)
	rel_glbs.sort()

	var ini_links := _load_ini_links(root)
	var entries: Array[Dictionary] = []
	for rel in rel_glbs:
		var abs_path := root.path_join(rel)
		var group := _group_for(rel)
		var fallback_title := rel.get_file().get_basename()
		var title := fallback_title
		var cost := -1
		var sprite := ""
		var section := ""

		if ini_links.has(rel):
			var info: Dictionary = ini_links[rel]
			var info_title: String = info["title"]
			var is_interior: bool = info["is_interior"]
			if not info_title.is_empty():
				title = info_title
			elif is_interior:
				title = fallback_title + " (interior)"
			cost = info["cost"]
			sprite = info["sprite"]
			section = info["section"]

		entries.append({
			"glb": abs_path,
			"group": group,
			"title": title,
			"cost": cost,
			"sprite": sprite,
			"section": section,
		})
	return entries


## Returns INI-referenced mesh paths (relative .glb paths) that do not exist under import_dir.
static func missing_meshes(import_dir: String) -> PackedStringArray:
	var root := _resolve_path(import_dir)
	var ini_links := _load_ini_links(root)
	var missing := PackedStringArray()
	for rel: String in ini_links:
		if not FileAccess.file_exists(root.path_join(rel)):
			missing.append(rel)
	missing.sort()
	return missing


static func _load_ini_links(root: String) -> Dictionary:
	var links: Dictionary = {}
	if root.is_empty() or not DirAccess.dir_exists_absolute(root):
		return links

	var strings := _load_friendly_names(root)
	var ini_paths := _list_ini_jsons(root)

	for path in ini_paths:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Array:
			continue
		for item: Variant in parsed as Array:
			if not item is Array or (item as Array).size() < 2:
				continue
			var sec_arr := item as Array
			var section_name := String(sec_arr[0])
			var pairs: Variant = sec_arr[1]
			if not pairs is Array:
				continue

			var kv: Dictionary = {}
			for pair: Variant in pairs as Array:
				if pair is Array and (pair as Array).size() >= 2:
					var k := String((pair as Array)[0]).to_lower()
					var v := String((pair as Array)[1])
					# Later non-empty duplicate wins (Entertainment.ini lists MiniGolf then GoCart).
					if not kv.has(k) or not v.is_empty():
						kv[k] = v

			var friendly_raw := String(kv.get("friendlyname", ""))
			var base_title := String(strings.get(friendly_raw, friendly_raw))
			var cost := -1
			var cost_raw := String(kv.get("cost", "")).strip_edges()
			if cost_raw.is_valid_int():
				cost = int(cost_raw)
			var sprite := String(kv.get("spritenameofrender", ""))

			for mesh_key: String in _MESH_KEYS:
				if not kv.has(mesh_key):
					continue
				var rel_glb := _map_mesh_path(String(kv[mesh_key]))
				if rel_glb.is_empty() or links.has(rel_glb):
					continue
				var is_interior: bool = mesh_key == "meshinterior"
				var title := base_title
				if is_interior and not title.is_empty():
					title += " (interior)"
				links[rel_glb] = {
					"title": title,
					"is_interior": is_interior,
					"cost": cost,
					"sprite": sprite,
					"section": section_name,
				}
	return links


static func _load_friendly_names(root: String) -> Dictionary:
	var out: Dictionary = {}
	for rel in _FRIENDLY_NAME_FILES:
		var full := root.path_join(rel)
		if not FileAccess.file_exists(full):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
		if not parsed is Dictionary:
			continue
		var table: Variant = (parsed as Dictionary).get("strings")
		if not table is Dictionary:
			continue
		for key: Variant in table as Dictionary:
			out[String(key)] = String((table as Dictionary)[key])
	return out


static func _list_ini_jsons(root: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub in ["buildings", "buildings/decorative"]:
		var dir_path := root.path_join(sub)
		if not DirAccess.dir_exists_absolute(dir_path):
			continue
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		var names := PackedStringArray()
		for fname in dir.get_files():
			if fname.to_lower().ends_with(".json"):
				names.append(fname)
		names.sort()
		for fname in names:
			out.append(dir_path.path_join(fname))
	return out


static func _collect_glbs(abs_dir: String, rel_prefix: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	for fname in dir.get_files():
		if fname.to_lower().ends_with(".glb"):
			var rel := fname if rel_prefix.is_empty() else rel_prefix + "/" + fname
			out.append(rel)
	for sub in dir.get_directories():
		var next_prefix := sub if rel_prefix.is_empty() else rel_prefix + "/" + sub
		_collect_glbs(abs_dir.path_join(sub), next_prefix, out)


static func _map_mesh_path(raw: String) -> String:
	var norm := raw.strip_edges().replace("\\", "/").to_lower()
	if norm.is_empty():
		return ""
	if norm.begins_with("data/"):
		norm = norm.substr(5)
	var dot := norm.rfind(".")
	var slash := norm.rfind("/")
	if dot > slash:
		return norm.substr(0, dot) + ".glb"
	return norm + ".glb"


static func _group_for(rel_path: String) -> String:
	var parts := rel_path.split("/")
	if parts.size() <= 1:
		return ""
	var dir_count := mini(parts.size() - 1, 2)
	return "/".join(parts.slice(0, dir_count))


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
