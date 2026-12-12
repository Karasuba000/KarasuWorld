extends SceneTree

## 编辑器 HMS 面板自检：新建自由层、基准变换、关键帧、绑定音符、保存 JSON。
## 运行: godot --headless --path <工程> -s res://tests/test_editor_hms.gd

var errors := 0


func _initialize() -> void:
	print("[EDITOR-HMS] begin")
	_run()


func _check(name: String, ok: bool) -> void:
	if ok:
		print("[PASS] " + name)
	else:
		errors += 1
		print("[FAIL] " + name)


func _run() -> void:
	var packed = load("res://scenes/editor.tscn")
	if packed == null:
		print("[FAIL] 无法加载编辑器场景")
		quit(1)
		return
	var ed = packed.instantiate()
	root.add_child(ed)
	await process_frame
	await process_frame

	_check("HMS 面板已创建", ed.motion_space_list != null and ed.motion_space_list.item_count >= 6)
	_check("默认参考系包含 lane_0", ed._motion_space_ids().has("lane_0"))

	ed._create_free_space()
	_check("新建自由层", ed.motion_current_space.begins_with("free_"))
	var free_id: String = ed.motion_current_space
	_check("自由层已进入列表", ed._motion_space_ids().has(free_id))

	ed.motion_x_spin.value = 120.0
	ed.motion_y_spin.value = -80.0
	ed.motion_rot_spin.value = 45.0
	ed.motion_scale_x_spin.value = 1.5
	ed.motion_scale_y_spin.value = 1.5
	var ev: MotionEvaluator = ed._motion_evaluator()
	var tr := ev.evaluate_world_transform(free_id, 0.0)
	_check("基准位置写入求值器", absf(tr.origin.x - 120.0) < 0.01 and absf(tr.origin.y + 80.0) < 0.01)
	_check("45° 旋转保留", absf(tr.get_rotation() - deg_to_rad(45.0)) < 0.001)

	ed.cursor_time = 2.0
	ed._motion_add_keyframe()
	var payload: Dictionary = ed._motion_payload()
	var track: Dictionary = ed._motion_find_track(free_id)
	_check("关键帧已创建", not track.is_empty() and (track.get("keyframes", []) as Array).size() == 1)

	# 目标音符：判定仍是 lane 2，视觉绑定自由层
	ed.diff = "ez"
	ed.notes_by_diff["ez"] = [{
		"t": 2.0, "lane": 2, "type": "tap",
	}]
	ed.sel_keys = {ed._note_key(ed.notes_by_diff["ez"][0]): true}
	ed._assign_motion_to_selected()
	var note: Dictionary = ed.notes_by_diff["ez"][0]
	_check("音符获得 motion.space", str((note.get("motion", {}) as Dictionary).get("space", "")) == free_id)
	_check("音符判定 lane 未改变", int(note["lane"]) == 2)

	var files: Dictionary = ed.build_files()
	var chart_text := str(files.get("charts/ez.json", ""))
	var parsed = JSON.parse_string(chart_text)
	_check("保存 JSON 含 motion", parsed is Dictionary and parsed.has("motion"))
	if parsed is Dictionary:
		var m: Dictionary = parsed["motion"]
		_check("保存自由层", (m.get("spaces", []) as Array).size() >= 1)
		_check("保存关键帧", (m.get("tracks", []) as Array).size() >= 1)
		_check("保存音符绑定", str(((parsed["notes"] as Array)[0].get("motion", {}) as Dictionary).get("space", "")) == free_id)

	ed.queue_free()
	print("[EDITOR-HMS] errors=%d" % errors)
	quit(1 if errors > 0 else 0)
