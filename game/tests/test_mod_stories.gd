extends TestCase
## Mod storylines (ModStories): every trigger kind, who/"same", effects, popup choices, save and load mid-story,
## bad files reported, and the example mod's story. Runs on a bare sim; no import needed.

const EXAMPLE_STORIES := "res://../mods/examples/example-content/stories"

static var _folder_n := 0  # tests run on fresh instances; folders must not be reused
var _kept: Array[ModStories] = []  # a sim's signals don't hold the stories, so the test does


# A sim on a bare session with no catalog; illness and fires off (as test_banners does).
func _bare_sim() -> SchoolSim:
	var session := BuildSession.new()
	session.rules = SimRules.new()
	var sim := SchoolSim.new()
	sim.setup(session, null, 1)
	sim.health.disable()
	sim.events.fire_chance_per_day = 0.0
	return sim


func _type(type: String, id := "") -> PersonType:
	var t := PersonType.new()
	t.type = type
	t.id = id if not id.is_empty() else type
	return t


func _add_student(sim: SchoolSim, pid: int, name: String, stat := 50.0, type := "Jock") -> Person:
	var p := Person.new()
	p.id = pid
	p.name = name
	p.type = _type(type)
	p.academics = stat
	p.athletics = stat
	p.obedience = stat
	p.happiness = stat
	sim.students.append(p)
	return p


func _add_staff(sim: SchoolSim, pid: int, type: String) -> Person:
	var p := Person.new()
	p.id = pid
	p.name = "Staff %d" % pid
	p.is_staff = true
	p.type = _type(type)
	sim.staff.append(p)
	return p


func _build(sim: SchoolSim, unique_name: String, id: int) -> void:
	var d := BuildingDef.new()
	d.id = unique_name.to_lower()
	d.unique_name = unique_name
	d.group = "administration"
	sim.session._placed[id] = {"def": d, "node": null, "built_at": sim.session.clock.total_seconds, "rot": 0}


# The calendar turning to Day `day` (no clock time; just the day-end listeners).
func _end_day(sim: SchoolSim, day: int) -> void:
	sim.session.clock.day = day
	sim.session.clock.day_ended.emit(day)


# Writes each of `files` (name -> JSON text, or a Dictionary to stringify) into a fresh mods/<mod>/stories folder.
func _folder(files: Dictionary) -> String:
	_folder_n += 1
	var dir := tmp_dir().path_join("stories_test/mod%d/stories" % _folder_n)
	DirAccess.make_dir_recursive_absolute(dir)
	for name: String in files:
		var f := FileAccess.open(dir.path_join(name), FileAccess.WRITE)
		f.store_string(files[name] if files[name] is String else JSON.stringify(files[name]))
		f.close()
	return dir


func _stories(steps: Array, sim: SchoolSim) -> ModStories:
	var stories := ModStories.load_all(PackedStringArray([_folder({"s.json": {"id": "s", "steps": steps}})]))
	check_eq(stories.errors, PackedStringArray(), "the test story loads cleanly")
	stories.attach(sim)
	_kept.append(stories)
	return stories


func _shown(sim: SchoolSim, text: String) -> bool:
	return text in sim.banners.ticker.history


func _story_money(sim: SchoolSim) -> int:
	var n := 0
	for e: Dictionary in sim.session.ledger.entries:
		if e["kind"] == "story":
			n += int(e["amount"])
	return n


func test_day_every_days_and_after() -> void:
	var sim := _bare_sim()
	var stories := _stories([
		{"id": "d3", "trigger": {"day": 3}, "show": {"ticker": "day three"}},
		{"id": "later", "trigger": {"after": "d3", "days": 2}, "show": {"ticker": "two days on"}},
		{"id": "now", "trigger": {"after": "d3"}, "show": {"ticker": "right after"}},
		{"id": "tick", "trigger": {"every_days": 2}, "once": false, "show": {"ticker": "even day"}},
	], sim)
	_end_day(sim, 2)
	check(not _shown(sim, "day three"), "not before Day 3")
	check_eq(sim.banners.ticker.history.count("even day"), 1, "every_days fires on Day 2")
	_end_day(sim, 3)
	check(_shown(sim, "day three") and _shown(sim, "right after"), "Day 3, and the step after it the same day")
	check(not _shown(sim, "two days on"), "the delayed step waits")
	_end_day(sim, 4)
	check(not _shown(sim, "two days on"), "still waiting on Day 4")
	_end_day(sim, 5)
	check(_shown(sim, "two days on"), "fires two days after")
	_end_day(sim, 6)
	check_eq(sim.banners.ticker.history.count("even day"), 3, "repeats on Days 2, 4 and 6")
	check_eq(sim.banners.ticker.history.count("day three"), 1, "a once step fires once")
	stories.detach()
	_end_day(sim, 8)
	check_eq(sim.banners.ticker.history.count("even day"), 3, "nothing after detach")


