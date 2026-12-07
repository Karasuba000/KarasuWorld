extends SceneTree

## 编辑器大图自检：1600x900 下看右侧栏（血日关数值表）与轨道对应
## 用法：Godot --path <工程> --script res://tools/shot_editor_big.gd（非 headless）

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.editor_target = "res://songs/_boss_riyue"
	var sc: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(sc)
	await process_frame
	await process_frame
	print("WIN ", DisplayServer.window_get_size())
	if sc.canvas != null:
		print("CANVAS ", sc.canvas.size, " row_h=%.1f" % sc._lane_row_height())
	var counts := [0, 0, 0, 0]
	for n in sc.notes_by_diff.get(sc.diff, []):
		counts[int(n["lane"])] += 1
	print("LANE NOTES ", counts)
	for lane in 4:
		print(" lane", lane + 1, " key=", game.LANE_KEYS[lane])
	await create_timer(0.6).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_big.png")
	print("SHOT ", img.get_size())
	quit()
