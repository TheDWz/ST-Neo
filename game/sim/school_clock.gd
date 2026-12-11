class_name SchoolClock
extends RefCounted
## The school calendar: a day counter and the class/break cycle (simulation.ini TIME_VARS).
## The original holds Day 0 until the first thing is built, then a day lasts LengthOfDay game
## seconds (100 s at 1x). Advance it with game time; speed 0 pauses.

signal day_ended(day: int)

const SPEEDS: Array[int] = [0, 1, 2, 4]  # pause and the HUD's 1x / 2x / 4x

var class_length := 70.0
var break_length := 30.0
var day_length := 100.0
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
	while time_of_day >= day_length:
		time_of_day -= day_length
		day += 1
		day_ended.emit(day)


## "class" or "break".
# shortcut: assumes the day opens with class; check the order against the original in M5.
func phase() -> String:
	return "class" if time_of_day < class_length else "break"
