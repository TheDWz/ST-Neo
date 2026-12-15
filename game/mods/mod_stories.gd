class_name ModStories
extends RefCounted
## Mod storylines: short scripted stories a mod adds in `<mod>/stories/*.json`. Each file is one story:
## `{"id": "robot-club", "steps": [ ... ]}`. A story id must be unique; a later mod's story with the same id
## replaces an earlier one. Bad files are listed in `errors` (file, step, what is wrong) and skipped whole;
## nothing here ever stops the game.
##
## When steps run: at each day end (SchoolClock.day_ended(day), when the calendar turns to Day `day`), every
## story's steps are checked once, in file order, so a step can follow one above it on the same day. A step whose
## trigger holds (and whose `who` finds someone) fires: its effects apply, then it shows its text. A step fires
## once unless it says `"once": false`; a repeating step fires at most once a day while its trigger holds.
## The only other time a step fires is a popup choice (`choose()`), which fires its `next` step at once.
##
## A step: `{"id", "trigger", "who", "show", "effects", "once"}`; only `id` is required.
##
## "trigger" (one of these; a step without one fires only as a popup choice's `next`):
## - `{"day": N}`: Day N has come (it fires on the first day end from Day N on).
## - `{"every_days": N}`: every Nth day (Day N, 2N, ...); for `"once": false` steps.
## - `{"stat": "academics|athletics|obedience|happiness", "below": X}` or `"above": X`, with `"of": "school"`
##   (the students' average, the default; false with no students) or `"of": "who"` (the story's person).
## - `{"built": "<building UniqueName or def id>"}`: such a building stands now.
## - `{"hired": "<staff Type or type id>"}`: such a staff member works here now.
## - `{"event": "tornado|earthquake|hurricane|fire"}`: one happened since the last day end.
## - `{"after": "<step id>", "days": N}`: that step has fired, N days ago or more (`days` defaults to 0).
## - `{"chance": 0.1}`: a 10% roll at each check.
## - `{"setting": "<key>", "is": <value>}`: the story's mod has that setting (mod.json "settings") at that value.
## - `{"all": [trigger, ...]}`: every trigger in the list holds.
##
## "who" picks the person the story is about, remembered by the story for later steps (and their `{name}`):
## - `{"pick": "student"|"staff", "type": "<PersonType type or id>", "min_<stat>": X, "max_<stat>": X}`: a random
##   person who matches (`type` and the limits are optional).
## - `"same"`: the person an earlier step picked.
## When nobody matches (or the same person has left), the step waits and is tried again at the next day end.
##
## "show" (any of these; text may use `{name}`, the story's person, and `{school}`):
## - `{"ticker": "text"}`: a line on the banner ticker.
## - `{"popup": {"title", "text", "choices": [{"label", "next": "<step id>"}]}}`: a window with up to 3 choices;
##   picking one fires its `next` step (none: the window just closes). With no choices the UI shows an OK.
## - `{"newspaper": {"headline", "text"}}`: a story in the next issue (news_requested).
##
## "effects", a list of:
## - `{"money": N}`: add N dollars (negative takes them away, even into the red).
## - `{"stat": "<stat>", "add": N, "to": "who"|"students"}`: change the story's person or every student (0-100).
## - `{"event": "tornado|earthquake|hurricane"}`: start a disaster.
## - `{"unlock": "<building UniqueName>"}`: unlock a building (added to `unlocked`).

## A popup step fired: show it, then call choose(story_id, step_id, index) with the player's pick.
signal popup_requested(story_id: String, step_id: String, title: String, text: String, choices: PackedStringArray)
## A newspaper step fired: add this story to the next issue.
signal news_requested(headline: String, text: String)

const STATS := ["academics", "athletics", "obedience", "happiness"]
const MAX_CHOICES := 3
## Each trigger kind and the keys it may have.
const TRIGGER_KEYS := {
	"all": ["all"], "day": ["day"], "every_days": ["every_days"], "stat": ["stat", "below", "above", "of"],
	"built": ["built"], "hired": ["hired"], "event": ["event"], "after": ["after", "days"], "chance": ["chance"],
	"setting": ["setting", "is"],
}
const EFFECT_KEYS := {"money": ["money"], "stat": ["stat", "add", "to"], "event": ["event"], "unlock": ["unlock"]}
const STEP_KEYS := ["id", "trigger", "who", "show", "effects", "once"]

