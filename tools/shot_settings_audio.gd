extends SceneTree

## 设置页「轨道律动」滑块自检：默认值、拖动后写回的设置项、以及截图
## 运行: Godot --path <工程> -s res://tools/shot_settings_audio.gd

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var ps: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await create_timer(0.5).timeout
	var s: HSlider = ps.field_slider
	print("FIELD slider=", s != null, " value=", s.value if s != null else -1.0,
		" saved=", game.settings.get("field_motion", 0.7))
	if s != null:
		s.value = 35.0
		await process_frame
		print("FIELD after_drag=", game.settings.get("field_motion", 0.7),
			" label=", ps.field_value.text if ps.field_value != null else "?")
		s.value = 70.0
		await process_frame
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://tools/shot_settings_audio.png")
	print("SHOT_SETTINGS_AUDIO ", img.get_size())
	quit()
