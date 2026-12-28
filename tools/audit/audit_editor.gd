extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.set("diff", "ez")
	var full := {"t": 5.0, "lane": 0, "type": "hold", "end": 6.0,
		"speed": 1.7, "rot": 22.0, "scale": 1.3, "alpha": 0.5, "layer": "notes_alt",
		"pos": {"x": 40.0, "y": -20.0}, "move": {"to": 2, "t0": 5.1, "t1": 5.8},
		"motion": {"space": "s1", "track": {"keys": [{"time": 5.0, "origin": [1, 2]}]}}}
	var nb: Dictionary = scene.get("notes_by_diff")
	nb["ez"] = [full.duplicate(true)]
	scene.call("_select_all_notes")
	scene.call("_delete_selected")
	var select_all_delete_noop: bool = (nb["ez"] as Array).size() == 1
	print("AUDIT_SELECT_ALL_DELETE_NOOP=", select_all_delete_noop)

	scene.set("select_all", false)
	scene.set("sel_keys", {scene.call("_note_key", full): true})
	scene.call("_copy_selected")
	scene.set("cursor_time", 20.0)
	scene.call("_paste_clipboard")
	var arr: Array = nb["ez"]
	var pasted: Dictionary = arr[arr.size() - 1]
	var copy_lost_fields: bool = not pasted.has("motion") and not pasted.has("move") and not pasted.has("rot") \
		and not pasted.has("speed") and not pasted.has("layer")
	print("AUDIT_COPY_LOST_FIELDS=", copy_lost_fields, " pasted=", pasted)

	var fx := {"t": 5.0, "type": "gray", "duration": 4.0, "strength": 0.5}
	var eb: Dictionary = scene.get("effects_by_diff")
	eb["ez"] = [fx]
	scene.set("bpm", 120.0)
	scene.set("bpm_spin", scene.get("bpm_spin"))
	(scene.get("bpm_spin") as SpinBox).value = 60.0
	var moved: Dictionary = (nb["ez"] as Array)[0]
	var fx_after: Dictionary = (eb["ez"] as Array)[0]
	var move_unchanged: bool = is_equal_approx(float((moved.get("move", {}) as Dictionary).get("t0", -1)), 5.1)
	var motion_unchanged: bool = is_equal_approx(float((((moved.get("motion", {}) as Dictionary).get("track", {}) as Dictionary).get("keys", []) as Array)[0].get("time", -1)), 5.0)
	var fx_duration_unchanged: bool = is_equal_approx(float(fx_after.get("duration", 0)), 4.0)
	print("AUDIT_RETIME move_time_unchanged=", move_unchanged, " motion_time_unchanged=", motion_unchanged,
		" fx_duration_unchanged=", fx_duration_unchanged, " fx=", fx_after)

	# 真实加载管道：编辑字段写进 JSON 后，游玩加载是否保留。
	var dir := "user://audit_loader_song"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var load_full := full.duplicate(true)
	load_full["move"] = {"from_lane": 0, "to_lane": 2, "t0": 5.1, "t1": 5.8}
	load_full["motion"] = {"space": "s1", "track": "tr1"}
	var raw := {"format": "karazip-chart", "version": 1, "bpm": 120, "notes": [load_full]}
	var f := FileAccess.open(dir.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var song := {"id": "audit_loader", "source": "dir", "dir": dir, "audio": "audio.ogg",
		"bpm": 120.0, "difficulties": {"ez": {"chart": "chart_ez.json", "level": 1}}}
	var loaded: Array = ChartLoader.load_chart(song, "ez")
	var loader_lost: bool = loaded.size() == 1 and not loaded[0].has("layer") and not loaded[0].has("rot") \
		and not loaded[0].has("move") and not loaded[0].has("speed") and loaded[0].has("motion")
	print("AUDIT_LOADER_LOST_EXTENDED_FIELDS=", loader_lost, " loaded=", loaded)
	print("AUDIT_EDITOR_DONE")
	quit(0)
