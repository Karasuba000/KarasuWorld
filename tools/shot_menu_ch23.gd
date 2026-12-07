extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _shot(pack: String, pick: String, name: String) -> void:
	var game = root.get_node_or_null("Game")
	game.current_pack = pack
	game.menu_pick[pack] = pick
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/%s.png" % name)
	print("SHOT ", name, " songs=", (scene.get("songs_in_pack") as Array).size(), " sel=", scene.get("sel"))
	scene.queue_free()
	await create_timer(0.3).timeout

func _run() -> void:
	await _shot("chapter2", "bomu_yuanzheng", "shot_ch2_normal")
	await _shot("chapter2", "greenhouse", "shot_ch2_boss")
	await _shot("chapter3", "huanmeng_lvtu", "shot_ch3_normal")
	await _shot("chapter3", "the_blooming", "shot_ch3_boss")
	quit()
