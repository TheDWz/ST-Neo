# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Tests for the imported bankruptcy warning, are-you-sure, and banner history dialogs.

const _WORLD := preload("res://scenes/world/world_view.tscn")


func test_bankruptcy_countdown_in_sim() -> void:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	session.clock.start()
	var sim := SchoolSim.new()
	sim.setup(session, PeopleCatalog.new())
	var events: Array[int] = []
	sim.bankruptcy_changed.connect(func(days_left: int) -> void: events.append(days_left))

	session.ledger.charge(session.ledger.money + 100, "test")
	session.clock.advance(session.rules.day_length)
	check_eq(sim.bankruptcy_days_left, 3, "first negative day end starts 3-day countdown")
	check(not sim.bankrupt, "not lost with 3 days left")

	# Recovering above zero cancels the countdown.
	session.ledger.earn(500, "test")
	check_eq(sim.bankruptcy_days_left, -1, "recovering balance clears countdown")
	session.clock.advance(session.rules.day_length)
	check_eq(events, [3], "solvent day end does not warn")

	# Four consecutive negative day ends reach bankruptcy loss.
	session.ledger.charge(session.ledger.money + 100, "test")
	for _i in 4:
		session.clock.advance(session.rules.day_length)
	check_eq(events, [3, 3, 2, 1, 0], "countdown steps 3 -> 2 -> 1 -> 0")
	check_eq(sim.bankruptcy_days_left, 0, "0 days left at loss")
	check(sim.bankrupt, "sim marks school bankrupt at 0")
	session.free()


func test_bankruptcy_dialog_shows_when_money_goes_negative() -> void:
	var view := _load_world()
	if view == null:
		return
	var dialog := view.find_child("ingameui_bankrupcywarning", true, false) as UiScreen
	var session: BuildSession = view.call("get_build_session")
	var sim: SchoolSim = view.call("get_school_sim")
	check(dialog != null, "imported bankruptcy dialog is loaded")
	if dialog == null:
		view.free()
		return
	check(not dialog.visible, "bankruptcy dialog starts hidden")

	session.clock.start()
	session.ledger.charge(session.ledger.money + 500, "test")
	view.call("step", session.rules.day_length)
	check(dialog.visible, "bankruptcy dialog shows when money goes negative")
	check(dialog.widget("Background3").visible, "3 days left artwork is shown")
	check(not dialog.widget("Background0").visible, "lost artwork is hidden while days remain")
	check(dialog.widget("Continue").visible, "Continue is shown during countdown")
	check(dialog.text_label("message").text.contains("cut costs"), "warning message uses original text")
	check_eq(session.clock.speed, 0, "warning pauses the clock")

	dialog.widget("Continue").pressed.emit()
	check(not dialog.visible, "Continue closes the bankruptcy dialog")
	check_eq(session.clock.speed, 1, "Continue resumes the clock")

	# Step through 2 days left, 1 day left, and 0 (game lost).
	for expected_days in [2, 1]:
		view.call("step", session.rules.day_length)
		check(dialog.visible, "dialog reappears at %d days left" % expected_days)
		check(dialog.widget("Background%d" % expected_days).visible, "artwork matches %d days left" % expected_days)
		dialog.widget("Continue").pressed.emit()
	view.call("step", session.rules.day_length)
	check(dialog.visible, "dialog shows on bankruptcy loss")
	check(sim.bankrupt, "sim reaches bankrupt state")
	check(dialog.widget("Background0").visible, "lost artwork is shown at 0 days")
	check(not dialog.widget("Continue").visible, "Continue is hidden when lost")
	check(dialog.text_label("message").text.contains("lost the game"), "loss message uses original text")
	check_eq(session.clock.speed, 0, "loss pauses the clock")
	view.free()


func _load_world() -> Control:
	var import_dir := OS.get_environment("ST_IMPORT")
	if import_dir.is_empty():
		skip("ST_IMPORT is not set")
		return null
	var view: Control = _WORLD.instantiate()
	view.call("set_import_dir", import_dir)
	var loaded := bool(view.call("select_level", "Farmland"))
	check(loaded, "load Farmland")
	if not loaded:
		view.free()
		return null
	return view
