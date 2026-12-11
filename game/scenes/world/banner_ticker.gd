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

var _left := 0.0


## Shows `text`. Returns false when it was dropped: droppable (`forced` false) while a banner is up, or empty.
func show(text: String, forced := true) -> bool:
	if text.is_empty() or (not forced and not current.is_empty()):
		return false
	current = text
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
	return {"current": current, "history": Array(history), "left": _left}


func from_dict(d: Dictionary) -> void:
	current = String(d["current"])
	history = PackedStringArray(d["history"])
	_left = float(d["left"])
	changed.emit(current)


## Empties the ticker and the history (a new session).
func reset() -> void:
	current = ""
	history = PackedStringArray()
	changed.emit(current)
