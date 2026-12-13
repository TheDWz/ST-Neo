# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The original's saved games (.sts): StsReader on a synthetic file, then on every challenge school of the
## player's copy, and those schools loaded into the world view.

const _WORLD := preload("res://scenes/world/world_view.tscn")
## One challenge school per person record version (docs/formats.md): save version 7 with record 10, save
## version 8 with record 11, and the oldest, record 7.
const _LOADED := ["e0010", "e002", "h003"]


class _Writer:
	var b := PackedByteArray()

	func u8(v: int) -> _Writer:
		b.append(v)
		return self

	func u32(v: int) -> _Writer:
		var at := b.size()
		b.resize(at + 4)
		b.encode_u32(at, v)
		return self

	func f32(v: float) -> _Writer:
		var at := b.size()
		b.resize(at + 4)
		b.encode_float(at, v)
		return self

	func lstr(s: String) -> _Writer:
		u32(s.length() + 1)
		b.append_array(s.to_ascii_buffer())
		return u8(0)

	func zeros(n: int) -> _Writer:
		b.resize(b.size() + n)
		return self


# A version-8 save on FarmLand: $1234 on day 3 at 250 s, one structure, no people, two painted tiles.
func _synthetic() -> PackedByteArray:
	var w := _Writer.new()
	w.u32(1).u8(0).lstr("data/Scenario/FarmLand.ini").lstr("[BEGIN_SIM_SAVE]").u32(1).u32(8).zeros(8)
	w.lstr("[SIM_VARS]").zeros(8).u32(1234).f32(250.0).zeros(8).u32(3).lstr("")
	w.lstr("[STRUCTURE_LIST]").u32(1).lstr("[STRUCTURE_ENTRY]").u32(1).u32(2).f32(40.0)
	for v in [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 30.0, 50.0, 0.1]:
		w.f32(v)
	w.u32(77).u32(1).u32(5).f32(1.0).u32(1).u32(730).u32(0).u8(0).f32(0.75).lstr("MathSmall")
	w.lstr("[ActionPoints]").u32(27)
	for i in 27:
		w.u32(1 if i == 3 else 0)
		if i == 3:
			w.u32(78)
	w.lstr("[STAFF_LIST]").u32(0).lstr("[STUDENT_LIST]").u32(0).lstr("[DECORATIONS_LIST]").u32(0)
	w.lstr("[PATH_DATA]").u32(1).u32(2).u32(201).u32(201)
	for i in 201 * 201:
		var tile := 3 if i == 5 * 201 + 7 else (16 if i == 5 * 201 + 8 else 0xFF)
		w.u8(tile).f32(0.5 if tile == 3 else 1.0)
	w.lstr("[END_SIM_SAVE]")
	return w.b


func test_reads_a_synthetic_save() -> void:
	var d := StsReader.read(_synthetic())
	check_eq(d["scenario"], "data/Scenario/FarmLand.ini", "scenario path")
	check_eq([d["save_ver"], d["money"], d["day"], d["sim_time"], d["challenge_ini"]], [8, 1234, 3, 250.0, ""],
			"version, money, day, time, no challenge")
	check_eq(d["structures"].size(), 1, "one structure")
	var s: Dictionary = d["structures"][0]
	check_eq([s["name"], s["id"], s["age"], s["condition"], s["state"]], ["MathSmall", 77, 40.0, 0.75, 1],
			"its name, id, age, condition and state")
	check_eq(s["xform"].slice(9, 11), [30.0, 50.0], "its position")
	check_eq([d["staff"], d["students"], d["decorations"]], [[], [], []], "no people or decorations")
	check_eq(d["paths"], [[7, 5, 3, 0.5], [8, 5, 16, 1.0]], "painted tiles only, with their condition")


func test_refuses_a_damaged_save() -> void:
	expected_errors = 3
	var good := _synthetic()
	check_eq(StsReader.read(good.slice(0, good.size() - 3)), {}, "a cut-off file")
	var extra := good.duplicate()
	extra.append(0)
	check_eq(StsReader.read(extra), {}, "a byte after the end")
	var wrong := good.duplicate()
	wrong[good.size() - 5] = 0x42  # an "A" inside "[END_SIM_SAVE]"
	check_eq(StsReader.read(wrong), {}, "a wrong section tag")


func _games() -> String:
	return TestCase.st_data().path_join("Data/CHALLENGES/GAMES")


func test_reads_every_challenge_school() -> void:
	if TestCase.st_data().is_empty():
		skip("ST_DATA is not set")
		return
	var files := Array(DirAccess.get_files_at(_games())).filter(func(f: String) -> bool:
		return f.get_extension().to_lower() == "sts")
	check_eq(files.size(), 27, "27 challenge schools")
	var versions := {}
	for f: String in files:
		var d := StsReader.read_file(_games().path_join(f))
		check(not d.is_empty(), "%s reads" % f)
		if not d.is_empty():
			versions[d["save_ver"]] = true
			for p: Dictionary in d["staff"] + d["students"]:
				versions["person %d" % p["ver"]] = true
	check_eq(versions.keys().size(), 5, "save versions 7 and 8 and person records 7, 10 and 11 all read")


