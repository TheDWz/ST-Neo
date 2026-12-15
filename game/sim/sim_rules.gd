class_name SimRules
extends RefCounted
## Game-rule numbers loaded from the imported simulation.json and groundskeeping.json.

const _SIMULATION_FILE := "simulation.json"
const _GROUNDSKEEPING_FILE := "groundskeeping.json"

## Length of a class period in seconds (TIME_VARS/LengthOfClasses).
var class_length := 70.0
## Length of a break period in seconds (TIME_VARS/LengthOfBreaks).
var break_length := 30.0
## Length of a school day in seconds (TIME_VARS/LengthOfDay).
var day_length := 100.0
## Base daily income (INCOME_VARS/BaseDailyIncome). The original pays none at 0 students (oracle), so it
## needs students: M5.
var base_daily_income := 2000.0
## Additional daily income per student (INCOME_VARS/DailyIncomePerStudent).
var daily_income_per_student := 250.0
## Multiplier applied to building sales (INCOME_VARS/BuildingSalesScalar).
var building_sales_scalar := 0.5
## Cost in dollars to paint one path tile (COSTS/PathCost).
var path_cost := 5
## Cost in dollars to paint one grass tile (COSTS/GrassCost).
var grass_cost := 5
## Cost in dollars to paint one flower tile (COSTS/FlowerCost).
var flower_cost := 10
## Base obedience change per tick (BASE_TICK_VARS/BaseObedianceTickFactor).
var base_obedience_tick_factor := 0.001
## Base knowledge change per tick (BASE_TICK_VARS/BaseKnowledgeTickFactor).
var base_knowledge_tick_factor := 0.0024
## Base fitness change per tick (BASE_TICK_VARS/BaseFitnessTickFactor).
var base_fitness_tick_factor := 0.0008
## Base happiness change per tick (BASE_TICK_VARS/BaseHappinessTickFactor).
var base_happiness_tick_factor := 0.0024
## Obedience lost per tick when degrading (BASE_TICK_VARS/BaseObedienceDegredationFactor).
var base_obedience_degradation_factor := 0.05
## Intelligence lost per tick when degrading (BASE_TICK_VARS/BaseIntelligenceDegredationFactor).
var base_intelligence_degradation_factor := 0.075
## Athletics lost per tick when degrading (BASE_TICK_VARS/BaseAthleticsDegredationFactor).
var base_athletics_degradation_factor := 0.07
## Happiness lost per tick when degrading (BASE_TICK_VARS/BaseHappinessDegredationFactor).
var base_happiness_degradation_factor := 0.05
## Scale on academic trait gains (BASE_TICK_VARS/AcademicTraitScalar).
var academic_trait_scalar := 1.0
## Scale on athletic trait gains (BASE_TICK_VARS/AthleticTraitScalar).
var athletic_trait_scalar := 1.0
## Scale on rowdiness trait gains (BASE_TICK_VARS/RowdinessTraitScalar).
var rowdiness_trait_scalar := 1.0
## Scale on health gains (BASE_TICK_VARS/HealthScalar).
var health_scalar := 1.0
## Scale on how widely health varies (BASE_TICK_VARS/HealthSpreadScalar).
var health_spread_scalar := 1.0
## Divides the random-disaster rate (a challenge's DisasterScalar). The sim rolls no random disasters yet.
var disaster_scalar := 1.0
## Need-to-eat gained per tick (BASE_TICK_VARS/BaseNeedToEatTickFactor).
var base_need_to_eat_tick_factor := 0.005
## Need-to-wee gained per tick (BASE_TICK_VARS/BaseNeedToWeeTickFactor).
var base_need_to_wee_tick_factor := 0.005
## Academic gain per teacher skill point (TEACHER_INFLUENCE/AcademicTickPerSkillPoint).
var academic_tick_per_skill_point := 0.045
## Fitness gain per teacher skill point (TEACHER_INFLUENCE/FitnessTickPerSkillPoint).
var fitness_tick_per_skill_point := 0.02
## Obedience gain per teacher skill point (TEACHER_INFLUENCE/ObedienceTickPerSkillPoint).
var obedience_tick_per_skill_point := 0.025
## Happiness gain per teacher skill point (TEACHER_INFLUENCE/HappinessTickPerSkillPoint).
var happiness_tick_per_skill_point := 0.3
## Students the school needs before anyone arrives (SPAWN_VARS/MinPopulation).
var min_population := 12
## Daily salary of a teacher with no skill (COST_VARS/BaseTeacherSalary).
var base_teacher_salary := 20
## Additional teacher salary per skill point (COST_VARS/TeacherSalaryPerSkillPoint).
var teacher_salary_per_skill_point := 70
## Cost of an event per staff member (COST_VARS/EventCostPerStaff).
var event_cost_per_staff := 1000
## Cost of an event per student (COST_VARS/EventCostPerStudent).
var event_cost_per_student := 120
## Cost of an event per teacher (COST_VARS/EventCostPerTeacher).
var event_cost_per_teacher := 1000
## Weight of student count in the star rating (STAR_RATING/NumStudentScaler).
var num_student_scaler := 0.05
## Weight of student stats in the star rating (STAR_RATING/StudentStatsScaler).
var student_stats_scaler := 140.0
## Weight of teacher stats in the star rating (STAR_RATING/TeacherStatsScaler).
var teacher_stats_scaler := 2.0
## Weight of the staff structure ratio in the star rating (STAR_RATING/StaffStructureRatioScaler).
var staff_structure_ratio_scaler := 0.0
## Weight of building stats in the star rating (STAR_RATING/BuildingStatsScaler).
var building_stats_scaler := 0.9
## Student count that stops counting towards stars (STAR_RATING/NumStudentLimit).
var num_student_limit := 0.0
## Student stat total that stops counting towards stars (STAR_RATING/StudentStatsLimit).
var student_stats_limit := 12.0
## Teacher stat total that stops counting towards stars (STAR_RATING/TeacherStatsLimit).
var teacher_stats_limit := 6.0
## Staff structure ratio that stops counting towards stars (STAR_RATING/StaffStructureRatioLimit).
var staff_structure_ratio_limit := 0.0
## Building stat total that stops counting towards stars (STAR_RATING/BuildingStatsLimit).
var building_stats_limit := 12.0
## Star weight of student academics (STAR_RATING/StudentAcademics).
var student_academics := 0.025
## Star weight of student athletics (STAR_RATING/StudentAthletics).
var student_athletics := 0.025
## Star weight of student obedience (STAR_RATING/StudentObedience).
var student_obedience := 0.01
## Star weight of student happiness (STAR_RATING/StudentHappiness).
var student_happiness := 0.025
## Star weight of teacher strictness (STAR_RATING/TeacherStrictness).
var teacher_strictness := 1.0
## Star weight of teacher fun (STAR_RATING/TeacherFun).
var teacher_fun := 1.0
## Star weight of teacher ability (STAR_RATING/TeacherAbility).
var teacher_ability := 1.0
## Star penalty multiplier for duplicate academic buildings (STAR_RATING/DuplicateAcademicScalar).
var duplicate_academic_scalar := 1.0
## Star penalty multiplier for duplicate administration buildings (STAR_RATING/DuplicateAdministrationScalar).
var duplicate_administration_scalar := 1.0
## Star penalty multiplier for duplicate athletic buildings (STAR_RATING/DuplicateAthleticScalar).
var duplicate_athletic_scalar := 1.0
## Star penalty multiplier for duplicate entertainment buildings (STAR_RATING/DuplicateEntertainmentScalar).
var duplicate_entertainment_scalar := 1.0
## Star penalty multiplier for duplicate food buildings (STAR_RATING/DuplicateFoodScalar).
var duplicate_food_scalar := 1.0
## Star penalty multiplier for duplicate restrooms (STAR_RATING/DuplicateRestroomsScalar).
var duplicate_restrooms_scalar := 1.0
## Star penalty multiplier for duplicate fences (STAR_RATING/DuplicateFencesScalar).
var duplicate_fences_scalar := 1.0
## Star penalty multiplier for duplicate fountains (STAR_RATING/DuplicateFountainsScalar).
var duplicate_fountains_scalar := 1.0
## Star penalty multiplier for duplicate statues (STAR_RATING/DuplicateStatuesScalar).
var duplicate_statues_scalar := 1.0
## Star penalty multiplier for duplicate other objects (STAR_RATING/DuplicateOtherObjectsScalar).
var duplicate_other_objects_scalar := 1.0
## Star penalty multiplier for duplicate trees (STAR_RATING/DuplicateTreesScalar).
var duplicate_trees_scalar := 1.0
## Star penalty multiplier for duplicate bushes (STAR_RATING/DuplicateBushesScalar).
var duplicate_bushes_scalar := 1.0
## Rating points for one star (STAR_RATING/PointsForOneStar).
var points_for_one_star := 5.0
## Rating points for two stars (STAR_RATING/PointsForTwoStars).
var points_for_two_stars := 10.0
## Rating points for three stars (STAR_RATING/PointsForThreeStars).
var points_for_three_stars := 15.0
## Rating points for four stars (STAR_RATING/PointsForFourStars).
var points_for_four_stars := 20.0
## Rating points for five stars (STAR_RATING/PointsForFiveStars).
var points_for_five_stars := 25.0
## Damage a tornado does (DISASTERS/TornadoDamage).
var tornado_damage := 3.7
## Damage a hurricane does (DISASTERS/HurricaneDamage).
var hurricane_damage := 0.022
## Damage an earthquake does (DISASTERS/EarthquakeDamage).
var earthquake_damage := 0.022
## Character path damage (DISASTERS/CharacterPathDamage).
var character_path_damage := 0.002
## Percent chance a misbehaving student is sent to detention (OTHER/SendToDetentionChance).
var send_to_detention_chance := 30

