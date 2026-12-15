# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernBuildModel
extends RefCounted
## What the modern build rail and building card show, read from the same BuildSession / SchoolSim as the
## original build menu: the categories, the buildings in each (grouped into families with a Small / Medium /
## Large choice) and a card of numbers for one building. Placing goes through WorldView.begin_placement.

const STAFF := "staff"
## "Paths" opens the paving and lawn card (ModernPathsWindow) instead of listing buildings.
const PATHS := "paths"
## id, label, icon, catalog groups. "Staff" opens the hire menu and "Paths" the paving card instead
## of listing buildings.
const CATEGORIES: Array[Dictionary] = [
	{"id": "academic", "label": "Academic", "icon": "academic", "groups": ["academic"]},
	{"id": "admin", "label": "Admin", "icon": "admin", "groups": ["administration"]},
	{"id": "athletic", "label": "Athletic", "icon": "athletic", "groups": ["athletic"]},
	{"id": "fun", "label": "Fun", "icon": "fun", "groups": ["entertainment"]},
	{"id": "food", "label": "Food", "icon": "food", "groups": ["food"]},
	{"id": "restrooms", "label": "Restrooms", "icon": "restrooms", "groups": ["restrooms"]},
	{"id": "grounds", "label": "Grounds", "icon": "grounds", "groups": [
		"decorative/trees", "decorative/bushes", "decorative/statues", "decorative/fountains", "decorative/signs",
		"decorative/fences", "decorative/other"]},
	{"id": PATHS, "label": "Paths", "icon": "paths", "groups": []},
	{"id": STAFF, "label": "Staff", "icon": "staff", "groups": []},
]
const _SIZES := ["portable", "standard", "deluxe"]
const _SIZE_LABELS := ["Small", "Medium", "Large"]

var session: BuildSession
var sim: SchoolSim
var _strings: StringTable


func _init(the_session: BuildSession = null, the_sim: SchoolSim = null, import_dir: String = "") -> void:
	session = the_session
	sim = the_sim
	_strings = StringTable.load_from(import_dir, [
		"ui/building_friendly_name_text.json", "ui/decoration_friendly_name_text.json",
		"ui/building_description_text.json", "ui/random_text.json",
	])


## The buildings of category `category_id` as families: {"key", "name", "defs": [BuildingDef, ...]} with the
## defs small to large, in the original menu's order.
func families(category_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if session == null:
		return out
	var by_key := {}
	var add := func(def: BuildingDef) -> void:
		var key := def.icon if not def.icon.is_empty() else def.id
		if not by_key.has(key):
			by_key[key] = {"key": key, "name": "", "defs": [] as Array[BuildingDef]}
			out.append(by_key[key])
		(by_key[key]["defs"] as Array[BuildingDef]).append(def)
	for cat in categories():
		if cat["id"] != category_id:
			continue
		for group: String in cat["groups"]:
			for def in session.catalog.in_group(group):
				if def.category.is_empty() or def.category.to_lower() == category_id:
					add.call(def)
		for def in session.catalog.all():  # a mod's building listed here from another group (Category=)
			if def.category.to_lower() == category_id and not def.group in cat["groups"]:
				add.call(def)
	for family in out:
		var defs: Array[BuildingDef] = family["defs"]
		defs.sort_custom(func(a: BuildingDef, b: BuildingDef) -> bool:
			var left := size_rank(a)
			var right := size_rank(b)
			return left < right if left != right else a.id.nocasecmp_to(b.id) < 0)
		family["name"] = display_name(defs[0])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["defs"][0] as BuildingDef).icon_order < (b["defs"][0] as BuildingDef).icon_order)
	return out


## The rail's tabs: CATEGORIES, plus one before Paths for each new `Category=` a mod's building names.
func categories() -> Array[Dictionary]:
	var out: Array[Dictionary] = CATEGORIES.duplicate()
	if session == null:
		return out
	var ids := out.map(func(c: Dictionary) -> String: return c["id"])
	var at := ids.find(PATHS)
	for def in session.catalog.all():
		var id := def.category.to_lower()
		if id.is_empty() or id in ids:
			continue
		ids.append(id)
		out.insert(at, {"id": id, "label": def.category, "icon": "star", "groups": []})
		at += 1
	return out


static func size_rank(def: BuildingDef) -> int:
	return maxi(_SIZES.find(def.classification_icon.to_lower()), 0)


func display_name(def: BuildingDef) -> String:
	return _strings.lookup(def.friendly_name, def.id) if not def.friendly_name.is_empty() else def.id


## The card for building `def`, belonging to `family` (what `families()` returned):
## name, sizes ([{label, def_id, locked, selected}], empty for a single building), cost, upkeep, seats, needs,
## description, `locked` (names of the buildings still to build first) and `can_place`.
func card(def: BuildingDef, family: Dictionary) -> Dictionary:
	var missing := PackedStringArray()
	if session != null and session.unlocks_enforced:
		for required in session.missing_prerequisites(def):
			missing.append(display_name(required))
	var sizes: Array[Dictionary] = []
	var defs: Array[BuildingDef] = family.get("defs", [] as Array[BuildingDef])
	if defs.size() > 1:
		for other in defs:
			sizes.append({
				"label": _SIZE_LABELS[size_rank(other)], "def_id": other.id, "selected": other == def,
				"locked": session != null and session.unlocks_enforced and not session.missing_prerequisites(other).is_empty(),
			})
	var seats := sim.seats(def) if sim != null and not def.is_decoration else 0
	var needs := "-"
	if def.max_staff > 0:
		needs = "%d staff" % def.max_staff
	return {
		"def_id": def.id, "name": display_name(def), "sizes": sizes, "cost": def.cost, "upkeep": def.operating_cost,
		"seats": seats, "needs": needs, "description": description(def), "locked": missing, "subject": def.subject,
		"can_place": missing.is_empty(),
	}


func description(def: BuildingDef) -> String:
	var key := def.description
	if key.is_empty() and not def.friendly_name.is_empty():
		key = def.friendly_name.trim_suffix("_Name") + "_Desc"
	return _strings.lookup(key, "\n").strip_edges() if not key.is_empty() else ""
