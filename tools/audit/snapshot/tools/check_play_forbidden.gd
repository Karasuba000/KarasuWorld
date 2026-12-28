extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _reset_note(scene: Control, t: float, lane: int) -> Array:
	var notes: Array = scene.get("notes")
	notes.clear()
	var n := {"t": t, "lane": lane, "type": "tap", "forbidden": true, "hit": false}
	notes.append(n)
	var counts: Dictionary = scene.get("counts")
	for k in counts.keys():
		counts[k] = 0
	scene.set("miss_cursor", 0)
	scene.set("combo", 0)
	scene.set("max_combo", 0)
	scene.set("offset", 0.0)
	scene.set("state", "playing")
	scene.set("paused", true)
	scene.set("now", t)
	return notes

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.refresh_songs()
	var song: Dictionary = game.songs_of_pack("chapter1")[0]
	game.last_play = {"song": song, "diff": "ez", "practice": true, "from_editor": false}
	var scene: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(scene)
	for i in 4:
		await process_frame
	var intro = scene.get("intro_layer")
	if intro != null:
		intro.visible = false
	scene.set("offset", 0.0)
	var notes: Array = _reset_note(scene, 5.0, 2)
	# 1) 画面：普通曲里的禁键应画成红白禁键，不是普通键
	scene.get("stage").queue_redraw()
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tools/shot_play_forbidden.png")
	print("DRAW note=", notes[0])

	# 2) 误按禁键 = miss，断连
	notes = _reset_note(scene, 5.0, 2)
	scene.set("paused", false)
	scene.call("_press_lane", 2)
	scene.set("paused", true)
	var n0: Dictionary = notes[0]
	var c0: Dictionary = scene.get("counts")
	var press_ok: bool = bool(n0.get("hit", false)) and str(n0.get("grade", "")) == "forbidden" \
		and int(c0["miss"]) == 1 and int(scene.get("combo")) == 0
	print("PRESS_OK=", press_ok, " note=", n0, " counts=", c0)

	# 3) 不按、滑过判定线 = clean，不加分不断连不补音效
	notes = _reset_note(scene, 5.0, 2)
	var good_s := float((scene.get("windows") as Dictionary).get("good_ms", 120)) / 1000.0
	scene.set("paused", false)
	scene.call("_check_misses")
	var early_ok: bool = not bool(notes[0].get("hit", false))
	scene.set("now", 5.0 + good_s + 0.05)
	scene.call("_check_misses")
	scene.set("paused", true)
	var n1: Dictionary = notes[0]
	var c1: Dictionary = scene.get("counts")
	var pass_ok: bool = early_ok and bool(n1.get("hit", false)) and str(n1.get("grade", "")) == "clean" \
		and int(c1["perfect"]) == 0 and int(c1["good"]) == 0 and int(c1["miss"]) == 0 and int(scene.get("combo")) == 0
	print("PASS_OK=", pass_ok, " note=", n1, " counts=", c1, " combo=", scene.get("combo"))
	print("PLAY_FORBIDDEN_CHECK=", "OK" if press_ok and pass_ok else "FAIL")
	quit(0 if press_ok and pass_ok else 1)