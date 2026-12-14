# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## The School Gazette's story queue and issues (docs/newspaper.md), from synthetic sim state, and the
## paper's page against the import (skips without ST_IMPORT).


# A sim on a bare session with illness and fires off.
func _bare_sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	sim.events.fire_chance_per_day = 0.0
	return sim


func _student(academics := 50.0) -> Person:
	var s := Person.new()
	s.academics = academics
	s.athletics = academics
	s.happiness = academics
	return s


func _staffer() -> Person:
	var p := Person.new()
	p.is_staff = true
	return p


# Ends day `day` the way the clock does.
func _end_day(sim: SchoolSim, day: int) -> void:
	sim.session.clock.day = day
	sim.session.clock.day_ended.emit(day)


# The stories of the newest issue.
func _last(sim: SchoolSim) -> Array:
	return sim.news.issues[-1]["types"]


func test_dedupe_sort_five_and_clear() -> void:
	var sim := _bare_sim()
	var news := sim.news
	for t in [45, 18, 3, 18, 0, 2, 19, 1]:
		news.add(t)
	check_eq(news.queue.size(), 7, "a type already queued is not added again")
	var issue := news.make_issue()
	# keys: 0 -> 0, 1 -> 1, 2 -> 2, 18 -> 2, 3 -> 3, 19 -> 3, 45 -> 29; ties keep the order added.
	check_eq(issue["types"], [0, 1, 18, 2, 3], "the five most important, lead first, ties in added order")
	check(news.queue.is_empty(), "the queue is emptied, dropped stories are lost")
	news.add(19)
	news.add(4)
	check_eq(news.make_issue()["types"].slice(0, 2), [19, 4], "3 month anniversary (key 3) comes before fire (key 4)")
	check_eq(news.issues.size(), 2, "every issue is kept")
	sim.session.free()


func test_sort_keys() -> void:
	check_eq(SchoolNews.sort_key(0), 0, "bankruptcy")
	check_eq(SchoolNews.sort_key(16), 16, "type 16 keeps its number")
	check_eq(SchoolNews.sort_key(17), 1, "new school")
	check_eq(SchoolNews.sort_key(40), 24, "book sale")
	check_eq(SchoolNews.sort_key(45), 29, "video game")


func test_fillers_make_five_without_repeats_and_birthday_needs_staff() -> void:
	var sim := _bare_sim()
	for i in 60:
		var types: Array = sim.news.make_issue()["types"]
		check_eq(types.size(), 5, "every issue has five stories")
		var seen := {}
		for t: int in types:
			check(t >= 40 and t <= 45 and t != SchoolNews.BIRTHDAY and not seen.has(t),
					"no staff: five different fillers, no birthday")
			seen[t] = true
	sim.staff.append(_staffer())
	var birthdays := 0
	for i in 60:
		var types: Array = sim.news.make_issue()["types"]
		check_eq(types.size(), 5, "five stories with staff")
		if SchoolNews.BIRTHDAY in types:
			birthdays += 1
	check(birthdays > 0, "with staff a birthday comes up")
	sim.session.free()


func test_start_issue_leads_with_new_school() -> void:
	var sim := _bare_sim()
	sim.news.begin()
	check_eq(sim.news.issues.size(), 1, "one issue at the start")
	check_eq(_last(sim)[0], SchoolNews.NEW_SCHOOL, "it leads with the new school")
	check_eq(sim.news.issues[0]["day"], 1, "day 0 is stored as day 1")
	sim.session.free()


func test_issues_on_days_4_7_10() -> void:
	var sim := _bare_sim()
	for day in range(1, 11):
		_end_day(sim, day)
	check_eq(sim.news.issues.size(), 3, "days 4, 7 and 10")
	check_eq([sim.news.issues[0]["day"], sim.news.issues[1]["day"], sim.news.issues[2]["day"]], [4, 7, 10], "issue days")
	sim.session.free()


func test_disasters_fire_and_offers() -> void:
	var sim := _bare_sim()
	sim.events.started.emit("tornado")
	sim.events.started.emit("hurricane")
	sim.events.started.emit("earthquake")
	sim.events.fire_started.emit(1)
	sim.offers.offered.emit(SchoolOffers.STAFF_MEETING)
	sim.offers.offered.emit(SchoolOffers.SCHOOL_DANCE)
	check_eq(sim.news.queue, [1, 2, 3, 4, 23, 27], "disasters, fire and upcoming events")
	sim.session.free()


