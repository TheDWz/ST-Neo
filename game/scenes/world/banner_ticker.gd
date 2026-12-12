class_name BannerTicker
extends RefCounted
## The HUD ticker's banner: one message at a time, each up for LIFETIME game seconds (docs/banners.md).
## A forced message replaces what is showing; a droppable one is thrown away while a banner is up and
## never reaches the history. Driven by game time, so pausing freezes it.

signal changed(text: String)

const LIFETIME := 10.0
## Float slack so a banner is still up at exactly its 10th second (a trigger on that tick is dropped).
const _TIE := 1e-6

## The banner showing now, "" when the ticker is blank.
var current := ""
## Every banner that was shown, newest first.
var history := PackedStringArray()
## The building the latest shown banner points at (0: none). It outlives the banner: the Focus arrow stays lit
## on a blank ticker until the next banner replaces it (docs/banners.md, rule 5).
var location := 0

var _left := 0.0


## Shows `text`, pointing at building `at` (0: none). Returns false when it was dropped: droppable (`forced`
## false) while a banner is up, or empty.
func show(text: String, forced := true, at := 0) -> bool:
	if text.is_empty() or (not forced and not current.is_empty()):
		return false
	current = text
	location = at
	_left = LIFETIME
	history.insert(0, text)
	changed.emit(current)
	return true


## Ages the banner by `dt` game seconds; it goes blank once past its 10th second.
func advance(dt: float) -> void:
	if current.is_empty() or dt <= 0.0:
		return
	_left -= dt
	if _left < -_TIE:
		current = ""
		changed.emit(current)


func to_dict() -> Dictionary:
	return {"current": current, "history": Array(history), "left": _left, "location": location}


func from_dict(d: Dictionary) -> void:
	current = String(d["current"])
	history = PackedStringArray(d["history"])
	_left = float(d["left"])
	location = int(d.get("location", 0))  # saves from before 1.2 have none
	changed.emit(current)


## Empties the ticker and the history (a new session).
func reset() -> void:
	current = ""
	history = PackedStringArray()
	location = 0
	changed.emit(current)
