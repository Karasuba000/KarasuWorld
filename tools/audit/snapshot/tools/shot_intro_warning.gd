extends SceneTree

## 强制重播开机演示并截下警示语那一帧（不依赖存档里的 seen/demo 标记）

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	for i in 3:
		await process_frame
	scene.call("_play_intro")
	await create_timer(6.0).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_intro_article.png")
	print("SHOT_INTRO_ARTICLE ", img.get_size(), " active=", scene.get("intro_active"))
	quit()