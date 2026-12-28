extends SceneTree

## 白穗谱面编辑器自检：直接打开隐藏曲目，截一张图，验证 HP 面板与拼接试听是否就绪

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.editor_target = "res://songs/_boss_riyue"
	var sc: Control = load("res://scenes/editor.tscn").instantiate()
	root.add_child(sc)
	await process_frame
	await process_frame
	var notes: Array = sc.notes_by_diff.get(sc.diff, [])
	print("ED ready diff=", sc.diff, " special=", sc.is_special,
		" notes=", notes.size(), " fx=", (sc.effects_by_diff.get(sc.diff, []) as Array).size(),
		" hp=", sc.hp_cfg, " hp_events=", sc.hp_events.size(),
		" splice=", sc.splice_a, "/", sc.splice_noise,
		" dur=%.2f" % sc.duration)
	await create_timer(0.8).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_boss.png")
	print("SHOT ", img.get_size())
	quit()