## What was wrong with the files loaded, one line each ("<mod>/stories/<file>: <step>: <problem>").
var errors := PackedStringArray()
## Building UniqueNames stories have unlocked, name -> true.
var unlocked := {}
## What `{school}` says in story text.
var school_name := "the school"

var _stories: Array[Dictionary] = []  # {"id", "steps", "by_id": {step id: step}, "mod", "settings"}, in load order
var _state := {}  # story id -> {"fired": {step id: day}, "who": person id, "name": String, "chosen": {step id: true}}
var _seen := {}  # event kinds since the last day end
var _popups: Array[Dictionary] = []  # popups waiting for a choice: {"story", "step", "title", "text", "choices"}
var _rng := RandomNumberGenerator.new()  # the stories' own dice, so they never shift the sim's
var _sim: SchoolSim


func _init() -> void:
	_rng.seed = 1


## Every story in `folders` (ModContent.mod_folders("stories"), first loaded first).
static func load_all(folders: PackedStringArray) -> ModStories:
	var out := ModStories.new()
	var by_id := {}
	for folder in folders:
		var mod := ModLoader.read_manifest(folder.get_base_dir())  # once per mod: its id and settings
		var mod_id := String(mod.get("id", folder.get_base_dir().get_file()))
		var files := Array(DirAccess.get_files_at(folder)).filter(
				func(f: String) -> bool: return f.get_extension().to_lower() == "json")
		files.sort()
		for f: String in files:
			var story := out._parse(folder.path_join(f), mod_id, mod.get("settings", []))
			if not story.is_empty():
				by_id[story["id"]] = story
	for story: Dictionary in by_id.values():
		out._stories.append(story)
		out._state[story["id"]] = _fresh()
	return out


## Story ids loaded, in load order.
func story_ids() -> PackedStringArray:
	return PackedStringArray(_stories.map(func(s: Dictionary) -> String: return s["id"]))


## Runs the stories in `sim` from now on.
func attach(sim: SchoolSim) -> void:
	_sim = sim
	sim.session.clock.day_ended.connect(_on_day_ended)
	sim.events.started.connect(_on_event)
	sim.events.fire_started.connect(_on_fire)


func detach() -> void:
	if _sim == null:
		return
	_sim.session.clock.day_ended.disconnect(_on_day_ended)
	_sim.events.started.disconnect(_on_event)
	_sim.events.fire_started.disconnect(_on_fire)
	_sim = null


## The player picked choice `index` in the popup of step `step_id`: its `next` step fires now (or, if its `who`
## finds nobody, at a later day end). Ignored unless that popup is waiting.
func choose(story_id: String, step_id: String, index: int) -> void:
	var at := -1
	for i in _popups.size():
		if _popups[i]["story"] == story_id and _popups[i]["step"] == step_id:
			at = i
	if at < 0:
		return
	_popups.remove_at(at)
	var story := _story(story_id)
	var choices := _choices(story["by_id"].get(step_id, {}))  # the mod's file may have changed since the save
	if index < 0 or index >= choices.size() or not (choices[index] as Dictionary).has("next"):
		return
	var next: Dictionary = story["by_id"][choices[index]["next"]]
	_state[story_id]["chosen"][next["id"]] = true
	if _sim != null and _may_fire(story, next):
		_fire(story, next, _sim.session.clock.day)


## Popups still waiting for a choice (each {"story", "step", "title", "text", "choices"}): show them again after
## a load.
func pending_popups() -> Array[Dictionary]:
	return _popups.duplicate(true)


func to_dict() -> Dictionary:
	var stories := {}
	for id: String in _state:
		var s: Dictionary = _state[id]
		stories[id] = {"fired": s["fired"], "who": s["who"], "name": s["name"], "chosen": s["chosen"].keys()}
	return {"stories": stories, "seen": _seen.keys(), "unlocked": unlocked.keys(), "popups": _popups.duplicate(true),
			"rng": SaveGame.rng_to_dict(_rng)}


