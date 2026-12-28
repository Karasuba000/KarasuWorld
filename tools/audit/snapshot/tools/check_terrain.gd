extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var game = root.get_node_or_null("Game")
	var song: Dictionary = game.find_song("black_wings")
	print("SONG=", song.get("title", ""), " dur=", song.get("duration", 0.0))
	game.last_play = {"song": song, "diff": "ez"}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 10:
		await process_frame
	var terrain = scene.get("bg_terrain")
	print("TERRAIN exists=", terrain != null, " accent=", terrain.accent if terrain else "null",
		" analyzer=", terrain.analyzer != null if terrain else "null",
		" bus=", AudioServer.get_bus_index("Music"), " fx=", AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Music")))
	scene.call("_begin_play")
	for i in 24:
		await process_frame
	terrain = scene.get("bg_terrain")
	var levels: Array = terrain.levels if terrain else []
	var total := 0.0
	for v in levels:
		total += float(v)
	print("LEVELS=", levels.size(), " sum=", snappedf(total, 0.01), " audio_bus=", scene.get("audio").bus if scene.get("audio") else "none",
		" playing=", scene.get("audio").playing if scene.get("audio") else false)
	quit()
