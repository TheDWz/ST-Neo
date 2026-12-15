extends TestCase
## Unit tests for Psys parsing, curve sampling, PsysEmitter simulation, and ParticlesBrowser,
## plus an ST_IMPORT integration test across all 94 retail particle systems.

const _IMPORTED_SYSTEM_COUNT := 94


static func _approx(a: float, b: float, eps: float = 1e-4) -> bool:
	return absf(a - b) <= eps


static func _approx_vec3(a: Vector3, b: Vector3, eps: float = 1e-4) -> bool:
	return a.distance_to(b) <= eps


static func _approx_color(a: Color, b: Color, eps: float = 1e-3) -> bool:
	return (absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps
			and absf(a.b - b.b) <= eps and absf(a.a - b.a) <= eps)


static func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func _write_text(path: String, text: String) -> bool:
	return _write_bytes(path, text.to_utf8_buffer())


## Minimal valid 2x2 32-bit uncompressed RGBA TGA image.
static func _tiny_tga() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(18 + 2 * 2 * 4)
	out[2] = 2  # uncompressed true-color
	out.encode_u16(12, 2)  # width
	out.encode_u16(14, 2)  # height
	out[16] = 32  # bpp
	out[17] = 8  # 8-bit alpha
	for i in range(18, out.size()):
		out[i] = 255
	return out