## Loads what to_dict() saved. Stories no longer loaded (their mod is off) are dropped. Emits no signals: show
## pending_popups() again afterwards.
func from_dict(d: Dictionary) -> void:
	var saved: Dictionary = d.get("stories", {})
	for id: String in _state:
		_state[id] = _fresh()
		if not saved.has(id):
			continue
		var s: Dictionary = saved[id]
		for step: String in s.get("fired", {}):
			_state[id]["fired"][step] = int(s["fired"][step])
		_state[id]["who"] = int(s.get("who", 0))
		_state[id]["name"] = String(s.get("name", ""))
		for step: Variant in s.get("chosen", []):
			_state[id]["chosen"][String(step)] = true
	_seen.clear()
	for kind: Variant in d.get("seen", []):
		_seen[String(kind)] = true
	unlocked.clear()
	for name: Variant in d.get("unlocked", []):
		unlocked[String(name)] = true
	_popups.clear()
	for p: Dictionary in d.get("popups", []):
		if _state.has(String(p["story"])):
			_popups.append({"story": String(p["story"]), "step": String(p["step"]), "title": String(p["title"]),
					"text": String(p["text"]), "choices": PackedStringArray(p["choices"])})
	if d.has("rng"):
		SaveGame.rng_from_dict(_rng, d["rng"])


static func _fresh() -> Dictionary:
	return {"fired": {}, "who": 0, "name": "", "chosen": {}}


func _story(id: String) -> Dictionary:
	for s in _stories:
		if s["id"] == id:
			return s
	return {}


func _on_event(kind: String) -> void:
	_seen[kind] = true


func _on_fire(_id: int) -> void:
	_seen["fire"] = true


func _on_day_ended(day: int) -> void:
	for story in _stories:
		for step: Dictionary in story["steps"]:
			if not _may_fire(story, step):
				continue
			var chosen: bool = _state[story["id"]]["chosen"].has(step["id"])
			if chosen or (step.has("trigger") and _holds(step["trigger"], story, step, day)):
				_fire(story, step, day)
	_seen.clear()


# Whether the step may fire today: a once step that fired never does again, a repeating one once a day.
func _may_fire(story: Dictionary, step: Dictionary) -> bool:
	var fired: Dictionary = _state[story["id"]]["fired"]
	if not fired.has(step["id"]):
		return true
	return not step["once"] and int(fired[step["id"]]) < _sim.session.clock.day


func _holds(t: Dictionary, story: Dictionary, step: Dictionary, day: int) -> bool:
	match _kind(t):
		"all":
			for sub: Dictionary in t["all"]:
				if not _holds(sub, story, step, day):
					return false
			return true
		"day":
			return day >= int(t["day"])
		"every_days":
			return day > 0 and day % int(t["every_days"]) == 0
		"stat":
			var value := NAN
			if t.get("of", "school") == "who":
				var p := _person(int(_state[story["id"]]["who"]))
				if p != null:
					value = float(p.get(t["stat"]))
			elif not _sim.students.is_empty():
				value = 0.0
				for s in _sim.students:
					value += float(s.get(t["stat"])) / _sim.students.size()
			if is_nan(value):
				return false
			return value < float(t["below"]) if t.has("below") else value > float(t["above"])
		"built":
			for id: int in _sim.session.placed_ids():
				var def := _sim.session.def_of(id)
				if t["built"] in [def.unique_name, def.id]:
					return true
			return false
		"hired":
			for p in _sim.staff:
				if p.type != null and t["hired"] in [p.type.type, p.type.id]:
					return true
			return false
		"event":
			return _seen.has(t["event"])
		"after":
			var fired: Dictionary = _state[story["id"]]["fired"]
			if not fired.has(t["after"]):
				return false
			var at := int(fired[t["after"]])
			# A repeating step follows each new firing of the one it waits on.
			return day >= at + int(t.get("days", 0)) and int(fired.get(step["id"], -1)) < at
		"chance":
			return _rng.randf() < float(t["chance"])
		"setting":
			var def := ModSettings.find(story["settings"], t["setting"])
			return ModSettings.value(story["mod"], def) == ModSettings.coerce(def, t["is"])
	return false


