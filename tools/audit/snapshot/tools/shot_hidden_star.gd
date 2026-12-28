extends SceneTree

## 截取凯尔特三角页面（六魔王全通状态）用于验收。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	var old: Dictionary = game.scores.duplicate(true)
	game.scores = {}
	for b in game.star_bosses():
		game.scores[str(b["id"]) + "_in"] = {"grade": "S", "score": 1000000}
	var scene: Control = load("res://scenes/hidden_triquetra.tscn").instantiate()
	root.add_child(scene)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_hidden_star.png")
	print("SHOT_HIDDEN ", img.get_size())
	game.scores = old
	scene.queue_free()
	await process_frame
	quit()