func test_day_trigger_catches_up_after_a_missed_day() -> void:
	var sim := _bare_sim()
	_stories([{"id": "d3", "trigger": {"day": 3}, "show": {"ticker": "late"}}], sim)
	_end_day(sim, 5)  # e.g. a save taken just before the Day 3 check
	check(_shown(sim, "late"), "a day trigger fires on the first check from that day on")


func test_stat_triggers() -> void:
	var sim := _bare_sim()
	_stories([
		{"id": "none", "trigger": {"stat": "happiness", "below": 101}, "show": {"ticker": "x"}},
	], sim)
	_end_day(sim, 1)
	check(not _shown(sim, "x"), "a school stat is false with no students")
	sim = _bare_sim()
	_stories([
		{"id": "sad", "trigger": {"stat": "happiness", "below": 30}, "show": {"ticker": "sad school"}},
		{"id": "smart", "trigger": {"stat": "academics", "above": 60, "of": "school"}, "show": {"ticker": "smart"}},
		{"id": "pick", "trigger": {"day": 1}, "who": {"pick": "student", "min_athletics": 80}},
		{"id": "fit", "trigger": {"stat": "athletics", "above": 85, "of": "who"}, "show": {"ticker": "fit {name}"}},
	], sim)
	var a := _add_student(sim, 1, "Ann", 20.0)
	var b := _add_student(sim, 2, "Bo", 30.0)
	b.athletics = 82.0
	_end_day(sim, 1)
	check(_shown(sim, "sad school"), "average happiness 25 is below 30")
	check(not _shown(sim, "smart"), "average academics 25 is not above 60")
	check(not _shown(sim, "fit Bo"), "Bo's athletics 82 is not above 85")
	a.academics = 100.0
	b.academics = 100.0
	b.athletics = 90.0
	_end_day(sim, 2)
	check(_shown(sim, "smart"), "average academics 100 is above 60")
	check(_shown(sim, "fit Bo"), "\"of\": \"who\" reads the story's person")


func test_built_hired_event_and_chance() -> void:
	var sim := _bare_sim()
	_stories([
		{"id": "lab", "trigger": {"built": "ExampleRoboticsLab"}, "show": {"ticker": "lab"}},
		{"id": "lab2", "trigger": {"built": "exampleroboticslab"}, "show": {"ticker": "lab by def id"}},
		{"id": "guard", "trigger": {"hired": "Guard"}, "show": {"ticker": "guard"}},
		{"id": "quake", "trigger": {"event": "earthquake"}, "show": {"ticker": "quake"}},
		{"id": "fire", "trigger": {"event": "fire"}, "show": {"ticker": "fire"}},
		{"id": "never", "trigger": {"chance": 0.0}, "show": {"ticker": "never"}},
		{"id": "always", "trigger": {"chance": 1.0}, "show": {"ticker": "always"}},
		{"id": "both", "trigger": {"all": [{"built": "ExampleRoboticsLab"}, {"hired": "Guard"}]},
				"show": {"ticker": "both"}},
	], sim)
	_end_day(sim, 1)
	for line in ["lab", "guard", "quake", "fire", "both", "never"]:
		check(not _shown(sim, line), "nothing yet: " + line)
	check(_shown(sim, "always"), "chance 1 fires")
	_build(sim, "ExampleRoboticsLab", 10)
	_end_day(sim, 2)
	check(_shown(sim, "lab") and _shown(sim, "lab by def id"), "built: by UniqueName or def id")
	check(not _shown(sim, "both"), "\"all\" waits for every part")
	_add_staff(sim, 5, "Guard")
	sim.events.start("earthquake")
	sim.events.fire_started.emit(10)
	_end_day(sim, 3)
	check(_shown(sim, "guard") and _shown(sim, "both"), "hired, and all of them")
	check(_shown(sim, "quake") and _shown(sim, "fire"), "events since the last day end")
	check(not _shown(sim, "never"), "chance 0 never fires")


