# SPDX-License-Identifier: GPL-3.0-or-later
class_name WorldNet
extends RefCounted
## WorldView's multiplayer side (docs/multiplayer.md). Every player action goes through act(): offline and on the host
## it is applied at once, on a guest it goes to the host as a request. The host records each step (real seconds,
## speed, the actions applied before it, what the crowd fed the school during it) and sends them in batches; a guest
## plays them back in order and never moves time itself, so both run the same steps on the same school. People are
## not simulated on a guest: it shows the host's (CrowdMirror), so they match exactly.

## A line was added to the activity log: {"day", "time", "who", "text"}.
signal log_added(entry: Dictionary)
## The guest is waiting for (true) or has loaded (false) a fresh copy of the school.
signal resyncing(on: bool)
## Multiplayer opened or closed, or a player joined or left (ModernMultiplayerWindow).
signal changed

## How often the host sends its ticks, people and cursors (real seconds).
const BATCH_SECONDS := 0.1
## How often the host sends a checksum of the school for guests to compare (real seconds).
const CHECK_SECONDS := 5.0
const LOG_LIMIT := 500
# What each request carries, so a guest can't make the host fail on a bad one.
const _ARG_TYPES := {
	"place": [TYPE_STRING, TYPE_VECTOR2I, TYPE_INT], "move": [TYPE_INT, TYPE_VECTOR2I, TYPE_INT],
	"sell": [TYPE_INT], "paint": [TYPE_VECTOR2I, TYPE_STRING, TYPE_INT], "unpaint": [TYPE_VECTOR2I],
	"hire": [TYPE_DICTIONARY, TYPE_VECTOR2], "fire": [TYPE_INT], "expel": [TYPE_INT], "treat": [TYPE_INT],
	"detain": [TYPE_INT], "create_student": [TYPE_STRING, TYPE_STRING, TYPE_ARRAY, TYPE_INT],
	"buy_event": [TYPE_INT], "havoc": [TYPE_STRING], "story": [TYPE_STRING, TYPE_STRING, TYPE_INT],
	"speed": [TYPE_INT], "resync": [], "relocate_staff": [TYPE_INT, TYPE_VECTOR2I],
}

var net: NetSession = null
## Every action applied to this school, oldest first, saved with it: {"day", "time", "who", "text"}.
var entries: Array[Dictionary] = []
## Rolls hire candidates in a multiplayer game: they are each player's own, and must not draw from the school's rng.
var ui_rng := RandomNumberGenerator.new()
## Who paused the game (a peer id), 0 while it runs. Only they or the host may unpause it.
var paused_by := 0
## Ticks recorded (host) or played back (guest).
var tick := 0

var _view: Control
var _playing := false  # guest: inside a played-back step, the only time it may advance
var _pending: Array = []  # host: actions applied since the last step, sent with the next one
var _log_pending: Array = []
var _outdoor: Array = []  # host: this step's outdoor_positions answers; guest: the ones still to give
var _stepped: Array = []  # host: cells the crowd walked on this step
var _batch: Array = []
var _batch_age := 0.0
var _check_age := 0.0
var _inbox: Array = []  # guest: ticks to play back
var _waiting_for := -1  # guest: ticks up to this one are in the copy being loaded
var _cursors: WorldCursors = null  # the other players' pointers, under the level's world
var _names: Dictionary = {}  # host: peer -> name, to log who joined and left
var _paint_runs: Dictionary = {}  # host: peer -> {"kind", "n", "idle"}, a stroke not yet logged


func _init(view: Control) -> void:
	_view = view
	ui_rng.randomize()


func active() -> bool:
	return net != null and net.role != NetSession.Role.OFF


func is_host() -> bool:
	return net != null and net.is_host()


func is_guest() -> bool:
	return net != null and net.is_guest()


## Whether the guest's world view must not step on its own (it only plays back the host's ticks).
func holds_time() -> bool:
	return is_guest() and not _playing


## Each frame (WorldView._process): a guest plays the ticks that came and shows the host's people; everyone sends
## their pointer and shows the others'.
func frame(delta: float) -> void:
	if not active():
		return
	var session: BuildSession = _view.get("_session")
	if is_guest():
		play_back()
		if _view.get("_crowd") != null and session != null:
			CrowdMirror.advance(_view.get("_crowd"), delta * session.clock.speed, session.clock.speed)
	var vp: SubViewport = _view.get("_viewport")
	if session != null and vp != null:
		_cursor_node().tick(delta, net, _view.call("_ground_point_at", vp.get_mouse_position()),
				String(_view.call("cursor_tool")))


