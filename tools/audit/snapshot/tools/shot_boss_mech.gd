extends SceneTree

## 0.9.2 Boss 机制视觉验收：分别截第 2 章轨道封锁、第 3 章 CRT 失真。

func _initialize() -> void:
	call_deferred("_shot_all")

func _shot_all() -> void:
	var game = root.get_node("Game")
	await _shot("greenhouse", "veil", "res://tools/shot_boss_veil.png")
	await _shot("the_blooming", "jam", "res://tools/shot_boss_jam.png")
	quit()

func _shot(song_id: String, mode: String, path: String) -> void:
	var game = root.get_node("Game")
	var song = game.find_song(song_id)
	if song == null or song.is_empty():
		print("MISSING_SONG ", song_id)
		return
	game.last_play = {"song": song, "diff": "ez", "fake_boss": false}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 8:
		await process_frame
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.set("autoplay", true)
	scene.set("audio_missing", true)
	scene.set_process(false)
	if mode == "veil":
		scene.set("now", 30.0)
		scene.set("veil_alpha", 1.0)
		var veil = scene.get("boss_veil")
		if veil != null:
			veil.set_cover(scene.get("veil_lane"), 1.0)
		var stage = scene.get("stage")
		if stage != null:
			stage.queue_redraw()
		scene.call("_set_gimmick_label", "轨道封锁 / AUTO")
	else:
		scene.set("now", 60.0)
		scene.set("jam_active", true)
		scene.set("jam_value", 0.72)
		scene.set("jam_purge_flash", 0.4)
		scene.call("_update_boss_jam", 0.0)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SHOT_BOSS ", mode, " ", img.get_size())
	scene.queue_free()
	await process_frame
	await process_frame
