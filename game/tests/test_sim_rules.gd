extends TestCase
## Unit tests for SimRules fixtures, plus ST_IMPORT data validation.

## The original's values from simulation.ini for the sections added in M5 phase C.
const _VARS_DEFAULTS := {
	"base_obedience_tick_factor": 0.001,
	"base_knowledge_tick_factor": 0.0024,
	"base_fitness_tick_factor": 0.0008,
	"base_happiness_tick_factor": 0.0024,
	"base_obedience_degradation_factor": 0.05,
	"base_intelligence_degradation_factor": 0.075,
	"base_athletics_degradation_factor": 0.07,
	"base_happiness_degradation_factor": 0.05,
	"academic_trait_scalar": 1.0,
	"athletic_trait_scalar": 1.0,
	"rowdiness_trait_scalar": 1.0,
	"health_scalar": 1.0,
	"health_spread_scalar": 1.0,
	"base_need_to_eat_tick_factor": 0.005,
	"base_need_to_wee_tick_factor": 0.005,
	"academic_tick_per_skill_point": 0.045,
	"fitness_tick_per_skill_point": 0.02,
	"obedience_tick_per_skill_point": 0.025,
	"happiness_tick_per_skill_point": 0.3,
	"min_population": 12,
	"base_teacher_salary": 20,
	"teacher_salary_per_skill_point": 70,
	"event_cost_per_staff": 1000,
	"event_cost_per_student": 120,
	"event_cost_per_teacher": 1000,
	"num_student_scaler": 0.05,
	"student_stats_scaler": 140.0,
	"teacher_stats_scaler": 2.0,
	"staff_structure_ratio_scaler": 0.0,
	"building_stats_scaler": 0.9,
	"num_student_limit": 0.0,
	"student_stats_limit": 12.0,
	"teacher_stats_limit": 6.0,
	"staff_structure_ratio_limit": 0.0,
	"building_stats_limit": 12.0,
	"student_academics": 0.025,
	"student_athletics": 0.025,
	"student_obedience": 0.01,
	"student_happiness": 0.025,
	"teacher_strictness": 1.0,
	"teacher_fun": 1.0,
	"teacher_ability": 1.0,
	"duplicate_academic_scalar": 1.0,
	"duplicate_administration_scalar": 1.0,
	"duplicate_athletic_scalar": 1.0,
	"duplicate_entertainment_scalar": 1.0,
	"duplicate_food_scalar": 1.0,
	"duplicate_restrooms_scalar": 1.0,
	"duplicate_fences_scalar": 1.0,
	"duplicate_fountains_scalar": 1.0,
	"duplicate_statues_scalar": 1.0,
	"duplicate_other_objects_scalar": 1.0,
	"duplicate_trees_scalar": 1.0,
	"duplicate_bushes_scalar": 1.0,
	"points_for_one_star": 5.0,
	"points_for_two_stars": 10.0,
	"points_for_three_stars": 15.0,
	"points_for_four_stars": 20.0,
	"points_for_five_stars": 25.0,
	"tornado_damage": 3.7,
	"hurricane_damage": 0.022,
	"earthquake_damage": 0.022,
	"character_path_damage": 0.002,
	"send_to_detention_chance": 30,
}

## Values the fixture writes; every one differs from its default.
const _VARS_FIXTURE := {
	"base_obedience_tick_factor": 0.11,
	"base_knowledge_tick_factor": 0.12,
	"base_fitness_tick_factor": 0.13,
	"base_happiness_tick_factor": 0.14,
	"base_obedience_degradation_factor": 0.15,
	"base_intelligence_degradation_factor": 0.16,
	"base_athletics_degradation_factor": 0.17,
	"base_happiness_degradation_factor": 0.18,
	"academic_trait_scalar": 2.0,
	"athletic_trait_scalar": 3.0,
	"rowdiness_trait_scalar": 4.0,
	"health_scalar": 5.0,
	"health_spread_scalar": 6.0,
	"base_need_to_eat_tick_factor": 0.21,
	"base_need_to_wee_tick_factor": 0.22,
	"academic_tick_per_skill_point": 0.31,
	"fitness_tick_per_skill_point": 0.32,
	"obedience_tick_per_skill_point": 0.33,
	"happiness_tick_per_skill_point": 0.34,
	"min_population": 7,
	"base_teacher_salary": 21,
	"teacher_salary_per_skill_point": 71,
	"event_cost_per_staff": 1001,
	"event_cost_per_student": 121,
	"event_cost_per_teacher": 1002,
	"num_student_scaler": 0.41,
	"student_stats_scaler": 141.0,
	"teacher_stats_scaler": 3.0,
	"staff_structure_ratio_scaler": 0.42,
	"building_stats_scaler": 0.43,
	"num_student_limit": 1.0,
	"student_stats_limit": 13.0,
	"teacher_stats_limit": 7.0,
	"staff_structure_ratio_limit": 0.44,
	"building_stats_limit": 13.5,
	"student_academics": 0.031,
	"student_athletics": 0.032,
	"student_obedience": 0.033,
	"student_happiness": 0.034,
	"teacher_strictness": 1.1,
	"teacher_fun": 1.2,
	"teacher_ability": 1.3,
	"duplicate_academic_scalar": 0.51,
	"duplicate_administration_scalar": 0.52,
	"duplicate_athletic_scalar": 0.53,
	"duplicate_entertainment_scalar": 0.54,
	"duplicate_food_scalar": 0.55,
	"duplicate_restrooms_scalar": 0.56,
	"duplicate_fences_scalar": 0.57,
	"duplicate_fountains_scalar": 0.58,
	"duplicate_statues_scalar": 0.59,
	"duplicate_other_objects_scalar": 0.6,
	"duplicate_trees_scalar": 0.61,
	"duplicate_bushes_scalar": 0.62,
	"points_for_one_star": 6.0,
	"points_for_two_stars": 11.0,
	"points_for_three_stars": 16.0,
	"points_for_four_stars": 21.0,
	"points_for_five_stars": 26.0,
	"tornado_damage": 4.1,
	"hurricane_damage": 0.123,
	"earthquake_damage": 0.124,
	"character_path_damage": 0.125,
	"send_to_detention_chance": 31,
}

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


