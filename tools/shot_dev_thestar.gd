extends SceneTree

## 截取本机诊断面板底部新加的 thestar 口令框。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Control = load("res://scenes/boot.tscn").instantiate()
	root.add_child(scene)
	for i in 10:
		await process_frame
	scene.call("_open_dev_panel")
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_dev_thestar.png")
	print("SHOT_DEV ", img.get_size())
	scene.queue_free()
	await process_frame
	quit()
