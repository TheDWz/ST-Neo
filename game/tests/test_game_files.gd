extends TestCase


static func _tmp_root(subdir: String) -> String:
	return OS.get_user_data_dir().path_join("test_tmp").path_join(subdir)


static func _rm_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for f in dir.get_files():
		dir.remove(f)
	for sub in dir.get_directories():
		_rm_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func _count_files(path: String) -> int:
	var dir := DirAccess.open(path)
	if dir == null:
		return 0
	var total := dir.get_files().size()
	for sub in dir.get_directories():
		total += _count_files(path.path_join(sub))
	return total


static func _make_dir_record(lba: int, data_len: int, flags: int, raw_name: PackedByteArray) -> PackedByteArray:
	var rec_len := 33 + raw_name.size()
	if rec_len % 2 != 0:
		rec_len += 1
	var rec := PackedByteArray()
	rec.resize(rec_len)
	rec[0] = rec_len
	rec.encode_u32(2, lba)
	rec.encode_u32(10, data_len)
	rec[25] = flags
	rec[32] = raw_name.size()
	for i in raw_name.size():
		rec[33 + i] = raw_name[i]
	return rec


static func _build_synthetic_iso(volume_label: String, file_data: PackedByteArray) -> PackedByteArray:
	# 21 logical sectors: 0..15 empty, 16 PVD, 17..18 root dir (2 sectors), 19..20 file data.
	var sector_size := 2048
	var img := PackedByteArray()
	img.resize(21 * sector_size)
	# PVD at sector 16
	var pvd_off := 16 * sector_size
	img[pvd_off] = 1
	var id := "CD001".to_ascii_buffer()
	for i in id.size():
		img[pvd_off + 1 + i] = id[i]
	img[pvd_off + 6] = 1
	var lbl := volume_label.rpad(32, " ").to_ascii_buffer()
	for i in 32:
		img[pvd_off + 40 + i] = lbl[i]
	# Root directory record at PVD + 156 (extent LBA 17, size 4096 = 2 sectors)
	img[pvd_off + 156] = 34
	img.encode_u32(pvd_off + 156 + 2, 17)
	img.encode_u32(pvd_off + 156 + 10, 2 * sector_size)
	img[pvd_off + 156 + 25] = 0x02
	img[pvd_off + 156 + 32] = 1
	# Sector 17: ".", "..", "HELLO.TXT;1" (placed at LBA 19), then 0 padding to sector 18
	var s17 := 17 * sector_size
	var pos := s17
	for rec in [
		_make_dir_record(17, 2 * sector_size, 0x02, PackedByteArray([0])),
		_make_dir_record(17, 2 * sector_size, 0x02, PackedByteArray([1])),
		_make_dir_record(19, file_data.size(), 0x00, "HELLO.TXT;1".to_ascii_buffer()),
	]:
		for i in rec.size():
			img[pos + i] = rec[i]
		pos += rec.size()
	# Sector 18: "NOEXT.;1" (trailing dot stripped) and a subdirectory "SUBDIR" (skipped)
	var s18 := 18 * sector_size
	pos = s18
	for rec in [
		_make_dir_record(19, 4, 0x00, "NOEXT.;1".to_ascii_buffer()),
		_make_dir_record(18, sector_size, 0x02, "SUBDIR".to_ascii_buffer()),
	]:
		for i in rec.size():
			img[pos + i] = rec[i]
		pos += rec.size()
	# File payload starting at sector 19
	var data_off := 19 * sector_size
	for i in file_data.size():
		img[data_off + i] = file_data[i]
	return img


static func _iso_to_raw_bin(iso: PackedByteArray) -> PackedByteArray:
	var sec_count := iso.size() >> 11
	var bin := PackedByteArray()
	bin.resize(sec_count * 2352)
	var sync := PackedByteArray([0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00])
	for s in sec_count:
		var dst := s * 2352
		for i in 12:
			bin[dst + i] = sync[i]
		# Alternate Mode 1 (offset 16) and Mode 2 (offset 24) to test both modes.
		var mode := 1 if (s % 2 == 0) else 2
		bin[dst + 15] = mode
		var payload_off := dst + (16 if mode == 1 else 24)
		var src := s * 2048
		for i in 2048:
			bin[payload_off + i] = iso[src + i]
	return bin


func test_path_normalisation() -> void:
	check_eq(
		GameFiles.normalize_path("Data\\Buildings\\Academic\\Art\\Large\\Art_Large_Exterior.mesh"),
		"data/buildings/academic/art/large/art_large_exterior.mesh",
		"backslashes and uppercase should normalize"
	)
	check_eq(
		GameFiles.normalize_path("./Data//Buildings\\Academic.ini"),
		"data/buildings/academic.ini",
		"leading ./ and repeated slashes should normalize"
	)
	check_eq(
		GameFiles.normalize_path("/DATA/Buildings/Academic.ini"),
		"data/buildings/academic.ini",
		"leading slash should normalize"
	)
	# Also verify folder-mode case/backslash lookup on disk.
	var root := _tmp_root("norm")
	_rm_tree(root)
	var bdir := root.path_join("Data").path_join("Buildings")
	check_eq(DirAccess.make_dir_recursive_absolute(bdir), OK, "create temp Data/Buildings")
	var sample := "LengthOfDay=100\n".to_utf8_buffer()
	var f := FileAccess.open(bdir.path_join("Academic.ini"), FileAccess.WRITE)
	check(f != null, "write temp Academic.ini")
	if f != null:
		f.store_buffer(sample)
		f.close()
	var gf := GameFiles.open(root)
	check(gf != null, "open synthetic folder mode")
	if gf != null:
		check_eq(gf.label, "", "folder mode label is empty")
		check_eq(gf.list().size(), 1, "synthetic folder has 1 file")
		check(gf.has("data\\buildings\\academic.ini"), "has() matches backslashes and lowercase")
		check_eq(gf.read("data\\buildings\\academic.ini"), sample, "read() matches backslash path")
		check_eq(gf.read("DATA/BUILDINGS/ACADEMIC.INI"), sample, "read() matches uppercase path")
	_rm_tree(root)