func test_population_milestones() -> void:
	var sim := _bare_sim()
	for i in 100:
		sim.students.append(_student())
		sim.enrolled.emit(sim.students[-1])
	check_eq(sim.news.queue, [35], "the 100th student")
	sim.students.append(_student())
	sim.enrolled.emit(sim.students[-1])
	check_eq(sim.news.queue, [35], "101 is nothing")
	sim.session.free()


func test_money_and_anniversary_stories() -> void:
	var sim := _bare_sim()
	sim.session.ledger.earn(1000000, "t")
	_end_day(sim, 90)
	check_eq(sim.news.queue, [18, 22], "millionaire and the 3 month anniversary")
	sim.news.queue.clear()
	sim.session.ledger.charge(sim.session.ledger.money + 5, "t", "")
	_end_day(sim, 365)
	check_eq(sim.news.queue, [0, 19], "bankruptcy and the 1 year anniversary")
	sim.session.free()


func test_left_fired_and_illness_thresholds() -> void:
	var sim := _bare_sim()
	for i in 20:
		sim.students.append(_student())
	for i in 3:
		sim.staff.append(_staffer())
	# 2 of 20 students sick is 1/10; 1 is not enough.
	sim.students[0].illness = SchoolHealth.FLU
	sim.students[1].illness = SchoolHealth.LICE
	sim.students[2].illness = SchoolHealth.LICE
	sim.students[3].illness = SchoolHealth.INJURED
	sim.students[4].illness = SchoolHealth.INJURED
	# Students left: 2 against 20 now (2 >= 22/10); staff fired: 1 of 3 left + 1.
	sim.left.emit(sim.students[0])
	sim.left.emit(sim.students[0])
	sim.fired.emit(sim.staff[0])
	_end_day(sim, 4)
	var types := _last(sim)
	check_eq(types.slice(0, 4), [7, 9, 10, 11], "lice, injured, leave and layoffs by key; flu (1) is below a tenth")
	check_eq([sim.news.students_left, sim.news.staff_fired], [0, 0], "the counters reset after a newspaper day")
	# One student left among 20 is under a tenth of 21; nobody fired is no layoff.
	sim.left.emit(sim.students[0])
	_end_day(sim, 5)
	_end_day(sim, 6)
	_end_day(sim, 7)
	check(not (SchoolNews.STUDENTS_LEAVE in _last(sim)) and not (SchoolNews.STAFF_LAYOFFS in _last(sim)),
			"no leave story under a tenth, no layoffs without firings")
	sim.session.free()


func test_star_stories() -> void:
	var sim := _bare_sim()
	for i in 10:
		sim.students.append(_student())
	sim.rules.points_for_one_star = 1.0
	var points := sim.star_rating()
	check(points > 0.0, "ten students give some rating")
	for want in [[5.2, 29], [4.3, 30], [3.1, 31]]:
		sim.rules.points_for_one_star = points / want[0]
		_end_day(sim, 4)
		check_eq(_last(sim)[0], want[1], "%d stars lead" % int(want[0]))
		_end_day(sim, 5)
		_end_day(sim, 6)
		sim.news.issues.clear()
	sim.rules.points_for_one_star = points / 2.5
	_end_day(sim, 4)
	check(not (29 in _last(sim) or 30 in _last(sim) or 31 in _last(sim)), "under 3 stars: no star story")
	sim.session.free()


func test_graph_rises_and_drops() -> void:
	var sim := _bare_sim()
	var s := _student(50.0)
	sim.students.append(s)
	_end_day(sim, 1)
	_end_day(sim, 2)
	_end_day(sim, 3)
	# Report card percents are 100 x sqrt(stat / 100): 50 -> 71, 90 -> 95.
	s.academics = 90.0
	s.athletics = 10.0
	_end_day(sim, 4)
	var types := _last(sim)
	check(SchoolNews.ACADEMICS_RISE in types, "academics up 24 over 3 days")
	check(SchoolNews.ACADEMICS_DROP + 1 in types, "athletics down over 3 days")
	check(not (SchoolNews.ACADEMICS_RISE + 1 in types), "athletics is not rising")
	# Under four samples nothing is checked.
	var young := _bare_sim()
	young.students.append(_student(90.0))
	_end_day(young, 4)
	check(not (SchoolNews.ACADEMICS_RISE in _last(young)), "fewer than four daily samples")
	sim.session.free()
	young.session.free()


