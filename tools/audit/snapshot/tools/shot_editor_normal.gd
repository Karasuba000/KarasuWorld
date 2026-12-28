extends SceneTree

## 普通编辑器回归：不应被白穗草稿带跑（应弹曲目选择向导）
## 用法：Godot --path <工程> --script res://tools/shot_editor_normal.gd（非 headless）

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.editor_target = ""
	game.editor_entry = ""
	var sc: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(sc)
	await process_frame
	await process_frame
	print("NORMAL ready special=", sc.is_special, " diff=", sc.diff,
		" notes=", (sc.notes_by_diff.get(sc.diff, []) as Array).size(),
		" song=", str(sc.song.get("id", "")), " picker=", sc.wiz_layer != null and sc.wiz_layer.visible)
	await create_timer(0.6).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_normal.png")
	print("SHOT ", img.get_size())
	quit()
