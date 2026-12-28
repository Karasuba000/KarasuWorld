extends SceneTree

## 结算页“通关 → 片尾”：先拍倒计时条，再等它自动跳进片尾拍一张
## 需要在临时 APPDATA 下运行，避免把真实存档的 credits.seen 改掉

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	game.account["name"] = "鸦羽"
	game.account["id"] = "WY-1A2B3C"
	game.account["avatar"] = ""
	game.last_result = {
		"title": "Black Wings",
		"diff": "in",
		"rec": {
			"score": 1024000, "acc": 0.991, "combo": 512, "grade": "S",
			"counts": {"perfect": 498, "good": 10, "miss": 4},
			"total": 512, "early": 20, "late": 24, "avg_delta": 2.4,
			"fc": false, "ap": false, "judge": {"perfect_ms": 45, "good_ms": 100},
		},
		"timeline": [],
		"duration": 120.0,
	}
	game.credits_pending = true
	var scene: Control = load("res://scenes/result.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_result_credits.png")
	print("SHOT_RESULT_CREDITS ", img.get_size(), " PENDING=", game.credits_pending, " LEFT=", scene.credits_left)

	# 截图/存盘会卡住主循环，倒计时可能被拖慢：这里轮询等它真的切过去
	var waited := 0.0
	while waited < 30.0:
		if current_scene != null and str(current_scene.name) == "Credits":
			break
		await create_timer(0.4).timeout
		waited += 0.4
	print("AFTER_WAIT SCENE=", current_scene.name if current_scene != null else "null", " SEEN=", game.credits_seen(), " WAITED=", waited)
	await create_timer(4.2).timeout
	await RenderingServer.frame_post_draw
	var img2 := root.get_texture().get_image()
	img2.save_png("res://tools/shot_credits_auto.png")
	print("SHOT_CREDITS_AUTO ", img2.get_size())

	await create_timer(6.0).timeout
	await RenderingServer.frame_post_draw
	var img3 := root.get_texture().get_image()
	img3.save_png("res://tools/shot_credits_auto2.png")
	print("SHOT_CREDITS_AUTO2 ", img3.get_size())
	quit()
