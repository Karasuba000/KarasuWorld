extends SceneTree

const EXTENSIONS := ["gd", "tscn", "cfg", "godot", "py", "ps1", "bat", "sh"]
const WATCH := ["DirAccess.remove_absolute", "OS.execute", "HTTPRequest", "InputEventScreenTouch", "Time.get_ticks_msec", "FileAccess.open", "JSON.parse_string", "ZIPPacker", "TODO", "FIXME"]
var rows: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _walk(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := path.path_join(name)
		if dir.current_is_dir():
			if full != "res://tools/_pydeps" and full != "res://tools/audit/snapshot" and full != "res://tools/audit/isolated_appdata":
				_walk(full)
		elif EXTENSIONS.has(name.get_extension().to_lower()):
			var text := FileAccess.get_file_as_string(full)
			var flags: Array = []
			for token in WATCH:
				if text.contains(token):
					flags.append(token)
			rows.append({"path": full, "bytes": FileAccess.get_file_as_bytes(full).size(),
				"lines": text.count("\n") + (0 if text.is_empty() else 1),
				"sha256": FileAccess.get_sha256(full), "flags": flags})
		name = dir.get_next()
	dir.list_dir_end()

func _run() -> void:
	_walk("res://scripts")
	_walk("res://scenes")
	_walk("res://tools")
	_walk("res://tests")
	for p in ["res://project.godot", "res://export_presets.cfg"]:
		if FileAccess.file_exists(p):
			var text := FileAccess.get_file_as_string(p)
			rows.append({"path": p, "bytes": FileAccess.get_file_as_bytes(p).size(),
				"lines": text.count("\n") + 1, "sha256": FileAccess.get_sha256(p), "flags": []})
	rows.sort_custom(func(a, b): return str(a.path) < str(b.path))
	var out := FileAccess.open("res://tools/audit/current_code_inventory.csv", FileAccess.WRITE)
	out.store_line("path,lines,bytes,sha256,flags")
	for r in rows:
		out.store_csv_line(PackedStringArray([str(r.path), str(r.lines), str(r.bytes), str(r.sha256), ";".join(r.flags)]))
	out.close()
	var by_group := {}
	var total_lines := 0
	for r in rows:
		var group := str(r.path).get_slice("/", 2)
		by_group[group] = int(by_group.get(group, 0)) + 1
		total_lines += int(r.lines)
	print("AUDIT_CURRENT_INVENTORY files=", rows.size(), " lines=", total_lines, " groups=", by_group)
	var export_text := FileAccess.get_file_as_string("res://export_presets.cfg")
	var secret_re := RegEx.new()
	secret_re.compile("keystore/(release|debug)_password=\\\"[^\\\"]+\\\"")
	print("AUDIT_PLAINTEXT_SIGNING_FIELDS=", secret_re.search(export_text) != null,
		" PYDEPS_GDIGNORE=", FileAccess.file_exists("res://tools/_pydeps/.gdignore"))
	quit(0)
