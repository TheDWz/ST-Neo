extends TestCase
## Parses every text file of the extracted game data. Skipped unless ST_DATA points at an install.

const EXPECTED := {"ini": 179, "psys": 94, "sndt": 64, "eng": 27}


func test_all_text_files_parse() -> void:
	var data := TestCase.st_data()
	if data.is_empty():
		skip("ST_DATA not set")
		return
	var root := _content_root(data)
	# Any parse error calls push_error, which the runner counts and fails this test on.
	var entries := 0
	for ext in ["ini", "psys", "sndt"]:
		var paths: Array[String] = []
		_find(root, ext, paths)
		check_eq(paths.size(), EXPECTED[ext], "number of .%s files" % ext)
		for path in paths:
			entries += KvText.parse(TextDecode.game_text(FileAccess.get_file_as_bytes(path))).size()
	check(entries > 0, "the key/value files produced entries")

	var eng_paths: Array[String] = []
	_find(root, "eng", eng_paths)
	check_eq(eng_paths.size(), EXPECTED["eng"], "number of .eng files")
	for path in eng_paths:
		var strings: Dictionary = EngText.parse(TextDecode.eng(FileAccess.get_file_as_bytes(path))).get("strings", {})
		check(not strings.is_empty(), "%s has strings" % path.get_file())


func test_spot_checks() -> void:
	var data := TestCase.st_data()
	if data.is_empty():
		skip("ST_DATA not set")
		return
	var root := _content_root(data)

	var academic := _tree(root.path_join("Buildings/Academic.ini"))
	check_eq(_child_value(_child_section(academic, "Art_Large"), "Cost"), "16000",
			"Academic.ini Art_Large Cost")

	var simulation := _tree(root.path_join("simulation.ini"))
	check_eq(_child_value(_child_section(simulation, "TIME_VARS"), "LengthOfClasses"), "70",
			"simulation.ini TIME_VARS LengthOfClasses")

	var front_end := _eng(root.path_join("UI/ART TEXT/Front_End_Text.eng"))
	check_eq(front_end["strings"].get("School Bus", ""), "School Bus",
			"Front_End_Text.eng School Bus")

	var sndt_paths: Array[String] = []
	_find(root, "sndt", sndt_paths)
	for path in sndt_paths:
		var tree := _tree(path)
		check_eq(_count_key(tree, "m_WavFilename"), int(_find_value(tree, "NumTriggers")),
				"%s NumTriggers matches m_WavFilename count" % path.get_file())


## The install keeps the game files under Data/; accept ST_DATA pointing at either level.
func _content_root(data: String) -> String:
	var nested := data.path_join("Data")
	return nested if DirAccess.dir_exists_absolute(nested) else data


func _find(root: String, ext: String, out: Array[String]) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var path := root.path_join(name)
			if dir.current_is_dir():
				_find(path, ext, out)
			elif name.get_extension().to_lower() == ext:
				out.append(path)
		name = dir.get_next()
	dir.list_dir_end()


func _tree(path: String) -> Array:
	return KvText.parse(TextDecode.game_text(FileAccess.get_file_as_bytes(path)))


func _eng(path: String) -> Dictionary:
	return EngText.parse(TextDecode.eng(FileAccess.get_file_as_bytes(path)))


func _child_section(entries: Array, name: String) -> Array:
	for entry in entries:
		if entry.size() == 2 and entry[0] == name and entry[1] is Array:
			return entry[1] as Array
	return []


func _child_value(entries: Array, key: String) -> String:
	for entry in entries:
		if entry.size() == 2 and entry[0] == key and entry[1] is String:
			return entry[1] as String
	return ""


func _find_value(entries: Array, key: String) -> String:
	for entry in entries:
		if entry.size() == 2:
			if entry[0] == key and entry[1] is String:
				return entry[1] as String
			if entry[1] is Array:
				var found := _find_value(entry[1] as Array, key)
				if not found.is_empty():
					return found
	return ""


func _count_key(entries: Array, key: String) -> int:
	var count := 0
	for entry in entries:
		if entry.size() == 2:
			if entry[0] == key:
				count += 1
			if entry[1] is Array:
				count += _count_key(entry[1] as Array, key)
	return count
