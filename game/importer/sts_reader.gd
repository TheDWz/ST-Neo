# SPDX-License-Identifier: GPL-3.0-or-later
class_name StsReader
extends RefCounted
## Reads the original's saved games (.sts) into plain lists: docs/formats.md, "Save files (.sts)".
## Strict: every byte is walked as the spec lays it out, and anything unexpected fails the whole file.
## Only the fields ST-Neo uses are kept; the rest (animations, paths, action points, emoticons) is skipped.
## to_state() turns that into our own save state once its level is loaded (docs/saves.md, "From .sts").

## Empty tile in [PATH_DATA] (unpainted grass).
const NO_TILE := 0xFF
## [PATH_DATA] tile types: 0-15 are the paths menu's walkway styles, 16-23 its eight lawn swatches in menu order
## (grass1, flowers1, flowers01, flowers01a-e; docs/comments.md's ground groups 16-23).
const GRASS_TILE := 16
const LAST_TILE := 23
## Student type by the tag before each [STUDENT_ENTRY], matched on trait ranges (docs/formats.md). 3 never occurs.
const STUDENT_TYPES := {1: "MaleNormal", 2: "FemaleNormal", 4: "MaleNerd", 5: "Jock1", 6: "Cheerleader1",
		7: "Rocker1", 8: "Snob1", 9: "Bully1"}
## Staff Type by role id; the saved type name's trailing number picks among several (Teacher3, Lunch Lady2).
const STAFF_TYPES := {11: "Principal", 12: "Teacher", 13: "Coach", 14: "Janitor", 15: "Food", 16: "Maintainance",
		17: "Landscaper"}

var _b: PackedByteArray
var _p := 0
var _error := ""


## {scenario, save_ver, money, sim_time, day, challenge_ini, structures, staff, students, decorations, paths},
## or {} after push_error() for a file that isn't a save as the spec describes it. Each list holds the records
## in file order; `paths` holds only painted tiles, [x, y, tile_type, condition].
static func read(bytes: PackedByteArray) -> Dictionary:
	var r := StsReader.new()
	r._b = bytes
	var out := r._file()
	if r._error.is_empty() and r._p != bytes.size():
		r._fail("%d bytes after [END_SIM_SAVE]" % (bytes.size() - r._p))
	if not r._error.is_empty():
		push_error("StsReader: %s (at byte %d)" % [r._error, r._p])
		return {}
	return out


