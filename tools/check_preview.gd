extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var game = root.get_node_or_null("Game")
	print("GAME=", game != null)
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var list = scene.get("song_list")
	var player: AudioStreamPlayer = scene.get("preview_player")
	var bars = scene.get("preview_bars")
	var art: Control = scene.get("cover_art")
	print("PREVIEW id=", scene.get("preview_song_id"), " playing=", scene.get("preview_playing"),
		" stream=", (player.stream.get_class() if player.stream else "null"),
		" bus=", player.bus, " bus_idx=", AudioServer.get_bus_index("Preview"))
	print("PREVIEW bytes=", (player.stream.get_length() if player.stream else 0.0),
		" start=", scene.get("preview_tune").get("start"), " levels=", scene.get("preview_levels").size())
	print("BARS visible=", bars.visible, " active=", bars.active, " art_scale=", art.scale, " cover=", scene.get("cover_tex").visible)
	print("GLOBAL_UI streams=", game.get("_ui_sfx_stream") != null if game else "no-game",
		" list=", game.get("_list_sfx_stream") != null if game else "no-game")
	if list.rows.size() > 1:
		list.go(list.rows.size() - 1, false)
		for i in 4:
			await process_frame
		player = scene.get("preview_player")
		var sel_song: Dictionary = scene.get("songs_in_pack")[scene.get("sel")] if not scene.get("songs_in_pack").is_empty() else {}
		print("LAST id=", scene.get("preview_song_id"), " playing=", scene.get("preview_playing"),
			" stream=", (player.stream.get_class() if player.stream else "null"),
			" boss=", game.is_boss(sel_song),
			" cleared=", game.boss_any_cleared(sel_song))
		print("BARS2 visible=", scene.get("preview_bars").visible, " active=", scene.get("preview_bars").active)
	scene.call("_toggle_preview_panel")
	print("PANEL visible=", scene.get("preview_panel").visible if scene.get("preview_panel") else "none")
	quit()
