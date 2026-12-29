extends SceneTree

## 轨道律动预览：把轨道板推到"强拍砸下 + 命中冲拳 + 摆到一边"的极限帧，
## 截图里的斜角/下沉就是玩家在游戏里能看到的最大幅度（120BPM、默认 70% 强度）。
## 运行: Godot --path <工程> -s res://tools/shot_field_motion.gd

func _init() -> void:
	call_deferred("_run")

func _write_silent_wav(path: String, seconds := 4.0, rate := 8000) -> void:
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	var chunk := frames * 2
	data.append_array("RIFF".to_ascii_buffer())
	data.append_array(_le32(36 + chunk))
	data.append_array("WAVEfmt ".to_ascii_buffer())
	data.append_array(_le32(16))
	data.append_array(_le16(1))
	data.append_array(_le16(1))
	data.append_array(_le32(rate))
	data.append_array(_le32(rate * 2))
	data.append_array(_le16(2))
	data.append_array(_le16(16))
	data.append_array("data".to_ascii_buffer())
	data.append_array(_le32(chunk))
	data.resize(44 + chunk)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(data)
	f.close()

func _le16(v: int) -> PackedByteArray:
	return PackedByteArray([v & 0xFF, (v >> 8) & 0xFF])

func _le32(v: int) -> PackedByteArray:
	return PackedByteArray([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF])

func _run() -> void:
	var base := "user://field_motion"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	_write_silent_wav(base.path_join("audio.wav"))
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 120,
		"notes": [
			{"t": 1.0, "lane": 0, "type": "tap"},
			{"t": 1.0, "lane": 1, "type": "tap"},
			{"t": 1.5, "lane": 2, "type": "tap"},
			{"t": 1.5, "lane": 3, "type": "tap"},
		],
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "field_motion",
		"title": "FIELD MOTION",
		"source": "dir",
		"dir": base,
		"bpm": 120.0,
		"duration": 4.0,
		"audio": "audio.wav",
		"difficulties": {"ez": {"chart": "chart_ez.json", "level": 1}},
	}
	var game: Node = root.get_node("Game")
	game.last_play = {"song": song, "diff": "ez"}
	var sc: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(sc)
	for i in 4:
		await process_frame
	sc.set_process(false)
	sc.state = "playing"
	sc.now = sc.chart_lead + 1.0
	if sc.intro_layer != null:
		sc.intro_layer.visible = false
	sc.field_motion = 1.0          # 预览用满强度，实际默认 0.7
	# 把连击顶到 150：判定线与键位板会转金，数字也跟着变色
	sc.combo = 150
	sc._refresh_hud()
	# 连打几下把冲拳和摆向都推起来，再手动推进 8 帧让插值收敛到该有的位置
	sc._field_punch("perfect", 0)
	sc._field_punch("perfect", 1)
	sc._field_miss(2)              # 漏掉的两轨会压出暗红短痕 + 整板下沉
	sc._field_miss(3)
	for i in 8:
		sc.now += 0.016
		sc._update_screen_fx(0.016)
	sc.stage.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_field_motion.png")
	print("SHOT_FIELD_MOTION ", img.get_size(), " rot=", rad_to_deg(sc.stage.rotation),
		" dy=", sc.stage.position.y - sc.stage_base_pos.y,
		" sx=", sc.stage.scale.x,
		" lane_flash=", sc.lane_flash, " lane_miss=", sc.lane_miss,
		" combo_col=", sc.hud_combo.get_theme_color("font_color"))
	quit()
