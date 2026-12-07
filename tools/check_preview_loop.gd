extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _now(scene: Control, tag: String) -> void:
	var player: AudioStreamPlayer = scene.get("preview_player")
	print(tag, " id=", scene.get("preview_song_id"),
		" playing=", scene.get("preview_playing"),
		" noise=", scene.get("_noise_active"),
		" elapsed=", scene.get("preview_elapsed"),
		" player_playing=", player.playing,
		" pos=", player.get_playback_position(),
		" db=", player.volume_db)

func _check() -> void:
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var list = scene.get("song_list")
	list.go(list.rows.size() - 1, false)
	for i in 4:
		await process_frame
	_now(scene, "BOSS_0")
	await create_timer(5.0).timeout
	_now(scene, "BOSS_5")
	await create_timer(15.0).timeout
	_now(scene, "BOSS_20")
	await create_timer(10.0).timeout
	_now(scene, "BOSS_30")
	list.go(0, false)
	for i in 4:
		await process_frame
	_now(scene, "NORMAL_0")
	await create_timer(9.0).timeout
	_now(scene, "NORMAL_9")
	quit()