## Every value keyed by lowercased section, then lowercased key.
var _values: Dictionary = {}


## Loads both rule files from import_dir. Missing or invalid files keep the defaults and warn.
static func load_from(import_dir: String) -> SimRules:
	var rules := SimRules.new()
	var root := _resolve_path(import_dir)
	rules._load_file(root, _SIMULATION_FILE)
	rules._load_file(root, _GROUNDSKEEPING_FILE)

	rules.class_length = rules.get_value("TIME_VARS", "LengthOfClasses", rules.class_length)
	rules.break_length = rules.get_value("TIME_VARS", "LengthOfBreaks", rules.break_length)
	rules.day_length = rules.get_value("TIME_VARS", "LengthOfDay", rules.day_length)
	rules.base_daily_income = rules.get_value("INCOME_VARS", "BaseDailyIncome", rules.base_daily_income)
	rules.daily_income_per_student = \
			rules.get_value("INCOME_VARS", "DailyIncomePerStudent", rules.daily_income_per_student)
	rules.building_sales_scalar = rules.get_value("INCOME_VARS", "BuildingSalesScalar", rules.building_sales_scalar)
	rules.path_cost = int(rules.get_value("COSTS", "PathCost", float(rules.path_cost)))
	rules.grass_cost = int(rules.get_value("COSTS", "GrassCost", float(rules.grass_cost)))
	rules.flower_cost = int(rules.get_value("COSTS", "FlowerCost", float(rules.flower_cost)))

	rules.base_obedience_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseObedianceTickFactor", rules.base_obedience_tick_factor)
	rules.base_knowledge_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseKnowledgeTickFactor", rules.base_knowledge_tick_factor)
	rules.base_fitness_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseFitnessTickFactor", rules.base_fitness_tick_factor)
	rules.base_happiness_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseHappinessTickFactor", rules.base_happiness_tick_factor)
	rules.base_obedience_degradation_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseObedienceDegredationFactor", rules.base_obedience_degradation_factor)
	rules.base_intelligence_degradation_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseIntelligenceDegredationFactor", rules.base_intelligence_degradation_factor)
	rules.base_athletics_degradation_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseAthleticsDegredationFactor", rules.base_athletics_degradation_factor)
	rules.base_happiness_degradation_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseHappinessDegredationFactor", rules.base_happiness_degradation_factor)
	rules.academic_trait_scalar = rules.get_value("BASE_TICK_VARS", "AcademicTraitScalar", rules.academic_trait_scalar)
	rules.athletic_trait_scalar = rules.get_value("BASE_TICK_VARS", "AthleticTraitScalar", rules.athletic_trait_scalar)
	rules.rowdiness_trait_scalar = rules.get_value("BASE_TICK_VARS", "RowdinessTraitScalar", rules.rowdiness_trait_scalar)
	rules.health_scalar = rules.get_value("BASE_TICK_VARS", "HealthScalar", rules.health_scalar)
	rules.health_spread_scalar = rules.get_value("BASE_TICK_VARS", "HealthSpreadScalar", rules.health_spread_scalar)
	rules.base_need_to_eat_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseNeedToEatTickFactor", rules.base_need_to_eat_tick_factor)
	rules.base_need_to_wee_tick_factor = \
			rules.get_value("BASE_TICK_VARS", "BaseNeedToWeeTickFactor", rules.base_need_to_wee_tick_factor)
	rules.academic_tick_per_skill_point = \
			rules.get_value("TEACHER_INFLUENCE", "AcademicTickPerSkillPoint", rules.academic_tick_per_skill_point)
	rules.fitness_tick_per_skill_point = \
			rules.get_value("TEACHER_INFLUENCE", "FitnessTickPerSkillPoint", rules.fitness_tick_per_skill_point)
	rules.obedience_tick_per_skill_point = \
			rules.get_value("TEACHER_INFLUENCE", "ObedienceTickPerSkillPoint", rules.obedience_tick_per_skill_point)
	rules.happiness_tick_per_skill_point = \
			rules.get_value("TEACHER_INFLUENCE", "HappinessTickPerSkillPoint", rules.happiness_tick_per_skill_point)
	rules.min_population = int(rules.get_value("SPAWN_VARS", "MinPopulation", float(rules.min_population)))
	rules.base_teacher_salary = int(rules.get_value("COST_VARS", "BaseTeacherSalary", float(rules.base_teacher_salary)))
	rules.teacher_salary_per_skill_point = \
			int(rules.get_value("COST_VARS", "TeacherSalaryPerSkillPoint", float(rules.teacher_salary_per_skill_point)))
	rules.event_cost_per_staff = int(rules.get_value("COST_VARS", "EventCostPerStaff", float(rules.event_cost_per_staff)))
	rules.event_cost_per_student = \
			int(rules.get_value("COST_VARS", "EventCostPerStudent", float(rules.event_cost_per_student)))
	rules.event_cost_per_teacher = \
			int(rules.get_value("COST_VARS", "EventCostPerTeacher", float(rules.event_cost_per_teacher)))
	rules.num_student_scaler = rules.get_value("STAR_RATING", "NumStudentScaler", rules.num_student_scaler)
	rules.student_stats_scaler = rules.get_value("STAR_RATING", "StudentStatsScaler", rules.student_stats_scaler)
	rules.teacher_stats_scaler = rules.get_value("STAR_RATING", "TeacherStatsScaler", rules.teacher_stats_scaler)
	rules.staff_structure_ratio_scaler = \
			rules.get_value("STAR_RATING", "StaffStructureRatioScaler", rules.staff_structure_ratio_scaler)
	rules.building_stats_scaler = rules.get_value("STAR_RATING", "BuildingStatsScaler", rules.building_stats_scaler)
	rules.num_student_limit = rules.get_value("STAR_RATING", "NumStudentLimit", rules.num_student_limit)
	rules.student_stats_limit = rules.get_value("STAR_RATING", "StudentStatsLimit", rules.student_stats_limit)
	rules.teacher_stats_limit = rules.get_value("STAR_RATING", "TeacherStatsLimit", rules.teacher_stats_limit)
	rules.staff_structure_ratio_limit = \
			rules.get_value("STAR_RATING", "StaffStructureRatioLimit", rules.staff_structure_ratio_limit)
	rules.building_stats_limit = rules.get_value("STAR_RATING", "BuildingStatsLimit", rules.building_stats_limit)
	rules.student_academics = rules.get_value("STAR_RATING", "StudentAcademics", rules.student_academics)
	rules.student_athletics = rules.get_value("STAR_RATING", "StudentAthletics", rules.student_athletics)
	rules.student_obedience = rules.get_value("STAR_RATING", "StudentObedience", rules.student_obedience)
	rules.student_happiness = rules.get_value("STAR_RATING", "StudentHappiness", rules.student_happiness)
	rules.teacher_strictness = rules.get_value("STAR_RATING", "TeacherStrictness", rules.teacher_strictness)
	rules.teacher_fun = rules.get_value("STAR_RATING", "TeacherFun", rules.teacher_fun)
	rules.teacher_ability = rules.get_value("STAR_RATING", "TeacherAbility", rules.teacher_ability)
	rules.duplicate_academic_scalar = \
			rules.get_value("STAR_RATING", "DuplicateAcademicScalar", rules.duplicate_academic_scalar)
	rules.duplicate_administration_scalar = \
			rules.get_value("STAR_RATING", "DuplicateAdministrationScalar", rules.duplicate_administration_scalar)
	rules.duplicate_athletic_scalar = \
			rules.get_value("STAR_RATING", "DuplicateAthleticScalar", rules.duplicate_athletic_scalar)
	rules.duplicate_entertainment_scalar = \
			rules.get_value("STAR_RATING", "DuplicateEntertainmentScalar", rules.duplicate_entertainment_scalar)
	rules.duplicate_food_scalar = rules.get_value("STAR_RATING", "DuplicateFoodScalar", rules.duplicate_food_scalar)
	rules.duplicate_restrooms_scalar = \
			rules.get_value("STAR_RATING", "DuplicateRestroomsScalar", rules.duplicate_restrooms_scalar)
	rules.duplicate_fences_scalar = rules.get_value("STAR_RATING", "DuplicateFencesScalar", rules.duplicate_fences_scalar)
	rules.duplicate_fountains_scalar = \
			rules.get_value("STAR_RATING", "DuplicateFountainsScalar", rules.duplicate_fountains_scalar)
	rules.duplicate_statues_scalar = \
			rules.get_value("STAR_RATING", "DuplicateStatuesScalar", rules.duplicate_statues_scalar)
	rules.duplicate_other_objects_scalar = \
			rules.get_value("STAR_RATING", "DuplicateOtherObjectsScalar", rules.duplicate_other_objects_scalar)
	rules.duplicate_trees_scalar = rules.get_value("STAR_RATING", "DuplicateTreesScalar", rules.duplicate_trees_scalar)
	rules.duplicate_bushes_scalar = rules.get_value("STAR_RATING", "DuplicateBushesScalar", rules.duplicate_bushes_scalar)
	rules.points_for_one_star = rules.get_value("STAR_RATING", "PointsForOneStar", rules.points_for_one_star)
	rules.points_for_two_stars = rules.get_value("STAR_RATING", "PointsForTwoStars", rules.points_for_two_stars)
	rules.points_for_three_stars = rules.get_value("STAR_RATING", "PointsForThreeStars", rules.points_for_three_stars)
	rules.points_for_four_stars = rules.get_value("STAR_RATING", "PointsForFourStars", rules.points_for_four_stars)
	rules.points_for_five_stars = rules.get_value("STAR_RATING", "PointsForFiveStars", rules.points_for_five_stars)
	rules.tornado_damage = rules.get_value("DISASTERS", "TornadoDamage", rules.tornado_damage)
	rules.hurricane_damage = rules.get_value("DISASTERS", "HurricaneDamage", rules.hurricane_damage)
	rules.earthquake_damage = rules.get_value("DISASTERS", "EarthquakeDamage", rules.earthquake_damage)
	rules.character_path_damage = rules.get_value("DISASTERS", "CharacterPathDamage", rules.character_path_damage)
	rules.send_to_detention_chance = \
			int(rules.get_value("OTHER", "SendToDetentionChance", float(rules.send_to_detention_chance)))
	return rules