## Autosaves of challenge runs in the original, kept next to ST_DATA in `sts-failing/` (never in the repo); some
## carry a running person's extra animation name (docs/formats.md, [STUDENT_ENTRY] +0x37).
func test_reads_the_original_autosaves() -> void:
	var dir := TestCase.st_data().path_join("../sts-failing")
	if TestCase.st_data().is_empty() or not DirAccess.dir_exists_absolute(dir):
		skip("no sts-failing folder next to ST_DATA")
		return
	var files := Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool:
		return f.get_extension().to_lower() == "sts")
	check(not files.is_empty(), "the folder has autosaves")
	for f: String in files:
		var d := StsReader.read_file(dir.path_join(f))
		check(not d.is_empty(), "%s reads to the end" % f)
		if d.is_empty():
			continue
		check_eq(d["save_ver"], 9, "%s is an autosave" % f)
		check(d["structures"].size() in range(1, 200) and d["staff"].size() in range(1, 100)
				and d["students"].size() in range(0, 500), "%s: plausible counts" % f)
		for s: Dictionary in d["students"]:
			check(not String(s["name"]).is_empty() and (s["traits"] as Array).all(func(t: int) -> bool:
				return t >= 0 and t <= 10), "%s: %s has a name and traits 0-10" % [f, s["name"]])


func test_challenge_schools_convert_to_our_state() -> void:
	if TestCase.st_data().is_empty() or _import_dir().is_empty():
		skip("ST_DATA or ST_IMPORT is not set")
		return
	var kept_at_zero := 0
	for f: String in DirAccess.get_files_at(_games()):
		var sts := StsReader.read_file(_games().path_join(f))
		var view := _world_for(sts)
		if view == null:
			check(false, "%s: its level loads" % f)
			continue
		var state := StsReader.to_state(sts, view.call("get_build_session"), view.call("get_school_sim"),
				view.call("get_crowd"))
		var s: Dictionary = state.get("session", {})
		var m: Dictionary = state.get("sim", {})
		check(not state.is_empty(), "%s converts" % f)
		if not state.is_empty():
			check_eq([s["placed"].size(), m["staff"].size(), m["students"].size(), state["crowd"]["people"].size()],
					[sts["structures"].size() + sts["decorations"].size(), sts["staff"].size(), sts["students"].size(),
					sts["staff"].size() + sts["students"].size()], "%s: buildings and decorations, staff, students" % f)
			check_eq([s["ledger"]["money"], s["clock"]["day"]], [sts["money"], sts["day"]], "%s: money and day" % f)
			var decos: Array = s["placed"].filter(func(p: Dictionary) -> bool:
				return (view.call("get_build_session") as BuildSession).catalog.get_def(p["def"]).is_decoration)
			check_eq(decos.size(), sts["decorations"].size(), "%s: decorations are decorations" % f)
			# Every decoration keeps its stored condition, fences and walls that never wear included.
			var conds: Dictionary = m["grounds"]["decorations"]
			for i in mini(decos.size(), sts["decorations"].size()):
				var stored := clampf(float(sts["decorations"][i]["condition"]), 0.0, 1.0)
				var def := (view.call("get_build_session") as BuildSession).catalog.get_def(decos[i]["def"])
				check(is_equal_approx(float(conds[str(decos[i]["id"])]), stored),
						"%s: %s keeps condition %.2f" % [f, def.id, stored])
				if stored == 0.0 and not GroundsKeeping.wears(def):
					kept_at_zero += 1
		view.free()
	check(kept_at_zero > 0, "some retail fences or walls stay at condition 0 (%d)" % kept_at_zero)


