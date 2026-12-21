# SPDX-License-Identifier: GPL-3.0-or-later
class_name NetSession
extends Node
## One multiplayer connection (docs/multiplayer.md): a host that others join by IP, over ENet (UDP). The host runs the
## school; a guest sends requests and plays back the host's ticks. This node owns its own MultiplayerAPI, set on its own
## branch, so a test can run a host and a guest in one process.

## The school arrived (guest): a SaveGame-shaped {info, state} to load, and the host's tick it was taken after.
signal joined(save: Dictionary, tick: int)
## Joining failed or the host refused (guest), with why.
signal refused(reason: String)
## The connection is over (guest: the host left or was lost).
signal ended(reason: String)
signal players_changed
## A guest asked for something (host): `op` with `args`, from player `peer`.
signal request_received(peer: int, op: String, args: Array)
## A batch of the host's ticks (guest), in order.
signal ticks_received(ticks: Array)
## A fresh copy of the school after the host's tick `tick` (guest, after a checksum mismatch).
signal resync_received(save: Dictionary, tick: int)
## Player `peer`'s pointer and tool (everyone): {"at": Vector3 ground point or null, "tool": String}.
signal cursor_received(peer: int, data: Dictionary)
## The host refused one of this guest's requests.
signal request_refused(reason: String)

enum Role { OFF, HOST, GUEST }

const PORT := 24680
const MAX_GUESTS := 3
const HOST_ID := 1
const COLORS: Array[Color] = [Color("#e8483b"), Color("#2f80ed"), Color("#27ae60"), Color("#f2b705")]

var role := Role.OFF
## Every player, this one included: peer id -> {"name", "color" (index into COLORS)}.
var players: Dictionary = {}
## Hosting setting: whether guests may pause (and lift their own pause).
var guests_may_pause := true
## This player's name, sent when joining.
var player_name := "Player"
## What the host checks before letting a guest in: {"version", "importer", "mods"}.
var compatibility: Dictionary = {}
## Host: makes the school to send a joining guest, as {"save": {info, state}, "tick": int}.
var school_for_guest := Callable()

## Ticks that came before anything listened (a joining guest loads the school in between); WorldNet takes them.
var held_ticks: Array = []
## The port hosted on.
var port := PORT
var _api: SceneMultiplayer = null
var _peer: ENetMultiplayerPeer = null


## Opens this school to guests on UDP `port`. Returns OK or the error.
func host(on_port := PORT) -> Error:
	close()
	port = on_port
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(on_port, MAX_GUESTS)
	if err != OK:
		_peer = null
		return err
	_attach()
	role = Role.HOST
	players = {HOST_ID: {"name": player_name, "color": 0}}
	players_changed.emit()
	return OK


## Connects to a host at `address`; joined or refused follows.
func join(address: String, port := PORT) -> Error:
	close()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address.strip_edges(), port)
	if err != OK:
		_peer = null
		return err
	_attach()
	role = Role.GUEST
	return OK


# The connection's messages go to wherever this node is: it moves (the join window hands it to the school).
func _enter_tree() -> void:
	if _api != null:
		get_tree().set_multiplayer(_api, get_path())


func _exit_tree() -> void:
	if _api != null:
		get_tree().set_multiplayer(null, get_path())


# Freed with its school (a guest back to the menu): the connection goes too.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _api != null:
			_api.multiplayer_peer = null
		if _peer != null:
			_peer.close()


## Leaves (a guest) or closes the school to everyone (the host).
func close() -> void:
	if _api != null:
		_api.multiplayer_peer = null
		if is_inside_tree():
			get_tree().set_multiplayer(null, get_path())
	if _peer != null:
		_peer.close()
	_api = null
	_peer = null
	role = Role.OFF
	players = {}


func is_host() -> bool:
	return role == Role.HOST


func is_guest() -> bool:
	return role == Role.GUEST


## This player's peer id (1 for the host, 0 when off).
func my_id() -> int:
	return _api.get_unique_id() if _api != null else 0


