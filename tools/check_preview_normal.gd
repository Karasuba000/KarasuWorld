extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var game = root.get_node_or_null("Game")
	game.scores["black_wings_ez"] = {"grade": "A", "score": 1, "acc": 0.9}
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var list = scene.get("song_list")
	list.go(1, false)
	for i in 4:
		await process_frame
	var pl: AudioStreamPlayer = scene.get("preview_player")
	print("NORMAL id=", scene.get("preview_song_id"), " stream=", (pl.stream.get_class() if pl.stream else "null"),
		" playing=", scene.get("preview_playing"), " bars=", scene.get("preview_bars").visible)
	# 魔王曲：写入一条 A 级成绩后应切回真实音频
	var boss_i := 0
	for i in scene.get("songs_in_pack").size():
		var s: Dictionary = scene.get("songs_in_pack")[i]
		if game.is_boss(s):
			boss_i = i
			break
	list.go(boss_i, false)
	for i in 4:
		await process_frame
	pl = scene.get("preview_player")
	print("BOSS_CLEAR id=", scene.get("preview_song_id"), " stream=", (pl.stream.get_class() if pl.stream else "null"),
		" bars=", scene.get("preview_bars").visible, " color=", scene.get("preview_bars").color)
	scene.call("_toggle_preview_panel")
	var panel = scene.get("preview_panel")
	print("PANEL=", panel.visible, " sliders=", scene.get("preview_panel_sliders").size())
	quit()
