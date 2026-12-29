extends SceneTree

## 手感第 2 组预览：满连击转金 + 命中光锥满亮 + 漏击暗痕 + 长按常亮
## 这一帧是"最亮的那一瞬"，用来判断光锥会不会糊住读谱。
## 运行: Godot --path <工程> -s res://tools/shot_feel2.gd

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
	var base := "user://feel2"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	_write_silent_wav(base.path_join("audio.wav"))
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 150,
		"notes": [
			{"t": 1.0, "lane": 0, "type": "tap"},
			{"t": 1.0, "lane": 3, "type": "tap"},
		],
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "feel2",
		"title": "FEEL 02",
		"source": "dir",
		"dir": base,
		"bpm": 150.0,
		"duration": 4.0,
		"audio": "audio.wav",
		"difficulties": {"ez": {"chart": "chart_ez.json", "level": 3}},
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
	sc.field_motion = 1.0
	# 满连击：判定线、键位板、连击数字全部转金
	sc.combo = 240
	sc.max_combo = 240
	sc.score = 24680
	sc._refresh_hud()
	# 0 轨命中到最亮，1 轨漏击留暗痕，2 轨按住长条（常亮），3 轨轻点一下
	sc._field_punch("perfect", 0)
	sc._field_miss(1)
	sc.held[2] = true
	sc._field_punch("perfect", 3)
	for i in 2:
		sc.now += 0.016
		sc._update_screen_fx(0.016)
	sc.stage.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_feel2.png")
	print("SHOT_FEEL2 ", img.get_size(), " lane_flash=", sc.lane_flash, " lane_miss=", sc.lane_miss,
		" combo_col=", sc.hud_combo.get_theme_color("font_color"), " dip=", sc.field_dip)
	quit()
