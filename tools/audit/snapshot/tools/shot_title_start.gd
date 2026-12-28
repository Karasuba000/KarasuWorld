extends SceneTree

## 验证：日常启动先到开始画面（title.tscn），不再直接进章节地图 / 不播开机动画。
## 运行: Godot --path <工程> -s res://tools/shot_title_start.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	print("MAIN_SCENE=", main_scene)
	var sc: Control = load("res://scenes/title.tscn").instantiate()
	root.add_child(sc)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_title_start.png")
	print("SHOT_TITLE ", img.get_size())
	quit()