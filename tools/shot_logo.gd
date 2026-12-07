extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.set_meta("wuyu_intro_played_session", false)
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.2).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("res://tools/shot_logo_scene.png")
	print("SHOT logo size=", img.get_size())
	quit()