## The name of player `peer`, "Host" for the host when unnamed.
func name_of(peer: int) -> String:
	return String(players.get(peer, {}).get("name", "Player %d" % peer))


## Player `peer`'s colour (their cursor, their dot in the players list).
func color_of(peer: int) -> Color:
	return COLORS[int(players.get(peer, {}).get("color", 0)) % COLORS.size()]


## What a guest must share with the host: this build's version, its import's importer version and the mods on.
static func compatibility_here() -> Dictionary:
	return {"version": str(ProjectSettings.get_setting("application/config/version", "")),
			"importer": ImportJob.IMPORTER_VERSION, "mods": Mods.loaded_list()}


## This machine's IPv4 addresses a guest on the network could use (loopback left out).
static func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a: String in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


# --- host -> guests

## Sends a batch of ticks to every guest.
func send_ticks(ticks: Array) -> void:
	if is_host() and players.size() > 1:
		_ticks.rpc(_pack(ticks))


## Sends guest `peer` a fresh copy of the school (after its tick `tick`).
func send_resync(peer: int, save: Dictionary, tick: int) -> void:
	if is_host():
		_resync.rpc_id(peer, _pack_save(save), tick)


## Tells guest `peer` why its request was refused.
func refuse_request(peer: int, reason: String) -> void:
	if is_host() and peer != HOST_ID:
		_refused_request.rpc_id(peer, reason)


## Changes the guests-may-pause setting and tells everyone.
func set_guests_may_pause(on: bool) -> void:
	guests_may_pause = on
	if is_host():
		_players.rpc(players, guests_may_pause)
		players_changed.emit()


# --- guest -> host

## Asks the host to do `op` with `args` (the host's own requests go straight to request_received).
func request(op: String, args: Array) -> void:
	if is_host():
		request_received.emit(HOST_ID, op, args)
	elif is_guest():
		_request.rpc_id(HOST_ID, op, args)


## Shares this player's pointer and tool with the others.
func send_cursor(data: Dictionary) -> void:
	if role != Role.OFF and players.size() > 1:
		_cursor.rpc(data)


# --- the wire

@rpc("any_peer", "call_remote", "reliable")
func _hello(info: Dictionary) -> void:
	var peer := _api.get_remote_sender_id()
	if not is_host():
		return
	var reason := _incompatibility(info)
	if reason.is_empty() and players.size() > MAX_GUESTS:
		reason = "The school is full (%d players)." % (MAX_GUESTS + 1)
	var school: Dictionary = school_for_guest.call() if school_for_guest.is_valid() else {}
	if reason.is_empty() and school.is_empty():
		reason = "The host has no school open."
	if not reason.is_empty():
		_refuse.rpc_id(peer, reason)
		return
	var used := players.values().map(func(p: Dictionary) -> int: return int(p["color"]))
	var color := range(COLORS.size()).filter(func(c: int) -> bool: return not used.has(c))
	players[peer] = {"name": String(info.get("name", "Player")).left(24), "color": color[0] if not color.is_empty() else 0}
	_players.rpc(players, guests_may_pause)
	_welcome.rpc_id(peer, _pack_save(school["save"]), int(school["tick"]))
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _welcome(save: PackedByteArray, tick: int) -> void:
	# Deferred: opening the school moves this node, which the multiplayer can't take mid-poll (it crashes).
	joined.emit.call_deferred(_unpack_save(save), tick)


@rpc("authority", "call_remote", "reliable")
func _refuse(reason: String) -> void:
	refused.emit(reason)
	_close_soon()


@rpc("authority", "call_remote", "reliable")
func _players(list: Dictionary, may_pause: bool) -> void:
	players = list
	guests_may_pause = may_pause
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _ticks(packed: PackedByteArray) -> void:
	if ticks_received.get_connections().is_empty():
		held_ticks.append_array(_unpack(packed))  # the guest's school is still loading
	else:
		ticks_received.emit(_unpack(packed))


