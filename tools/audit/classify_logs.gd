extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var out := FileAccess.open("res://tools/audit/test_log_classification.csv", FileAccess.WRITE)
	out.store_line("mode,script,runner_state,category,script_errors,engine_errors,first_error")
	for mode in ["checks", "tests", "tools_tests", "audit"]:
		var csv_path := "res://tools/audit/results_%s.csv" % mode
		if not FileAccess.file_exists(csv_path):
			continue
		var lines := FileAccess.get_file_as_string(csv_path).split("\n")
		for li in range(1, lines.size()):
			var line := lines[li].strip_edges()
			if line.is_empty():
				continue
			var parts := line.split(",")
			if parts.size() < 5:
				continue
			var script_path := parts[0]
			var state := parts[1]
			var script_errors := int(parts[3])
			var engine_errors := int(parts[4])
			var base := script_path.get_file().get_basename()
			var log_dir := "res://tools/audit/logs_%s/" % mode
			var err := ""
			var stdout := ""
			if FileAccess.file_exists(log_dir + base + ".err.txt"):
				err = FileAccess.get_file_as_string(log_dir + base + ".err.txt")
			if FileAccess.file_exists(log_dir + base + ".out.txt"):
				stdout = FileAccess.get_file_as_string(log_dir + base + ".out.txt")
			var category := "completed_review_assertions"
			if script_errors > 0:
				category = "test_or_product_script_error"
				if err.contains("Identifier not found: Game") or err.contains("Failed to load script") or err.contains("Parse Error") or err.contains("Compile Error"):
					category = "harness_compile_or_load_failure"
				if err.contains("save_png") or err.contains("headless") or err.contains("DisplayServer"):
					category = "headless_environment_limit"
			elif state == "timeout":
				category = "diagnostic_no_exit_or_product_hang"
			elif engine_errors > 0:
				category = "completed_with_engine_errors"
			var first_error := ""
			for el in err.split("\n"):
				if el.contains("SCRIPT ERROR") or el.contains("ERROR:"):
					first_error = el.strip_edges().replace(",", ";")
					break
			out.store_line("%s,%s,%s,%s,%d,%d,%s" % [mode, script_path, state, category, script_errors, engine_errors, first_error])
	out.close()
	print("CLASSIFICATION_WRITTEN")
	quit()
