extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	Engine.set_meta("wuyu_intro_played_session", false)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	await create_timer(6.0).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_intro_article.png")
	print("SHOT_INTRO_ARTICLE ", img.get_size(), " active=", scene.get("intro_active"))
	await create_timer(12.0).timeout
	await RenderingServer.frame_post_draw
	var img2 := root.get_texture().get_image()
	img2.save_png("res://tools/shot_intro_main.png")
	print("SHOT_INTRO_MAIN ", img2.get_size(), " active=", scene.get("intro_active"))
	quit()

