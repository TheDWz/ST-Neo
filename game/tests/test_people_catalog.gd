extends TestCase
## Unit tests for PersonType and PeopleCatalog, plus ST_IMPORT data validation.

const _TRAIT_NAMES := ["iq", "athletic", "friendly", "cute", "clutz", "rowdy"]


static func _write_json(path: String, data: Variant) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func test_fixture_parsing_and_lookups() -> void:
	expected_errors = 1  # Mystery1's type has no trait ranges, so the catalog warns
	var dir := TestCase.tmp_dir().path_join("people_catalog_fixture")
	ImportJob.remove_dir_recursive(dir)

	var students := [
		["MaleNormal", [
			["mEsH", "data\\people\\Students\\normal_male\\normal_male.mesh"],
			["Name", "MaleNormal"],
			["Type", "MaleNormal"],
			["Gender", "Male"],
			["Walkspeed", "1.8"],
			["Runspeed", "3.1"],
			["Select", "data\\sounds\\people\\male_click.wav"],
		]],
		["Jock1", [
			["Mesh", "data\\People\\Students\\jock\\jock.mesh"],
			["Name", "Jock"],
			["Type", "Jock"],
			["Gender", "Male"],
			["Walkspeed", "1.9"],
			["Runspeed", "3.2"],
		]],
		["Mystery1", [
			["Mesh", "data\\people\\Students\\mystery\\mystery.mesh"],
			["Name", "Mystery"],
			["Type", "Mystery"],
			["Gender", "Female"],
		]],
	]
	var staff := [
		["Teacher1", [
			["Mesh", "Data\\People\\Teachers\\Teacher_Female01\\Teacher_Female01.mesh"],
			["Name", "Teacher"],
			["Type", "Teacher"],
			["UIFaceID", "56,57,58"],
			["Strictness", "7"],
			["Skill", "5"],
			["Fun", "3"],
			["Salary", "800"],
			["Description", ""],
			["RangeOfInfluence", "10.5"],
			["Walkspeed", "1.5"],
			["Gender", "Female"],
		]],
		["Teacher2", [
			["Name", "Teacher2"],
			["Type", "Teacher"],
			["Salary", "750"],
		]],
		["Principal1", [
			["Name", "Principal"],
			["Type", "Principal"],
			["UIFaceID", "55"],
			["Salary", "0"],
		]],
	]
	var traits := [
		["StudentTypes", [
			["MaleNormal", ""],
			["Jock", ""],
		]],
		["MaleNormal", [
			["IQ", "2,7"],
			["Athletic", "1,5"],
		]],
		["Jock", [
			["IQ", "1,5"],
			["Athletic", "8,10"],
		]],
	]
	check(_write_json(dir.path_join("people/students.json"), students), "write students.json")
	check(_write_json(dir.path_join("people/staff.json"), staff), "write staff.json")
	check(_write_json(dir.path_join("people/studenttraits.json"), traits), "write studenttraits.json")

	var catalog := PeopleCatalog.load_from(dir)
	check_eq(catalog.students().size(), 3, "catalog loads 3 students")
	check_eq(catalog.staff().size(), 3, "catalog loads 3 staff")

	var male := catalog.get_type("mALEnORMAL")
	check(male != null, "get_type case-insensitive")
	check(catalog.get_type("Mystery1") == catalog.get_type("mystery1"), "get_type same object for any case")
	check(catalog.get_type("NoSuchPerson") == null, "get_type absent returns null")
	if male != null:
		check_eq(male.id, "MaleNormal", "student id")
		check_eq(male.name, "MaleNormal", "student name")
		check_eq(male.type, "MaleNormal", "student type")
		check_eq(male.gender, "Male", "student gender")
		check_eq(male.mesh, "data\\people\\Students\\normal_male\\normal_male.mesh", "student mesh")
		check_eq(male.walk_speed, 1.8, "student walk_speed")
		check_eq(male.run_speed, 3.1, "student run_speed")
		check_eq(male.traits.size(), 2, "student has two trait ranges")
		check_eq(male.traits.get("iq", Vector2i.ZERO), Vector2i(2, 7), "student IQ range")
		check_eq(male.traits.get("athletic", Vector2i.ZERO), Vector2i(1, 5), "student Athletic range")
		check_eq(male.raw.get("select", ""), "data\\sounds\\people\\male_click.wav",
				"student raw stores extra keys lowercased")
		check_eq(PeopleCatalog.glb_path(dir, male),
				dir.path_join("people/students/normal_male/normal_male.glb"), "glb_path maps the student mesh")
		check_eq(PeopleCatalog.glb_path(dir, null), "", "glb_path of null is empty")

	var jock := catalog.get_type("Jock1")
	check(jock != null, "Jock1 loaded")
	if jock != null:
		check_eq(jock.name, "Jock", "Jock1 display name differs from its id")
		check_eq(jock.traits.get("athletic", Vector2i.ZERO), Vector2i(8, 10), "Jock trait range")

	var mystery := catalog.get_type("Mystery1")
	check(mystery != null, "Mystery1 loaded")
	if mystery != null:
		check_eq(mystery.traits.size(), 0, "a type without trait ranges gets none")

	var teacher := catalog.get_type("Teacher1")
	check(teacher != null, "Teacher1 loaded")
	if teacher != null:
		check_eq(teacher.name, "Teacher", "staff name")
		check_eq(teacher.type, "Teacher", "staff type")
		check_eq(teacher.gender, "Female", "staff gender")
		check_eq(teacher.strictness, 7, "staff strictness")
		check_eq(teacher.skill, 5, "staff skill")
		check_eq(teacher.fun, 3, "staff fun")
		check_eq(teacher.salary, 800, "staff salary")
		check_eq(teacher.range_of_influence, 10.5, "staff range_of_influence")
		check_eq(teacher.walk_speed, 1.5, "staff walk_speed")
		check_eq(teacher.face_ids, PackedInt32Array([56, 57, 58]), "staff face_ids")
		check_eq(teacher.raw.get("uifaceid", ""), "56,57,58", "staff raw key lowercased")

	check_eq(catalog.staff_of_type("teacher").size(), 2, "staff_of_type Teacher count")
	var uppercase_teachers := catalog.staff_of_type("TEACHER")
	check_eq(uppercase_teachers.size(), 2, "staff_of_type case-insensitive")
	if not uppercase_teachers.is_empty():
		check(uppercase_teachers[0] == teacher, "staff_of_type keeps file order")
	check_eq(catalog.staff_of_type("Principal").size(), 1, "staff_of_type Principal count")
	check_eq(catalog.staff_of_type("NoSuchType").size(), 0, "staff_of_type unknown type is empty")

	ImportJob.remove_dir_recursive(dir)


