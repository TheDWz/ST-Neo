# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Multiplayer (docs/multiplayer.md): a host and a guest in one process over localhost. The guest gets the school,
## both players' actions reach both schools, and they stay the same as time runs; the pause rules.

const _WORLD := preload("res://scenes/world/world_view.tscn")
const _SHELL := preload("res://scenes/shell/shell.tscn")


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
	await _run(host, guest, 1)  # both at the same tick: the host kept going while the guest loaded
	check_eq(gn.tick, hn.tick, "the guest caught up")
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
	var camera: GameCamera = guest.get("_camera")
	camera.edge_pan_margin = -1.0  # the headless pointer rests on an edge
	camera.zoom_fov = camera.min_fov
	camera.focus(camera.target + Vector3(12, 0, 9))
	var looking_at := camera.target
	await _run(host, guest, 12)  # past a checksum
	for i in 300:
		await _frames(1)
		gn.play_back()
		if resyncs == [true, false]:
			break
	check_eq(resyncs, [true, false], "the guest notices and loads a fresh copy")
	check_eq([camera.target, camera.zoom_fov], [looking_at, camera.min_fov], "still looking where it was")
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


# Has `view`'s school note every non-empty answer to "who stands outdoors" as {person id: place}.
func _note_outdoor(view: Control) -> Array:
	var comments: SchoolComments = (view.call("get_school_sim") as SchoolSim).banners.comments
	var answer := comments.outdoor_positions
	var seen := []
	comments.outdoor_positions = func() -> Dictionary:
		var found: Dictionary = answer.call()
		var by_id := {}
		for p: Person in found:
			by_id[p.id] = found[p]
		if not by_id.is_empty():
			seen.append(by_id)
		return found
	return seen


func test_the_guests_school_hears_who_stands_outdoors() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(5)
	if pair[1] == null:
		await _close(pair)
		return
	var host: Control = pair[0]
	var guest: Control = pair[1]
	_place(host, "MathSmall", Vector2i(44, 165))
	var s: BuildSession = host.call("get_build_session")
	var sim: SchoolSim = host.call("get_school_sim")
	var nav: NavGrid = host.call("get_nav_grid")
	host.call("_act", "hire", [sim.candidates("Teacher", 1, (host.call("get_net") as WorldNet).ui_rng)[0],
			s.grid.centre_of(nav.nearest_walkable(Vector2i(46, 172)))])
	host.call("_select_speed", 3)
	var on_host := _note_outdoor(host)
	var on_guest := _note_outdoor(guest)
	for i in 60:
		await _run(host, guest, 20)
		if on_host.size() >= 3:
			break
	check(not on_host.is_empty(), "the host's school asked who stands outdoors")
	check_eq(on_guest, on_host, "the guest's school got the same answers")
	await _close(pair)


func test_only_admitted_players_may_act() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host := NetSession.new()
	tree.root.add_child(host)
	host.compatibility = {"version": "1", "importer": "1", "mods": []}
	check_eq(host.host(_port(6)), OK, "the host opens")
	var asked := []
	host.request_received.connect(func(_peer: int, op: String, _args: Array) -> void: asked.append(op))
	var stranger := NetSession.new()
	tree.root.add_child(stranger)
	stranger.compatibility = {"version": "2", "importer": "1", "mods": []}
	var sent := []  # asks for something the moment it connects, before and after the host turns it away
	stranger.join("127.0.0.1", _port(6))
	var api: SceneMultiplayer = stranger.get("_api")
	api.connected_to_server.connect(func() -> void:
		stranger.request("sell", [1])
		sent.append(true))
	for i in 120:
		await _frames(1)
	check(not sent.is_empty(), "the stranger asked")
	check_eq(asked, [], "the host ignored it")
	for n: NetSession in [stranger, host]:
		n.close()
		n.queue_free()
	await _frames(2)


func test_a_resting_pointer_stays_shown() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(7)
	if pair[1] == null:
		await _close(pair)
		return
	var session: NetSession = pair[2]
	var hn: WorldNet = (pair[0] as Control).call("get_net")
	var mine := WorldCursors.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(mine)
	(pair[1] as Control).set_process(false)  # only `mine` sends
	(pair[0] as Control).set_process(false)
	for i in 80:  # 4 seconds without moving
		mine.tick(0.05, session, Vector3(5, 0, 5), "")
		await _frames(1)
		hn.frame(0.05)
	var cursors: WorldCursors = (pair[0] as Control).get("_world").get_node_or_null("Cursors")
	var marker: Dictionary = cursors.markers().get(session.my_id(), {}) if cursors != null else {}
	check(not marker.is_empty() and (marker["node"] as Node3D).visible, "a pointer at rest is still shown")
	if not marker.is_empty():
		check((marker["node"] as Node3D).position.is_equal_approx(Vector3(5, 0, 5)), "where it is")
		var label: Label3D = marker["label"]
		var cam: GameCamera = (pair[0] as Control).get("_camera")
		for fov: float in [cam.min_fov, cam.max_fov]:  # the lens is a few degrees: a label once filled the screen
			cam.fov = rad_to_deg(fov)
			hn.frame(0.05)
			var line := label.font_size * label.pixel_size * label.global_basis.get_scale().y
			var view := 2.0 * cam.distance * tan(fov * 0.5)
			check(line / view > 0.01 and line / view < 0.05, "its label is a readable size at any zoom (%.3f)" % (line / view))
	mine.queue_free()
	await _close(pair)


