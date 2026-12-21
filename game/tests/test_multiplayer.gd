# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Multiplayer (docs/multiplayer.md): a host and a guest in one process over localhost. The guest gets the school,
## both players' actions reach both schools, and they stay the same as time runs; the pause rules.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func _import() -> String:
	return OS.get_environment("ST_IMPORT")


# A port of this process's own, so parallel test shards don't meet.
static func _port(test: int) -> int:
	return NetSession.PORT + 1 + (OS.get_process_id() % 2000) * 2 + test


func _view() -> Control:
	var v: Control = _WORLD.instantiate()
	v.call("set_import_dir", _import())
	v.set_process(false)  # (Godot turns it back on at _ready: a guest plays ticks and sends its pointer each frame)
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	return v


func _frames(n: int) -> void:
	for i in n:
		await (Engine.get_main_loop() as SceneTree).process_frame


# The host steps `n` times by `dt`, then the guest catches up with every tick sent.
func _run(host: Control, guest: Control, n: int, dt := 0.5) -> void:
	for i in n:
		host.call("step", dt)
		if host.call("is_newspaper_open"):
			host.call("close_newspaper")  # the day-end paper pauses the host until read
	var hn: WorldNet = host.call("get_net")
	var gn: WorldNet = guest.call("get_net")
	for i in 120:
		await _frames(1)
		gn.play_back()
		if gn.tick == hn.tick:
			return


# Host and guest up and joined, or [] (the reason is checked).
func _pair(test: int) -> Array:
	var host := _view()
	host.call("select_level", "Farmland")
	(host.call("get_build_session") as BuildSession).unlocks_enforced = false
	(host.call("get_school_sim") as SchoolSim).events.fire_chance_per_day = 0.0
	(host.call("get_build_session") as BuildSession).ledger.money = 200000  # building it all can't bankrupt it
	check_eq(host.call("open_multiplayer", "Hosty", _port(test)), OK, "the host opens the school")
	var session := NetSession.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(session)
	session.player_name = "Guesty"
	session.compatibility = NetSession.compatibility_here()
	var got := []
	session.joined.connect(func(save: Dictionary, tick: int) -> void: got.append_array([save, tick]))
	check_eq(session.join("127.0.0.1", _port(test)), OK, "the guest connects")
	for i in 300:
		await _frames(1)
		if not got.is_empty():
			break
	check(not got.is_empty(), "the guest gets the school")
	if got.is_empty():
		return [host, null, session]
	var guest := _view()
	check(bool(guest.call("load_game", got[0])), "the guest loads it")
	(guest.call("get_build_session") as BuildSession).unlocks_enforced = false  # test settings, not saved
	(guest.call("get_school_sim") as SchoolSim).events.fire_chance_per_day = 0.0
	guest.call("join_multiplayer", session, got[1])
	return [host, guest, session]


func _close(pair: Array) -> void:
	(pair[0] as Control).call("close_multiplayer")
	(pair[2] as NetSession).close()
	for n: Node in pair:
		if n != null:
			n.queue_free()
	await _frames(2)


func _place(view: Control, unique_name: String, cell: Vector2i) -> void:
	var s: BuildSession = view.call("get_build_session")
	var def := s.catalog.by_unique_name(unique_name)
	view.call("_act", "place", [def.id, cell, 0])


# Has `view` place the first building `want` takes that the school accepts somewhere below `from`.
func _place_first(view: Control, s: BuildSession, want: Callable, from: Vector2i) -> bool:
	for d: BuildingDef in s.catalog.all():
		if want.call(d):
			for y in range(from.y, from.y + 60, 4):
				if s.check(d, Vector2i(from.x, y), 0).is_empty():
					view.call("_act", "place", [d.id, Vector2i(from.x, y), 0])
					return true
	return false