func _cursor_node() -> WorldCursors:
	var world: Node3D = _view.get("_world")
	if not is_instance_valid(_cursors) or _cursors.get_parent() != world:
		if is_instance_valid(_cursors):
			_cursors.queue_free()
		_cursors = WorldCursors.new()
		_cursors.name = "Cursors"
		world.add_child(_cursors)
	return _cursors


## Starts using `session` (hosting, or a guest whose school was just loaded after the host's tick `at_tick`).
func attach(session: NetSession, at_tick := 0) -> void:
	net = session
	tick = at_tick
	_inbox.clear()
	_waiting_for = -1
	net.request_received.connect(_on_request)
	net.ticks_received.connect(_on_ticks)
	net.resync_received.connect(_on_resync)
	net.players_changed.connect(_on_players_changed)
	net.ended.connect(_on_ended)
	net.request_refused.connect(_on_refused)
	net.cursor_received.connect(func(peer: int, data: Dictionary) -> void: _cursor_node().show_cursor(net, peer, data))
	_inbox.append_array(net.held_ticks)
	net.held_ticks.clear()
	_names = {}
	for peer: int in net.players:
		_names[peer] = net.name_of(peer)
	if is_host():
		net.school_for_guest = _school_for_guest
	hook_school()
	changed.emit()


## Stops using the connection (the school stays as it is).
func detach() -> void:
	if net != null:
		for sig: Signal in [net.request_received, net.ticks_received, net.resync_received, net.players_changed,
				net.ended, net.request_refused, net.cursor_received]:
			for c: Dictionary in sig.get_connections():
				if (c["callable"] as Callable).get_object() == self:
					sig.disconnect(c["callable"])
		net.school_for_guest = Callable()
	net = null
	paused_by = 0
	if is_instance_valid(_cursors):
		_cursors.queue_free()
	_cursors = null
	hook_school()
	changed.emit()


## Points the school's inputs from the crowd (where people stand, the paths they walk on) at this player's role:
## recorded on the host, played back on a guest. Called again after every level load.
func hook_school() -> void:
	var sim: SchoolSim = _view.get("_sim")
	var crowd: Crowd = _view.get("_crowd")
	if sim == null or crowd == null:
		return
	var own := Callable(crowd, "_outdoor_positions")
	crowd.on_stepped = sim.grounds.stepped_on
	if is_host():
		sim.banners.comments.outdoor_positions = func() -> Dictionary:
			var found: Dictionary = own.call()
			var by_id := {}
			for p: Person in found:
				by_id[p.id] = found[p]
			_outdoor.append(by_id)
			return found
		crowd.on_stepped = func(cell: Vector2i) -> void:
			_stepped.append(cell)
			sim.grounds.stepped_on(cell)
	elif is_guest():
		sim.banners.comments.outdoor_positions = _played_outdoor
	else:
		sim.banners.comments.outdoor_positions = own


## A player action: `op` with `args` (see apply()). Offline it is applied and its result returned; on the host it is
## also logged and sent with the next step; on a guest it goes to the host and true is returned.
func act(op: String, args: Array) -> Variant:
	if is_guest():
		net.request(op, _wire(op, args))
		return true
	if not is_host():
		return apply(op, args)
	return _host_apply(NetSession.HOST_ID, op, args)


