# SPDX-License-Identifier: GPL-3.0-or-later
class_name ChallengeProgress
extends RefCounted
## The best pass time of each challenge, kept in a ConfigFile (docs/challenges.md, "What best time measures"):
## section = the challenge's objective file as challenges.ini names it, key `time`.

## Tests point this at a scratch file.
static var path := "user://progress.cfg"


## The best time of the challenge, or -1.0 when it has never been passed.
static func best_time(objective_file: String) -> float:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing file means nothing passed yet
	return float(cfg.get_value(objective_file.to_lower(), "time", -1.0))


## Records a pass at `time` (day + fraction). It is written when there is no best yet or when the whole day
## number is below the stored best, so the fraction doesn't count in the comparison (the original's rule: 5.80
## replaces a best of 5.30). True if written.
static func record(objective_file: String, time: float) -> bool:
	var best := best_time(objective_file)
	if best >= 0.0 and floorf(time) >= best:
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)  # keep the other challenges
	cfg.set_value(objective_file.to_lower(), "time", snappedf(time, 0.01))
	return cfg.save(path) == OK
