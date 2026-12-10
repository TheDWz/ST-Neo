extends TestCase
## Decodes every .tex under ST_DATA and compares it byte-for-byte with tools/tex2png.py.


func _collect_tex(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if name != "." and name != "..":
			var path := dir.path_join(name)
			if d.current_is_dir():
				_collect_tex(path, out)
			elif name.to_lower().ends_with(".tex"):
				out.append(path)
		name = d.get_next()
	d.list_dir_end()


func _md5(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(data)
	return ctx.finish().hex_encode()


func test_all_textures_match_reference() -> void:
	var root := TestCase.st_data()
	if root == "":
		skip("ST_DATA is not set")
		return
	var files: Array[String] = []
	_collect_tex(root, files)
	check_eq(files.size(), 160, "number of .tex files under ST_DATA")
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var script := repo.path_join("tools/tex2png.py")
	var tmp_dir := OS.get_user_data_dir().path_join("test_tmp")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var gd_usec := 0
	for i in files.size():
		var file := files[i]
		var data := FileAccess.get_file_as_bytes(file)
		var before := Time.get_ticks_usec()
		var image := TexDecoder.decode(data)
		gd_usec += Time.get_ticks_usec() - before
		check(image != null, "%s: decode failed" % file)
		if image == null:
			continue
		var tmp_png := tmp_dir.path_join("ref_%d.png" % i)
		var code := OS.execute("python3", ["-I", script, file, tmp_png])
		check_eq(code, 0, "%s: tex2png.py failed" % file)
		var reference := Image.new()
		check_eq(reference.load(tmp_png), OK, "%s: cannot load reference png" % file)
		reference.convert(Image.FORMAT_RGBA8)
		check_eq(image.get_width(), reference.get_width(), "%s: width" % file)
		check_eq(image.get_height(), reference.get_height(), "%s: height" % file)
		check_eq(_md5(image.get_data()), _md5(reference.get_data()), "%s: pixel data" % file)
		DirAccess.remove_absolute(tmp_png)
	DirAccess.remove_absolute(tmp_dir)
	print("TexDecoder decoded %d textures in %d ms" % [files.size(), gd_usec / 1000])
