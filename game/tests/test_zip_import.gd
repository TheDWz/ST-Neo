extends TestCase
## Importing from a .zip: a disc image (stored: read in place; deflated: unpacked to a temp file) or an
## installed folder, with and without a top folder. Small zips are written here byte by byte.

const GameFilesTest := preload("res://tests/test_game_files.gd")


static func _tmp(name: String) -> String:
	return TestCase.tmp_dir().path_join("zip_" + name)


## items: [[name, bytes, deflated], ...]. Zip bytes by hand so a stored entry really is method 0.
static func _zip(items: Array) -> PackedByteArray:
	var body := PackedByteArray()
	var cd := PackedByteArray()
	for item: Array in items:
		var name: PackedByteArray = (item[0] as String).to_utf8_buffer()
		var data: PackedByteArray = item[1]
		var packed := data
		if item[2]:
			var z := data.compress(FileAccess.COMPRESSION_DEFLATE)  # zlib-wrapped: drop the header and Adler-32
			packed = z.slice(2, z.size() - 4)
		var local := PackedByteArray()
		local.resize(30)
		local.encode_u32(0, 0x04034b50)
		local.encode_u16(4, 20)
		local.encode_u16(8, 8 if item[2] else 0)
		local.encode_u32(18, packed.size())
		local.encode_u32(22, data.size())
		local.encode_u16(26, name.size())
		var head := PackedByteArray()
		head.resize(46)
		head.encode_u32(0, 0x02014b50)
		head.encode_u16(4, 20)
		head.encode_u16(6, 20)
		head.encode_u16(10, 8 if item[2] else 0)
		head.encode_u32(20, packed.size())
		head.encode_u32(24, data.size())
		head.encode_u16(28, name.size())
		head.encode_u32(42, body.size())
		cd += head + name
		body += local + name + packed
	var end := PackedByteArray()
	end.resize(22)
	end.encode_u32(0, 0x06054b50)
	end.encode_u16(8, items.size())
	end.encode_u16(10, items.size())
	end.encode_u32(12, cd.size())
	end.encode_u32(16, body.size())
	return body + cd + end


static func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


static func _payload() -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(2500)
	for i in p.size():
		p[i] = (i * 31 + 7) & 0xFF
	return p


func test_stored_iso_read_in_place() -> void:
	var payload := _payload()
	var iso := GameFilesTest._build_synthetic_iso("TESTDISC", payload)
	var path := _tmp("stored.zip")
	_write(path, _zip([["readme.txt", "hi".to_utf8_buffer(), true], ["Game/disc.iso", iso, false]]))
	var z := ZipArchive.open(path)
	check(z != null and z.kind == "image" and z.image["method"] == 0, "a stored .iso is found as the image")
	var src := DiscSource.open(path)
	check(src != null, "open the zip as a disc")
	if src != null:
		check_eq(src.label, "TESTDISC", "label read through the zip")
		check_eq(src.read("hello.txt", 2000, 300), payload.slice(2000, 2300), "read in place across a sector")
	DirAccess.remove_absolute(path)


func test_deflated_bin_and_cue_unpacked_and_cleaned_up() -> void:
	var payload := _payload()
	var bin := GameFilesTest._iso_to_raw_bin(GameFilesTest._build_synthetic_iso("TESTDISC", payload))
	var path := _tmp("deflated.zip")
	var cue := "FILE \"Disc.BIN\" BINARY\r\n  TRACK 01 MODE2/2352\r\n    INDEX 01 00:00:00\r\n"
	_write(path, _zip([["x/disc.cue", cue.to_utf8_buffer(), true], ["x/other.bin", "no".to_utf8_buffer(), false],
			["x/disc.bin", bin, true]]))
	var job := ImportJob.new(path, _tmp("out"))
	check_eq(job._unpack_zip_image(), "", "unpacks without error")
	check(job._resolved_source.get_file() == "image.bin" and FileAccess.file_exists(job._resolved_source),
			"image unpacked to a temp file")
	var src := DiscSource.open(job._resolved_source)
	check(src != null, "open the unpacked image")
	if src != null:
		check_eq(src.read("hello.txt", 0, payload.size()), payload, "unpacked image reads back")
	src = null
	# The synthetic disc has no game on it: the import fails, and the temp file must still go.
	expected_errors = 1
	var report := ImportJob.new(path, _tmp("out")).run()
	check((report["errors"] as Array).size() == 1, "an image without a game is an error")
	check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://import_tmp")),
			"temp image deleted after the run")
	DirAccess.remove_absolute(path)
	ImportJob.remove_dir_recursive(job._temp_dir)