func test_chance_is_seeded_and_repeatable() -> void:
	var days := []
	for run in 2:
		var sim := _bare_sim()
		var fired := []
		_stories([{"id": "c", "trigger": {"chance": 0.3}, "once": false, "show": {"ticker": "c"}}], sim)
		for day in range(1, 21):
			var before := sim.banners.ticker.history.size()
			_end_day(sim, day)
			if sim.banners.ticker.history.size() > before:
				fired.append(day)
		days.append(fired)
	check(not days[0].is_empty() and days[0].size() < 20, "a 30%% roll fires some days: %s" % [days[0]])
	check_eq(days[1], days[0], "the same days every run")


func test_who_pick_type_limits_and_same() -> void:
	var sim := _bare_sim()
	_stories([
		{"id": "pick", "trigger": {"day": 1},
				"who": {"pick": "student", "type": "ExampleTinkerer", "min_academics": 60, "max_obedience": 50},
				"show": {"ticker": "picked {name}"}},
		{"id": "again", "trigger": {"after": "pick"}, "who": "same", "show": {"ticker": "same {name}"}},
		{"id": "late", "trigger": {"after": "pick", "days": 1}, "who": "same", "show": {"ticker": "still {name}"}},
		{"id": "boss", "trigger": {"day": 1}, "who": {"pick": "staff", "type": "Teacher"}, "show": {"ticker": "boss"}},
	], sim)
	_add_student(sim, 1, "Jock Joe", 70.0)  # wrong type
	var t := _add_student(sim, 2, "Tina", 70.0, "ExampleTinkerer")  # obedience 70: too high
	_end_day(sim, 1)
	check(not _shown(sim, "picked Tina"), "nobody matches: the step waits")
	t.obedience = 40.0
	_end_day(sim, 2)
	check(_shown(sim, "picked Tina") and _shown(sim, "same Tina"), "picked by type and limits; same is her")
	sim.expel(t)
	_end_day(sim, 3)
	check(not _shown(sim, "still Tina"), "\"same\" waits while the person is gone")
	sim.students.append(t)
	_end_day(sim, 4)
	check(_shown(sim, "still Tina"), "and fires once she is back")
	check(not _shown(sim, "boss"), "the staff pick found no teacher and showed nothing")


func test_effects() -> void:
	var sim := _bare_sim()
	var stories := _stories([
		{"id": "pick", "trigger": {"day": 1}, "who": {"pick": "student", "type": "Nerd"}, "effects": [
			{"money": 250}, {"money": -100}, {"stat": "academics", "add": 30, "to": "who"},
			{"stat": "happiness", "add": -60, "to": "students"}, {"unlock": "ExampleRoboticsLab"},
			{"event": "earthquake"},
		]},
	], sim)
	var jo := _add_student(sim, 1, "Jo", 50.0)
	var ned := _add_student(sim, 2, "Ned", 80.0, "Nerd")
	_end_day(sim, 1)
	check_eq(_story_money(sim), 150, "money in and out, booked as \"story\"")
	check_eq(ned.academics, 100.0, "the person's stat goes up, capped at 100")
	check_eq(jo.academics, 50.0, "the others' stay")
	check_eq([jo.happiness, ned.happiness], [0.0, 20.0], "every student's happiness down, floored at 0")
	check(stories.unlocked.has("ExampleRoboticsLab"), "the unlock is recorded")
	check_eq(sim.events.kind, "earthquake", "the disaster started")