func test_parse_all_modules_and_defaults() -> void:
	var rows := [
		["Name", "TestParticles"],
		["AdditiveTextures", ""],
		["AnimateTextures", ""],
		["VisCheckOnCreation", ""],
		["LightOnCreation", ""],
		["SourceArt", "data/particles/WaterSpurtB.tga"],
		["NumTextureAnimationLoops", "60"],
		["MinPixels", "1"],
		["MaxPixels", "10"],
		["MaxParticlesLowDetail", "100"],
		["MaxParticlesHighDetail", "250"],
		["DefaultParticleSize", ".25"],
		["DefaultLifespan", "1.5"],
		["Range", "6"],
		["EmitScalarReference", "4.0f"],
		["DragConstant", "-9"],
		["Direction", "9, 9, 9"],
		["VolumeGenerator", [
			["ParticlesPerSecond", "20"],
			["EmitCount", "2"],
			["EmitOffset", "0, 0 ,.2"],
			["EmitDimensions", "1 , 2, 3"],
			["BoundaryVariance", ".5"],
			["GeometryType", "Sphere"],
			["Timing", "{1}"],
		]],
		["InitialVelocity", [
			["BoundaryOffset", "0, 0 ,2"],
			["BoundaryDimensions", ".2, .4, 0"],
			["BoundaryVariance", ".1"],
			["GeometryType", "POINT"],
			["RelativeEmitDirection", ""],
			["RelativeEmitVelocity", ""],
		]],
		["InitialVariance", [
			["SizeVariance", "0.2"],
			["LifeVariance", "0.1"],
			["Color1", "255, 128, 0, 255"],
			["Color2", "0, 255, 128, 128"],
			["\\Color1", "10, 10, 10, 0"],
			["function( type", "(1))"],
		]],
		["PositionUpdater", [
			["GlobalVelocity", "1.0, -2.0, 0.5"],
			["]", ""],
		]],
		["PlanarAcceleration", [
			["Direction", "0, 0, -3.3"],
			["RelativeToEmitter", ""],
			["FunctionTimingToLife", ""],
			["TimingFunction", "{ (function( type=(1, 0.5), P, period=3, amp=2, phase=0.25 ) }"],
		]],
		["LinearDrag", [
			["DragConstant", "-.4"],
		]],
		["2DRotation", [
			["MinInitialRotationalVelocity", "0.2"],
			["MaxInitialRotationalVelocity", "0.8"],
			["RotationalVelocityPerSpeed", "0.5"],
		]],
		["GrowthRate", [
			["function( type", "(0,.5,1,) )"],
		]],
		["AlphaFunction", [
			["function( type", "(30,70,90,40))"],
		]],
		["ColorBlendFunction", [
			["BlendOverParticleLife", ""],
			["DestColor1", "50, 100, 150, 200"],
			["DestColor2", "200, 200, 200, 255"],
			["Timing", "{ function( type=(0,1) ) }"],
		]],
		["StandardRenderer", []],
	]

	var s := Psys.parse(rows)
	check_eq(s["name"], "TestParticles", "name")
	check_eq(s["source_art"], "data/particles/WaterSpurtB.tga", "source_art")
	check_eq(s["additive_textures"], true, "additive_textures")
	check_eq(s["animate_textures"], true, "animate_textures")
	check_eq(s["vis_check_on_creation"], true, "vis_check_on_creation")
	check_eq(s["light_on_creation"], true, "light_on_creation")
	check_eq(s["num_texture_animation_loops"], 60, "num_texture_animation_loops")
	check(_approx(s["min_pixels"], 1.0), "min_pixels")
	check(_approx(s["max_pixels"], 10.0), "max_pixels")
	check_eq(s["max_particles_low_detail"], 100, "max_particles_low_detail")
	check_eq(s["max_particles_high_detail"], 250, "max_particles_high_detail")
	check(_approx(s["default_particle_size"], 0.25), "default_particle_size")
	check(_approx(s["default_lifespan"], 1.5), "default_lifespan")
	check(_approx(s["range"], 6.0), "range")
	check(_approx(s["emit_scalar_reference"], 4.0), "emit_scalar_reference strips trailing f")

	var vg: Dictionary = s["volume_generator"]
	check(_approx(vg["particles_per_second"], 20.0), "particles_per_second")
	check_eq(vg["emit_count"], 2, "emit_count")
	check(_approx_vec3(vg["emit_offset"], Vector3(0.0, 0.0, 0.2)), "emit_offset")
	check(_approx_vec3(vg["emit_dimensions"], Vector3(1.0, 2.0, 3.0)), "emit_dimensions")
	check(_approx(vg["boundary_variance"], 0.5), "vg boundary_variance")
	check_eq(vg["geometry_type"], "sphere", "vg geometry_type lowercased")
	check_eq(vg["timing"]["keys"], PackedFloat32Array([1.0]), "vg timing {1}")

	var iv: Dictionary = s["initial_velocity"]
	check(_approx_vec3(iv["boundary_offset"], Vector3(0.0, 0.0, 2.0)), "iv boundary_offset")
	check(_approx_vec3(iv["boundary_dimensions"], Vector3(0.2, 0.4, 0.0)), "iv boundary_dimensions")
	check(_approx(iv["boundary_variance"], 0.1), "iv boundary_variance")
	check_eq(iv["geometry_type"], "point", "iv geometry_type")
	check_eq(iv["relative_emit_direction"], true, "relative_emit_direction")
	check_eq(iv["relative_emit_velocity"], true, "relative_emit_velocity")

	var ivar: Dictionary = s["initial_variance"]
	check(_approx(ivar["size_variance"], 0.2), "size_variance")
	check(_approx(ivar["life_variance"], 0.1), "life_variance")
	check(_approx_color(ivar["color1"], Color(1.0, 128.0 / 255.0, 0.0, 1.0)), "color1")
	check(_approx_color(ivar["color2"], Color(0.0, 1.0, 128.0 / 255.0, 128.0 / 255.0)), "color2")

	var pu: Dictionary = s["position_updater"]
	check(_approx_vec3(pu["global_velocity"], Vector3(1.0, -2.0, 0.5)), "global_velocity")

	var pa: Dictionary = s["planar_acceleration"]
	check(_approx_vec3(pa["direction"], Vector3(0.0, 0.0, -3.3)), "accel direction")
	check_eq(pa["relative_to_emitter"], true, "relative_to_emitter")
	check_eq(pa["function_timing_to_life"], true, "function_timing_to_life")
	var tf: Dictionary = pa["timing_function"]
	check_eq(tf["keys"], PackedFloat32Array([1.0, 0.5]), "timing_function keys")
	check_eq(tf["periodic"], true, "timing_function periodic")
	check(_approx(tf["period"], 3.0), "timing_function period")
	check(_approx(tf["amp"], 2.0), "timing_function amp")
	check(_approx(tf["phase"], 0.25), "timing_function phase")

	check(_approx(s["linear_drag"]["drag_constant"], -0.4), "drag_constant")

	var rot: Dictionary = s["rotation_2d"]
	check(_approx(rot["min_initial_rotational_velocity"], 0.2), "min_rot")
	check(_approx(rot["max_initial_rotational_velocity"], 0.8), "max_rot")
	check(_approx(rot["rotational_velocity_per_speed"], 0.5), "rot_per_speed")

	check_eq(s["growth_rate"], PackedFloat32Array([0.0, 0.5, 1.0]), "growth_rate keys")
	check_eq(s["alpha_function"], PackedFloat32Array([30.0, 70.0, 90.0, 40.0]), "alpha_function keys")

	var cb: Dictionary = s["color_blend"]
	check_eq(cb["enabled"], true, "color_blend enabled")
	check_eq(cb["blend_over_particle_life"], true, "blend_over_particle_life")
	check(_approx_color(cb["dest_color1"], Color(50.0 / 255.0, 100.0 / 255.0, 150.0 / 255.0, 200.0 / 255.0)),
			"dest_color1")
	check(_approx_color(cb["dest_color2"], Color(200.0 / 255.0, 200.0 / 255.0, 200.0 / 255.0, 1.0)), "dest_color2")
	check_eq(cb["timing"], PackedFloat32Array([0.0, 1.0]), "color_blend timing")

	# Absent modules get neutral defaults.
	var empty := Psys.parse([])
	check(_approx_vec3(empty["planar_acceleration"]["direction"], Vector3.ZERO), "default no acceleration")
	check(_approx(empty["linear_drag"]["drag_constant"], 0.0), "default no drag")
	check_eq(empty["growth_rate"], PackedFloat32Array([0.0]), "default no growth")
	check_eq(empty["alpha_function"], PackedFloat32Array([255.0]), "default alpha 255")
	check_eq(empty["color_blend"]["enabled"], false, "default no colour blend")

	# Alternate timing forms: { 0 }, missing closing brace, periodic without explicit amp/phase.
	var alt := Psys.parse([
		["PlanarAcceleration", [
			["Direction", "0, 0, -1"],
			["TimingFunction", "{ (function( type=(1, 1), P, period=3) }"],
		]],
		["ColorBlendFunction", [
			["Timing", "{ function( type=(0,1) )"],
		]],
	])
	var alt_tf: Dictionary = alt["planar_acceleration"]["timing_function"]
	check_eq(alt_tf["periodic"], true, "alt periodic")
	check(_approx(alt_tf["period"], 3.0), "alt period")
	check(_approx(alt_tf["amp"], 1.0), "alt default amp")
	check(_approx(alt_tf["phase"], 0.0), "alt default phase")
	check_eq(alt["color_blend"]["timing"], PackedFloat32Array([0.0, 1.0]), "unclosed brace timing")


