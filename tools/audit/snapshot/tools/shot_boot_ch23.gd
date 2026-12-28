extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var game = root.get_node_or_null("Game")
	game.boot["seen"] = 1
	game.boot["demo"] = 0
	Engine.set_meta("wuyu_intro_played_session", true)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	await create_timer(9.0).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_boot_ch23.png")
	print("SHOT_BOOT ", img.get_size(), " ch2=", scene.get("chapter2_i"), " ch3=", scene.get("chapter3_i"),
		" tris=", (scene.get("tris") as Array).size())
	quit()
