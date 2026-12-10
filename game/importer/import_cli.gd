extends SceneTree
## Command-line importer:
##   godot --headless --path game -s res://importer/import_cli.gd -- <source> [out_dir]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2:
		print("Usage: godot --headless --path game -s res://importer/import_cli.gd -- <source> [out_dir]")
		quit(1)
		return

	var source := args[0]
	var out_dir := args[1] if args.size() >= 2 else "user://import"
	var already_current := ImportJob.is_current(source, out_dir)
	var job := ImportJob.new(source, out_dir)
	var report := job.run()

	var imported: Dictionary = report.get("imported", {})
	var imported_total := 0
	var imported_parts: PackedStringArray = []
	var imp_keys := imported.keys()
	imp_keys.sort()
	for k in imp_keys:
		var cnt := int(imported[k])
		imported_total += cnt
		imported_parts.append("%s=%d" % [k, cnt])
	print("Imported: %d (%s)" % [imported_total, ", ".join(imported_parts)])

	var skipped: Dictionary = report.get("skipped", {})
	var skipped_total := 0
	var skipped_parts: PackedStringArray = []
	var skip_keys := skipped.keys()
	skip_keys.sort()
	for k in skip_keys:
		var entry: Dictionary = skipped[k]
		var cnt := int(entry.get("count", 0))
		skipped_total += cnt
		skipped_parts.append("%s=%d (%s)" % [k, cnt, String(entry.get("reason", ""))])
	print("Skipped: %d (%s)" % [skipped_total, ", ".join(skipped_parts)])

	var unsupported: Array = report.get("unsupported", [])
	print("Unsupported: %d" % unsupported.size())

	var errors: Array = report.get("errors", [])
	print("Errors: %d" % errors.size())
	for i in mini(errors.size(), 20):
		var err: Dictionary = errors[i]
		print("  ERROR %s: %s" % [String(err.get("path", "")), String(err.get("error", ""))])

	var seconds := float(report.get("seconds", 0.0))
	var suffix := ""
	if already_current:
		suffix = " (already current)"
	elif bool(report.get("cancelled", false)):
		suffix = " (cancelled)"
	print("Time: %.2fs%s" % [seconds, suffix])

	quit(0 if errors.is_empty() and not bool(report.get("cancelled", false)) else 1)