func test_sample_curves() -> void:
	var one := PackedFloat32Array([42.0])
	check(_approx(Psys.sample(one, 0.0), 42.0), "1-key at 0")
	check(_approx(Psys.sample(one, 0.5), 42.0), "1-key at 0.5")
	check(_approx(Psys.sample(one, 1.0), 42.0), "1-key at 1")

	var two := PackedFloat32Array([10.0, 30.0])
	check(_approx(Psys.sample(two, 0.0), 10.0), "2-key at 0")
	check(_approx(Psys.sample(two, 0.25), 15.0), "2-key at 0.25")
	check(_approx(Psys.sample(two, 0.5), 20.0), "2-key at 0.5")
	check(_approx(Psys.sample(two, 1.0), 30.0), "2-key at 1")
	check(_approx(Psys.sample(two, -0.5), 10.0), "2-key clamps low")
	check(_approx(Psys.sample(two, 1.5), 30.0), "2-key clamps high")

	var five := PackedFloat32Array([0.0, 100.0, 50.0, 200.0, 0.0])
	check(_approx(Psys.sample(five, 0.0), 0.0), "5-key at 0")
	check(_approx(Psys.sample(five, 0.125), 50.0), "5-key at 0.125")
	check(_approx(Psys.sample(five, 0.25), 100.0), "5-key at 0.25")
	check(_approx(Psys.sample(five, 0.5), 50.0), "5-key at 0.5")
	check(_approx(Psys.sample(five, 0.625), 125.0), "5-key at 0.625")
	check(_approx(Psys.sample(five, 0.75), 200.0), "5-key at 0.75")
	check(_approx(Psys.sample(five, 1.0), 0.0), "5-key at 1")

	var periodic := {
		"keys": PackedFloat32Array([2.0]),
		"periodic": true,
		"period": 4.0,
		"amp": 1.5,
		"phase": 0.0,
	}
	check(_approx(Psys.sample_timing(periodic, 0.0, 1.0), 3.0), "periodic sine peak")
	check(_approx(Psys.sample_timing(periodic, 0.0, 3.0), -3.0), "periodic sine trough")


