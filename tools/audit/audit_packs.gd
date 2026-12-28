extends SceneTree

var rows: Array = []
var issue_count := 0
var pack_count := 0

func _initialize() -> void:
	call_deferred("_run")

func _walk(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var p := path.path_join(name)
			if d.current_is_dir():
				_walk(p)
			elif name.to_lower().ends_with(".karazip"):
				_check_pack(p)
		name = d.get_next()
	d.list_dir_end()

func _issue(pack: String, kind: String, detail: String) -> void:
	issue_count += 1
	var line := "%s | %s | %s" % [pack, kind, detail]
	rows.append(line)
	print("PACK_ISSUE ", line)

func _read_json(z: ZIPReader, entry: String) -> Variant:
	return JSON.parse_string(z.read_file(entry).get_string_from_utf8())

func _check_pack(path: String) -> void:
	pack_count += 1
	var z := ZIPReader.new()
	if z.open(path) != OK:
		_issue(path, "open", "ZIPReader open failed")
		return
	var files := z.get_files()
	var seen := {}
	for f in files:
		if seen.has(f):
			_issue(path, "duplicate_entry", f)
		seen[f] = true
		var norm := f.replace("\\", "/")
		if norm.begins_with("/") or norm.contains("../") or norm.contains(":"):
			_issue(path, "unsafe_entry", f)
	if not seen.has("manifest.json"):
		_issue(path, "manifest", "missing")
		z.close()
		return
	var man = _read_json(z, "manifest.json")
	if typeof(man) != TYPE_DICTIONARY or typeof(man.get("song")) != TYPE_DICTIONARY:
		_issue(path, "manifest", "invalid JSON or song")
		z.close()
		return
	var song: Dictionary = man["song"]
	for key in ["id", "title", "audio"]:
		if str(song.get(key, "")).strip_edges().is_empty():
			_issue(path, "song_field", key + " empty")
	for key in ["audio", "cover"]:
		var entry := str(song.get(key, ""))
		if not entry.is_empty() and not seen.has(entry):
			_issue(path, "missing_resource", key + "=" + entry)
	var diffs = song.get("difficulties", {})
	if typeof(diffs) != TYPE_DICTIONARY or diffs.is_empty():
		_issue(path, "difficulties", "missing or empty")
		z.close()
		return
	for diff in diffs:
		var dd = diffs[diff]
		if typeof(dd) != TYPE_DICTIONARY:
			_issue(path, "difficulty", str(diff) + " invalid")
			continue
		var chart_path := str(dd.get("chart", ""))
		if chart_path.is_empty() or not seen.has(chart_path):
			_issue(path, "missing_chart", str(diff) + "=" + chart_path)
			continue
		var chart = _read_json(z, chart_path)
		if typeof(chart) != TYPE_DICTIONARY or typeof(chart.get("notes")) != TYPE_ARRAY:
			_issue(path, "chart_json", str(diff) + " invalid or notes missing")
			continue
		var last_t := -INF
		var note_seen := {}
		var notes: Array = chart["notes"]
		for i in notes.size():
			var n = notes[i]
			if typeof(n) != TYPE_DICTIONARY:
				_issue(path, "note_type", "%s[%d]" % [diff, i])
				continue
			var t := float(n.get("t", NAN))
			var lane := int(n.get("lane", -1))
			if is_nan(t) or is_inf(t) or t < 0.0:
				_issue(path, "note_time", "%s[%d]=%s" % [diff, i, str(t)])
			if t + 0.000001 < last_t:
				_issue(path, "note_order", "%s[%d]" % [diff, i])
			last_t = maxf(last_t, t)
			if lane < 0 or lane > 3:
				_issue(path, "note_lane", "%s[%d]=%d" % [diff, i, lane])
			var typ := str(n.get("type", "tap"))
			if typ not in ["tap", "hold", "catch"]:
				_issue(path, "note_kind", "%s[%d]=%s" % [diff, i, typ])
			if typ == "hold" and float(n.get("end", t)) <= t:
				_issue(path, "hold_end", "%s[%d]" % [diff, i])
			var nk := "%d|%.6f" % [lane, t]
			if note_seen.has(nk):
				_issue(path, "duplicate_note", "%s[%d] %s" % [diff, i, nk])
			note_seen[nk] = true
		for key in ["effects", "layers", "motion", "hp_events"]:
			if chart.has(key) and typeof(chart[key]) not in [TYPE_ARRAY, TYPE_DICTIONARY]:
				_issue(path, "extended_field", "%s.%s invalid" % [diff, key])
	print("PACK_OK_SCANNED ", path, " difficulties=", diffs.size())
	z.close()

func _run() -> void:
	_walk("res://songs")
	_walk("res://content/songs")
	var f := FileAccess.open("res://tools/audit/pack_audit.txt", FileAccess.WRITE)
	for r in rows:
		f.store_line(r)
	f.store_line("SUMMARY packs=%d issues=%d" % [pack_count, issue_count])
	f.close()
	print("AUDIT_PACKS_SUMMARY packs=", pack_count, " issues=", issue_count)
	quit()