static func read_file(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_error("StsReader: can't read %s" % path)
		return {}
	return read(bytes)


## The unique name of the level whose scenario `sts` was saved on, or "" if this import has none.
static func level_of(sts: Dictionary, import_dir: String) -> String:
	var want := String(sts["scenario"]).get_file().get_basename().to_lower()
	for lvl in Scenario.levels(import_dir):
		if String(lvl["scenario_path"]).get_file().get_basename().to_lower() == want:
			return String(lvl["unique_name"])
	return ""


## Writes `sts` (a read() result) as the save `save_name` in `folder` (SaveGame.dir when ""), ready for Load Game.
## The state holds the reader's lists; WorldView.load_game() turns them into the school with to_state().
static func save_as(sts: Dictionary, save_name: String, import_dir: String, folder := "") -> Error:
	var level := level_of(sts, import_dir)
	if level.is_empty():
		return ERR_FILE_NOT_FOUND
	return SaveGame.save(save_name, level, int(sts["day"]), int(sts["money"]), (sts["students"] as Array).size(),
			{"sts": sts}, folder)


## Our save state {session, sim, crowd} for `sts`, built on the freshly loaded level that `session`, `sim` and
## `crowd` hold: whatever the .sts lacks keeps the value that fresh level has. {} after push_error() if a building,
## decoration, person type or ground tile is unknown to this import. A challenge start (`cash` >= 0) takes the
## school but sets day 0, sim time 0 and that money; the buildings keep their ages (docs/challenges.md).
static func to_state(sts: Dictionary, session: BuildSession, sim: SchoolSim, crowd: Crowd, cash := -1) -> Dictionary:
	# Copies: some holders' to_dict() share arrays with their live state, which from_dict() then clears.
	var s := session.to_dict().duplicate(true)
	var m := sim.to_dict().duplicate(true)
	var c := crowd.to_dict().duplicate(true)
	var clock: Dictionary = s["clock"]
	var challenge := cash >= 0
	var total := 0.0 if challenge else float(sts["sim_time"])
	var day := 0 if challenge else int(sts["day"])
	clock["day"] = day
	clock["time_of_day"] = fposmod(total, session.clock.day_length)
	clock["total_seconds"] = total
	clock["started"] = day > 0 or not (sts["structures"] as Array).is_empty()
	s["ledger"] = {"money": cash if challenge else int(sts["money"]), "entries": []}
	s["quiet_day0_end"] = challenge and not (sts["structures"] as Array).is_empty()

	# Buildings, then decorations, take lot ids 1, 2, ... in file order, as placing them would. Each holds the free
	# cells under it: the original sets fences and lamps on cell edges, where neighbours share cells, and its lot can
	# reach past ours (Beach, m002); those cells stay with the first holder, or the map.
	var grid := LotGrid.for_world(session.world)
	var held := {}
	var taken := {}  # cell -> true once an object holds it
	var apron := {}  # cell -> true on a building's walkway: its path tiles are the apron's, not painted ones
	var placed := []
	var repaired := {}
	var damage := {}
	var decos := {}
	for e: Dictionary in sts["structures"] + sts["decorations"]:
		var def := session.catalog.by_unique_name(String(e["name"]))
		if def == null:  # decorations have no UniqueName: the save names their section
			def = session.catalog.get_def(String(e["name"]))
		if def == null:
			push_error("StsReader: this import has no building %s" % e["name"])
			return {}
		var at := _placement(e, def, session)
		var id := placed.size() + 1
		var cells := []
		for cell: Vector2i in session.held_cells(def, at["cell"], at["rot"]):
			if grid.state(cell) == LotGrid.FREE and not taken.has(cell):
				taken[cell] = true
				cells.append(cell.y * grid.size.x + cell.x)
		if not def.is_decoration:
			for cell: Vector2i in session.apron_cells(def, at["cell"], at["rot"]):
				apron[cell] = true
		held[str(id)] = cells
		var age := float(e["age"])
		placed.append({"id": id, "def": def.id, "cell": [at["cell"].x, at["cell"].y], "rot": at["rot"],
				"built_at": total - age})
		var cond := clampf(float(e["condition"]), 0.0, 1.0)
		if def.is_decoration:
			decos[str(id)] = cond  # fences and walls that never wear keep theirs too, often 0 (docs/star_rating.md)
		elif def.decay > 0.0:
			# SchoolSim.condition(): 1 - decay x (age - repaired_at), floored at WORN_OUT, minus disaster damage.
			repaired[str(id)] = age - (1.0 - maxf(cond, Ledger.WORN_OUT)) / def.decay
			damage[str(id)] = maxf(Ledger.WORN_OUT - cond, 0.0)
		else:
			damage[str(id)] = 1.0 - cond
	s["grid"] = {"size": [grid.size.x, grid.size.y], "next_id": placed.size() + 1, "held": held}
	s["placed"] = placed
	m["repaired_at"] = repaired
	m["damage"] = damage
	m["grounds"]["decorations"] = decos

	# Painted tiles on the lot, except paths under objects: the original lays path under every building, and ours
	# keep buildings off paths. Lawns stay under trees, as ours allow.
	var tiles := []
	var conds := []
	for t: Array in sts["paths"]:
		var cell := grid.cell_at(Vector2(float(t[0]) + 0.5, -float(t[1]) - 0.5))  # file (x, y) is Godot (x, -z)
		var tile := int(t[2])
		if tile > LAST_TILE:
			push_error("StsReader: unknown ground tile %d" % tile)
			return {}
		if grid.state(cell) != LotGrid.FREE or (tile < GRASS_TILE and (taken.has(cell) or apron.has(cell))):
			continue
		if tile < GRASS_TILE:
			tiles.append([cell.x, cell.y, GroundTiles.PATH, tile])
			conds.append([cell.x, cell.y, float(t[3])])
		else:  # shortcut: we paint one grass and one flower swatch; the other six lawns show as flowers
			tiles.append([cell.x, cell.y, GroundTiles.GRASS if tile == GRASS_TILE else GroundTiles.FLOWERS, 0])
	s["ground"] = {"tiles": tiles, "conds": conds}
	m["grounds"]["paths"] = conds.duplicate(true)

	# People get our own ids; everything the .sts lacks is what a fresh Person holds (docs/saves.md).
	var students := []
	var staff := []
	var spots := []
	for e: Dictionary in sts["staff"] + sts["students"]:
		var p := Person.new()
		p.id = students.size() + staff.size() + 1
		p.name = String(e["name"])
		p.is_staff = e.has("role")
		p.type = _staff_type(e, sim.people) if p.is_staff else sim.people.get_type(STUDENT_TYPES.get(int(e["tag"]), ""))
		if p.type == null:
			push_error("StsReader: this import has no person type for %s" % p.name)
			return {}
		if p.is_staff:
			p.skill = int(e["skill"])
			p.fun = int(e["fun"])
			p.strictness = int(e["strictness"])
			p.salary = roundi(float(e["salary"]))
			staff.append(p.to_dict())
		else:
			p.traits = PackedInt32Array((e["traits"] as Array).map(func(v: Variant) -> int: return int(v)))
			for stat: String in ["obedience", "academics", "athletics", "happiness", "hunger", "bladder"]:
				p.set(stat, float(e[stat]))
			p.illness = int(e["illness"])
			students.append(p.to_dict())
		var xf: Array = e["xform"]
		spots.append({"id": p.id, "x": float(xf[9]), "z": -float(xf[10]), "state": PersonView.State.IDLE,
				"room": 0, "wait": 0.0})
	m["students"] = students
	m["staff"] = staff
	m["next_id"] = students.size() + staff.size() + 1
	c["people"] = spots
	return {"session": s, "sim": m, "crowd": c}


# The cell and quarter turn that BuildSession.plan() turns into the saved transform: the turn from the
# transform's heading, the cell from where plan() would put the origin for cell (0, 0).
static func _placement(e: Dictionary, def: BuildingDef, session: BuildSession) -> Dictionary:
	var xf := MeshBuilder.local_to_transform(PackedFloat32Array(e["xform"]))
	var x_axis := xf.basis.x
	var rot := posmod(roundi(atan2(x_axis.z, x_axis.x) / (PI * 0.5)), 4)  # plan() turns by -90 degrees per step
	var zero: Vector3 = session.plan(def, Vector2i.ZERO, rot)["transform"].origin
	var cell := Vector2i(((Vector2(xf.origin.x, xf.origin.z) - Vector2(zero.x, zero.z))).round())
	return {"cell": cell, "rot": rot}


static func _staff_type(e: Dictionary, people: PeopleCatalog) -> PersonType:
	var choices := people.staff_of_type(STAFF_TYPES.get(int(e["role"]), ""))
	if choices.is_empty():
		return null
	var digits := String(e["type"]).right(1)
	var n := int(digits) if digits.is_valid_int() else 1
	return choices[clampi(n - 1, 0, choices.size() - 1)]


func _file() -> Dictionary:
	var out := {}
	_expect_u32(1, "header")
	_expect_u8(0, "header")
	out["scenario"] = _lstr()
	_tag("[BEGIN_SIM_SAVE]")
	_expect_u32(1, "sim save")
	var ver := _u32()
	if ver < 7 or ver > 9:
		_fail("unknown save version %d" % ver)
	out["save_ver"] = ver
	_skip(76 if ver == 9 else 8)
	if ver == 7:  # the older saves keep [PATH_DATA] here
		out["paths"] = _path_data()
	_tag("[SIM_VARS]")
	_skip(8)
	out["money"] = _i32()
	out["sim_time"] = _f32()
	_skip(8)
	out["day"] = _u32()
	out["challenge_ini"] = _lstr()
	out["structures"] = _list("[STRUCTURE_LIST]", _structure)
	out["staff"] = _list("[STAFF_LIST]", _staff)
	out["students"] = _list("[STUDENT_LIST]", _student)
	out["decorations"] = _list("[DECORATIONS_LIST]", _decoration)
	if ver != 7:
		out["paths"] = _path_data()
	_tag("[END_SIM_SAVE]")
	return out


func _list(tag: String, entry: Callable) -> Array:
	var out := []
	_tag(tag)
	var count := _u32()
	if count > _b.size():  # a count no file could hold
		_fail("%s count %d" % [tag, count])
	for i in count:
		if not _error.is_empty():
			break
		out.append(entry.call())
	return out


func _structure() -> Dictionary:
	_tag("[STRUCTURE_ENTRY]")
	var d := _object_head()
	if int(d["ver"]) != 5:
		_fail("structure record version %d" % d["ver"])
	_skip(4)  # burn-down progress
	d["state"] = _u32()  # 1 normal, 2 worn or damaged, 3 burning
	_skip(4 + 4 + 1)  # resale value, two constants
	d["condition"] = _f32()
	d["name"] = _lstr()
	_action_points()
	return d


func _decoration() -> Dictionary:
	_tag("[DECORATION_ENTRY]")
	var d := _object_head()
	var ver := int(d["ver"])
	if ver != 5 and ver != 6:
		_fail("decoration record version %d" % ver)
	if ver >= 6:
		_lstr()  # display name
	_action_points()
	_tag("[/ActionPoints]")
	d["condition"] = _f32()
	d["name"] = _lstr()
	return d


func _staff() -> Dictionary:
	_tag("[STAFF_ENTRY]")
	var role := _u32()
	if role < 11 or role > 17:
		_fail("staff role %d" % role)
	var type := _lstr()
	var d := _person_head()
	d["role"] = role
	d["type"] = type
	_expect_u32(1, "staff")
	_expect_u32(1, "staff")
	d["skill"] = _u8()
	d["fun"] = _u8()
	d["strictness"] = _u8()
	d["salary"] = _f32()
	_person_tail(int(d["ver"]))
	_skip(0 if role == 11 else (12 if role <= 13 else 8))  # constants by role
	return d


func _student() -> Dictionary:
	var tag := _u32()
	_tag("[STUDENT_ENTRY]")
	var d := _person_head()
	d["tag"] = tag
	_skip(16)  # constants 1, 2, 1, 1
	var traits := []
	for i in 6:
		traits.append(_u8())
	d["traits"] = traits
	d["archetype"] = _u8()
	_skip(3)
	for stat: String in ["obedience", "academics", "athletics", "happiness"]:
		d[stat] = _f32()
	_skip(1)
	d["hunger"] = _f32()
	d["bladder"] = _f32()
	d["illness"] = _u32()
	if d["illness"] > 4:
		_fail("illness %d" % d["illness"])
	_person_tail(int(d["ver"]))
	_skip(8)  # constants 1, 2
	d["detentions"] = _u32()
	_skip(5)  # constants 1, 0
	return d


# The 72 bytes every saved object starts with: age, transform, id, record version.
func _object_head() -> Dictionary:
	_expect_u32(1, "object")
	_expect_u32(2, "object")
	var d := {"age": _f32()}
	var xf := []
	for i in 12:
		xf.append(_f32())
	d["xform"] = xf
	d["id"] = _u32()
	_expect_u32(1, "object")
	d["ver"] = _u32()
	return d


# A person's object head, then the constants and the name.
func _person_head() -> Dictionary:
	var d := _object_head()
	var ver := int(d["ver"])
	if ver != 7 and ver != 10 and ver != 11:
		_fail("person record version %d" % ver)
	_skip(20)  # constants 1, 1, 0, 1, 1
	_lstr()  # "OLDFOOD", -1, "OLDFOOD"
	_skip(4)
	_lstr()
	d["name"] = _lstr()
	return d


# From the v11 block to the end of [PATH]: animations, the AI block and the walking path, all skipped.
func _person_tail(ver: int) -> void:
	if ver >= 11:
		_lstr()  # "" or "Run" (docs/formats.md)
	_lstr()  # current animation
	if ver >= 10:
		_skip(16)
		_lstr()  # walking animation
	_skip(122 if ver >= 10 else 113)
	_tag("[PATH]")
	var waypoints := _u32()
	if waypoints > _b.size() / 20:
		_fail("path of %d waypoints" % waypoints)
	_skip(20 * waypoints)
	_tag("[/PATH]")


func _action_points() -> void:
	_tag("[ActionPoints]")
	var buckets := _u32()
	if buckets != 26 and buckets != 27:
		_fail("%d action point buckets" % buckets)
	for i in buckets:
		var count := _u32()
		if count > _b.size() / 4:
			_fail("action point bucket of %d" % count)
			return
		_skip(4 * count)


# Painted tiles only: [x, y, tile_type, condition]. v1 has no condition (1.0).
func _path_data() -> Array:
	var out := []
	_tag("[PATH_DATA]")
	_expect_u32(1, "path data")
	var ver := _u32()
	if ver != 1 and ver != 2:
		_fail("path data version %d" % ver)
	var w := _u32()
	var h := _u32()
	if w != 201 or h != 201:
		_fail("path data %dx%d" % [w, h])
	var stride := 5 if ver == 2 else 1
	if not _error.is_empty() or _p + w * h * stride > _b.size():
		_fail("path data past the end")
		return out
	for i in w * h:
		var tile := _b[_p]
		if tile != NO_TILE:
			out.append([i % w, i / w, tile, _b.decode_float(_p + 1) if ver == 2 else 1.0])
		_p += stride
	return out


func _fail(msg: String) -> void:
	if _error.is_empty():
		_error = msg


func _need(n: int) -> bool:
	if _error.is_empty() and _p + n > _b.size():
		_fail("file ends early")
	return _error.is_empty()


func _skip(n: int) -> void:
	if _need(n):
		_p += n


func _u8() -> int:
	if not _need(1):
		return 0
	_p += 1
	return _b[_p - 1]


func _u32() -> int:
	if not _need(4):
		return 0
	_p += 4
	return _b.decode_u32(_p - 4)


func _i32() -> int:
	if not _need(4):
		return 0
	_p += 4
	return _b.decode_s32(_p - 4)


func _f32() -> float:
	if not _need(4):
		return 0.0
	_p += 4
	return _b.decode_float(_p - 4)


# u32 length counting the trailing NUL, then latin-1 text.
func _lstr() -> String:
	var n := _u32()
	if n == 0 or not _need(n):
		_fail("bad string length %d" % n)
		return ""
	if _b[_p + n - 1] != 0:
		_fail("string not NUL-terminated")
		return ""
	var s := _b.slice(_p, _p + n - 1)
	_p += n
	# latin-1: every byte is its own code point
	var text := ""
	for c in s:
		text += char(c)
	return text


func _tag(tag: String) -> void:
	var at := _p
	var got := _lstr()
	if _error.is_empty() and got != tag:
		_p = at
		_fail("expected %s, found %s" % [tag, got.left(40)])


func _expect_u32(v: int, what: String) -> void:
	var got := _u32()
	if _error.is_empty() and got != v:
		_fail("%s: expected %d, found %d" % [what, v, got])


func _expect_u8(v: int, what: String) -> void:
	var got := _u8()
	if _error.is_empty() and got != v:
		_fail("%s: expected %d, found %d" % [what, v, got])
