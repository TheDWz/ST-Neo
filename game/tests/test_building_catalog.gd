extends TestCase
## Unit tests for BuildingDef and BuildingCatalog, plus ST_IMPORT data validation.

const _ALL_GROUPS: PackedStringArray = [
	"academic",
	"administration",
	"athletic",
	"entertainment",
	"food",
	"restrooms",
	"decorative/trees",
	"decorative/statues",
	"decorative/fountains",
	"decorative/signs",
	"decorative/other",
	"decorative/fences",
	"decorative/bushes",
]


static func _approx(a: float, b: float, eps: float = 1e-6) -> bool:
	return absf(a - b) <= eps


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
	var dir := TestCase.tmp_dir().path_join("building_catalog_fixture")
	ImportJob.remove_dir_recursive(dir)

	for group: String in _ALL_GROUPS:
		check(_write_json(dir.path_join("buildings").path_join(group + ".json"), []), "seed empty %s" % group)

	var academic_rows := [
		["Test_Lab", [
			["mEsHeXtErIoR", "Data\\Buildings\\Academic\\Test\\Test_Exterior.mesh"],
			["MeshInterior", "Data\\Buildings\\Academic\\Test\\Test_Interior.mesh"],
			["Type", "Academic"],
			["UniqueName", "TestLab"],
			["CategoryIconName", "Acad_Test"],
			["ClassificationIconName", "deluxe"],
			["SpriteNameOfRender", "Test_Lab_Render"],
			["IconOrder", "4"],
			["cOsT", "16000"],
			["operatingCost", "250"],
			["FriendlyName", "Test_Lab_Name"],
			["Description", "Test_Lab_Desc"],
			["AcademicBonus", ".3"],
			["AthleticBonus", ".01"],
			["EntertainmentBonus", ".2"],
			["StarRatingBonus", "0.8"],
			["DecayRate", ".0005"],
			["lOcKeD", "1"],
			["LockType", "prereq"],
			["LockValue", " FirstPrereq , SecondPrereq ,  ThirdPrereq "],
			["MaxStaff", "3"],
			["Select", "data\\sounds\\buildings\\test_click.wav"],
		]],
	]
	var trees_rows := [
		["Oak_Test", [
			["mEsH", "data\\buildings\\decorative\\trees\\Oak_Green\\Green_Large.MESH"],
			["FriendlyName", "Large Green Oak"],
			["Description", "A shady campus oak."],
			["IconName", "OakGreenLrg"],
			["CategoryName", "OakGreenMed"],
			["Cost", "30"],
			["Decay", ".0007"],
			["StarRatingBonus", ".01"],
			["RangeOfInfluence", "10.5"],
			["EntertainmentBonus", ".5"],
		]],
	]
	check(_write_json(dir.path_join("buildings/academic.json"), academic_rows), "write academic.json")
	check(_write_json(dir.path_join("buildings/decorative/trees.json"), trees_rows), "write trees.json")

	var catalog := BuildingCatalog.load_from(dir)
	check_eq(catalog.all().size(), 2, "catalog loads 2 defs")

	var bldg := catalog.get_def("Test_Lab")
	check(bldg != null, "get_def exact id")
	check(catalog.get_def("test_lab") == bldg, "get_def case-insensitive lower")
	check(catalog.get_def("TEST_LAB") == bldg, "get_def case-insensitive upper")
	check(catalog.get_def("NoSuchBuilding") == null, "get_def absent returns null")
	check(catalog.by_unique_name("TestLab") == bldg, "by_unique_name exact")
	check(catalog.by_unique_name("testlab") == bldg, "by_unique_name case-insensitive")
	check(catalog.by_unique_name("NoSuchUnique") == null, "by_unique_name absent returns null")

	if bldg != null:
		check_eq(bldg.id, "Test_Lab", "building id")
		check_eq(bldg.group, "academic", "building group")
		check_eq(bldg.is_decoration, false, "building is_decoration")
		check_eq(bldg.unique_name, "TestLab", "building unique_name")
		check_eq(bldg.type, "Academic", "building type")
		check_eq(bldg.friendly_name, "Test_Lab_Name", "building friendly_name")
		check_eq(bldg.description, "Test_Lab_Desc", "building description")
		check_eq(bldg.cost, 16000, "building cost")
		check_eq(bldg.operating_cost, 250, "building operating_cost")
		check(_approx(float(bldg.bonuses["academic"]), 0.3), "building academic bonus .3")
		check(_approx(float(bldg.bonuses["athletic"]), 0.01), "building athletic bonus .01")
		check(_approx(float(bldg.bonuses["discipline"]), 0.0), "building missing discipline bonus defaults 0.0")
		check(_approx(float(bldg.bonuses["entertainment"]), 0.2), "building entertainment bonus .2")
		check(_approx(float(bldg.bonuses["star_rating"]), 0.8), "building star_rating bonus 0.8")
		check(_approx(bldg.decay, 0.0005), "building decay .0005")
		check(_approx(bldg.range_of_influence, 0.0), "building range_of_influence default 0.0")
		check_eq(bldg.locked, true, "building locked")
		check_eq(bldg.lock_type, "prereq", "building lock_type")
		check_eq(bldg.lock_values, PackedStringArray(["FirstPrereq", "SecondPrereq", "ThirdPrereq"]),
				"building lock_values trimmed")
		check_eq(bldg.max_staff, 3, "building max_staff")
		check_eq(bldg.icon, "Acad_Test", "building icon from CategoryIconName")
		check_eq(bldg.classification_icon, "deluxe", "building classification_icon")
		check_eq(bldg.icon_order, 4, "building icon_order")
		check_eq(bldg.mesh_exterior, "Data\\Buildings\\Academic\\Test\\Test_Exterior.mesh", "building mesh_exterior")
		check_eq(bldg.mesh_interior, "Data\\Buildings\\Academic\\Test\\Test_Interior.mesh", "building mesh_interior")
		check_eq(bldg.sprite_name, "Test_Lab_Render", "building sprite_name")
		check_eq(bldg.raw.get("select", ""), "data\\sounds\\buildings\\test_click.wav",
				"building raw stores lowercased extra keys")
		check_eq(bldg.raw.get("cost", ""), "16000", "building raw lowercases mixed-case keys")
		check_eq(BuildingCatalog.glb_path(dir, bldg.mesh_exterior),
				dir.path_join("buildings/academic/test/test_exterior.glb"), "glb_path maps exterior mesh")
		check_eq(BuildingCatalog.glb_path(dir, ""), "", "glb_path empty returns empty")

	var deco := catalog.get_def("oak_test")
	check(deco != null, "get_def decoration case-insensitive")
	if deco != null:
		check_eq(deco.id, "Oak_Test", "deco id")
		check_eq(deco.group, "decorative/trees", "deco group")
		check_eq(deco.is_decoration, true, "deco is_decoration")
		check_eq(deco.unique_name, "", "deco unique_name empty")
		check_eq(deco.friendly_name, "Large Green Oak", "deco plain-text friendly_name")
		check_eq(deco.description, "A shady campus oak.", "deco plain-text description")
		check_eq(deco.cost, 30, "deco cost")
		check_eq(deco.operating_cost, 0, "deco operating_cost default 0")
		check(_approx(float(deco.bonuses["academic"]), 0.0), "deco academic bonus 0.0")
		check(_approx(float(deco.bonuses["athletic"]), 0.0), "deco athletic bonus 0.0")
		check(_approx(float(deco.bonuses["discipline"]), 0.0), "deco discipline bonus 0.0")
		check(_approx(float(deco.bonuses["entertainment"]), 0.5), "deco entertainment bonus .5")
		check(_approx(float(deco.bonuses["star_rating"]), 0.01), "deco star_rating bonus .01")
		check(_approx(deco.decay, 0.0007), "deco decay .0007")
		check(_approx(deco.range_of_influence, 10.5), "deco range_of_influence")
		check_eq(deco.locked, false, "deco locked default false")
		check_eq(deco.lock_values.size(), 0, "deco lock_values empty")
		check_eq(deco.icon, "OakGreenLrg", "deco icon from IconName")
		check_eq(deco.mesh_exterior, "data\\buildings\\decorative\\trees\\Oak_Green\\Green_Large.MESH",
				"deco mesh_exterior from Mesh")
		check_eq(deco.mesh_interior, "", "deco mesh_interior empty")
		check_eq(deco.raw.get("categoryname", ""), "OakGreenMed", "deco raw preserves CategoryName")
		check_eq(BuildingCatalog.glb_path(dir, deco.mesh_exterior),
				dir.path_join("buildings/decorative/trees/oak_green/green_large.glb"), "glb_path maps decoration mesh")

	check_eq(catalog.in_group("academic").size(), 1, "in_group academic count")
	check_eq(catalog.in_group("ACADEMIC").size(), 1, "in_group case-insensitive")
	check_eq(catalog.in_group("decorative/trees").size(), 1, "in_group decorative/trees count")
	check_eq(catalog.in_group("food").size(), 0, "in_group empty group")
	check_eq(catalog.in_group("nonexistent").size(), 0, "in_group unknown group")

	ImportJob.remove_dir_recursive(dir)