func test_emitter_simulation_synthetic() -> void:
	var rows := [
		["AdditiveTextures", ""],
		["MaxParticlesHighDetail", "20"],
		["DefaultParticleSize", "0.2"],
		["DefaultLifespan", "1.0"],
		["Range", "3.0"],
		["VolumeGenerator", [
			["ParticlesPerSecond", "25"],
			["EmitCount", "1"],
			["EmitOffset", "-0.1, -0.1, 0.0"],
			["EmitDimensions", "0.2, 0.2, 0.2"],
			["BoundaryVariance", "0.05"],
			["GeometryType", "box"],
			["Timing", "{1}"],
		]],
		["InitialVelocity", [
			["BoundaryOffset", "0, 0, 1.0"],
			["BoundaryDimensions", "0.2, 0.2, 0.2"],
			["BoundaryVariance", "0.1"],
			["GeometryType", "sphere"],
		]],
		["PositionUpdater", [
			["GlobalVelocity", "0, 0, 0.5"],
		]],
		["PlanarAcceleration", [
			["Direction", "0, 0, -1.5"],
			["TimingFunction", "{ 1 }"],
		]],
		["LinearDrag", [
			["DragConstant", "-0.2"],
		]],
		["GrowthRate", [
			["function( type", "(0.2, 0.5) )"],
		]],
		["2DRotation", [
			["MinInitialRotationalVelocity", "0.5"],
			["MaxInitialRotationalVelocity", "1.0"],
			["RotationalVelocityPerSpeed", "0.1"],
		]],
		["AlphaFunction", [
			["function( type", "(255, 128, 0))"],
		]],
		["ColorBlendFunction", [
			["BlendOverParticleLife", ""],
			["DestColor1", "100, 100, 255, 255"],
			["DestColor2", "100, 100, 255, 255"],
			["Timing", "{ function( type=(0,1) ) }"],
		]],
	]
	var settings := Psys.parse(rows)

	var emitter := PsysEmitter.new()
	emitter.set_seed(12345)
	emitter.setup(settings, null)
	for _i in 60:
		emitter.step(1.0 / 30.0)

	var count := emitter.get_particle_count()
	check(count > 0, "live particle count > 0 (got %d)" % count)
	check(count <= 20, "live particle count <= cap 20 (got %d)" % count)

	var positions := emitter.get_particle_positions()
	var colors := emitter.get_particle_colors()
	var ages := emitter.get_particle_ages()
	var lifespans := emitter.get_particle_lifespans()
	var alpha_keys: PackedFloat32Array = settings["alpha_function"]

	var youngest_age := 1e9
	var youngest_alpha := 0.0
	var oldest_age := -1.0
	var oldest_alpha := 1.0
	for i in count:
		var dist := positions[i].length()
		check(dist <= 3.0 + 1e-4, "particle %d inside Range (dist=%.3f)" % [i, dist])
		var expected_a := Psys.sample(alpha_keys, clampf(ages[i] / lifespans[i], 0.0, 1.0)) / 255.0
		check(_approx(colors[i].a, expected_a, 1e-3),
				"particle %d alpha matches AlphaFunction (got %.3f, expected %.3f)" % [i, colors[i].a, expected_a])
		if ages[i] < youngest_age:
			youngest_age = ages[i]
			youngest_alpha = colors[i].a
		if ages[i] > oldest_age:
			oldest_age = ages[i]
			oldest_alpha = colors[i].a
	check(oldest_age > youngest_age and oldest_alpha < youngest_alpha,
			"fade-out AlphaFunction lowers alpha with age (young=%.3f, old=%.3f)" % [youngest_alpha, oldest_alpha])

	# Determinism check with the same seed.
	var emitter2 := PsysEmitter.new()
	emitter2.set_seed(12345)
	emitter2.setup(settings, null)
	for _i in 60:
		emitter2.step(1.0 / 30.0)
	check_eq(emitter2.get_particle_count(), count, "fixed seed reproduces particle count")
	check_eq(emitter2.get_particle_positions(), positions, "fixed seed reproduces positions")

	emitter.free()
	emitter2.free()