func test_a_guest_shares_the_hosts_school() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(0)
	if pair[1] == null:
		await _close(pair)
		return
	var host: Control = pair[0]
	var guest: Control = pair[1]
	var hn: WorldNet = host.call("get_net")
	var gn: WorldNet = guest.call("get_net")
	host.call("_select_speed", 1)
	var resyncs := []
	gn.resyncing.connect(func(on: bool) -> void: resyncs.append(on))
	check_eq(gn.checksum(), hn.checksum(), "the guest starts with the host's school")

	var s: BuildSession = host.call("get_build_session")
	_place(host, "MathSmall", Vector2i(44, 165))
	_place(guest, "Port_o_potty", Vector2i(52, 150))  # a request: the host places it
	check(_place_first(guest, s, func(d: BuildingDef) -> bool: return d.group == "food" and not d.mesh_interior.is_empty(),
			Vector2i(30, 130)), "a food building fits")
	check(_place_first(host, s, func(d: BuildingDef) -> bool:
			return d.unique_name.begins_with(SchoolSim.OFFICE_OF["Janitor"]), Vector2i(64, 130)), "a janitor's office fits")
	await _frames(10)
	var sim: SchoolSim = host.call("get_school_sim")
	var cand := (host.call("get_school_sim") as SchoolSim).candidates("Teacher", 1, hn.ui_rng)[0]
	var nav: NavGrid = host.call("get_nav_grid")
	var door := nav.entrance_cell(1)
	var spot := s.grid.centre_of(nav.nearest_walkable(Vector2i(46, 172)))
	host.call("_act", "hire", [cand, spot])
	var janitor := sim.candidates("Janitor", 1, gn.ui_rng)
	if not janitor.is_empty():
		guest.call("_act", "hire", [janitor[0], spot])
	for dx in range(-8, 9):
		guest.call("_act", "paint", [door + Vector2i(dx, 3), GroundTiles.PATH, 0])
	for dy in range(-8, 9):
		host.call("_act", "paint", [door + Vector2i(0, dy), GroundTiles.PATH, 0])
	await _frames(10)
	await _run(host, guest, 20)
	check_eq(gn.tick, hn.tick, "the guest has played every tick")
	var gs: BuildSession = guest.call("get_build_session")
	check_eq(gs.placed_ids(), s.placed_ids(), "both have both players' buildings")
	check(s.placed_ids().size() >= 2, "the guest's building was placed (%d)" % s.placed_ids().size())
	check_eq((guest.call("get_school_sim") as SchoolSim).staff.size(), sim.staff.size(), "both have the hires")
	check(sim.staff.size() >= 2, "the guest's janitor was hired (%d staff)" % sim.staff.size())
	check_eq(gn.checksum(), hn.checksum(), "the schools match after both players' actions")

	var day := s.clock.day
	await _run(host, guest, 2400)  # 20 game minutes at 1x, people walking the new paths
	check(s.clock.day >= day + 2, "days passed (day %d to %d)" % [day, s.clock.day])
	check_eq(gn.tick, hn.tick, "the guest kept up")
	check_eq(gn.checksum(), hn.checksum(), "the schools still match as time runs")
	check(not resyncs.has(true), "without ever needing a fresh copy")
	check_eq((guest.call("get_school_sim") as SchoolSim).students.size(), sim.students.size(), "same students")
	var whos := gn.entries.map(func(e: Dictionary) -> String: return "%s %s" % [e["who"], e["text"]])
	check(whos.any(func(w: String) -> bool: return w.begins_with("Guesty placed")), "the log has the guest's building")
	check(whos.any(func(w: String) -> bool: return w.begins_with("Hosty hired")), "and the host's hire")
	check(whos.any(func(w: String) -> bool: return w.begins_with("Guesty painted")), "and the guest's path")

	var hp := CrowdMirror.snapshot(host.get("_crowd"))
	var gp := CrowdMirror.snapshot(guest.get("_crowd"))
	check_eq(gp.keys().size(), hp.keys().size(), "the guest shows every person the host has")
	await _close(pair)


func test_pause_rules() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(1)
	if pair[1] == null:
		await _close(pair)
		return
	var host: Control = pair[0]
	var guest: Control = pair[1]
	var clock := (host.call("get_build_session") as BuildSession).clock
	var refusals := []
	(pair[2] as NetSession).request_refused.connect(func(r: String) -> void: refusals.append(r))
	host.call("_select_speed", 1)
	guest.call("_select_speed", 3)
	await _frames(10)
	check_eq(clock.speed, 1, "a guest can't change the speed")
	check_eq(refusals.size(), 1, "and is told why")
	guest.call("_select_speed", 0)
	await _frames(10)
	check_eq(clock.speed, 0, "a guest can pause")
	guest.call("_select_speed", 1)
	await _frames(10)
	check_eq(clock.speed, 1, "and unpause its own pause")
	host.call("_select_speed", 0)
	guest.call("_select_speed", 1)
	await _frames(10)
	check_eq(clock.speed, 0, "but not the host's")
	host.call("_select_speed", 3)
	guest.call("_select_speed", 0)
	await _frames(10)
	guest.call("_select_speed", 1)
	await _frames(10)
	check_eq(clock.speed, 3, "a guest's unpause resumes the host's speed")
	host.call("_select_speed", 1)
	(host.call("get_net") as WorldNet).net.set_guests_may_pause(false)
	guest.call("_select_speed", 0)
	await _frames(10)
	check_eq(clock.speed, 1, "a guest can't pause when the host has turned that off")
	await _run(host, guest, 2)
	check_eq((guest.call("get_build_session") as BuildSession).clock.speed, 1, "the guest's clock follows the host's")
	await _close(pair)


