extends SceneTree

## 神秘小按钮菜单截图：确认赞助入口已消失，只剩「反馈」「关闭」。
## Godot --path <工程> --script res://tools/shot_mystery_menu.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	root.get_node("Game").settings["language"] = "zh"
	root.get_node("Loc").language = "zh"
	var ps: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(ps)
	for i in 6:
		await process_frame
	ps.call("_open_mystery")
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_mystery_menu.png")
	print("SHOT mystery menu ", img.get_width(), "x", img.get_height())
	quit()