# Fires the step if its `who` finds someone: effects, then what it shows. False when it has to wait.
func _fire(story: Dictionary, step: Dictionary, day: int) -> bool:
	var state: Dictionary = _state[story["id"]]
	if step.has("who"):
		var p := _pick(state, step["who"])
		if p == null:
			return false
		state["who"] = p.id
		state["name"] = p.name
	state["fired"][step["id"]] = day
	state["chosen"].erase(step["id"])
	for e: Dictionary in step.get("effects", []):
		_apply(e, story, state)
	var show: Dictionary = step.get("show", {})
	var fill := func(text: String) -> String: return text.format({"name": state["name"], "school": school_name})
	if show.has("ticker"):
		_sim.banners.ticker.show(fill.call(show["ticker"]))
	if show.has("newspaper"):
		news_requested.emit(fill.call(show["newspaper"]["headline"]), fill.call(show["newspaper"]["text"]))
	if show.has("popup"):
		var popup: Dictionary = show["popup"]
		var labels := PackedStringArray()
		for c: Dictionary in popup.get("choices", []):
			labels.append(fill.call(c["label"]))
		var entry := {"story": story["id"], "step": step["id"], "title": fill.call(popup["title"]),
				"text": fill.call(popup["text"]), "choices": labels}
		_popups.append(entry)
		popup_requested.emit(story["id"], step["id"], entry["title"], entry["text"], labels)
	return true


func _pick(state: Dictionary, who: Variant) -> Person:
	if who is String:  # "same"
		return _person(int(state["who"]))
	var fits: Array[Person] = []
	for p in (_sim.students if who["pick"] == "student" else _sim.staff):
		if who.has("type") and (p.type == null or not who["type"] in [p.type.type, p.type.id]):
			continue
		var ok := true
		for stat: String in STATS:
			var v := float(p.get(stat))
			if v < float(who.get("min_" + stat, -INF)) or v > float(who.get("max_" + stat, INF)):
				ok = false
		if ok:
			fits.append(p)
	return null if fits.is_empty() else fits[_rng.randi_range(0, fits.size() - 1)]


func _person(id: int) -> Person:
	for p in _sim.students + _sim.staff:
		if id != 0 and p.id == id:
			return p
	return null


func _apply(e: Dictionary, story: Dictionary, state: Dictionary) -> void:
	match _kind(e, EFFECT_KEYS):
		"money":
			var n := int(e["money"])
			if n > 0:
				_sim.session.ledger.earn(n, "story", story["id"])
			elif n < 0:
				_sim.session.ledger.charge(-n, "story", story["id"])
		"stat":
			var who := _person(int(state["who"]))
			var targets: Array[Person] = []
			if e["to"] == "students":
				targets = _sim.students
			elif who != null:
				targets.append(who)
			for p in targets:
				p.set(e["stat"], clampf(float(p.get(e["stat"])) + float(e["add"]), 0.0, 100.0))
		"event":
			_sim.events.start(e["event"])
		"unlock":
			unlocked[e["unlock"]] = true


# ---- Loading and checking ----

static func _kind(d: Dictionary, kinds := TRIGGER_KEYS) -> String:
	for k: String in kinds:
		if d.has(k):
			return k
	return ""


