extends SceneTree
func _initialize() -> void:
	call_deferred("_shot")
func _shot() -> void:
	var scene: Control = load("res://scenes/story_demo.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	await create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_story_1.png")
	scene.call("try_advance")
	for i in 2:
		await process_frame
	# 第一行之后是 <停顿><1.0>，等停顿结束后进入第二句
	await create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_story_2.png")
	print("SHOT_STORY_OK state=", scene.get("state"))
	quit()
