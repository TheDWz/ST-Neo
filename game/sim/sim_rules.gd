class_name SimRules
extends IniValues
## Game-rule numbers loaded from the imported simulation.json and groundskeeping.json.

const _SIMULATION_FILE := "simulation.json"
const _GROUNDSKEEPING_FILE := "groundskeeping.json"
## Each rule's field and where the import keeps it, as "SECTION/Key".
const _KEYS := {
	"class_length": "TIME_VARS/LengthOfClasses",
	"break_length": "TIME_VARS/LengthOfBreaks",
	"day_length": "TIME_VARS/LengthOfDay",
	"base_daily_income": "INCOME_VARS/BaseDailyIncome",
	"daily_income_per_student": "INCOME_VARS/DailyIncomePerStudent",
	"building_sales_scalar": "INCOME_VARS/BuildingSalesScalar",
	"path_cost": "COSTS/PathCost",
	"grass_cost": "COSTS/GrassCost",
	"flower_cost": "COSTS/FlowerCost",
	"base_obedience_tick_factor": "BASE_TICK_VARS/BaseObedianceTickFactor",
	"base_knowledge_tick_factor": "BASE_TICK_VARS/BaseKnowledgeTickFactor",
	"base_fitness_tick_factor": "BASE_TICK_VARS/BaseFitnessTickFactor",
	"base_happiness_tick_factor": "BASE_TICK_VARS/BaseHappinessTickFactor",
	"base_obedience_degradation_factor": "BASE_TICK_VARS/BaseObedienceDegredationFactor",
	"base_intelligence_degradation_factor": "BASE_TICK_VARS/BaseIntelligenceDegredationFactor",
	"base_athletics_degradation_factor": "BASE_TICK_VARS/BaseAthleticsDegredationFactor",
	"base_happiness_degradation_factor": "BASE_TICK_VARS/BaseHappinessDegredationFactor",
	"academic_trait_scalar": "BASE_TICK_VARS/AcademicTraitScalar",
	"athletic_trait_scalar": "BASE_TICK_VARS/AthleticTraitScalar",
	"rowdiness_trait_scalar": "BASE_TICK_VARS/RowdinessTraitScalar",
	"health_scalar": "BASE_TICK_VARS/HealthScalar",
	"health_spread_scalar": "BASE_TICK_VARS/HealthSpreadScalar",
	"base_need_to_eat_tick_factor": "BASE_TICK_VARS/BaseNeedToEatTickFactor",
	"base_need_to_wee_tick_factor": "BASE_TICK_VARS/BaseNeedToWeeTickFactor",
	"academic_tick_per_skill_point": "TEACHER_INFLUENCE/AcademicTickPerSkillPoint",
	"fitness_tick_per_skill_point": "TEACHER_INFLUENCE/FitnessTickPerSkillPoint",
	"obedience_tick_per_skill_point": "TEACHER_INFLUENCE/ObedienceTickPerSkillPoint",
	"happiness_tick_per_skill_point": "TEACHER_INFLUENCE/HappinessTickPerSkillPoint",
	"min_population": "SPAWN_VARS/MinPopulation",
	"base_teacher_salary": "COST_VARS/BaseTeacherSalary",
	"teacher_salary_per_skill_point": "COST_VARS/TeacherSalaryPerSkillPoint",
	"event_cost_per_staff": "COST_VARS/EventCostPerStaff",
	"event_cost_per_student": "COST_VARS/EventCostPerStudent",
	"event_cost_per_teacher": "COST_VARS/EventCostPerTeacher",
	"num_student_scaler": "STAR_RATING/NumStudentScaler",
	"student_stats_scaler": "STAR_RATING/StudentStatsScaler",
	"teacher_stats_scaler": "STAR_RATING/TeacherStatsScaler",
	"staff_structure_ratio_scaler": "STAR_RATING/StaffStructureRatioScaler",
	"building_stats_scaler": "STAR_RATING/BuildingStatsScaler",
	"num_student_limit": "STAR_RATING/NumStudentLimit",
	"student_stats_limit": "STAR_RATING/StudentStatsLimit",
	"teacher_stats_limit": "STAR_RATING/TeacherStatsLimit",
	"staff_structure_ratio_limit": "STAR_RATING/StaffStructureRatioLimit",
	"building_stats_limit": "STAR_RATING/BuildingStatsLimit",
	"student_academics": "STAR_RATING/StudentAcademics",
	"student_athletics": "STAR_RATING/StudentAthletics",
	"student_obedience": "STAR_RATING/StudentObedience",
	"student_happiness": "STAR_RATING/StudentHappiness",
	"teacher_strictness": "STAR_RATING/TeacherStrictness",
	"teacher_fun": "STAR_RATING/TeacherFun",
	"teacher_ability": "STAR_RATING/TeacherAbility",
	"duplicate_academic_scalar": "STAR_RATING/DuplicateAcademicScalar",
	"duplicate_administration_scalar": "STAR_RATING/DuplicateAdministrationScalar",
	"duplicate_athletic_scalar": "STAR_RATING/DuplicateAthleticScalar",
	"duplicate_entertainment_scalar": "STAR_RATING/DuplicateEntertainmentScalar",
	"duplicate_food_scalar": "STAR_RATING/DuplicateFoodScalar",
	"duplicate_restrooms_scalar": "STAR_RATING/DuplicateRestroomsScalar",
	"duplicate_fences_scalar": "STAR_RATING/DuplicateFencesScalar",
	"duplicate_fountains_scalar": "STAR_RATING/DuplicateFountainsScalar",
	"duplicate_statues_scalar": "STAR_RATING/DuplicateStatuesScalar",
	"duplicate_other_objects_scalar": "STAR_RATING/DuplicateOtherObjectsScalar",
	"duplicate_trees_scalar": "STAR_RATING/DuplicateTreesScalar",
	"duplicate_bushes_scalar": "STAR_RATING/DuplicateBushesScalar",
	"points_for_one_star": "STAR_RATING/PointsForOneStar",
	"points_for_two_stars": "STAR_RATING/PointsForTwoStars",
	"points_for_three_stars": "STAR_RATING/PointsForThreeStars",
	"points_for_four_stars": "STAR_RATING/PointsForFourStars",
	"points_for_five_stars": "STAR_RATING/PointsForFiveStars",
	"tornado_damage": "DISASTERS/TornadoDamage",
	"hurricane_damage": "DISASTERS/HurricaneDamage",
	"earthquake_damage": "DISASTERS/EarthquakeDamage",
	"character_path_damage": "DISASTERS/CharacterPathDamage",
	"send_to_detention_chance": "OTHER/SendToDetentionChance",
}

## Length of a class period in seconds (TIME_VARS/LengthOfClasses).
var class_length := 70.0
## Length of a break period in seconds (TIME_VARS/LengthOfBreaks).
var break_length := 30.0
## Length of a school day in seconds (TIME_VARS/LengthOfDay).
var day_length := 100.0
## Base daily income (INCOME_VARS/BaseDailyIncome). The original pays none at 0 students (oracle).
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


## Loads both rule files from import_dir. Missing or invalid files keep the defaults and warn.
static func load_from(import_dir: String) -> SimRules:
	var rules := SimRules.new()
	var root := Paths.absolute(import_dir)
	rules.add_rows(ModContent.rows(root, _SIMULATION_FILE))  # null without the file: the defaults are the original's
	rules.add_rows(ModContent.rows(root, _GROUNDSKEEPING_FILE))
	for field: String in _KEYS:
		var at := String(_KEYS[field]).split("/")
		var default: Variant = rules.get(field)
		var value := rules.get_value(at[0], at[1], float(default))
		rules.set(field, int(value) if default is int else value)
	return rules
