extends SceneTree

func _initialize() -> void:
	call_deferred("_shot")

func _find_effect(scene: Control, typ: String) -> int:
	var effects: Array = scene.get("effects")
	for i in effects.size():
		if str(effects[i].get("type", "")) == typ:
			return i
	return effects.size()

func _shoot(scene: Control, audio_seek: float, cursor: int, path: String, label: String) -> void:
	var notes: Array = scene.get("notes")
	scene.set("effect_cursor", cursor)
	scene.set("miss_cursor", notes.size())
	var audio: AudioStreamPlayer = scene.get("audio")
	if audio != null:
		audio.seek(audio_seek)
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print(label, " ", img.get_size(), " now=", snappedf(float(scene.get("now")), 0.01),
		" gray_left=", snappedf(float(scene.get("gray_left")), 0.01),
		" noise_left=", snappedf(float(scene.get("noise_left")), 0.01))
	scene.queue_free()
	await process_frame

func _shot() -> void:
	var game = root.get_node("Game")
	game.refresh_songs()
	var song: Dictionary = game.find_song("about_death")
	if song.is_empty():
		print("SONG_NOT_FOUND")
		quit()
		return
	game.last_play = {"song": song, "diff": "ez", "practice": true, "from_editor": false}

	# 灰屏（休息段，无叠字）
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.call("_begin_play")
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.call("_start_audio")
	await _shoot(scene, 67.4, _find_effect(scene, "grayscale"), "E:/乌羽世界/build/about_death_work/shot_rest_gray.png", "SHOT_GRAY")

	# NO SIGNAL（同一段，单独起一个新场景避免叠字互相污染）
	var scene2: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene2)
	for i in 4:
		await process_frame
	scene2.call("_begin_play")
	var intro2 = scene2.get("intro_layer")
	if intro2 != null:
		intro2.visible = false
	scene2.call("_start_audio")
	await _shoot(scene2, 76.5, _find_effect(scene2, "no_signal"), "E:/乌羽世界/build/about_death_work/shot_rest_nosignal.png", "SHOT_NOSIGNAL")
	quit()