# The story in `path`, checked, or {} (with its problems in `errors`).
func _parse(path: String, mod_id: String, settings: Array) -> Dictionary:
	var where := path.get_base_dir().get_base_dir().get_file().path_join("stories").path_join(path.get_file())
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: line %d: %s" % [where, json.get_error_line(), json.get_error_message()])
		return {}
	var d: Variant = json.data
	if not d is Dictionary or not d.get("id") is String or String(d.get("id")).is_empty() \
			or not d.get("steps") is Array or (d["steps"] as Array).is_empty():
		errors.append("%s: needs {\"id\": \"...\", \"steps\": [...]}" % where)
		return {}
	var before := errors.size()
	var by_id := {}
	for step: Variant in d["steps"]:
		if not step is Dictionary or not step.get("id") is String or String(step.get("id")).is_empty():
			errors.append("%s: every step needs an \"id\"" % where)
		elif by_id.has(step["id"]):
			errors.append("%s: %s: a second step with this id" % [where, step["id"]])
		else:
			by_id[step["id"]] = step
	if errors.size() > before:
		return {}
	var picks := (d["steps"] as Array).any(func(s: Dictionary) -> bool: return s.get("who") is Dictionary)
	var targets := {}
	for step: Dictionary in d["steps"]:
		var problems := PackedStringArray()
		_check_step(step, by_id, picks, settings, problems)
		for c: Variant in _choices(step):
			if c is Dictionary and by_id.has(c.get("next")):
				targets[c["next"]] = true
		for p in problems:
			errors.append("%s: %s: %s" % [where, step["id"], p])
	for step: Dictionary in d["steps"]:
		if not step.has("trigger") and not targets.has(step["id"]):
			errors.append("%s: %s: needs a \"trigger\" (or to be a popup choice's \"next\")" % [where, step["id"]])
		step["once"] = step.get("once", true)
	if errors.size() > before:
		return {}
	return {"id": d["id"], "steps": d["steps"], "by_id": by_id, "settings": settings, "mod": mod_id}


static func _choices(step: Dictionary) -> Array:
	var show: Variant = step.get("show")
	if show is Dictionary and show.get("popup") is Dictionary and show["popup"].get("choices") is Array:
		return show["popup"]["choices"]
	return []


static func _is_number(v: Variant) -> bool:
	return v is int or v is float


func _check_step(step: Dictionary, ids: Dictionary, picks: bool, settings: Array, out: PackedStringArray) -> void:
	for k: String in step:
		if not k in STEP_KEYS:
			out.append("unknown key \"%s\"" % k)
	if step.has("trigger"):
		_check_trigger(step["trigger"], ids, settings, out)
	if step.has("once") and not step["once"] is bool:
		out.append("\"once\" must be true or false")
	if step.has("who"):
		var who: Variant = step["who"]
		if who is String:
			if who != "same":
				out.append("\"who\" must be \"same\" or {\"pick\": ...}")
			elif not picks:
				out.append("\"who\": \"same\" but no step picks anyone")
		elif not who is Dictionary or not who.get("pick") in ["student", "staff"]:
			out.append("\"who\" needs \"pick\": \"student\" or \"staff\"")
		else:
			for k: String in who:
				var limit := k.trim_prefix("min_").trim_prefix("max_")
				if k == "type":
					if not who[k] is String:
						out.append("\"who\" \"type\" must be text")
				elif k != "pick" and not (limit in STATS and k != limit and _is_number(who[k])):
					out.append("\"who\" has unknown key \"%s\"" % k)
	if step.has("show"):
		_check_show(step["show"], ids, out)
	if step.has("effects"):
		if not step["effects"] is Array:
			out.append("\"effects\" must be a list")
		else:
			for e: Variant in step["effects"]:
				_check_effect(e, out)