## Does `op` to the school. The same on every machine, so a guest playing it back ends where the host did.
func apply(op: String, args: Array) -> Variant:
	var session: BuildSession = _view.get("_session")
	var sim: SchoolSim = _view.get("_sim")
	match op:
		"place":
			var def := session.catalog.get_def(String(args[0]))
			return session.place(def, args[1], int(args[2])) if def != null else 0
		"move":
			return session.relocate(int(args[0]), args[1], int(args[2]))
		"sell":
			return session.remove(int(args[0]))
		"paint", "unpaint":
			var ok := session.paint(args[0], String(args[1]), int(args[2])) if op == "paint" \
					else session.unpaint(args[0])
			if ok and _view.get("_nav") != null:
				(_view.get("_nav") as NavGrid).refresh_cell(args[0])
			return ok
		"hire":  # here the candidate itself; from the wire, its dict
			var p: Person = args[0] if args[0] is Person else Person.from_dict(args[0], sim.people)
			(_view.get("_crowd") as Crowd).set_next_hire_position(args[1])
			return sim.hire(p)
		"fire", "expel", "treat", "detain":
			var p := _person(int(args[0]))
			if p == null:
				return false
			var ok := sim.health.can_treat(p) if op == "treat" else true  # a refused one isn't logged
			match op:
				"fire": sim.fire(p)
				"expel": sim.expel(p)
				"treat": sim.health.treat(p)
				"detain": sim.detain(p)
			return ok
		"relocate_staff":  # only the host's people walk; guests are shown where they are
			var p := _person(int(args[0]))
			return is_guest() or p != null and (_view.get("_crowd") as Crowd).relocate_staff(p, args[1])
		"create_student":
			var type := sim.people.get_type(String(args[0]))
			if type == null:
				return false
			sim.create_student(type, String(args[1]), PackedInt32Array(args[2]), int(args[3]))
			return true
		"buy_event":
			return sim.offers.buy(int(args[0]))
		"havoc":
			return sim.events.start(String(args[0]))
		"story":
			var stories: ModStories = _view.get("_stories")
			var step := {"story": String(args[0]), "step": String(args[1])}
			if stories == null or not stories.pending_popups().any(func(p: Dictionary) -> bool:
					return p["story"] == step["story"] and p["step"] == step["step"]):
				return false  # already chosen (two players at once): the first choice stands
			stories.choose(step["story"], step["step"], int(args[2]))
			_view.call("close_story_popup", step["story"], step["step"])
			return true
	push_error("WorldNet: unknown action %s" % op)
	return false


# --- host

## Host: after WorldView advanced by `real_delta` at `speed`. Adds the step to the batch and sends the batch when due.
func end_step(real_delta: float, speed: int) -> void:
	if not is_host():
		return
	for peer: int in _paint_runs.keys():
		_paint_runs[peer]["idle"] += real_delta
		if _paint_runs[peer]["idle"] >= 1.0:
			_end_paint(peer)
	_record(real_delta, speed)
	_batch_age += real_delta
	_check_age += real_delta
	if _check_age >= CHECK_SECONDS:
		_check_age = 0.0
		_batch[-1]["check"] = checksum()
	if _batch_age >= BATCH_SECONDS:
		_send_batch()


## Host: the school's checksum, of everything but the people's figures.
func checksum() -> int:
	var session: BuildSession = _view.get("_session")
	var sim: SchoolSim = _view.get("_sim")
	return SaveGame.to_text({"session": session.to_dict(), "sim": sim.to_dict()}).hash()


func _record(real_delta: float, speed: int) -> void:
	tick += 1
	var t := {"n": tick, "dt": real_delta, "speed": speed, "acts": _pending, "log": _log_pending}
	if not _outdoor.is_empty():
		t["out"] = _outdoor
	if not _stepped.is_empty():
		t["step"] = _stepped
	_batch.append(t)
	_pending = []
	_log_pending = []
	_outdoor = []
	_stepped = []


func _send_batch() -> void:
	if _batch.is_empty():
		return
	var crowd: Crowd = _view.get("_crowd")
	if crowd != null:
		_batch[-1]["people"] = CrowdMirror.snapshot(crowd)
	net.send_ticks(_batch)
	_batch = []
	_batch_age = 0.0


# Actions waiting for the next step go out now in a step of no time, so a copy of the school taken next has them.
func _flush() -> void:
	if not _pending.is_empty() or not _log_pending.is_empty():
		_record(0.0, (_view.get("_session") as BuildSession).clock.speed)
	_send_batch()


func _school_for_guest() -> Dictionary:
	_flush()
	return {"save": _view.call("school_save"), "tick": tick}


func _on_request(peer: int, op: String, args: Array) -> void:
	if not is_host():
		return
	if not _well_formed(op, args):
		push_warning("Multiplayer: ignored a malformed %s from player %d" % [op, peer])
		return
	if op == "resync":
		_flush()
		net.send_resync(peer, _view.call("school_save"), tick)
		return
	if op == "speed":
		var reason := _speed_request(peer, int(args[0]))
		if not reason.is_empty():
			net.refuse_request(peer, reason)
		return
	_host_apply(peer, op, args)


static func _well_formed(op: String, args: Array) -> bool:
	if not _ARG_TYPES.has(op) or args.size() != (_ARG_TYPES[op] as Array).size():
		return false
	for i in args.size():
		if typeof(args[i]) != _ARG_TYPES[op][i]:
			return false
	if op == "hire":  # shortcut: the guest's candidate is trusted (direct-IP play among friends); check its stats
		var d: Dictionary = args[0]  # against the staff type's ranges if games ever open to strangers
		return d.has("id") and d.has("type")
	return true


