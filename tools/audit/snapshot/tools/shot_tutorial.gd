extends SceneTree

## 教程截图：第 1 步 + 新增的「双押」「综合演练」两步

func _initialize() -> void:
	call_deferred("_shot")

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path, " ", img.get_size())

func _shot() -> void:
	var scene: Control = load("res://scenes/tutorial.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	await _snap("res://tools/shot_tutorial.png")
	scene.call("_set_phase", 6)
	await create_timer(2.4).timeout
	await _snap("res://tools/shot_tutorial_double.png")
	scene.call("_set_phase", 7)
	await create_timer(4.2).timeout
	await _snap("res://tools/shot_tutorial_mix.png")
	print("TUT_PHASES=", (scene.get("PHASES") as Array).size())
	quit()