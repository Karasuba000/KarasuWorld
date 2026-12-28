extends SceneTree

## 打击特效"密集谱面"压力验收：8 连打 + 2 个 miss 同时挂在场上，
## 检查大尺寸特效叠在一起会不会糊成一片、会不会盖住轨道与判定线。
## 运行: Godot --path <工程> -s res://tools/shot_fx_dense.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var base := "user://fx_dense"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	var chart := {
		"format": "karazip-chart",
		"version": 1,
		"bpm": 180,
		"notes": [
			{"t": 1.0, "lane": 0, "type": "tap"},
			{"t": 1.0, "lane": 1, "type": "tap"},
		],
	}
	var f := FileAccess.open(base.path_join("chart_ez.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(chart, "\t"))
	f.close()
	var song := {
		"id": "fx_dense",
		"title": "FX DENSE",
		"source": "dir",
		"dir": base,
		"bpm": 180.0,
		"duration": 4.0,
		"audio": "",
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
	# 8 连打，间隔 40ms，四轨轮流；再补两个 miss 让灰烟也压在一起
	var t0: float = sc.now
	for i in 8:
		var lane := i % 4
		var grade := "perfect" if i % 3 != 2 else "good"
		sc.fx.spawn_hit(lane, grade, "", t0 - 0.035 * (8 - i))
	sc.fx.spawn_miss(1, t0 - 0.02)
	sc.fx.spawn_miss(3, t0 - 0.05)
	if sc.stage != null:
		sc.stage.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_fx_dense.png")
	print("SHOT_FX_DENSE ", img.get_size())
	quit()
