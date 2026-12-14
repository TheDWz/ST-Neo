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


func test_export_zips_every_log() -> void:
	var dir := "user://test_tmp/game_log_export"
	var out := "user://test_tmp/game_log_out"
	for d in [dir, out]:
		DirAccess.make_dir_recursive_absolute(d)
		for n in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(n))
	FileAccess.open(dir.path_join("latest.log"), FileAccess.WRITE).store_string("now")
	FileAccess.open(dir.path_join("log-2026-12-13_07-38-00.log"), FileAccess.WRITE).store_string("before")
	FileAccess.open(dir.path_join("exit-2026-12-14_13-07-30.trace"), FileAccess.WRITE).store_string("tombstone")
	var path := GameLog.export_logs(out, dir)
	check(path.get_file().begins_with("ST-Neo-logs-") and path.ends_with(".zip"), "a dated zip: " + path)
	var zip := ZIPReader.new()
	check_eq(zip.open(path), OK, "that opens")
	var names := Array(zip.get_files())
	names.sort()
	check_eq(names, ["exit-2026-12-14_13-07-30.trace", "latest.log", "log-2026-12-13_07-38-00.log"],
			"with every log and Android's exit reports")
	check_eq(zip.read_file("latest.log").get_string_from_utf8(), "now", "as written")
	zip.close()
	for d in [dir, out]:
		for n in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(n))


func test_export_one_save_or_all() -> void:
	var saved_dir := SaveGame.dir
	SaveGame.dir = "user://test_tmp/game_log_saves"
	var out := "user://test_tmp/game_log_saves_out"
	for d in [SaveGame.dir, out]:
		DirAccess.make_dir_recursive_absolute(d)
		for n in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(n))
	for n in ["autosave", "NewSave"]:
		FileAccess.open(SaveGame.path_of(n), FileAccess.WRITE).store_string(n)
	var one := GameLog.zip_files(SaveGame.dir, out, "one", SaveGame.path_of("autosave").get_file(), true)
	var zip := ZIPReader.new()
	zip.open(one)
	check_eq(Array(zip.get_files()), ["autosave.stsave"], "only the chosen save")
	zip.close()
	var every := GameLog.zip_files(SaveGame.dir, out, "all", SaveGame.EXTENSION)
	zip.open(every)
	var names := Array(zip.get_files())
	names.sort()
	check_eq(names, ["NewSave.stsave", "autosave.stsave"], "or every save")
	zip.close()
	for d in [SaveGame.dir, out]:
		for n in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(n))
	SaveGame.dir = saved_dir
