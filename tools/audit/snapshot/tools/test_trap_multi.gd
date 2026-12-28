extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var song: Dictionary = game.find_song("bomu_yuanzheng")
	var old_ach: Dictionary = game.ach.duplicate(true)
	var old_pending: Array = game.pending_ach.duplicate()
	var rec := {
		"score": 12345, "acc": 0.42, "combo": 10,
		"counts": {"perfect": 20, "good": 5, "miss": 30},
		"fc": false, "ap": false, "total": 55, "grade": "F",
		"avg_abs_delta": 90.0, "holds_total": 0, "holds_ok": 0,
		"is_pb": false, "dev": false,
	}
	Ach.on_result(song, "in", rec)
	var first: bool = game.ach.has("trap_in")
	var p1: int = game.pending_ach.count("trap_in")
	Ach.on_result(song, "in", rec)
	var p2: int = game.pending_ach.count("trap_in")
	print("TRAP first=", first, " pending_after_1=", p1, " pending_after_2=", p2)
	Ach.on_result(song, "hd", rec)
	print("TRAP hd_does_not_trigger_pending=", game.pending_ach.count("trap_in"))
	var slow := rec.duplicate(true)
	slow["grade"] = "S"
	slow["is_pb"] = true
	slow["speed"] = 0.5
	Ach.on_result(song, "hd", slow)
	print("BULLET unlocked=", game.ach.has("bullet_time"), " pending=", game.pending_ach.count("bullet_time"))
	game.ach = old_ach
	game.pending_ach = old_pending
	game.save_game()

	var old_speed := float(game.settings.get("speed", 1.0))
	game.settings["speed"] = 3.0
	game.last_play = {"song": song, "diff": "ez", "fake_boss": false}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.call("_begin_play")
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.call("_start_audio")
	await create_timer(2.0).timeout
	var held: Array = scene.get("held")
	held[0] = true
	held[1] = true
	var stage = scene.get("stage")
	stage.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_multi_red.png")
	print("MULTI speed=", scene.get("speed"), " travel=", scene.get("travel"), " held=", held)
	game.settings["speed"] = old_speed
	quit()
