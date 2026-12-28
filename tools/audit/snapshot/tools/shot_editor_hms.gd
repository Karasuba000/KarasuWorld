extends SceneTree

## HMS 面板截图：载入寒霜，展开运动系统，建一个自由层并给两帧关键帧。
## 运行: Godot --path <工程> --script res://tools/shot_editor_hms.gd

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
	if picked.is_empty():
		for s in game.songs:
			picked = s
			break
	sc.load_song(picked)
	if sc.wiz_layer != null:
		sc.wiz_layer.visible = false
	sc.cursor_time = 40.0
	sc.view_start = 35.0
	sc.motion_box.visible = true
	sc.motion_btn.text = "运动系统 HMS ▾"
	sc._create_free_space()
	sc.motion_x_spin.value = 120.0
	sc.motion_y_spin.value = -80.0
	sc.motion_rot_spin.value = 24.0
	sc.cursor_time = 40.0
	sc._motion_add_keyframe()
	sc.cursor_time = 44.0
	sc.motion_x_spin.value = 320.0
	sc.motion_y_spin.value = 60.0
	sc.motion_rot_spin.value = 90.0
	sc._motion_add_keyframe()
	sc.cursor_time = 40.0
	sc.queue_redraw()
	await create_timer(0.8).timeout
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_editor_hms.png")
	print("SHOT ", img.get_size(), " spaces=", sc._motion_space_ids().size())
	quit()
