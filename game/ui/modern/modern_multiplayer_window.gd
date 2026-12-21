# SPDX-License-Identifier: GPL-3.0-or-later
class_name ModernMultiplayerWindow
extends ModernWindow
## Multiplayer (docs/multiplayer.md). In a school (WorldView): open it to other players, see who has joined and where
## they can reach it, and the host's "Guests may pause"; a guest can leave. On the main menu: join a school by its
## host's address. The opener frees the window on `closed`.

## The host let this player in: the shell opens `save` (the school after the host's tick `tick`) and gives it
## `session`, the open connection.
signal join_ready(session: NetSession, save: Dictionary, tick: int)

const _ACTIVITY_PX := 200.0

var _view: Control  # the school, or null on the main menu
var _status: Label
var _session: NetSession  # main menu: the connection being made


func _init(view: Control = null) -> void:
	super._init("ST-Neo", "Multiplayer", 440.0)
	name = "MultiplayerWindow"
	_view = view
	if _view != null:
		(_view.call("get_net") as WorldNet).changed.connect(_build)
	action_requested.connect(func(id: String) -> void:
		if id == "close":
			closed.emit())
	_build()


## The line under the controls (tests).
func status() -> String:
	return _status.text


func _build() -> void:
	clear_body()
	var net: WorldNet = _view.call("get_net") if _view != null else null
	if net == null or not net.active():
		body.add_child(label(&"MutedLabel", "YOUR NAME"))
		var name_edit := LineEdit.new()
		name_edit.name = "NameEdit"
		name_edit.text = UserSettings.player_name()
		name_edit.text_changed.connect(func(text: String) -> void: UserSettings.set_player_name(text.strip_edges()))
		body.add_child(name_edit)
	if net == null:
		_join_page()
	elif net.is_host():
		_host_page(net)
	elif net.is_guest():
		_guest_page(net)
	else:
		_open_page()
	_status = label(&"MutedLabel", "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)


func _note(text: String) -> void:
	var l := label(&"Label", text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)


func _open_page() -> void:
	_note("Let other players into this school. They join from Settings > Multiplayer on their main menu, with your "
			+ "address, the same ST-Neo version and the same mods.")
	var open := primary("Open to Multiplayer")
	open.pressed.connect(func() -> void:
		var err: Error = _view.call("open_multiplayer", UserSettings.player_name())
		if err != OK:
			_status.text = "Could not open UDP port %d: %s. Is another game using it?" % [NetSession.PORT,
					error_string(err)])
	body.add_child(open)


func _host_page(net: WorldNet) -> void:
	body.add_child(label(&"MutedLabel", "PLAYERS JOIN AT"))
	var addresses := NetSession.local_addresses()
	_note("\n".join(addresses) if not addresses.is_empty() else "(no network found)")
	_note("UDP port %d. Over the internet, forward that port on your router; allow it through your firewall." %
			net.net.port)
	_players(net)
	var may_pause := toggle()
	may_pause.button_pressed = net.net.guests_may_pause
	may_pause.toggled.connect(net.net.set_guests_may_pause)
	var row := hbox(10)
	var text := label(&"Label", "Guests may pause")
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	row.add_child(may_pause)
	body.add_child(row)
	var close := button("Close to Multiplayer")
	close.pressed.connect(func() -> void: _view.call("close_multiplayer"))
	body.add_child(close)
	_activity(net)


func _guest_page(net: WorldNet) -> void:
	_note("You are in %s's school. Only the host saves it and sets the speed." % net.net.name_of(NetSession.HOST_ID))
	_players(net)
	var leave := button("Leave")
	leave.pressed.connect(func() -> void:
		_view.call("close_multiplayer")
		closed.emit()
		_view.emit_signal("quit_requested"))
	body.add_child(leave)
	_activity(net)


func _players(net: WorldNet) -> void:
	body.add_child(label(&"MutedLabel", "PLAYERS"))
	for peer: int in net.net.players:
		var row := hbox(8)
		var dot := ColorRect.new()
		dot.color = net.net.color_of(peer)
		sized(dot, Vector2(14, 14))
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		row.add_child(label(&"Label", net.net.name_of(peer) + (" (host)" if peer == NetSession.HOST_ID else "")))
		body.add_child(row)


# The activity log, newest first, growing as players act.
func _activity(net: WorldNet) -> void:
	body.add_child(label(&"MutedLabel", "ACTIVITY"))
	var scroll := TouchScroll.new()  # a finger drags it (every modern list must)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sized(scroll, Vector2(0, _ACTIVITY_PX))
	var lines := vbox(2)
	lines.name = "Activity"
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lines)
	body.add_child(scroll)
	var add := func(e: Dictionary) -> void:
		var line := label(&"Label", "Day %d · %s %s" % [int(e["day"]), e["who"], e["text"]])
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(line)
		lines.move_child(line, 0)
	for e: Dictionary in net.entries:
		add.call(e)
	net.log_added.connect(add)
	lines.tree_exiting.connect(func() -> void:  # the window rebuilds, or goes
		if net.log_added.is_connected(add):
			net.log_added.disconnect(add))


func _join_page() -> void:
	body.add_child(label(&"MutedLabel", "HOST'S ADDRESS"))
	var address := LineEdit.new()
	address.name = "AddressEdit"
	address.placeholder_text = "192.168.1.20"
	address.text = UserSettings.last_host()
	body.add_child(address)
	var join := primary("Join")
	join.pressed.connect(func() -> void: _join(address.text.strip_edges()))
	address.text_submitted.connect(func(_text: String) -> void: _join(address.text.strip_edges()))
	body.add_child(join)


func _join(address: String) -> void:
	if address.is_empty() or _session != null:
		return
	UserSettings.set_last_host(address)
	var port := NetSession.PORT
	if address.count(":") == 1:  # host:port; a bare IPv6 address has more colons
		port = int(address.get_slice(":", 1))
		address = address.get_slice(":", 0)
	_session = NetSession.new()
	add_child(_session)
	_session.player_name = UserSettings.player_name()
	_session.compatibility = NetSession.compatibility_here()
	_session.joined.connect(func(save: Dictionary, tick: int) -> void:
		var session := _session
		_session = null
		join_ready.emit(session, save, tick))
	_session.refused.connect(_join_failed)
	_session.ended.connect(_join_failed)
	var err := _session.join(address, port)
	if err != OK:
		_join_failed("Could not connect: %s." % error_string(err))
		return
	_status.text = "Connecting to %s…" % address


func _join_failed(reason: String) -> void:
	if _session != null:
		_session.queue_free()  # its connection closes as it goes (and may be mid-callback now)
		_session = null
	_status.text = reason