func test_simulation_vars_defaults() -> void:
	var dir := TestCase.tmp_dir().path_join("sim_rules_vars_defaults")
	ImportJob.remove_dir_recursive(dir)

	var rules := SimRules.load_from(dir)
	for field: String in _VARS_DEFAULTS:
		check_eq(rules.get(field), _VARS_DEFAULTS[field], "%s default" % field)

	ImportJob.remove_dir_recursive(dir)


func test_simulation_vars_fixture() -> void:
	var dir := TestCase.tmp_dir().path_join("sim_rules_vars_fixture")
	ImportJob.remove_dir_recursive(dir)

	var simulation := [
		["BASE_TICK_VARS", [
			["BaseObedianceTickFactor", "0.11"],
			["BaseKnowledgeTickFactor", ".12"],
			["BaseFitnessTickFactor", "0.13;"],
			["BaseHappinessTickFactor", "0.14f"],
			["BaseObedienceDegredationFactor", "0.15"],
			["BaseIntelligenceDegredationFactor", "0.16"],
			["BaseAthleticsDegredationFactor", "0.17"],
			["BaseHappinessDegredationFactor", "0.18"],
			["AcademicTraitScalar", "2"],
			["AthleticTraitScalar", "3"],
			["RowdinessTraitScalar", "4"],
			["HealthScalar", "5"],
			["HealthSpreadScalar", "6"],
			["BaseNeedToEatTickFactor", "0.21"],
			["BaseNeedToWeeTickFactor", "0.22"],
		]],
		["teacher_influence", [
			["AcademicTickPerSkillPoint", "0.31"],
			["fitnessTickPerSkillPoint", "0.32"],
			["ObedienceTickPerSkillPoint", "0.33"],
			["HappinessTickPerSkillPoint", "0.34"],
		]],
		["SPAWN_VARS", [
			["MinPopulation", "7"],
		]],
		["COST_VARS", [
			["BaseTeacherSalary", "21"],
			["TeacherSalaryPerSkillPoint", "71"],
			["EventCostPerStaff", "1001"],
			["EventCostPerStudent", "121"],
			["EventCostPerTeacher", "1002"],
		]],
		["STAR_RATING", [
			["NumStudentScaler", "0.41"],
			["StudentStatsScaler", "141"],
			["TeacherStatsScaler", "3"],
			["StaffStructureRatioScaler", "0.42"],
			["BuildingStatsScaler", "0.43"],
			["NumStudentLimit", "1"],
			["StudentStatsLimit", "13"],
			["TeacherStatsLimit", "7"],
			["StaffStructureRatioLimit", "0.44"],
			["BuildingStatsLimit", "13.5"],
			["StudentAcademics", "0.031"],
			["StudentAthletics", "0.032"],
			["StudentObedience", "0.033"],
			["StudentHappiness", "0.034"],
			["TeacherStrictness", "1.1"],
			["TeacherFun", "1.2"],
			["TeacherAbility", "1.3"],
			["DuplicateAcademicScalar", "0.51"],
			["DuplicateAdministrationScalar", "0.52"],
			["DuplicateAthleticScalar", "0.53"],
			["DuplicateEntertainmentScalar", "0.54"],
			["DuplicateFoodScalar", "0.55"],
			["DuplicateRestroomsScalar", "0.56"],
			["DuplicateFencesScalar", "0.57"],
			["DuplicateFountainsScalar", "0.58"],
			["DuplicateStatuesScalar", "0.59"],
			["DuplicateOtherObjectsScalar", "0.6"],
			["DuplicateTreesScalar", "0.61"],
			["DuplicateBushesScalar", "0.62"],
			["PointsForOneStar", "6"],
			["PointsForTwoStars", "11"],
			["PointsForThreeStars", "16"],
			["PointsForFourStars", "21"],
			["PointsForFiveStars", "26"],
		]],
		["OTHER", [
			["SendToDetentionChance", "31"],
		]],
		["DISASTERS", [
			["TornadoDamage", "4.1"],
			["hurricaneDamage", "0.123"],
			["EarthquakeDamage", "0.124;"],
			["CharacterPathDamage", "0.125f"],
		]],
	]
	check(_write_json(dir.path_join("simulation.json"), simulation), "write simulation.json")

	var rules := SimRules.load_from(dir)
	for field: String in _VARS_FIXTURE:
		check_eq(rules.get(field), _VARS_FIXTURE[field], "%s loaded from simulation.json" % field)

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
	for field: String in _VARS_DEFAULTS:
		check_eq(rules.get(field), _VARS_DEFAULTS[field], "ST_IMPORT %s" % field)