func test_missing_files_warn_and_skip() -> void:
	expected_errors = 12  # 12 of the 13 catalog files are absent
	var dir := TestCase.tmp_dir().path_join("building_catalog_missing")
	ImportJob.remove_dir_recursive(dir)

	var academic_rows := [
		["Starter_Room", [
			["UniqueName", "StarterRoom"],
			["Cost", "500"],
			["Locked", "0"],
			["LockType", "none"],
			["LockValue", "none"],
		]],
	]
	check(_write_json(dir.path_join("buildings/academic.json"), academic_rows), "write single academic.json")

	var catalog := BuildingCatalog.load_from(dir)
	check_eq(catalog.all().size(), 1, "loads present file despite missing siblings")
	var def := catalog.get_def("Starter_Room")
	check(def != null, "Starter_Room loaded")
	if def != null:
		check_eq(def.locked, false, "Locked=0 is false")
		check_eq(def.lock_type, "none", "LockType preserved")
		check_eq(def.lock_values.size(), 0, "LockValue=none yields empty lock_values")

	ImportJob.remove_dir_recursive(dir)


func test_imported_catalog() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var catalog := BuildingCatalog.load_from(imp_dir)
	var defs := catalog.all()
	var building_count := 0
	var decoration_count := 0
	for def: BuildingDef in defs:
		if def.is_decoration:
			decoration_count += 1
		else:
			building_count += 1

	check_eq(building_count, 67, "67 buildings in ST_IMPORT")
	check_eq(decoration_count, 92, "92 decorations in ST_IMPORT")
	check_eq(defs.size(), 159, "159 total defs (67 buildings + 92 decorations)")

	var art := catalog.get_def("Art_Large")
	check(art != null, "Art_Large exists")
	check(catalog.get_def("art_large") == art, "Art_Large case-insensitive lookup")
	check(catalog.by_unique_name("ArtLarge") == art, "Art_Large by_unique_name")
	if art != null:
		check_eq(art.group, "academic", "Art_Large group")
		check_eq(art.is_decoration, false, "Art_Large is not decoration")
		check_eq(art.cost, 16000, "Art_Large cost")
		check_eq(art.operating_cost, 250, "Art_Large operating_cost")
		check_eq(art.locked, true, "Art_Large locked")
		check_eq(art.lock_type, "prereq", "Art_Large lock_type")
		check_eq(art.lock_values.size(), 6, "Art_Large has 6 prerequisite unique names")
		for prereq: String in art.lock_values:
			check(catalog.by_unique_name(prereq) != null, "Art_Large prereq '%s' resolves" % prereq)
		check(_approx(float(art.bonuses["academic"]), 0.3), "Art_Large academic bonus")
		check(_approx(float(art.bonuses["athletic"]), 0.01), "Art_Large athletic bonus")
		check(_approx(float(art.bonuses["discipline"]), 0.2), "Art_Large discipline bonus")
		check(_approx(float(art.bonuses["entertainment"]), 0.2), "Art_Large entertainment bonus")
		check(_approx(float(art.bonuses["star_rating"]), 0.8), "Art_Large star_rating bonus")
		check(_approx(art.decay, 0.0005), "Art_Large decay")

	var checked_exteriors := 0
	for def: BuildingDef in defs:
		if not def.mesh_exterior.is_empty():
			checked_exteriors += 1
			var glb := BuildingCatalog.glb_path(imp_dir, def.mesh_exterior)
			check(FileAccess.file_exists(glb), "%s mesh_exterior exists (%s)" % [def.id, glb])
		if not def.mesh_interior.is_empty():
			var interior_glb := BuildingCatalog.glb_path(imp_dir, def.mesh_interior)
			check(FileAccess.file_exists(interior_glb), "%s mesh_interior exists (%s)" % [def.id, interior_glb])
	check_eq(checked_exteriors, defs.size(), "every imported def has an exterior mesh")
