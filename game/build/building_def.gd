class_name BuildingDef
extends RefCounted
## Data definition for a single buildable building or decoration loaded from imported KvText JSON.

## Section name from the source INI/JSON (e.g. "Art_Large", "Tree1").
var id := ""
## Catalog group (e.g. "academic" or "decorative/trees").
var group := ""
## True for entries under buildings/decorative/*.json; false for buildings/*.json.
var is_decoration := false
## Unique identifier referenced by prerequisites and scripts (empty for decorations).
var unique_name := ""
## Building category/type string (e.g. "Academic").
var type := ""
## Display name or string-table key, stored as given in the source data.
var friendly_name := ""
## Description text or string-table key, stored as given in the source data.
var description := ""
## Construction cost in dollars.
var cost := 0
## Ongoing operating cost per cycle.
var operating_cost := 0
## Stat bonuses keyed by "academic", "athletic", "discipline", "entertainment", and "star_rating".
var bonuses: Dictionary = {
	"academic": 0.0,
	"athletic": 0.0,
	"discipline": 0.0,
	"entertainment": 0.0,
	"star_rating": 0.0,
}
## Decay rate (from DecayRate for buildings or Decay for decorations).
var decay := 0.0
## Influence radius (used by decorations).
var range_of_influence := 0.0
## Whether the building starts locked until prerequisites are met.
var locked := false
## Lock rule kind (e.g. "prereq", "none").
var lock_type := ""
## Trimmed prerequisite values parsed from comma-separated LockValue.
var lock_values := PackedStringArray()
## Maximum staff assignable to this building.
var max_staff := 0
## Icon identifier (IconName or CategoryIconName).
var icon := ""
## Classification badge icon identifier (e.g. "deluxe").
var classification_icon := ""
## Sort order within its build-menu category.
var icon_order := 0
## Game-relative exterior mesh path (MeshExterior for buildings, Mesh for decorations).
var mesh_exterior := ""
## Game-relative interior mesh path, or "" if none.
var mesh_interior := ""
## Render sprite name for UI previews.
var sprite_name := ""
## Every key-value pair from the section, with keys lowercased.
var raw: Dictionary = {}
## Mod keys (wiki: Mod-Format). `Seats=`: student seats, for a model without seat points (-1: count them).
var seats := -1
## `Footprint=w,d` in metres: the ground a model without a footprint box covers, centred on its origin.
var footprint_size := Vector2.ZERO
## `Subject=`: the class taught in this classroom (its gains: simulation.json [SUBJECTS]).
var subject := ""
## `Category=`: the modern rail tab it is listed under, instead of its group's (a new name adds a tab).
var category := ""


## Builds a BuildingDef from a KvText section name, group, decoration flag, and [[key, value], ...] pairs.
static func from_pairs(section_id: String, def_group: String, decoration: bool, pairs: Array) -> BuildingDef:
	var def := BuildingDef.new()
	def.id = section_id.strip_edges()
	def.group = def_group
	def.is_decoration = decoration

	var kv: Dictionary = {}
	for pair_var: Variant in pairs:
		if not pair_var is Array or (pair_var as Array).size() < 2:
			continue
		var pair := pair_var as Array
		if pair[0] is String and pair[1] is String:
			var key_lower := String(pair[0]).strip_edges().to_lower()
			kv[key_lower] = String(pair[1])
	def.raw = kv

	def.unique_name = String(kv.get("uniquename", ""))
	def.type = String(kv.get("type", ""))
	def.friendly_name = String(kv.get("friendlyname", ""))
	def.description = String(kv.get("description", ""))
	def.cost = parse_int(String(kv.get("cost", "")))
	def.operating_cost = parse_int(String(kv.get("operatingcost", "")))
	def.bonuses = {
		"academic": parse_float(String(kv.get("academicbonus", ""))),
		"athletic": parse_float(String(kv.get("athleticbonus", ""))),
		"discipline": parse_float(String(kv.get("disciplinebonus", ""))),
		"entertainment": parse_float(String(kv.get("entertainmentbonus", ""))),
		"star_rating": parse_float(String(kv.get("starratingbonus", ""))),
	}
	if kv.has("decayrate"):
		def.decay = parse_float(String(kv["decayrate"]))
	elif kv.has("decay"):
		def.decay = parse_float(String(kv["decay"]))
	def.range_of_influence = parse_float(String(kv.get("rangeofinfluence", "")))
	def.locked = _parse_bool(String(kv.get("locked", "")))
	def.lock_type = String(kv.get("locktype", ""))
	def.lock_values = _parse_lock_values(String(kv.get("lockvalue", "")))
	def.max_staff = parse_int(String(kv.get("maxstaff", "")))
	if kv.has("iconname"):
		def.icon = String(kv["iconname"])
	elif kv.has("categoryiconname"):
		def.icon = String(kv["categoryiconname"])
	def.classification_icon = String(kv.get("classificationiconname", ""))
	def.icon_order = parse_int(String(kv.get("iconorder", "")))
	if decoration:
		def.mesh_exterior = String(kv.get("mesh", ""))
	else:
		def.mesh_exterior = String(kv.get("meshexterior", ""))
	def.mesh_interior = String(kv.get("meshinterior", ""))
	def.sprite_name = String(kv.get("spritenameofrender", ""))
	if kv.has("seats"):
		def.seats = maxi(parse_int(String(kv["seats"])), 0)
	var size := String(kv.get("footprint", "")).split(",")
	if size.size() == 2:
		def.footprint_size = Vector2(maxf(parse_float(size[0]), 1.0), maxf(parse_float(size[1]), 1.0))
	def.subject = String(kv.get("subject", "")).strip_edges()
	def.category = String(kv.get("category", "")).strip_edges()
	return def


## Parses an INI number such as ".0024", "5.0f" or "5.0f;" into a float.
static func parse_float(value: String) -> float:
	var s := value.strip_edges()
	while s.ends_with(";"):
		s = s.left(s.length() - 1).strip_edges()
	if s.ends_with("f") or s.ends_with("F"):
		s = s.left(s.length() - 1).strip_edges()
	return s.to_float()


## Parses an INI number into an int, truncating a fractional value.
static func parse_int(value: String) -> int:
	var s := value.strip_edges()
	if s.is_empty():
		return 0
	if s.is_valid_int():
		return s.to_int()
	return int(parse_float(s))


static func _parse_bool(value: String) -> bool:
	var s := value.strip_edges().to_lower()
	return s == "1" or s == "true"


static func _parse_lock_values(value: String) -> PackedStringArray:
	var out := PackedStringArray()
	var trimmed := value.strip_edges()
	if trimmed.is_empty() or trimmed.to_lower() == "none":
		return out
	for part: String in trimmed.split(","):
		var item := part.strip_edges()
		if not item.is_empty() and item.to_lower() != "none":
			out.append(item)
	return out
