extends SceneTree

## 0.9.2 第三章最终曲终局机制自检：双轨封锁 -> 全轨封锁 -> 长尾 -> 假报错条件。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := true
	var game = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_star")
	if song.is_empty():
		print("FAIL boss_star missing")
		quit(1)
		return
	var old_play: Dictionary = game.last_play
	game.last_play = {"song": song, "diff": "in", "from_editor": false, "practice": false}
	var p: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(p)
	for i in 5:
		await process_frame
	p.set_process(false)
	p.set("state", "playing")
	p.set("now", float(p.get("chart_lead")) + float(p.get("finale_start")) + 1.0)
	p.call("_update_boss_gimmicks", 0.4)
	print("finale_mode=", p.get("finale_mode"), " song_len=", p.get("finale_song_len"), " duration=", p.get("duration"), " end=", p.get("finale_end"))
	if not bool(p.get("finale_mode")) or absf(float(p.get("duration")) - 215.2) > 0.1:
		print("FAIL finale duration")
		ok = false
	else:
		print("PASS finale duration 215.2 (3 lead + 80 medley + 118.2 final + 14 tail)")
	if p.get("finale_veils").size() != 4 or p.get("finale_tail") == null:
		print("FAIL finale nodes")
		ok = false
	else:
		print("PASS four veils + tail player")

	if not bool(p.call("_is_veil_lane", 0)) or not bool(p.call("_is_veil_lane", 3)) or bool(p.call("_is_veil_lane", 1)):
		print("FAIL first half DK cover")
		ok = false
	else:
		print("PASS first half D/K covered, F/J open")

	p.set("now", float(p.get("chart_lead")) + float(p.get("finale_start")) + float(p.get("finale_song_len")) * 0.51)
	p.call("_update_boss_gimmicks", 0.4)
	var all_covered := true
	for lane in 4:
		if not bool(p.call("_is_veil_lane", lane)):
			all_covered = false
	if not all_covered or not bool(p.get("finale_dialog_shown")):
		print("FAIL second half full seal / dialogue")
		ok = false
	else:
		print("PASS second half four-lane seal + boss dialogue")

	var tail = p.get("finale_tail")
	if tail == null or absf(float(tail.stream.get_length()) - 14.0) > 0.2:
		print("FAIL finale tail length")
		ok = false
	else:
		print("PASS finale tail 14.0s")

	# 首次通关：不结算，留下「已看假报错」标记。
	var old_story: Dictionary = game.story.duplicate(true)
	game.story["blooming_crash_seen"] = 0
	p.set("counts", {"perfect": p.get("notes").size(), "good": 0, "miss": 0})
	p.set("state", "done")
	p.set("_leaving", false)
	p.call("_goto_result")
	if not bool(p.get("finale_crash_shown")) or int(game.story.get("blooming_crash_seen", 0)) != 1:
		print("FAIL first clear fake crash")
		ok = false
	else:
		print("PASS first clear fake crash + saved flag")
	game.story = old_story

	game.last_play = old_play
	p.queue_free()
	await process_frame
	print("RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