func test_every_story_has_text_and_view_pages() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string(imp_dir.path_join("ui/newspaper_text.json")))
	if not json is Dictionary:
		skip("the import has no newspaper text")
		return
	var strings := (json["strings"] as Dictionary).keys()
	check_eq(strings.size(), 92, "46 headline/article pairs")
	# Every story type has its own non-empty pair (types 16 has none), and the pair index runs 0..45 once.
	var seen := {}
	for type in range(0, 47):
		var at := SchoolNews.text_index(type)
		if type == SchoolNews.NO_TEXT_TYPE:
			check_eq(at, -1, "type 16 has no text")
			continue
		check(at >= 0 and at + 1 < strings.size() and not seen.has(at), "story %d has its own pair" % type)
		seen[at] = true
		check(not String(strings[at]).is_empty() and not String(strings[at + 1]).is_empty(), "story %d has text" % type)
	# The groups the file lists in reverse, by short headline checks.
	var heads := {19: "1 year", 22: "3 month", 29: "5 star", 31: "3 star", 32: "400", 35: "100", 17: "New School",
			23: "Staff meeting", 46: "Beautiful", 0: "Bankruptcy", 45: "video game"}
	for type: int in heads:
		check(String(heads[type]) in String(strings[SchoolNews.text_index(type)]), "story %d headline" % type)

	var sim := _bare_sim()
	sim.staff.append(_staffer())
	var paper := NewspaperView.new()
	if not paper.setup(imp_dir):
		check(false, "the newspaper layouts load")
		paper.free()
		sim.session.free()
		return
	sim.news.begin()
	for day in range(1, 8):
		_end_day(sim, day)
	check_eq(sim.news.issues.size(), 3, "start, day 4 and day 7")
	paper.open(sim.news, sim.offers)
	var screen := paper.paper_screen()
	check_eq(paper.shown_index(), 2, "opening shows the newest issue")
	check_eq(screen.text_label("school_day").text, "7", "its day")
	for slot in [["headline_col2", "article_col2"], ["headline_col1", "article_col1"],
			["headline_col1b", "article_col1b"], ["headline_col3", "article_col3"],
			["headline_col3b", "article_col3b"]]:
		check(not screen.text_label(slot[0]).text.is_empty() and not screen.text_label(slot[1]).text.is_empty(),
				"%s has a headline and an article" % slot[0])
	check_eq(screen.widget("Images").frame, sim.news.issues[2]["types"][0], "the photo is the lead story's")
	screen.widget("Next").pressed.emit()
	check_eq(paper.shown_index(), 2, "NEXT stops at the newest")
	screen.widget("Prev").pressed.emit()
	check_eq(paper.shown_index(), 1, "BACK steps to the older issue")
	check_eq(screen.text_label("school_day").text, "4", "the older issue's day")
	screen.widget("Prev").pressed.emit()
	screen.widget("Prev").pressed.emit()
	check_eq(paper.shown_index(), 0, "BACK stops at the first")
	check_eq(screen.text_label("headline_col2").text, "New School starts!", "the start issue leads with the new school")
	_end_day(sim, 8)
	_end_day(sim, 9)
	_end_day(sim, 10)
	check_eq(paper.shown_index(), 3, "a new issue while open jumps to the newest")
	paper.free()
	sim.session.free()


func test_mod_stories_take_filler_slots_and_are_saved() -> void:
	var sim := _bare_sim()
	sim.news.add_text("Robot Club Rolls Out", "It waters the flower beds.")
	var saved := sim.news.to_dict()
	var again := _bare_sim()
	again.news.from_dict(saved)
	check_eq(again.news.texts.size(), 1, "a waiting mod story is saved")
	var issue := again.news.make_issue()
	check_eq(issue["types"].size(), SchoolNews.SLOTS - 1, "it takes one of the game's five slots")
	check(again.news.texts.is_empty(), "and is used up")
	var shown := NewspaperView.stories_of(StringTable.new(), issue)
	check_eq(shown[SchoolNews.SLOTS - 1], {"headline": "Robot Club Rolls Out", "article": "It waters the flower beds."},
			"the page shows it after the game's stories")
	for i in 6:
		again.news.add_text("Story %d" % i, "")
	check_eq((again.news.make_issue()["texts"] as Array).size(), SchoolNews.SLOTS - 1, "never the lead story")
	check_eq(again.news.texts.size(), 2, "the rest wait for the next issue")
