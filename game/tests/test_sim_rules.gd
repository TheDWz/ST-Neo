extends TestCase
## Unit tests for SimRules fixtures, plus ST_IMPORT data validation.

static func _write_json(path: String, data: Variant) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func test_fixture_values() -> void:
	var dir := TestCase.tmp_dir().path_join("sim_rules_fixture")
	ImportJob.remove_dir_recursive(dir)

	var simulation := [
		["time_vars", [
			["lengthofclasses", "42"],
			["LengthOfBreaks", "15.0f;"],
			["LengthOfDay", "0.5\t"],
		]],
		["income_vars", [
			["BaseDailyIncome", "1234"],
			["dailyincomeperstudent", "9"],
			["BuildingSalesScalar", "0.25;"],
		]],
	]
	var groundskeeping := [
		["costs", [
			["pathcost", "1"],
			["GrassCost", "2"],
			["FlowerCost", "3"],
		]],
	]
	check(_write_json(dir.path_join("simulation.json"), simulation), "write simulation.json")
	check(_write_json(dir.path_join("groundskeeping.json"), groundskeeping), "write groundskeeping.json")

	var rules := SimRules.load_from(dir)
	check_eq(rules.class_length, 42.0, "class_length")
	check_eq(rules.break_length, 15.0, "break_length strips 'f;'")
	check_eq(rules.day_length, 0.5, "day_length trims whitespace")
	check_eq(rules.base_daily_income, 1234.0, "base_daily_income")
	check_eq(rules.daily_income_per_student, 9.0, "daily_income_per_student")
	check_eq(rules.building_sales_scalar, 0.25, "building_sales_scalar strips ';'")
	check_eq(rules.path_cost, 1, "path_cost is an int")
	check_eq(rules.grass_cost, 2, "grass_cost is an int")
	check_eq(rules.flower_cost, 3, "flower_cost is an int")

	check_eq(rules.get_value("TIME_VARS", "LengthOfDay"), 0.5, "get_value parses a number")
	check_eq(rules.get_value("time_vars", "lengthofday"), 0.5, "get_value is case-insensitive")
	check_eq(rules.get_value("MISSING", "LengthOfDay", 7.0), 7.0, "get_value unknown section uses default")
	check_eq(rules.get_value("TIME_VARS", "NoSuchKey", 3.0), 3.0, "get_value unknown key uses default")
	check_eq(rules.get_value("costs", "flowercost"), 3.0, "get_value reads groundskeeping")

	ImportJob.remove_dir_recursive(dir)


func test_missing_files_keep_defaults() -> void:
	expected_errors = 2  # one push_warning per missing file
	var dir := TestCase.tmp_dir().path_join("sim_rules_missing")
	ImportJob.remove_dir_recursive(dir)

	var rules := SimRules.load_from(dir)
	check_eq(rules.class_length, 70.0, "class_length default")
	check_eq(rules.break_length, 30.0, "break_length default")
	check_eq(rules.day_length, 100.0, "day_length default")
	check_eq(rules.base_daily_income, 2000.0, "base_daily_income default")
	check_eq(rules.daily_income_per_student, 250.0, "daily_income_per_student default")
	check_eq(rules.building_sales_scalar, 0.5, "building_sales_scalar default")
	check_eq(rules.path_cost, 5, "path_cost default")
	check_eq(rules.grass_cost, 5, "grass_cost default")
	check_eq(rules.flower_cost, 10, "flower_cost default")

	ImportJob.remove_dir_recursive(dir)


func test_imported_rules() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var rules := SimRules.load_from(imp_dir)
	check_eq(rules.day_length, 100.0, "ST_IMPORT day_length")
	check_eq(rules.base_daily_income, 2000.0, "ST_IMPORT base_daily_income")
	check_eq(rules.building_sales_scalar, 0.5, "ST_IMPORT building_sales_scalar")
	check_eq(rules.flower_cost, 10, "ST_IMPORT flower_cost")
