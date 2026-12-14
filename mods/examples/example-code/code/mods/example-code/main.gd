extends StNeoMod
## The example code mod: a rail button that opens a small window, a weekly ticker line, and a number kept in the
## save. Built into code.zip by tools/make_mod.sh. Wiki: Scripting-API.

var _game: ModGame
var _weeks := 0  # weekly reports posted in this school (saved)


func _level_loaded(game: ModGame) -> void:
	_game = game
	_weeks = 0
	game.add_rail_button("example_report", "Report", "star", _open_report)


func _day_ended(game: ModGame) -> void:
	var day := game.session.clock.day
	if day > 0 and day % 7 == 0:
		_weeks += 1
		game.post_ticker("Week %d report: %d students, %s in the bank." % [_weeks, game.sim.students.size(),
				Ledger.format_money(game.session.ledger.money)])


func _save_state() -> Dictionary:
	return {"weeks": _weeks}


func _load_state(state: Dictionary) -> void:
	_weeks = int(state.get("weeks", 0))


func _open_report() -> void:
	var win := ModernWindow.new("Example mod", "School report")
	var students := _game.sim.students
	var average := 0.0
	for p in students:
		average += p.academics
	average = average / students.size() if not students.is_empty() else 0.0
	win.body.add_child(win.label(&"Label", "%d students, %d staff" % [students.size(), _game.sim.staff.size()]))
	win.body.add_child(win.label(&"Label", "Average academics: %d" % roundi(average)))
	win.body.add_child(win.label(&"MutedLabel", "Weekly reports so far: %d" % _weeks))
	var close := win.primary("Close")
	close.pressed.connect(win.closed.emit)
	win.body.add_child(close)
	_game.open_window(win)