func test_popup_choices_route_to_their_steps() -> void:
	var sim := _bare_sim()
	var stories := _stories([
		{"id": "ask", "trigger": {"day": 1}, "who": {"pick": "student"}, "show": {"popup": {
			"title": "Hi {name}", "text": "Pick one at {school}",
			"choices": [{"label": "Yes"}, {"label": "No", "next": "no"}, {"label": "Later", "next": "later"}]}}},
		{"id": "no", "show": {"ticker": "{name} said no"}},
		{"id": "later", "who": {"pick": "staff"}, "show": {"ticker": "later"}},
	], sim)
	stories.school_name = "Elm High"
	var asked := []
	stories.popup_requested.connect(func(story: String, step: String, title: String, text: String,
			choices: PackedStringArray) -> void: asked.append([story, step, title, text, choices]))
	_add_student(sim, 1, "Ann")
	_end_day(sim, 1)
	check_eq(asked, [["s", "ask", "Hi Ann", "Pick one at Elm High", PackedStringArray(["Yes", "No", "Later"])]],
			"the popup asks with the names filled in")
	check_eq(stories.pending_popups().size(), 1, "it waits for a choice")
	stories.choose("s", "ask", 1)
	check(_shown(sim, "Ann said no"), "\"No\" fires its next step at once")
	check(stories.pending_popups().is_empty(), "answered")
	stories.choose("s", "ask", 2)
	check(not _shown(sim, "later"), "a popup can't be answered twice")
	_end_day(sim, 2)
	check_eq(sim.banners.ticker.history.count("Ann said no"), 1, "a choice target has no trigger of its own")


func test_chosen_step_waits_for_its_person() -> void:
	var sim := _bare_sim()
	var stories := _stories([
		{"id": "ask", "trigger": {"day": 1}, "show": {"popup": {"title": "t", "text": "x",
				"choices": [{"label": "Hire", "next": "thanks"}]}}},
		{"id": "thanks", "who": {"pick": "staff"}, "show": {"ticker": "thanks {name}"}},
	], sim)
	_end_day(sim, 1)
	stories.choose("s", "ask", 0)
	check(not _shown(sim, "thanks Staff 7"), "no staff yet: the chosen step waits")
	_add_staff(sim, 7, "Janitor")
	_end_day(sim, 2)
	check(_shown(sim, "thanks Staff 7"), "and fires at the next day end")


func test_save_and_load_mid_story() -> void:
	var steps := [
		{"id": "pick", "trigger": {"day": 1}, "who": {"pick": "student"}, "effects": [{"unlock": "Lab"}]},
		{"id": "ask", "trigger": {"after": "pick"}, "show": {"popup": {"title": "Club?", "text": "{name}?",
				"choices": [{"label": "Yes", "next": "yes"}]}}},
		{"id": "yes", "show": {"ticker": "yes {name}"}},
		{"id": "news", "trigger": {"after": "pick", "days": 3}, "show": {"newspaper": {"headline": "H", "text": "{name}"}}},
		{"id": "roll", "trigger": {"chance": 0.5}, "once": false, "show": {"ticker": "roll"}},
		{"id": "quake", "trigger": {"event": "earthquake"}, "show": {"ticker": "quake"}},
	]
	var sim := _bare_sim()
	var stories := _stories(steps, sim)
	_add_student(sim, 1, "Ann")
	_add_student(sim, 2, "Bo")
	_end_day(sim, 1)
	var who := String(stories.pending_popups()[0]["text"]).trim_suffix("?")
	sim.events.start("earthquake")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(stories.to_dict()))  # ints come back as floats
	var at_save := sim.banners.ticker.history.size()
	# Carry on in the original to see what should happen.
	var news_a := []
	stories.news_requested.connect(func(h: String, t: String) -> void: news_a.append(t))
	for day in range(2, 8):
		_end_day(sim, day)
	stories.choose("s", "ask", 0)
	var lines_a := Array(sim.banners.ticker.history).slice(0, sim.banners.ticker.history.size() - at_save)
	# A fresh sim with the same school, the stories loaded from the save.
	var sim2 := _bare_sim()
	_add_student(sim2, 1, "Ann")
	_add_student(sim2, 2, "Bo")
	sim2.session.clock.day = 1
	var loaded := ModStories.load_all(PackedStringArray([_folder({"s.json": {"id": "s", "steps": steps}})]))
	loaded.attach(sim2)
	loaded.from_dict(saved)
	check_eq(loaded.unlocked.keys(), ["Lab"], "unlocks survive")
	check_eq(loaded.pending_popups().size(), 1, "the open popup survives")
	check_eq(loaded.pending_popups()[0]["choices"], PackedStringArray(["Yes"]), "with its choices")
	var news_b := []
	loaded.news_requested.connect(func(h: String, t: String) -> void: news_b.append(t))
	for day in range(2, 8):
		_end_day(sim2, day)
	loaded.choose("s", "ask", 0)
	check_eq(Array(sim2.banners.ticker.history), lines_a, "the same lines, rolls included, after the load")
	check_eq(news_b, [who], "the delayed story came on time, about the same person")
	check_eq(news_b, news_a, "as it did without the load")
	check(_shown(sim2, "quake"), "an event seen before the save still counts")
	check(_shown(sim2, "yes " + who), "the saved popup's choice still routes")


