extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var game = root.get_node("Game")
	game.account["name"] = "夜航者·霜凌"
	game.account["id"] = "WY-7F3A2C"
	game.account["avatar"] = ""
	var scene: Control = load("res://scenes/account.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_account.png")
	print("SHOT_ACCOUNT ", img.get_size())
	quit()
