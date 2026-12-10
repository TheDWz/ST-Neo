class_name TestCase
extends RefCounted
## Base class for tests. Methods named test_* are run by res://tests/run.gd.

var failures: PackedStringArray = []
var skipped := ""
## Set by a test that deliberately triggers engine errors (e.g. feeding a decoder garbage).
var expected_errors := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [message, str(expected).left(200), str(actual).left(200)])


func skip(reason: String) -> void:
	skipped = reason


## Directory holding an extracted copy of the player's game files, or "" when unset.
static func st_data() -> String:
	return OS.get_environment("ST_DATA")


## Scratch directory for this test run, per process so parallel runs (worktrees share user://) don't collide.
static func tmp_dir() -> String:
	return OS.get_user_data_dir().path_join("test_tmp/%d" % OS.get_process_id())