func test_a_drifted_guest_gets_a_fresh_copy() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(2)
	if pair[1] == null:
		await _close(pair)
		return
	var host: Control = pair[0]
	var guest: Control = pair[1]
	var hn: WorldNet = host.call("get_net")
	var gn: WorldNet = guest.call("get_net")
	var resyncs := []
	gn.resyncing.connect(func(on: bool) -> void: resyncs.append(on))
	host.call("_select_speed", 1)
	(guest.call("get_build_session") as BuildSession).ledger.money += 1  # something only the guest has
	await _run(host, guest, 12)  # past a checksum
	for i in 300:
		await _frames(1)
		gn.play_back()
		if resyncs == [true, false]:
			break
	check_eq(resyncs, [true, false], "the guest notices and loads a fresh copy")
	await _run(host, guest, 4)
	check_eq(gn.tick, hn.tick, "and plays on")
	check_eq(gn.checksum(), hn.checksum(), "matching the host's school")
	await _close(pair)


func test_the_window_opens_a_school_and_a_guest_joins_through_it() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("mp_settings.cfg")  # the join remembers the address
	var root := (Engine.get_main_loop() as SceneTree).root
	var host := _view()
	host.call("select_level", "Farmland")
	var win := ModernMultiplayerWindow.new(host)
	root.add_child(win)
	var open := _button(win, "Open to Multiplayer")
	check(open != null, "the window offers Open to Multiplayer")
	if open == null:
		host.free()
		win.free()
		return
	check_eq(host.call("open_multiplayer", "Hosty", _port(3)), OK, "the school opens")  # the button's, on a test port
	await _frames(1)
	check(_button(win, "Close to Multiplayer") != null, "the window shows the open school")
	var hn: WorldNet = host.call("get_net")
	host.call("_select_speed", 1)

	var joiner := ModernMultiplayerWindow.new()
	root.add_child(joiner)
	var got := []
	joiner.join_ready.connect(func(s: NetSession, save: Dictionary, tick: int) -> void: got.append_array([s, save, tick]))
	joiner.call("_join", "127.0.0.1:%d" % _port(3))
	for i in 300:
		await _frames(1)
		if not got.is_empty():
			break
	check(not got.is_empty(), "the join window gets the school")
	if got.is_empty():
		await _close([host, null, NetSession.new()])
		joiner.free()
		win.free()
		return
	var session: NetSession = got[0]
	session.reparent(root)
	joiner.free()
	for i in 6:  # the host plays on while the guest loads: those ticks wait for it
		host.call("step", 0.5)
		await _frames(2)
	var guest := _view()
	check(bool(guest.call("load_game", got[1])), "the guest loads it")
	guest.call("join_multiplayer", session, got[2])
	await _run(host, guest, 6)
	var gn: WorldNet = guest.call("get_net")
	check_eq(gn.tick, hn.tick, "the guest played the ticks sent while it loaded")
	check_eq(gn.checksum(), hn.checksum(), "and has the host's school")
	check(hn.entries.any(func(e: Dictionary) -> bool: return e["text"] == "joined" and e["who"] == "Player"),
			"the log says who joined")

	guest.call("begin_hire", (guest.call("get_school_sim") as SchoolSim).candidates("Teacher", 1, gn.ui_rng)[0])
	check_eq(guest.call("cursor_tool"), "Hiring", "the guest is hiring")
	for i in 30:
		await _frames(1)
		hn.frame(0.016)
	var cursors: WorldCursors = host.get("_world").get_node_or_null("Cursors")
	check(cursors != null and cursors.markers().has(session.my_id()), "the host sees the guest's pointer")
	if cursors != null and cursors.markers().has(session.my_id()):
		check(String((cursors.markers()[session.my_id()]["label"] as Label3D).text).contains("Hiring"),
				"with what the guest is doing")

	host.call("close_multiplayer")
	for i in 120:
		await _frames(1)
		if not gn.active():
			break
	check(not gn.active(), "a guest whose host closes plays on alone")
	check(guest.call("save_game", "mp_test") != ERR_UNAUTHORIZED, "and may save its copy")
	win.free()
	await _close([host, guest, session])
	UserSettings.path = "user://settings.cfg"


func _button(win: Node, text: String) -> Button:
	for b in win.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return b
	return null
