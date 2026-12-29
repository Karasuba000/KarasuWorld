extends SceneTree

## MIT（move it）验收：轨道厚度 + 顶部扭动 + 判定线厚沿。
## 把 _update_screen_fx 连推 70 帧，让剪切插值收敛到相位极值，再截一帧看效果。
## 运行: Godot --path <工程> -s res://tools/shot_mit.gd

func _init() -> void:
	call_deferred("_run")

func _write_silent_wav(path: String, seconds := 5.0, rate := 8000) -> void:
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
	var base := "user://mit_shot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	_write_silent_wav(base.path_join("audio.wav"))
	var notes: Array = []
	for i in 32:
		notes.append({"t": 0.5 + float(i) * 0.25, "lane": i % 4, "type": "tap"})
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 128,
		"notes": notes,
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "mit_shot",
		"title": "MOVE IT",
		"source": "dir",
		"dir": base,
		"bpm": 128.0,
		"duration": 5.0,
		"audio": "audio.wav",
		"difficulties": {"ez": {"chart": "chart_ez.json", "level": 2}},
	}
	var game: Node = root.get_node("Game")
	game.last_play = {"song": song, "diff": "ez"}
	var sc: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(sc)
	for i in 4:
		await process_frame
	sc.set_process(false)
	sc.state = "playing"
	sc.now = sc.chart_lead + 5.06
	if sc.intro_layer != null:
		sc.intro_layer.visible = false
	sc.field_motion = 1.0
	sc.combo = 120
	sc._refresh_hud()
	# 不推进 now（音符位置保持不变），只反复跑 _update_screen_fx 让剪切插值收敛到相位极值
	for i in 90:
		sc._update_screen_fx(0.05)
	sc.stage.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_mit.png")
	var lw: float = sc.stage.size.x / 4.0
	var line_y: float = sc.stage.size.y * 0.68
	var top_y := 0.0
	print("SHOT_MIT ", img.get_size(), " shear=", sc._shear_now,
		" top_x0=", sc._x_at(0.0, top_y, line_y, sc.stage.size.x * 0.5),
		" line_x0=", sc._x_at(0.0, line_y, line_y, sc.stage.size.x * 0.5),
		" lane_w=", lw)
	quit()