func test_missing_path_returns_null() -> void:
	expected_errors = 1
	var missing := _tmp_root("does_not_exist_12345")
	check_eq(GameFiles.open(missing), null, "opening a missing path must return null")


func test_synthetic_iso_bin_cue() -> void:
	var root := _tmp_root("iso_test")
	_rm_tree(root)
	check_eq(DirAccess.make_dir_recursive_absolute(root), OK, "create iso_test temp dir")
	# Payload spanning 2 sectors (2500 bytes) to exercise cross-sector reads.
	var payload := PackedByteArray()
	payload.resize(2500)
	for i in payload.size():
		payload[i] = (i * 31 + 7) & 0xFF
	var iso_bytes := _build_synthetic_iso("TESTDISC", payload)
	var bin_bytes := _iso_to_raw_bin(iso_bytes)
	var iso_path := root.path_join("test.iso")
	var bin_path := root.path_join("test.bin")
	var cue_path := root.path_join("test.cue")
	var fi := FileAccess.open(iso_path, FileAccess.WRITE)
	fi.store_buffer(iso_bytes)
	fi.close()
	var fb := FileAccess.open(bin_path, FileAccess.WRITE)
	fb.store_buffer(bin_bytes)
	fb.close()
	var fc := FileAccess.open(cue_path, FileAccess.WRITE)
	fc.store_string("FILE \"test.bin\" BINARY\r\n  TRACK 01 MODE2/2352\r\n    INDEX 01 00:00:00\r\n")
	fc.close()
	for p in [iso_path, bin_path, cue_path]:
		var src := DiscSource.open(p)
		check(src != null, "open %s" % p.get_file())
		if src == null:
			continue
		check_eq(src.label, "TESTDISC", "label for %s" % p.get_file())
		check_eq(src.list().size(), 2, "file count for %s" % p.get_file())
		check(src.has("hello.txt"), "case-insensitive has() for %s" % p.get_file())
		check(src.has("noext"), "trailing dot stripped for %s" % p.get_file())
		check(not src.has("subdir"), "directories excluded for %s" % p.get_file())
		check_eq(src.size("HELLO.TXT"), payload.size(), "size for %s" % p.get_file())
		check_eq(src.read("hello.txt", 0, payload.size()), payload, "full read for %s" % p.get_file())
		check_eq(src.read("hello.txt", 2000, 300), payload.slice(2000, 2300), "cross-sector slice for %s" % p.get_file())
	_rm_tree(root)


func _verify_disc_source(env_var: String, expected_label: String) -> void:
	var path := OS.get_environment(env_var)
	if path.is_empty():
		skip("%s not set" % env_var)
		return
	var t0 := Time.get_ticks_msec()
	var gf := GameFiles.open(path)
	check(gf != null, "GameFiles.open(%s)" % env_var)
	if gf == null:
		return
	check_eq(gf.label, expected_label, "%s volume label" % env_var)
	var paths := gf.list()
	check_eq(paths.size(), 2486, "%s entry count" % env_var)
	var total_bytes := 0
	for p in paths:
		var data := gf.read(p)
		total_bytes += data.size()
	var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
	check(total_bytes > 500_000_000, "%s total extracted bytes (%d)" % [env_var, total_bytes])
	print("  %s: %d files, %d bytes in %.2fs" % [env_var, paths.size(), total_bytes, elapsed])


func test_disc_bin() -> void:
	_verify_disc_source("ST_DISC", "SchoolV1")
	var bin_path := OS.get_environment("ST_DISC")
	if not bin_path.is_empty():
		var cue_path := bin_path.get_basename() + ".cue"
		if FileAccess.file_exists(cue_path):
			var cue_gf := GameFiles.open(cue_path)
			check(cue_gf != null, "open sibling .cue")
			if cue_gf != null:
				check_eq(cue_gf.label, "SchoolV1", ".cue volume label")
				check_eq(cue_gf.list().size(), 2486, ".cue entry count")


func test_disc_iso() -> void:
	_verify_disc_source("ST_ISO", "SchoolV1")


func test_disc_dir() -> void:
	_verify_disc_source("ST_DISC_DIR", "")


func test_installed_data() -> void:
	var data_dir := TestCase.st_data()
	if data_dir.is_empty():
		skip("ST_DATA not set")
		return
	var gf := GameFiles.open(data_dir)
	check(gf != null, "GameFiles.open(ST_DATA)")
	if gf == null:
		return
	check_eq(gf.label, "", "folder mode label is empty")
	var expected_count := _count_files(data_dir)
	check_eq(gf.list().size(), expected_count, "ST_DATA file count")
	var a := gf.read("data\\buildings\\academic.ini")
	var b := gf.read("Data/Buildings/Academic.ini")
	check(not a.is_empty(), "Academic.ini should not be empty")
	check_eq(a, b, "backslash lowercase read must match canonical read")
