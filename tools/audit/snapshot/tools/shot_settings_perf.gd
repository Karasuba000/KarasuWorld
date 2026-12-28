extends SceneTree

## 设置页性能开关自检

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://tools/" + name)
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())

func _run() -> void:
	var game := root.get_node("Game")
	var ps: Control = load("res://scenes/settings.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await create_timer(0.5).timeout
	print("PERF text=", ps.boss_anim_btn.text, " value=", game.settings.get("boss_avatar_anim", "none"))
	await _shot("shot_settings_perf.png")
	ps.boss_anim_btn.emit_signal("pressed")
	await process_frame
	print("TOGGLED text=", ps.boss_anim_btn.text, " value=", game.settings.get("boss_avatar_anim", "none"))
	ps.boss_anim_btn.emit_signal("pressed")
	await process_frame
	print("BACK text=", ps.boss_anim_btn.text, " value=", game.settings.get("boss_avatar_anim", "none"))
	quit()