func test_texture_path_and_browser_synthetic() -> void:
	var dir := TestCase.tmp_dir().path_join("particles_synth")
	ImportJob.remove_dir_recursive(dir)

	var tga_bytes := _tiny_tga()
	check(_write_bytes(dir.path_join("particles/spark.tga"), tga_bytes), "write spark.tga")
	check(_write_bytes(dir.path_join("particles/lice2.tga"), tga_bytes), "write lice2.tga")
	check(_write_bytes(dir.path_join("particles/lice0.tga"), tga_bytes), "write lice0.tga")

	check_eq(
		Psys.texture_path(dir, "data/particles/Spark.tga"),
		dir.path_join("particles/spark.tga"),
		"texture_path strips data/ and lowercases",
	)
	check_eq(
		Psys.texture_path(dir, "data/particles/Lice*.tga"),
		dir.path_join("particles/lice0.tga"),
		"texture_path wildcard picks first sorted match",
	)

	var sample_rows := [
		["SourceArt", "data/particles/Spark.tga"],
		["Range", "4"],
		["DefaultLifespan", "1"],
		["DefaultParticleSize", "0.2"],
		["MaxParticlesHighDetail", "50"],
		["VolumeGenerator", [
			["ParticlesPerSecond", "10"],
			["EmitCount", "1"],
			["GeometryType", "point"],
		]],
	]
	check(_write_text(dir.path_join("particles/sample.json"), JSON.stringify(sample_rows)), "write sample.json")

	var packed: PackedScene = load("res://scenes/viewer/particles_browser.tscn")
	check(packed != null, "particles_browser.tscn loads")
	if packed != null:
		var browser: Control = packed.instantiate()
		browser.call("set_import_dir", dir)
		check(bool(browser.call("select_system", "sample")), "select synthetic particle system")
		var em: PsysEmitter = browser.call("get_current_emitter")
		check(em != null, "emitter created on selection")
		if em != null:
			em.set_seed(7)
			for _i in 30:
				em.step(1.0 / 30.0)
			check(em.get_particle_count() > 0, "browser emitter spawns particles")
		browser.free()

	ImportJob.remove_dir_recursive(dir)


func test_imported_particles() -> void:
	var imp_dir := OS.get_environment("ST_IMPORT")
	if imp_dir.is_empty():
		skip("ST_IMPORT is not set")
		return

	var particles_dir := imp_dir.path_join("particles")
	var dir := DirAccess.open(particles_dir)
	check(dir != null, "open particles dir %s" % particles_dir)
	if dir == null:
		return

	var files := PackedStringArray()
	for file_name in dir.get_files():
		if file_name.to_lower().ends_with(".json"):
			files.append(file_name)
	files.sort()
	check_eq(files.size(), _IMPORTED_SYSTEM_COUNT, "imported particle system count")

	var started := Time.get_ticks_usec()
	for file_name in files:
		var json_path := particles_dir.path_join(file_name)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if not parsed is Array:
			check(false, "invalid JSON array: %s" % file_name)
			continue
		var settings := Psys.parse(parsed as Array)
		var tex_path := Psys.texture_path(imp_dir, String(settings["source_art"]))
		check(not tex_path.is_empty() and FileAccess.file_exists(tex_path),
				"texture exists for %s (%s -> %s)" % [file_name, String(settings["source_art"]), tex_path])

		var emitter := PsysEmitter.new()
		emitter.set_seed(42)
		emitter.setup(settings, null)
		var max_live := 0
		for _step in 90:
			emitter.step(1.0 / 30.0)
			var c := emitter.get_particle_count()
			if c > max_live:
				max_live = c
		check(max_live >= 1, "%s had at least 1 live particle over 3 s (max=%d)" % [file_name, max_live])
		emitter.free()

	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	print("Psys: parsed and simulated %d systems (3 s each) in %.2f s" % [files.size(), seconds])
