class_name SchoolClock
extends RefCounted
## The school calendar: a day counter and the class/break cycle (simulation.ini TIME_VARS).
## The original holds Day 0 until the first building is placed (a decoration, path or hire doesn't count),
## which sends the school bus; Day 0 ends when it arrives. Every later day lasts LengthOfDay game seconds
## (100 s at 1x). Advance it with game time; speed 0 pauses.

signal day_ended(day: int)

const SPEEDS: Array[int] = [1, 2, 4]  # the HUD's 1x / 2x / 4x buttons (speed 0 pauses)
## Day 0's length per map in game seconds: the bus trip (docs/challenges.md "Day 0"), measured whenever the
## first building is placed. ST-Neo has no bus yet, so this is a timer. Keyed by the lower-case level name.
const BUS_SECONDS := {"farmland": 11.0, "beach": 21.0, "city": 21.0}

var class_length := 70.0
var break_length := 30.0
var day_length := 100.0
var day0_length := 21.0  # see BUS_SECONDS
var speed := 1
var started := false
var day := 0
var time_of_day := 0.0  # game seconds into the current day
var total_seconds := 0.0  # game seconds since the clock started


func to_dict() -> Dictionary:
	return {"day": day, "time_of_day": time_of_day, "total_seconds": total_seconds, "speed": speed,
			"started": started}


func from_dict(d: Dictionary) -> void:
	day = int(d["day"])
	time_of_day = float(d["time_of_day"])
	total_seconds = float(d["total_seconds"])
	speed = int(d["speed"])
	started = bool(d["started"])


## Sets Day 0's length for the named level (the Beach/City time for one not in BUS_SECONDS).
func set_level(level_name: String) -> void:
	day0_length = float(BUS_SECONDS.get(level_name.to_lower(), day0_length))


## Starts the calendar (the first build does this). Does nothing if already running.
func start() -> void:
	started = true


## Advances by `real_delta` seconds of real time, scaled by speed. Emits day_ended for every day
## that finishes.
func advance(real_delta: float) -> void:
	if not started or speed <= 0 or real_delta <= 0.0 or day_length <= 0.0:
		return
	var dt := real_delta * speed
	total_seconds += dt
	time_of_day += dt
	while time_of_day >= (day_length if day > 0 else day0_length):
		time_of_day -= day_length if day > 0 else day0_length
		day += 1
		day_ended.emit(day)


## "class" or "break".
# shortcut: assumes the day opens with class; not yet checked against the original.
func phase() -> String:
	return "class" if time_of_day < class_length else "break"
