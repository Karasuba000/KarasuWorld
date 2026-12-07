extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var game = root.get_node("Game")
	game.account["name"] = "夜航者·霜凌"
	game.account["id"] = "WY-7F3A2C"
	game.account["avatar"] = ""
	var ev: Array = []
	for i in 48:
		var lane := i % 4
		var t := 2.0 + float(i) * 2.35
		var grade := "perfect" if i % 6 != 5 else "good"
		if i % 11 == 7:
			grade = "miss"
		ev.append({"t": t, "lane": lane, "type": "hold" if i % 9 == 0 else "tap", "grade": grade})
	game.last_result = {
		"title": "Black Wings",
		"diff": "hard",
		"rec": {
			"score": 986420, "acc": 0.973, "combo": 247, "grade": "A",
			"counts": {"perfect": 231, "good": 12, "miss": 4},
			"total": 247, "early": 18, "late": 26, "avg_delta": 3.2,
			"fc": false, "ap": false, "judge": {"perfect_ms": 32, "good_ms": 80},
			"speed": 1.35, "offset_ms": 12.0, "slant": true,
		},
		"timeline": ev,
		"duration": 124.0,
	}
	var scene: Control = load("res://scenes/result.tscn").instantiate()
	root.add_child(scene)
	await create_timer(2.8).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_result_timeline.png")
	print("SHOT_RESULT ", img.get_size())
	quit()
