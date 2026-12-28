extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/story_prologue.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	await create_timer(1.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_prologue_scene.png")

	# 快进到第一组选项，截取选项面板
	scene.set("type_speed", 0.0)
	var guard := 0
	while guard < 2000 and scene.get("state") != StoryPlayer.State.CHOOSING:
		guard += 1
		match int(scene.get("state")):
			StoryPlayer.State.TYPING:
				scene._process(10.0)
			StoryPlayer.State.PAUSED:
				scene._process(10.0)
			StoryPlayer.State.TRANSITION:
				scene._process(10.0)
			StoryPlayer.State.WAITING:
				scene._process(10.0)
				scene.call("try_advance")
			_:
				pass
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_prologue_choice.png")

	# 暂停菜单
	scene.call("set_paused", true)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_prologue_pause.png")
	print("SHOT_PROLOGUE_OK state=", scene.get("state"), " choices=", (scene.get("current_choices") as Array).size(), " paused=", scene.call("is_menu_paused"))
	quit()