func test_folder_zip_with_and_without_top_folder() -> void:
	var ini := "[S]\nk=v\n".to_utf8_buffer()
	var wav := PackedByteArray([0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00, 0x57, 0x41, 0x56, 0x45])
	for top in ["", "School Tycoon/"]:
		var path := _tmp("folder.zip")
		_write(path, _zip([[top + "Setup.exe", "x".to_utf8_buffer(), false], [top + "Data/a.ini", ini, true],
				[top + "data/Sub/x.wav", wav, false], ["__MACOSX/junk", "j".to_utf8_buffer(), false]]))
		var gf := GameFiles.open(path)
		check(gf != null, "open a folder zip (top folder '%s')" % top)
		if gf == null:
			continue
		var paths := Array(gf.list())
		paths.sort()
		check_eq(paths, ["Data/a.ini", "data/Sub/x.wav"], "lists the Data/ entries only (top '%s')" % top)
		check_eq(gf.read("DATA\\A.INI"), ini, "deflated member read")
		check_eq(gf.read("data/sub/x.wav"), wav, "stored member read")
		# Full import from the zip.
		var out := _tmp("out_folder")
		ImportJob.remove_dir_recursive(out)
		check(not ImportJob.is_current(path, out), "not current before import")
		var report := ImportJob.new(path, out).run()
		check_eq((report["errors"] as Array).size(), 0, "folder zip imports without errors")
		check_eq(int((report["imported"] as Dictionary).get("wav", 0)), 1, "wav imported from the zip")
		check(ImportJob.is_current(path, out), "current after import")
		ImportJob.remove_dir_recursive(out)
		DirAccess.remove_absolute(path)


func test_zip_without_game_and_damaged_zips() -> void:
	var path := _tmp("nogame.zip")
	_write(path, _zip([["readme.txt", "hi".to_utf8_buffer(), false]]))
	expected_errors = 4
	check_eq(GameFiles.open(path), null, "no game in the zip")
	check("no School Tycoon game" in ZipArchive.last_error, "the error says there is no game (%s)" % ZipArchive.last_error)
	_write(path, "this is not a zip at all, just text".to_utf8_buffer())
	check_eq(ZipArchive.open(path), null, "not a zip")
	check("damaged" in ZipArchive.last_error, "the error says damaged")
	var good := _zip([["Data/a.ini", "abc".to_utf8_buffer(), false]])
	_write(path, good.slice(0, good.size() - 30))  # cut off: no end-of-directory record
	check_eq(ZipArchive.open(path), null, "truncated zip")
	# A member whose bytes are cut short: the directory is fine, the read fails.
	var bad := _zip([["Data/a.ini", PackedByteArray([1, 2, 3]), false]])
	bad.encode_u32(18, 1000)  # local header's compressed size lies; the directory's still says 3
	_write(path, bad)
	var gf := GameFiles.open(path)
	check(gf != null and gf.read("data/a.ini").size() == 3, "the directory's size is the one used")
	var cut := _zip([["Data/a.ini", "abcdef".to_utf8_buffer(), true]])
	cut.encode_u32(24 + cut.size() - 22 - 46 - 10, 99)  # claims 99 bytes unpacked
	_write(path, cut)
	gf = GameFiles.open(path)
	check(gf != null and gf.read("data/a.ini").is_empty(), "a member that doesn't unpack to its size reads as empty")
	DirAccess.remove_absolute(path)


func test_zip_of_installed_data() -> void:
	var data := TestCase.st_data()
	if data.is_empty():
		skip("ST_DATA not set")
		return
	var path := _tmp("st_data.zip")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var packer := ZIPPacker.new()
	check_eq(packer.open(path), OK, "write the zip")
	var folder := GameFiles.open(data)
	for rel in folder.list():
		if not rel.to_lower().begins_with("data/"):
			continue
		packer.start_file("School Tycoon/" + rel)
		packer.write_file(folder.read(rel))
		packer.close_file()
	packer.close()
	var from_zip := GameFiles.open(path)
	check(from_zip != null, "open the zip")
	if from_zip != null:
		var want := Array(folder.list()).filter(func(p: String) -> bool: return p.to_lower().begins_with("data/"))
		want.sort()
		var got := Array(from_zip.list())
		got.sort()
		check_eq(got, want, "the zip lists the same Data/ files as the folder")
		check_eq(from_zip.read("Data/Buildings/Academic.ini"), folder.read("Data/Buildings/Academic.ini"), "same bytes")
		var bad := 0
		for rel in want:
			if from_zip.read(rel) != folder.read(rel):
				bad += 1
		check_eq(bad, 0, "every file reads back the same")
	DirAccess.remove_absolute(path)
