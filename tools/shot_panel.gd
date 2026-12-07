extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _shot() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.6).timeout
	scene.call("_toggle_preview_panel")
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_panel.png")
	print("SHOT_PANEL ", img.get_size(), " panel=", scene.get("preview_panel").visible)
	quit()