func test_load_drops_stories_no_longer_loaded() -> void:
	var sim := _bare_sim()
	var stories := _stories([{"id": "a", "trigger": {"day": 1}, "show": {"ticker": "a"}}], sim)
	stories.from_dict({"stories": {"gone": {"fired": {"x": 1}}}, "popups": [
			{"story": "gone", "step": "x", "title": "", "text": "", "choices": []}]})
	check(stories.pending_popups().is_empty(), "a removed mod's popup is dropped")
	_end_day(sim, 1)
	check(_shown(sim, "a"), "the loaded story runs from the start")
	stories.from_dict({})
	check_eq(stories.to_dict()["stories"]["s"]["fired"], {}, "an empty save is a fresh start")


func test_bad_files_are_reported_and_skipped() -> void:
	var good := {"id": "good", "steps": [{"id": "a", "trigger": {"day": 1}}]}
	var dir := _folder({
		"0_good.json": good,
		"broken.json": "{\"id\": \"x\", \"steps\": [",
		"list.json": [1, 2],
		"nosteps.json": {"id": "nosteps"},
		"bad.json": {"id": "bad", "steps": [
			{"id": "dup", "trigger": {"day": 1}},
			{"id": "dup", "trigger": {"day": 2}},
		]},
		"worse.json": {"id": "worse", "steps": [
			{"id": "t1", "trigger": {"weather": "rain"}},
			{"id": "t2", "trigger": {"stat": "luck", "below": 3}},
			{"id": "t3", "trigger": {"after": "nowhere"}},
			{"id": "t4", "trigger": {"all": [{"day": 1}, {"event": "flood"}]}},
			{"id": "t5", "trigger": {"day": 1}, "who": "same"},
			{"id": "t6", "trigger": {"day": 1}, "show": {"popup": {"title": "a", "text": "b", "choices": [
					{"label": "1"}, {"label": "2"}, {"label": "3"}, {"label": "4"}]}}},
			{"id": "t7", "trigger": {"day": 1}, "show": {"popup": {"title": "a", "text": "b",
					"choices": [{"label": "1", "next": "missing"}]}}},
			{"id": "t8", "trigger": {"day": 1}, "effects": [{"money": "lots"}, {"teleport": 1}, {"event": "fire"}]},
			{"id": "t9"},
			{"id": "t10", "trigger": {"chance": 2}, "colour": "red"},
		]},
	})
	var stories := ModStories.load_all(PackedStringArray([dir]))
	check_eq(stories.story_ids(), PackedStringArray(["good"]), "only the good story loads")
	var text := "\n".join(stories.errors)
	for want in ["broken.json: line", "list.json: needs", "nosteps.json: needs",
			"bad.json: dup: a second step", "worse.json: t1: unknown trigger", "t2: unknown stat \"luck\"",
			"t3: \"after\" names no step", "t4: unknown event \"flood\"", "t5: \"who\": \"same\" but no step picks",
			"t6: \"choices\" must be a list of up to 3", "t7: choice \"1\" goes to no step", "t8: \"money\" needs a number",
			"t8: unknown effect", "t8: unknown event \"fire\"", "t9: needs a \"trigger\"", "t10: \"chance\" must be",
			"t10: unknown key \"colour\""]:
		check(want in text, "reported: %s\n%s" % [want, text])
	check(text.contains("mod%d/stories/bad.json: dup" % _folder_n), "errors name the mod, its file and the step")