## Returns the text at section/key (case-insensitive), or default when it is absent.
func get_text(section: String, key: String, default := "") -> String:
	var bucket: Dictionary = _values.get(section.strip_edges().to_lower(), {})
	return String(bucket.get(key.strip_edges().to_lower(), default))


## Returns the number at section/key (case-insensitive), or default when it is absent.
func get_value(section: String, key: String, default: float = 0.0) -> float:
	var section_key := section.strip_edges().to_lower()
	var key_key := key.strip_edges().to_lower()
	if not _values.has(section_key):
		return default
	var bucket: Dictionary = _values[section_key]
	if not bucket.has(key_key):
		return default
	return BuildingDef.parse_float(String(bucket[key_key]))


func _load_file(root: String, rel: String) -> void:
	var parsed: Variant = ModContent.rows(root, rel)
	if parsed == null:
		return  # the defaults are the original's own values (or the file is not a list of sections)
	for row_var: Variant in parsed as Array:
		if not row_var is Array or (row_var as Array).size() < 2:
			continue
		var row := row_var as Array
		if not (row[0] is String and row[1] is Array):
			continue
		var section_key := String(row[0]).strip_edges().to_lower()
		var bucket: Dictionary = _values.get(section_key, {})
		for pair_var: Variant in row[1] as Array:
			if not pair_var is Array or (pair_var as Array).size() < 2:
				continue
			var pair := pair_var as Array
			if pair[0] is String and pair[1] is String:
				bucket[String(pair[0]).strip_edges().to_lower()] = String(pair[1])
		_values[section_key] = bucket


static func _resolve_path(path: String) -> String:
	var p := path
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	if p.length() > 1 and p.ends_with("/"):
		p = p.trim_suffix("/")
	return p