func _host_apply(peer: int, op: String, args: Array) -> Variant:
	var line := _describe(op, args)  # before the action: a fired or expelled person still has a name
	var result: Variant = apply(op, args)
	_pending.append([op, _wire(op, args)])  # refused ones too: a refusal can post a banner, which guests must post too
	if _succeeded(op, result):
		if op == "paint" or op == "unpaint":
			_note_paint(peer, String(args[1]) if op == "paint" else "erase")
		elif not line.is_empty():
			add_log(peer, line)
	return result


# A stroke is many tiles: one line once the player has painted nothing for a second.
func _note_paint(peer: int, kind: String) -> void:
	var run: Dictionary = _paint_runs.get(peer, {})
	if not run.is_empty() and run["kind"] != kind:
		_end_paint(peer)
		run = {}
	_paint_runs[peer] = {"kind": kind, "n": int(run.get("n", 0)) + 1, "idle": 0.0}


func _end_paint(peer: int) -> void:
	var run: Dictionary = _paint_runs[peer]
	_paint_runs.erase(peer)
	var n := int(run["n"])
	if run["kind"] == "erase":
		add_log(peer, "cleared %d tile%s" % [n, "" if n == 1 else "s"])
	else:
		add_log(peer, "painted %d %s tile%s" % [n, run["kind"], "" if n == 1 else "s"])


static func _succeeded(op: String, result: Variant) -> bool:
	match op:
		"place":
			return int(result) > 0
		"sell":
			return int(result) >= 0
	return result is bool and bool(result) or not result is bool


# The host's rules for speed: only it changes speed; a guest may pause when guests_may_pause, and unpause only a
# pause of its own. "" when allowed (and done), else why not.
func _speed_request(peer: int, speed: int) -> String:
	var clock := (_view.get("_session") as BuildSession).clock
	if peer == NetSession.HOST_ID:
		_view.call("_select_speed", speed)
		return ""
	if speed == 0 and clock.speed == 0:
		return ""  # a guest's school also asks when it stops by itself (bankrupt, a challenge's end)
	if not net.guests_may_pause:
		return "The host has turned off pausing for guests."
	if speed == 0:
		paused_by = peer
		_view.call("_select_speed", 0)
		add_log(peer, "paused the game")
		return ""
	if clock.speed > 0:
		return "Only the host can change the speed."
	if paused_by != peer:
		return "Only %s or the host can unpause." % ("the host" if paused_by == NetSession.HOST_ID
				else net.name_of(paused_by))
	_view.call("_select_speed", _view.get("_resume_speed"))  # the speed the host had, not one the guest asks for
	add_log(peer, "unpaused the game")
	return ""


## Host: the game's speed changed to `speed` (any cause). A pause the host made is the host's.
func speed_changed(speed: int) -> void:
	if speed > 0:
		paused_by = 0
	elif paused_by == 0:
		paused_by = NetSession.HOST_ID


func _on_players_changed() -> void:
	if is_host():
		for peer: int in net.players:
			if not _names.has(peer):
				_names[peer] = net.name_of(peer)
				add_log(peer, "joined")
		for peer: int in _names.keys():
			if not net.players.has(peer):
				add_log(peer, "left")
				_names.erase(peer)
				if paused_by == peer:
					paused_by = NetSession.HOST_ID  # their pause is the host's to lift now
	changed.emit()


# The host closed the school (or the connection broke): a guest plays on alone with its copy.
func _on_ended(reason: String) -> void:
	var session := net
	detach()
	_view.call("show_notice", reason + " You are playing on alone; save to keep this school.")
	session.queue_free()


# --- guest

func _on_refused(reason: String) -> void:
	_view.call("show_notice", reason)


func _on_ticks(ticks: Array) -> void:
	_inbox.append_array(ticks)


## Guest: plays back every tick that has arrived (WorldView._process calls it each frame).
func play_back() -> void:
	if not is_guest() or _waiting_for >= 0:
		return
	while not _inbox.is_empty():
		var t: Dictionary = _inbox.pop_front()
		if int(t["n"]) <= tick:
			continue  # already in the copy of the school this guest loaded
		_play(t)
		if _waiting_for >= 0:
			return