@rpc("authority", "call_remote", "reliable")
func _resync(packed: PackedByteArray, tick: int) -> void:
	resync_received.emit(_unpack_save(packed), tick)


@rpc("authority", "call_remote", "reliable")
func _refused_request(reason: String) -> void:
	request_refused.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _request(op: String, args: Array) -> void:
	var from := _api.get_remote_sender_id()
	if is_host() and players.has(from):  # connected isn't enough: only players the host let in
		request_received.emit(from, op, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _cursor(data: Dictionary) -> void:
	var from := _api.get_remote_sender_id()
	if not players.has(from):
		return
	if is_host():  # guests only hear the host: pass it on
		for peer: int in players:
			if peer != HOST_ID and peer != from:
				_relay_cursor.rpc_id(peer, from, data)
	cursor_received.emit(from, data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _relay_cursor(from: int, data: Dictionary) -> void:
	cursor_received.emit(from, data)


func _attach() -> void:
	_api = SceneMultiplayer.new()
	_api.server_relay = false
	get_tree().set_multiplayer(_api, get_path())
	_api.multiplayer_peer = _peer
	_api.peer_connected.connect(_on_peer_connected)
	_api.peer_disconnected.connect(_on_peer_disconnected)
	_api.connected_to_server.connect(_on_connected)
	_api.connection_failed.connect(_on_connection_failed)
	_api.server_disconnected.connect(_on_server_gone)


func _on_connected() -> void:
	_hello.rpc_id(HOST_ID, compatibility.merged({"name": player_name}))


func _on_connection_failed() -> void:
	_close_soon()
	refused.emit("Could not reach the host. Check the address, and that UDP port %d is open on the host." % PORT)


func _on_server_gone() -> void:
	_close_soon()
	ended.emit("The host closed the school.")


# Inside the connection's own callbacks the multiplayer can't go yet (it is mid-poll): off now, closed after.
func _close_soon() -> void:
	role = Role.OFF
	close.call_deferred()


func _on_peer_connected(_peer_id: int) -> void:
	pass  # a guest is only a player once its hello is accepted


func _on_peer_disconnected(peer_id: int) -> void:
	if is_host() and players.erase(peer_id):
		_players.rpc(players, guests_may_pause)
		players_changed.emit()


func _incompatibility(info: Dictionary) -> String:
	for key: String in ["version", "importer"]:
		if str(info.get(key, "")) != str(compatibility.get(key, "")):
			return "Different ST-Neo %s: the host has %s, you have %s." % [
					"version" if key == "version" else "game import", compatibility.get(key, "?"), info.get(key, "?")]
	var mine: Array = compatibility.get("mods", [])
	var theirs: Array = info.get("mods", [])
	if mine.duplicate() != theirs.duplicate():
		return "Different mods: the host has %s, you have %s." % [
				", ".join(mine) if not mine.is_empty() else "none", ", ".join(theirs) if not theirs.is_empty() else "none"]
	return ""


# Ticks travel as Godot's binary Variant form (exact doubles, cells and positions kept), gzip-compressed.
static func _pack(v: Variant) -> PackedByteArray:
	return _zip(var_to_bytes(v))


static func _unpack(bytes: PackedByteArray) -> Variant:
	return bytes_to_var(_unzip(bytes))


# A school travels in its save file's text form, so a guest loads exactly what a save file would give.
static func _pack_save(save: Dictionary) -> PackedByteArray:
	return _zip(SaveGame.to_text(save).to_utf8_buffer())


static func _unpack_save(bytes: PackedByteArray) -> Dictionary:
	var parsed: Variant = SaveGame.from_text(_unzip(bytes).get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


static func _zip(raw: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	return out + raw.compress(FileAccess.COMPRESSION_GZIP)


static func _unzip(bytes: PackedByteArray) -> PackedByteArray:
	return bytes.slice(4).decompress(bytes.decode_u32(0), FileAccess.COMPRESSION_GZIP)
