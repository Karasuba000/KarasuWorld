extends SceneTree

## HMS 游玩端截图：造一份带自由层运动的临时谱面，冻结在 1.0s，
## 验证 tap / catch / hold 都能按 motion 平移、旋转、缩放。
## 运行: Godot --path <工程> -s res://tools/shot_play_hms.gd

func _init() -> void:
	call_deferred("_run")


func _write_silent_wav(path: String, seconds := 6.0, rate := 8000) -> void:
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	var byte_rate := rate * 2
	var block_align := 2
	var chunk := frames * block_align
	data.append_array("RIFF".to_ascii_buffer())
	data.append_array(_le32(36 + chunk))
	data.append_array("WAVEfmt ".to_ascii_buffer())
	data.append_array(_le32(16))
	data.append_array(_le16(1))
	data.append_array(_le16(1))
	data.append_array(_le32(rate))
	data.append_array(_le32(byte_rate))
	data.append_array(_le16(block_align))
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
	var base := "user://hms_shot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	_write_silent_wav(base.path_join("audio.wav"))
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 120,
		"notes": [
			{"t": 1.0, "lane": 0, "type": "tap"},
			{"t": 1.0, "lane": 2, "type": "tap", "motion": {"space": "free_1"}},
			{"t": 1.0, "lane": 3, "type": "catch", "motion": {"space": "free_1"}},
			{"t": 1.0, "lane": 1, "type": "hold", "end": 1.2, "motion": {"space": "free_1"}},
		],
		"motion": {
			"spaces": [
				{"id": "free_1", "parent": "chart", "type": "free",
					"transform": {"position": [420, -330], "rotation": 0.55, "scale": [1.5, 1.5], "skew": 0.0}}
			],
		},
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "hms_shot",
		"title": "HMS SHOT",
		"source": "dir",
		"dir": base,
		"bpm": 120.0,
		"duration": 6.0,
		"audio": "audio.wav",
		"difficulties": {"ez": {"chart": "chart_ez.json", "level": 1}},
	}
	var game: Node = root.get_node("Game")
	game.last_play = {"song": song, "diff": "ez"}
	var sc: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(sc)
	await process_frame
	await process_frame
	await process_frame
	sc.set_process(false)
	sc.state = "playing"
	sc.now = sc.chart_lead + 1.0
	if sc.intro_layer != null:
		sc.intro_layer.visible = false
	if sc.stage != null:
		sc.stage.queue_redraw()
	await process_frame
	await process_frame
	print("STATE=", sc.state, " now=", sc.now, " intro=", sc.intro_layer, " stage=", sc.stage.size)
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_play_hms.png")
	print("SHOT_PLAY ", img.get_size(), " notes=", sc.notes.size(), " motion=", sc.motion_eval != null)
	quit()