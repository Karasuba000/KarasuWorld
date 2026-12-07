extends SceneTree

## 设置页实拍：确认“观看制作人员名单”入口不挤坏右栏

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_settings_credits.png")
	print("SHOT_SETTINGS ", img.get_size())
	quit()
