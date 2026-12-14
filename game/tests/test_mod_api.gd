extends TestCase
## A code mod's hooks in a running school (ModLoader.level_loaded/day_ended/save_states/load_states, ModGame):
## it is told when the school opens and a day ends, it can post to the ticker and add a rail button, and its state
## rides in the save. The mod's script is made here instead of mounted from a pack (test_mods covers mounting).

const _SOURCE := """extends StNeoMod
var levels := 0
var days := 0
var restored := {}
var pressed := false
func _level_loaded(game: ModGame) -> void:
	levels += 1
	game.post_ticker("Hello from a mod")
	game.add_rail_button("hello", "Hello", "star", func() -> void: pressed = true)
func _day_ended(game: ModGame) -> void:
	days += 1
func _save_state() -> Dictionary:
	return {"days": days}
func _load_state(d: Dictionary) -> void:
	restored = d
"""


func _mod() -> StNeoMod:
	var script := GDScript.new()
	script.source_code = _SOURCE
	script.reload()
	var node: StNeoMod = script.new()
	node.mod_id = "apitest"
	Mods.add_child(node)
	Mods.scripts["apitest"] = node
	return node


func test_a_code_mod_hears_the_school_and_saves_its_state() -> void:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var mod := _mod()
	var saves_before := SaveGame.dir
	SaveGame.dir = tmp_dir().path_join("mod_api_saves")
	var tree := Engine.get_main_loop() as SceneTree
	var view: Control = load("res://scenes/world/world_view.tscn").instantiate()
	view.call("set_import_dir", import_dir)
	tree.root.add_child(view)
	check(bool(view.call("select_level", "Farmland")), "Farmland loads")
	check_eq(mod.get("levels"), 1, "_level_loaded ran once")
	check(Mods.game != null and Mods.game.sim == view.call("get_school_sim"), "the ModGame is this school's")
	check_eq(String(view.call("get_ticker_text")), "Hello from a mod", "post_ticker shows on the ticker")

	# The school opened before the modern HUD (as at a real start): the mod's button arrives with the HUD.
	view.call("set_ui_theme", "glass")
	var btn := Mods.game.hud().find_child("Hello", true, false) as Button
	check(btn != null, "the mod's rail button is on the rail")
	if btn != null:
		btn.pressed.emit()
		check(mod.get("pressed"), "and calls the mod")

	var session: BuildSession = view.call("get_build_session")
	session.clock.day_ended.emit(1)
	check_eq(mod.get("days"), 1, "_day_ended ran")
	check_eq(view.call("save_game", "modapi"), OK, "saves")
	var save := SaveGame.load_save("modapi")
	check_eq(save["state"].get("mods", {}).get("apitest"), {"days": 1.0}, "the mod's state is in the save")
	check(bool(view.call("load_game", save)), "loads")
	check_eq(mod.get("restored"), {"days": 1.0}, "_load_state got it back (numbers come back as floats, as in JSON)")
	check_eq(mod.get("levels"), 2, "loading opened the school again")

	# A save's mod list against what is loaded now.
	check_eq(Mods.missing_from([{"id": "gone-mod", "version": "1"}]), PackedStringArray(["gone-mod"]),
			"a mod the save used that is not loaded")

	# A save whose mod is gone: its building and student are left out, the rest loads.
	var gone: Dictionary = save.duplicate(true)
	gone["info"]["mods"] = [{"id": "gone-mod", "version": "1"}]
	(gone["state"]["session"]["placed"] as Array).append({"id": 99999, "def": "GoneModHall", "cell": [2, 2],
			"rot": 0, "built_at": 0.0})
	var student: Dictionary = (gone["state"]["sim"]["students"] as Array)[0].duplicate(true) \
			if not (gone["state"]["sim"]["students"] as Array).is_empty() else {}
	if not student.is_empty():
		student["id"] = 99998
		student["type"] = "GoneModKid"
		(gone["state"]["sim"]["students"] as Array).append(student)
	check(bool(view.call("load_game", gone)), "a save with a missing mod loads anyway")
	var session2: BuildSession = view.call("get_build_session")
	check_eq(session2.dropped, 1, "without the missing mod's building")
	check(not session2.placed_ids().has(99999), "which is not placed")
	if not student.is_empty():
		check_eq((view.call("get_school_sim") as SchoolSim).dropped, 1, "or its student")
	check(String(view.call("get_ticker_text")).begins_with("Left out from missing mods"), "the ticker says so")

	view.queue_free()
	await tree.process_frame
	Mods.scripts.erase("apitest")
	mod.queue_free()
	Mods.game = null
	SaveGame.dir = saves_before
