extends TestCase
## Unit tests for StringTable fixtures, plus ST_IMPORT data validation.

static func _write_json(path: String, data: Variant) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func test_fixture_lookup_and_override() -> void:
	var dir := TestCase.tmp_dir().path_join("string_table_fixture")
	ImportJob.remove_dir_recursive(dir)

	check(_write_json(dir.path_join("ui/first.json"), {
		"strings": {
			"Alpha": "one",
			"Shared": "first",
		},
	}), "write first.json")
	check(_write_json(dir.path_join("ui/second.json"), {
		"strings": {
			"Shared": "second",
			"Beta": "two",
		},
	}), "write second.json")

	var table := StringTable.load_from(dir, PackedStringArray(["ui/first.json", "ui/second.json"]))
	check_eq(table.size(), 3, "size counts strings from both files")
	check_eq(table.lookup("Alpha"), "one", "lookup from first file")
	check_eq(table.lookup("Beta"), "two", "lookup from second file")
	check_eq(table.lookup("Shared"), "second", "later file overrides")
	check_eq(table.lookup("Missing", "fallback"), "fallback", "missing key uses fallback")
	check_eq(table.lookup("Missing"), "Missing", "missing key falls back to the key itself")
	check_eq(table.lookup("missing"), "missing", "lookup is case-sensitive")

	ImportJob.remove_dir_recursive(dir)


func test_fixture_missing_and_invalid_files_are_skipped() -> void:
	var dir := TestCase.tmp_dir().path_join("string_table_missing")
	ImportJob.remove_dir_recursive(dir)

	check(_write_json(dir.path_join("ui/valid.json"), {
		"strings": {
			"Kept": "yes",
		},
	}), "write valid.json")
	check(_write_json(dir.path_join("ui/no_strings.json"), {"other": {}}), "write no_strings.json")

	var table := StringTable.load_from(dir, PackedStringArray([
		"ui/absent.json",
		"ui/no_strings.json",
		"ui/valid.json",
	]))
	check_eq(table.size(), 1, "only the valid strings file is loaded")
	check_eq(table.lookup("Kept"), "yes", "valid file still loads")

	ImportJob.remove_dir_recursive(dir)


func test_imported_friendly_names() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var table := StringTable.load_from(imp_dir, PackedStringArray(["ui/building_friendly_name_text.json"]))
	check(table.size() > 0, "ST_IMPORT friendly-name table is not empty")
	check(not table.lookup("Deluxe_Art_Name").is_empty(), "Deluxe_Art_Name has a display name")
