extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _new_play(game: Node) -> Control:
	game.refresh_songs()
	var song: Dictionary = {}
	for s in game.songs:
		if str(s.get("source", "")) == "karazip" and str(s.get("id", "")) == "foolish":
			song = s
			break
	if song.is_empty():
		song = game.songs[0]
	game.last_play = {"song": song, "diff": "ez", "practice": false, "from_editor": false}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	return scene

func _base_note(t: float, lane: int, type_name := "tap") -> Dictionary:
	return {"t": t, "lane": lane, "type": type_name, "end": 0.0, "forbidden": false,
		"hit": false, "grade": "", "holding": false, "head_hit": false, "head_grade": "",
		"delta": 0.0, "delta_ms": 0.0, "motion": {}}

func _run() -> void:
	var game: Node = root.get_node("Game")
	var scene := _new_play(game)
	await process_frame
	await process_frame
	scene.set("paused", true)
	var notes: Array = scene.get("notes")
	notes.clear()
	var hold := _base_note(5.0, 0, "hold")
	hold["end"] = 10.0
	hold["holding"] = true
	hold["head_hit"] = true
	var later := _base_note(6.0, 1)
	notes.append(hold)
	notes.append(later)
	scene.set("miss_cursor", 0)
	scene.set("now", 6.20)
	scene.set("offset", 0.0)
	scene.call("_check_misses")
	var hold_blocks_miss: bool = not bool(later.get("hit", false))
	print("AUDIT_HOLD_BLOCKS_LATER_MISS=", hold_blocks_miss, " later_note=", later)

	# 设置/曲目给出更宽窗口时，游玩又强制截回 45/100ms。
	game.settings["perfect_ms"] = 80.0
	game.settings["good_ms"] = 140.0
	var song2: Dictionary = (game.last_play["song"] as Dictionary).duplicate(true)
	song2["judge"] = {"perfect_ms": 60, "good_ms": 120}
	game.last_play = {"song": song2, "diff": "ez", "practice": false, "from_editor": false}
	var scene2: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene2)
	await process_frame
	var windows: Dictionary = scene2.get("windows")
	print("AUDIT_PLAY_WINDOWS=", windows, " judge_helper=", Judge.with_settings(song2.get("judge", {}), game.settings))
	scene2.queue_free()
	await process_frame

	# 自动游玩走正式结算，检查它是否仍写入最高分与成就。
	game.scores.clear()
	game.ach.clear()
	game.pending_ach.clear()
	game.last_play = {"song": song2, "diff": "ez", "practice": false, "from_editor": false}
	var scene3: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene3)
	await process_frame
	scene3.set("paused", true)
	var n3 := _base_note(0.0, 0)
	n3["hit"] = true
	n3["grade"] = "perfect"
	var a3: Array = scene3.get("notes")
	a3.clear()
	a3.append(n3)
	scene3.set("counts", {"perfect": 1, "good": 0, "miss": 0})
	scene3.set("total", 1)
	scene3.set("hits", 1)
	scene3.set("max_combo", 1)
	scene3.set("combo", 1)
	scene3.set("autoplay", true)
	scene3.set("practice", false)
	scene3.set("from_editor", false)
	scene3.set("duration", 0.0)
	game.dev["autoplay"] = 1
	scene3.call("_goto_result")
	var key := str(song2.get("id", "")) + "_ez"
	var saved: Dictionary = game.scores.get(key, {})
	print("AUDIT_AUTOPLAY_SCORE_SAVED=", not saved.is_empty(), " dev=", saved.get("dev", false),
		" ach_first_clear=", game.ach.has("first_clear"), " song_cleared=", game.song_cleared(str(song2.get("id", ""))))
	print("AUDIT_PLAY_DONE")
	quit(0)
