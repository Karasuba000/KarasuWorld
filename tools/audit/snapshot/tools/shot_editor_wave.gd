extends SceneTree

## 编辑器波形截图：载入寒霜，定位到 40s，等自动保存提示消失后截图。
## Godot --path <工程> --script res://tools/shot_editor_wave.gd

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
	var picked: Dictionary = {}
	for s in game.songs:
		if str(s.get("id", "")) == "hanshuang":
			picked = s
			break
	sc.load_song(picked)
	if sc.wiz_layer != null:
		sc.wiz_layer.visible = false
	sc.cursor_time = 40.0
	sc.view_start = 35.0
	sc.queue_redraw()
	await create_timer(0.8).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_wave.png")
	print("SHOT ", img.get_size(), " peaks=", sc.wave_peaks.size())
	quit()