func test_a_refused_guest_is_told_and_staff_can_be_moved() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var pair := await _pair(8)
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
	guest.call("_select_speed", 3)
	await _run(host, guest, 4)
	await _frames(10)
	check(String(guest.call("get_ticker_text")).contains("Only the host"), "the guest reads why its speed was refused")
	check(not String(host.call("get_ticker_text")).contains("Only the host"), "the host doesn't")

	var s: BuildSession = host.call("get_build_session")
	var sim: SchoolSim = host.call("get_school_sim")
	var nav: NavGrid = host.call("get_nav_grid")
	check(_place_first(host, s, func(d: BuildingDef) -> bool:
			return d.unique_name.begins_with(SchoolSim.OFFICE_OF["Janitor"]), Vector2i(64, 130)), "a janitor's office fits")
	host.call("_act", "hire", [sim.candidates("Janitor", 1, hn.ui_rng)[0],
			s.grid.centre_of(nav.nearest_walkable(Vector2i(46, 172)))])
	check_eq(sim.staff.size(), 1, "a janitor is hired")
	if not sim.staff.is_empty():
		await _run(host, guest, 2)
		var to := nav.nearest_walkable(Vector2i(80, 180))
		guest.call("_act", "relocate_staff", [sim.staff[0].id, to])
		await _frames(10)
		var at := (host.get("_crowd") as Crowd).view_of(sim.staff[0]).current_xz()
		check(at.distance_to(s.grid.centre_of(to)) < 3.0, "a guest moved the janitor on the host")
		await _run(host, guest, 20)  # past a checksum
		check_eq(gn.tick, hn.tick, "in step")
		check_eq(gn.checksum(), hn.checksum(), "and the schools still match")
		check_eq(resyncs, [], "without a fresh copy")
	await _close(pair)


# The way players really join: the main menu's window, which goes as the shell opens the school. Kept last: when the
# connection moves inside its own callback, Godot crashes.
func test_joining_from_the_main_menu() -> void:
	if _import().is_empty():
		skip("ST_IMPORT is not set")
		return
	var host := _view()
	host.call("select_level", "Farmland")
	check_eq(host.call("open_multiplayer", "Hosty", _port(9)), OK, "the host opens the school")
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("mp_shell.cfg")
	var shell: Control = _SHELL.instantiate()
	shell.set("import_dir", _import())
	(Engine.get_main_loop() as SceneTree).root.add_child(shell)
	await _frames(5)
	shell.call("_open_multiplayer")
	await _frames(2)
	var win: ModernMultiplayerWindow = shell.find_children("*", "ModernMultiplayerWindow", true, false)[0]
	win.call("_join", "127.0.0.1:%d" % _port(9))
	var guest: Control = null
	for i in 400:
		await _frames(1)
		for c in shell.get_children():
			if c.has_method("get_net"):
				guest = c
		if guest != null:
			break
	check(guest != null, "the host's school opens")
	if guest != null:
		var gn: WorldNet = guest.call("get_net")
		var hn: WorldNet = host.call("get_net")
		check(gn.is_guest(), "as a guest")
		var resyncs := []
		gn.resyncing.connect(func(on: bool) -> void: resyncs.append(on))
		(host.call("get_build_session") as BuildSession).unlocks_enforced = false
		(guest.call("get_build_session") as BuildSession).unlocks_enforced = false
		_place(host, "Port_o_potty", Vector2i(52, 150))  # the clock starts
		for i in 4:
			await _run(host, guest, 20)
			await _frames(10)
		await _run(host, guest, 1)
		check_eq(resyncs, [], "never needing a fresh copy")
		check_eq(gn.tick, hn.tick, "in step with the host")
		check_eq(gn.checksum(), hn.checksum(), "with the same school")
		guest.emit_signal("quit_requested")
		for i in 120:
			await _frames(1)
			if hn.net.players.size() == 1:
				break
		check_eq(hn.net.players.size(), 1, "quitting to the menu leaves the host's school")
	host.call("close_multiplayer")
	shell.queue_free()
	host.queue_free()
	await _frames(3)
	UserSettings.path = "user://settings.cfg"


# randfn(), rotated() and the like use the system's log, sin and cos, which round differently on Windows, Linux and
# phones: a guest on another system drifts. The school must not roll with them (its own people only: the crowd is the
# host's alone).
func test_the_school_uses_no_system_dependent_maths() -> void:
	var banned := RegEx.create_from_string("\\b(randfn|rotated|sin|cos|tan|atan2?|asin|acos|exp|log|pow)\\(|\\*\\*")
	for dir: String in ["res://people", "res://sim", "res://build"]:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".gd") or dir == "res://people" and not (file.begins_with("school_")
					or file in ["person.gd", "grounds_keeping.gd"]):
				continue
			for line in FileAccess.get_file_as_string(dir.path_join(file)).split("\n"):
				check(banned.search(line.get_slice("#", 0)) == null, "%s: %s" % [file, line.strip_edges()])