func test_later_mod_replaces_a_story_with_the_same_id() -> void:
	var first := _folder({"a.json": {"id": "same-id", "steps": [{"id": "a", "trigger": {"day": 1},
			"show": {"ticker": "first"}}]}})
	var second := _folder({"b.json": {"id": "same-id", "steps": [{"id": "a", "trigger": {"day": 1},
			"show": {"ticker": "second"}}]}})
	var sim := _bare_sim()
	var stories := ModStories.load_all(PackedStringArray([first, second]))
	stories.attach(sim)
	_end_day(sim, 1)
	check(_shown(sim, "second") and not _shown(sim, "first"), "the later mod's story wins")


func test_the_example_story() -> void:
	var dir := ProjectSettings.globalize_path(EXAMPLE_STORIES).simplify_path()
	var stories := ModStories.load_all(PackedStringArray([dir]))
	check_eq(stories.errors, PackedStringArray(), "the example story is valid")
	check_eq(stories.story_ids(), PackedStringArray(["robot-club"]), "it loads")
	var sim := _bare_sim()
	stories.attach(sim)
	stories.school_name = "Maple Hill"
	var popups := []
	var news := []
	stories.popup_requested.connect(func(story: String, step: String, _t: String, text: String,
			choices: PackedStringArray) -> void: popups.append([story, step, text, choices]))
	stories.news_requested.connect(func(h: String, _t: String) -> void: news.append(h))
	var kid := _add_student(sim, 1, "Robin", 40.0)
	_end_day(sim, 1)
	check(sim.banners.ticker.history.is_empty(), "quiet on Day 1")
	_end_day(sim, 2)
	check(sim.banners.ticker.current.begins_with("Robin keeps sketching robots"), "Day 2: Robin's wish")
	check(sim.banners.ticker.current.contains("Maple Hill"), "with the school's name")
	_end_day(sim, 3)
	check(popups.is_empty(), "no offer before the lab stands")
	_build(sim, "ExampleRoboticsLab", 20)
	_end_day(sim, 4)
	check_eq(popups.size(), 1, "the lab is built: the offer")
	if popups.is_empty():
		return
	check(String(popups[0][2]).contains("Robin"), "about Robin")
	check_eq(popups[0][3].size(), 2, "fund it or not")
	stories.choose("robot-club", "offer", 0)
	check_eq(_story_money(sim), -500, "funding costs $500")
	check_eq(kid.happiness, 50.0, "the students are happier")
	check(sim.banners.ticker.current.contains("Robot Club is open"), "the club opens")
	for day in range(5, 8):
		_end_day(sim, day)
		check_eq(news.size(), 1 if day >= 7 else 0, "the newspaper story three days later (Day %d)" % day)


func test_setting_trigger_follows_the_mods_setting() -> void:
	var saved := UserSettings.path
	UserSettings.path = tmp_dir().path_join("stories_setting.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var club := {"key": "club", "label": "Club", "type": "toggle", "default": false}
	var steps := [{"id": "on", "trigger": {"all": [{"day": 1}, {"setting": "club", "is": true}]}, "once": false,
			"show": {"ticker": "club on"}}]
	var dir := _folder({})
	var manifest := FileAccess.open(dir.get_base_dir().path_join("mod.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify({"id": "clubmod", "settings": [club]}))
	manifest.close()
	var f := FileAccess.open(dir.path_join("s.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "s", "steps": steps}))
	f.close()
	f = FileAccess.open(dir.path_join("t.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "t", "steps": [
		{"id": "a", "trigger": {"setting": "nope", "is": true}},
		{"id": "b", "trigger": {"setting": "club", "is": "yes"}},
	]}))
	f.close()
	var stories := ModStories.load_all(PackedStringArray([dir]))
	check_eq(stories.story_ids(), PackedStringArray(["s"]), "the good story loads")
	check_eq(stories.errors, PackedStringArray([
		"mod%d/stories/t.json: a: \"setting\" names no setting in this mod's mod.json: \"nope\"" % _folder_n,
		"mod%d/stories/t.json: b: \"setting\" \"club\" needs \"is\": a value it can have" % _folder_n,
	]), "an unknown key or a value it can't have is an error")
	var sim := _bare_sim()
	stories.attach(sim)
	_kept.append(stories)
	_end_day(sim, 1)
	check(not _shown(sim, "club on"), "off by default")
	ModSettings.set_value("clubmod", ModSettings.parse([club]).defs[0], true)
	_end_day(sim, 2)
	check(_shown(sim, "club on"), "fires once the player turns it on")
	UserSettings.path = saved
