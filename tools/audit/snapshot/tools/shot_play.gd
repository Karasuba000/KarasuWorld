extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var game = root.get_node("Game")
	var song: Dictionary = game.find_song("everything")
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
	await create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_play.png")
	print("SHOT_PLAY ", img.get_size(), " levels=", _sum(scene.get("bg_terrain").levels), " fps=", Engine.get_frames_per_second())
	quit()

func _sum(a: Array) -> float:
	var t := 0.0
	for v in a:
		t += float(v)
	return t
