extends SceneTree

## 爱发电二维码弹窗截图：确认使用未裁切的 288×288 原图。
## Godot --path <工程> --script res://tools/shot_mystery_qr.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.settings["language"] = "zh"
	root.get_node("Loc").language = "zh"
	var ps: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	ps._show_qr()
	await create_timer(0.5).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_mystery_qr.png")
	print("SHOT qr ", img.get_width(), "x", img.get_height())
	quit()
