extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.get("song_list").go(3, false)
	await create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_menu_normal.png")
	var bars = scene.get("preview_bars")
	print("SHOT_NORMAL ", img.get_size(), " scale=", scene.get("cover_art").scale,
		" bars=", bars.visible, " energy=", snappedf(scene.get("preview_energy"), 0.01))
	quit()