func _play(t: Dictionary) -> void:
	tick = int(t["n"])
	_outdoor = t.get("out", [])
	for a: Array in t["acts"]:
		apply(String(a[0]), a[1])
	for e: Dictionary in t["log"]:
		_append_log(e)
	var session: BuildSession = _view.get("_session")
	session.clock.speed = int(t["speed"])
	var dt := float(t["dt"])
	if dt > 0.0:
		_playing = true
		_view.call("step", dt)
		_playing = false
	var sim: SchoolSim = _view.get("_sim")
	for cell: Vector2i in t.get("step", []):
		sim.grounds.stepped_on(cell)
	_view.call("_show_speed", session.clock.speed)
	if t.has("people"):
		CrowdMirror.show(_view.get("_crowd"), t["people"])
	if t.has("check") and int(t["check"]) != checksum():
		print("Multiplayer: the school drifted from the host's at tick %d; asking for a fresh copy" % tick)
		_waiting_for = tick
		resyncing.emit(true)
		_view.call("show_notice", "Resyncing with the host...")
		net.request("resync", [])


func _played_outdoor() -> Dictionary:
	var out := {}
	if _outdoor.is_empty():
		return out
	var by_id: Dictionary = _outdoor.pop_front()
	var sim: SchoolSim = _view.get("_sim")
	var people := {}
	for p: Person in sim.students + sim.staff:
		people[p.id] = p
	for id: int in by_id:  # in the host's order: the school may draw dice as it goes through them
		if people.has(id):
			out[people[id]] = by_id[id]
	return out


func _on_resync(save: Dictionary, at_tick: int) -> void:
	if not is_guest():
		return
	var camera: GameCamera = _view.get("_camera")
	var at := camera.target
	var zoom := camera.zoom_fov
	if _view.call("load_game", save):
		tick = at_tick
		camera.zoom_fov = zoom  # loading shows the map's start; this player was looking elsewhere
		camera.focus(at)
		load_log(save["state"].get("activity", []))
	_waiting_for = -1
	hook_school()
	resyncing.emit(false)


# --- the activity log

## Adds a line for player `peer` (host and offline); guests get it with the next step.
func add_log(peer: int, text: String) -> void:
	var clock := (_view.get("_session") as BuildSession).clock
	var who := net.name_of(peer) if active() else "You"
	var who_name: String = _names.get(peer, who) if is_host() else who
	var e := {"day": clock.day, "time": clock.time_of_day, "who": who_name, "text": text}
	_append_log(e)
	if is_host():
		_log_pending.append(e)


func load_log(list: Array) -> void:
	entries.clear()
	for e: Dictionary in list:
		entries.append(e)


func _append_log(e: Dictionary) -> void:
	entries.append(e)
	if entries.size() > LOG_LIMIT:
		entries = entries.slice(entries.size() - LOG_LIMIT)
	log_added.emit(e)


# What `op` does, for the log ("" for nothing worth a line).
func _describe(op: String, args: Array) -> String:
	var session: BuildSession = _view.get("_session")
	var sim: SchoolSim = _view.get("_sim")
	match op:
		"place":
			var def := session.catalog.get_def(String(args[0]))
			return "placed %s ($%d)" % [_name(def), def.cost] if def != null else ""
		"move":
			var def := session.def_of(int(args[0]))
			return "moved %s" % _name(def) if def != null else ""
		"sell":
			var def := session.def_of(int(args[0]))
			return "sold %s" % _name(def) if def != null else ""
		"paint", "unpaint":
			return ""  # one line per stroke instead (_note_paint)
		"hire":
			var d: Dictionary = _wire(op, args)[0]
			return "hired %s" % String(d.get("name", "staff"))
		"fire", "expel", "treat", "detain":
			var p := _person(int(args[0]))
			var who := p.display_name() if p != null else "someone"
			return {"fire": "fired %s", "expel": "expelled %s", "treat": "sent %s to the nurse",
					"detain": "sent %s to detention"}[op] % who
		"create_student":
			return "created the student %s" % String(args[1])
		"buy_event":
			var id := sim.offers.slots[int(args[0])] if range(sim.offers.slots.size()).has(args[0]) else 0
			var names: Dictionary = _view.get_script().get_script_constant_map()["EVENT_NAMES"]
			return "bought %s" % String(names.get(id, "an event")) if id != 0 else ""
		"havoc":
			return "started a %s" % String(args[0])
		"story":
			return "chose in a story"
	return ""


func _name(def: BuildingDef) -> String:
	return String(_view.call("_building_display_name", def))


# `args` as they travel: a hire's candidate as its dict.
static func _wire(op: String, args: Array) -> Array:
	return [(args[0] as Person).to_dict(), args[1]] if op == "hire" and args[0] is Person else args


func _person(id: int) -> Person:
	var sim: SchoolSim = _view.get("_sim")
	for p: Person in sim.students + sim.staff:
		if p.id == id:
			return p
	return null