func test_imported_people() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var catalog := PeopleCatalog.load_from(imp_dir)
	var students := catalog.students()
	check_eq(students.size(), 9, "9 student types in ST_IMPORT")
	for student: PersonType in students:
		check_eq(student.traits.size(), 6, "%s has six trait ranges" % student.id)
		for trait_name: String in _TRAIT_NAMES:
			check(student.traits.has(trait_name), "%s has trait %s" % [student.id, trait_name])
			if student.traits.has(trait_name):
				var range: Vector2i = student.traits[trait_name]
				check(range.x <= range.y, "%s trait %s has min <= max" % [student.id, trait_name])
		check(not student.mesh.is_empty(), "%s has a mesh" % student.id)
		check(FileAccess.file_exists(PeopleCatalog.glb_path(imp_dir, student)), "%s glb exists" % student.id)

	var teacher := catalog.get_type("Teacher1")
	check(teacher != null, "Teacher1 exists")
	if teacher != null:
		check_eq(teacher.type, "Teacher", "Teacher1 type")
		check_eq(teacher.salary, 800, "Teacher1 salary 800")
		check_eq(teacher.face_ids.size(), 10, "Teacher1 has ten face ids")
		check(FileAccess.file_exists(PeopleCatalog.glb_path(imp_dir, teacher)), "Teacher1 glb exists")

	var teachers := catalog.staff_of_type("Teacher")
	check_eq(teachers.size(), 5, "5 Teacher entries in ST_IMPORT")
	for entry: PersonType in teachers:
		check_eq(entry.salary, 800, "%s salary 800" % entry.id)

	var principal := catalog.get_type("Principal1")
	check(principal != null, "Principal1 exists")
	if principal != null:
		check_eq(principal.salary, 0, "Principal1 salary 0")
		check_eq(catalog.staff_of_type("Principal").size(), 1, "one Principal entry")
