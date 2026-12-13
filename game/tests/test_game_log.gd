extends TestCase
## GameLog.rotate: latest.log becomes log-<its start>.log, and only the newest five old logs stay.


func test_rotate_keeps_the_newest_five() -> void:
	var dir := "user://test_tmp/game_log"
	DirAccess.make_dir_recursive_absolute(dir)
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	for i in 5:
		FileAccess.open(dir.path_join("log-2026-12-0%d_10-00-00.log" % (i + 1)), FileAccess.WRITE).store_string("old")
	var latest := FileAccess.open(dir.path_join("latest.log"), FileAccess.WRITE)
	latest.store_string("ST-Neo log, session started 2026-12-13_07-38-00\nmore\n")
	latest = null
	GameLog.rotate(dir, 5)
	var names := Array(DirAccess.get_files_at(dir))
	names.sort()
	check_eq(names, ["log-2026-12-02_10-00-00.log", "log-2026-12-03_10-00-00.log", "log-2026-12-04_10-00-00.log",
			"log-2026-12-05_10-00-00.log", "log-2026-12-13_07-38-00.log"], "the oldest goes, latest is renamed by its start")
	check_eq(FileAccess.get_file_as_string(dir.path_join("log-2026-12-13_07-38-00.log")).get_slice("\n", 1), "more",
			"the renamed log keeps its text")
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
