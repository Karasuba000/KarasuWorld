extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await create_timer(2.4).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_menu.png")
	var bars = scene.get("preview_bars")
	var levels: Array = scene.get("preview_levels")
	var mx := 0.0
	for v in levels:
		mx = maxf(mx, float(v))
	print("SHOT_MENU ", img.get_size(), " bars=", bars.visible, " max=", snappedf(mx, 0.01),
		" scale=", scene.get("cover_art").scale)
	quit()
