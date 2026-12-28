extends SceneTree

## 实机打击特效截图：自动游玩官方曲目，等第一组命中光带出现后抓帧。
## 运行: Godot --path <工程> -s res://tools/shot_hitfx_play.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.set_autoplay(true)
	var song: Dictionary = game.find_song("everything")
	game.last_play = {"song": song, "diff": "ez", "fake_boss": false}
	var sc: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(sc)
	for i in 4:
		await process_frame
	sc.call("_begin_play")
	if sc.get("intro_layer") != null:
		sc.get("intro_layer").visible = false
	sc.call("_start_audio")
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 15000:
		await process_frame
		if sc.fx == null:
			continue
		var glows: Array = sc.fx._glows
		for g in glows:
			var age: float = float(sc.now) - float(g["t0"])
			if age >= 0.035 and age <= 0.10:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.save_png("res://tools/shot_hitfx_play.png")
				print("SHOT_HITFX_PLAY ", img.get_size(), " now=", sc.now, " glows=", glows.size())
				quit()
				return
	print("SHOT_HITFX_PLAY timeout")
	quit()
