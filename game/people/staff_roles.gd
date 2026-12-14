class_name StaffRoles
extends RefCounted
## The jobs staff can do: each staff PersonType's `role`. The original's types are their own role; a mod's new type
## picks one with `Role=` in people/staff.json (wiki: Mod-Format). The hire window gives each new type a tab.

## Every job, as the original data spells it (Food is lunch, Maintainance is maintenance).
const ALL: Array[String] = ["Teacher", "Coach", "Food", "Maintainance", "Janitor", "Landscaper", "Nurse", "Principal"]
## The jobs the hire menu offers, in its order.
const HIREABLE: Array[String] = ["Teacher", "Coach", "Food", "Maintainance", "Janitor", "Landscaper"]
const _ALIASES := {"lunch": "Food", "cook": "Food", "maintenance": "Maintainance"}


## `name` as one of ALL (any case; "lunch", "cook" and "maintenance" work too), or `name` unchanged when it is none.
static func normalize(name: String) -> String:
	var key := name.strip_edges().to_lower()
	if _ALIASES.has(key):
		return _ALIASES[key]
	for role in ALL:
		if role.to_lower() == key:
			return role
	return name.strip_edges()


## The staff types a mod added as new jobs (their Type is none of the original's), hireable unless their role is
## Nurse or Principal, in catalog order.
static func extra_jobs(catalog: PeopleCatalog) -> PackedStringArray:
	var out := PackedStringArray()
	if catalog == null:
		return out
	for t: PersonType in catalog.staff():
		if not t.type in ALL and t.role in HIREABLE and not t.type in out:
			out.append(t.type)
	return out
