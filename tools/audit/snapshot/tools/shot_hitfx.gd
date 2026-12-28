extends SceneTree

## 打击特效预览：冻结在命中后 40ms，检查光带 / 双环 / 火花 / 飘字的实际观感。
## 运行: Godot --path <工程> -s res://tools/shot_hitfx.gd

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
	var base := "user://hitfx_shot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	_write_silent_wav(base.path_join("audio.wav"))
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 120,
		"notes": [
			{"t": 1.0, "lane": 0, "type": "tap"},
			{"t": 1.0, "lane": 2, "type": "tap"},
		],
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "hitfx_shot",
		"title": "HITFX SHOT",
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
	sc.fx.quality = 1.0
	sc.fx.spawn_hit(0, "perfect", "", sc.now - 0.02)
	sc.fx.spawn_hit(1, "good", "late", sc.now - 0.10)
	sc.fx.spawn_hit(2, "perfect", "", sc.now - 0.20)
	if sc.stage != null:
		sc.stage.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_hitfx.png")
	print("SHOT_HITFX ", img.get_size(), " now=", sc.now, " fx=", sc.fx != null)
	quit()