func _check_trigger(t: Variant, ids: Dictionary, settings: Array, out: PackedStringArray) -> void:
	if not t is Dictionary:
		out.append("a trigger must be an object")
		return
	var kind := _kind(t)
	if kind.is_empty():
		out.append("unknown trigger %s" % JSON.stringify(t))
		return
	for k: String in t:
		if not k in TRIGGER_KEYS[kind]:
			out.append("trigger \"%s\" has unknown key \"%s\"" % [kind, k])
	var v: Variant = t[kind]
	match kind:
		"all":
			if not v is Array or (v as Array).is_empty():
				out.append("\"all\" needs a list of triggers")
			else:
				for sub: Variant in v:
					_check_trigger(sub, ids, settings, out)
		"day", "every_days":
			if not _is_number(v) or int(v) < (0 if kind == "day" else 1):
				out.append("\"%s\" needs a whole number of days" % kind)
		"stat":
			if not v in STATS:
				out.append("unknown stat \"%s\" (use %s)" % [v, ", ".join(STATS)])
			if t.has("below") == t.has("above") or not _is_number(t.get("below", t.get("above"))):
				out.append("\"stat\" needs a number in \"below\" or \"above\"")
			if not t.get("of", "school") in ["school", "who"]:
				out.append("\"of\" must be \"school\" or \"who\"")
		"built", "hired":
			if not v is String or String(v).is_empty():
				out.append("\"%s\" needs a name" % kind)
		"event":
			if not v in SchoolEvents.KINDS + ["fire"]:
				out.append("unknown event \"%s\"" % v)
		"after":
			if not ids.has(v):
				out.append("\"after\" names no step of this story: \"%s\"" % v)
			if t.has("days") and not (_is_number(t["days"]) and int(t["days"]) >= 0):
				out.append("\"days\" must be a whole number")
		"chance":
			if not _is_number(v) or float(v) < 0.0 or float(v) > 1.0:
				out.append("\"chance\" must be between 0 and 1")
		"setting":
			var def := ModSettings.find(settings, String(v)) if v is String else {}
			if def.is_empty():
				out.append("\"setting\" names no setting in this mod's mod.json: \"%s\"" % v)
			elif not t.has("is") or typeof(ModSettings.coerce(def, t["is"])) != typeof(t["is"]) \
					or ModSettings.coerce(def, t["is"]) != t["is"]:
				out.append("\"setting\" \"%s\" needs \"is\": a value it can have" % v)


func _check_show(show: Variant, ids: Dictionary, out: PackedStringArray) -> void:
	if not show is Dictionary:
		out.append("\"show\" must be an object")
		return
	for k: String in show:
		if not k in ["ticker", "popup", "newspaper"]:
			out.append("\"show\" has unknown key \"%s\"" % k)
	if show.has("ticker") and not show["ticker"] is String:
		out.append("\"ticker\" must be text")
	if show.has("newspaper"):
		var n: Variant = show["newspaper"]
		if not n is Dictionary or not n.get("headline") is String or not n.get("text") is String:
			out.append("\"newspaper\" needs \"headline\" and \"text\"")
	if show.has("popup"):
		var p: Variant = show["popup"]
		if not p is Dictionary or not p.get("title") is String or not p.get("text") is String:
			out.append("\"popup\" needs \"title\" and \"text\"")
			return
		var choices: Variant = p.get("choices", [])
		if not choices is Array or (choices as Array).size() > MAX_CHOICES:
			out.append("\"choices\" must be a list of up to %d" % MAX_CHOICES)
			return
		for c: Variant in choices:
			if not c is Dictionary or not c.get("label") is String:
				out.append("each choice needs a \"label\"")
			elif c.has("next") and not ids.has(c["next"]):
				out.append("choice \"%s\" goes to no step of this story: \"%s\"" % [c["label"], c["next"]])


func _check_effect(e: Variant, out: PackedStringArray) -> void:
	if not e is Dictionary:
		out.append("each effect must be an object")
		return
	var kind := _kind(e, EFFECT_KEYS)
	if kind.is_empty():
		out.append("unknown effect %s" % JSON.stringify(e))
		return
	for k: String in e:
		if not k in EFFECT_KEYS[kind]:
			out.append("effect \"%s\" has unknown key \"%s\"" % [kind, k])
	match kind:
		"money":
			if not _is_number(e["money"]):
				out.append("\"money\" needs a number")
		"stat":
			if not e["stat"] in STATS:
				out.append("unknown stat \"%s\"" % e["stat"])
			if not _is_number(e.get("add")):
				out.append("\"stat\" effect needs a number in \"add\"")
			if not e.get("to") in ["who", "students"]:
				out.append("\"to\" must be \"who\" or \"students\"")
		"event":
			if not e["event"] in SchoolEvents.KINDS:
				out.append("unknown event \"%s\" (use %s)" % [e["event"], ", ".join(SchoolEvents.KINDS)])
		"unlock":
			if not e["unlock"] is String or String(e["unlock"]).is_empty():
				out.append("\"unlock\" needs a building UniqueName")