## Each challenge building, placed where the save has it, stands where the original put it (its origin on a grid
## point, 0.1 m above the ground) and its apron is the walkway the save holds round it, in any walkway style (the
## schools' authors repainted some). One Large Bathroom (m002) has no walkway in its save at all.
func test_challenge_buildings_stand_where_the_original_put_them_on_its_walkway() -> void:
	if TestCase.st_data().is_empty() or _import_dir().is_empty():
		skip("ST_DATA or ST_IMPORT is not set")
		return
	var total := 0
	var placed := 0
	var matched := 0
	for f: String in DirAccess.get_files_at(_games()):
		var sts := StsReader.read_file(_games().path_join(f))
		var world := World.new()
		if not world.load_scenario(_import_dir(), StsReader.level_of(sts, _import_dir())):
			check(false, "%s: its level loads" % f)
			world.free()
			continue
		var s := BuildSession.new()
		s.setup(_import_dir(), world)
		var walkway := {}
		for t: Array in sts["paths"]:
			if int(t[2]) < StsReader.GRASS_TILE:
				walkway[s.grid.cell_at(Vector2(float(t[0]) + 0.5, -float(t[1]) - 0.5))] = true
		for e: Dictionary in sts["structures"]:
			var def := s.catalog.by_unique_name(String(e["name"]))
			if def == null or def.is_decoration:
				continue
			total += 1
			var at: Dictionary = StsReader._placement(e, def, s)
			var want := MeshBuilder.local_to_transform(PackedFloat32Array(e["xform"])).origin
			var got: Vector3 = s.plan(def, at["cell"], at["rot"])["transform"].origin
			if Vector2(got.x - want.x, got.z - want.z).length() < 0.01 and absf(got.y - want.y) < 0.001:
				placed += 1
			var apron := {}
			for c: Vector2i in s.apron_cells(def, at["cell"], at["rot"]):
				apron[c] = true
			var cells: Array = s.plan(def, at["cell"], at["rot"])["cells"]
			if cells.all(func(c: Vector2i) -> bool: return apron.has(c) == walkway.has(c)):
				matched += 1
		s.free()
		world.free()
	check_eq(total, 338, "338 buildings in the challenge schools")
	check_eq(placed, total, "each stands on the original's spot and height")
	check_eq(matched, total - 1, "each but one has the original's walkway as its apron")


# Split in three so tools/test_parallel.sh spreads the schools over its shards.
func test_challenge_schools_load_and_run_a_day_0() -> void: _load_and_run(0)
func test_challenge_schools_load_and_run_a_day_1() -> void: _load_and_run(1)
func test_challenge_schools_load_and_run_a_day_2() -> void: _load_and_run(2)


func _load_and_run(part: int) -> void:
	if TestCase.st_data().is_empty() or _import_dir().is_empty():
		skip("ST_DATA or ST_IMPORT is not set")
		return
	var dir := TestCase.tmp_dir().path_join("sts_%d" % Time.get_ticks_usec())
	for k in _LOADED.size():
		if k % 3 != part:
			continue
		var school: String = _LOADED[k]
		var sts := StsReader.read_file(_games().path_join(school + ".sts"))
		check_eq(StsReader.save_as(sts, school, _import_dir(), dir), OK, "%s saved as ours" % school)
		var save := SaveGame.load_file(SaveGame.path_of(school, dir))
		check_eq(int(save.get("info", {}).get("students", -1)), sts["students"].size(), "%s: its info" % school)
		var view: Control = _WORLD.instantiate()
		view.call("set_import_dir", _import_dir())
		check(bool(view.call("load_game", save)), "%s loads into the world view" % school)
		var session: BuildSession = view.call("get_build_session")
		var sim: SchoolSim = view.call("get_school_sim")
		var crowd: Crowd = view.call("get_crowd")
		var ids := session.placed_ids()
		check_eq(ids.size(), sts["structures"].size() + sts["decorations"].size(), "%s: everything is placed" % school)
		check_eq(ids.filter(func(id: int) -> bool: return session.node_of(id) == null), [],
				"%s: every building has its model" % school)
		check_eq([crowd.student_views().size(), crowd.staff_views().size()],
				[sts["students"].size(), sts["staff"].size()], "%s: everyone is on the lot" % school)
		check_eq(session.ledger.money, sts["money"], "%s: the money" % school)
		var day := session.clock.day
		for i in 100:
			view.call("step", 1.0)
		check_eq(session.clock.day, day + 1, "%s ran a day" % school)
		check(sim.students.size() > 0 or sts["students"].is_empty(), "%s still has students" % school)
		view.free()
	ImportJob.remove_dir_recursive(dir)


func test_the_import_converts_the_challenge_schools() -> void:
	if _import_dir().is_empty():
		skip("ST_IMPORT is not set")
		return
	var games := _import_dir().path_join("challenges/games")
	if not FileAccess.file_exists(games.path_join("e001.stsave")):
		skip("this import predates importer version 14")
		return
	var saves := Array(DirAccess.get_files_at(games)).filter(func(f: String) -> bool: return f.ends_with(".stsave"))
	check_eq(saves.size(), 27, "27 converted schools")
	var e0010 := SaveGame.load_file(games.path_join("e0010.stsave"))
	check_eq([e0010["info"]["level"], int(e0010["info"]["day"]), int(e0010["info"]["students"])], ["City", 3, 30],
			"e0010 is on City, day 3, 30 students")


func _import_dir() -> String:
	return OS.get_environment("ST_IMPORT")


func _world_for(sts: Dictionary) -> Control:
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", _import_dir())
	if not bool(view.call("select_level", StsReader.level_of(sts, _import_dir()))):
		view.free()
		return null
	return view
