extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.get("song_list").go(1, false)
	await create_timer(1.6).timeout
	var p: AudioStreamPlayer = scene.get("preview_player")
	print("SEEK pos=", snappedf(p.get_playback_position(), 0.01), " playing=", p.playing,
		" len=", snappedf(p.stream.get_length(), 0.01), " tune=", scene.get("preview_tune").get("start"))
	quit()
