extends SceneTree

## 诊断：结算页倒计时是否按真实时间推进、何时切场景

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	game.account["name"] = "鸦羽"
	game.account["id"] = "WY-1A2B3C"
	game.last_result = {
		"title": "Black Wings", "diff": "in",
		"rec": {"score": 1024000, "acc": 0.991, "combo": 512, "grade": "S",
			"counts": {"perfect": 498, "good": 10, "miss": 4}, "total": 512,
			"early": 20, "late": 24, "avg_delta": 2.4, "fc": false, "ap": false,
			"judge": {"perfect_ms": 45, "good_ms": 100}},
		"timeline": [], "duration": 120.0,
	}
	game.credits_pending = true
	var scene: Control = load("res://scenes/result.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	print("T0 ", Time.get_ticks_msec(), " pending=", game.credits_pending, " left=", scene.credits_left)
	for i in 24:
		await create_timer(0.5).timeout
		var nm: String = str(current_scene.name) if current_scene != null else "null"
		var left: float = -1.0
		if is_instance_valid(scene):
			left = scene.credits_left
		print("T+%.1f " % ((i + 1) * 0.5), Time.get_ticks_msec(), " scene=", nm, " pending=", game.credits_pending, " left=", left, " seen=", game.credits_seen())
	quit()
