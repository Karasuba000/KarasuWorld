extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node_or_null("Game")
	var songs: Array = game.songs_of_pack("chapter1")
	if songs.is_empty():
		print("NO_SONGS")
		quit(1)
		return
	var song: Dictionary = songs[0]
	var diffs: Array = ChartLoader.difficulty_list(song)
	game.settings["offset"] = 24.0
	game.settings["visual_offset"] = -16.0
	game.last_play = {
		"song": song,
		"diff": str(diffs[0]) if not diffs.is_empty() else "easy",
		"practice": true,
		"practice_rate": 0.5,
	}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.6).timeout
	print("PLAY offset=", scene.get("offset_ms"), " visual=", scene.get("visual_offset_ms"),
		" practice=", scene.get("practice"), " rate=", scene.get("play_rate"))
	scene.call("_set_practice_rate", 0.75)
	var audio: AudioStreamPlayer = scene.get("audio")
	print("AFTER_RATE rate=", scene.get("play_rate"), " pitch=", (audio.pitch_scale if audio != null else -1.0))
	await create_timer(3.8).timeout
	print("AUDIO started=", scene.get("audio_started"), " playing=", (audio.playing if audio != null else false),
		" pitch=", (audio.pitch_scale if audio != null else -1.0))
	quit()
