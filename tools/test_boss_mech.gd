extends SceneTree

## 0.9.2 Boss 机制逻辑自检（无渲染）：
## 1) 第 2 章封锁轨在玩家不按键时也能自动打掉该轨音符
## 2) 第 3 章一次空格 = 回退 50%，连续两次可清空并停止干扰

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := true
	var game = root.get_node("Game")
	game.last_play = {"song": game.find_song("greenhouse"), "diff": "ez", "fake_boss": false}
	var p: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(p)
	for i in 4:
		await process_frame
	p.set_process(false)
	p.set("state", "playing")
	p.set("audio_missing", true)
	p.set("autoplay", false)
	p.set("veil_alpha", 1.0)
	var lane := int(p.get("veil_lane"))
	var notes: Array = p.get("notes")
	var target: Dictionary = {}
	for n in notes:
		if int(n["lane"]) == lane and str(n.get("type", "tap")) == "tap":
			target = n
			break
	if target.is_empty():
		print("FAIL no note on veil lane")
		ok = false
	else:
		p.set("now", float(target["t"]) + float(p.get("offset")))
		p.call("_tick_autoplay_lane", lane)
		if not bool(target["hit"]):
			print("FAIL veil lane did not autoplay")
			ok = false
		else:
			print("PASS veil autoplay lane=", lane)
	p.queue_free()
	await process_frame
	await process_frame

	game.last_play = {"song": game.find_song("the_blooming"), "diff": "ez", "fake_boss": false}
	var q: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(q)
	for i in 4:
		await process_frame
	q.set_process(false)
	q.set("state", "playing")
	q.set("jam_mode", true)
	q.set("jam_active", true)
	q.set("jam_value", 0.72)
	q.call("_side_double_press", 0)
	var after_one := float(q.get("jam_value"))
	if absf(after_one - 0.22) > 0.001:
		print("FAIL jam purge expected 0.22 got ", after_one)
		ok = false
	else:
		print("PASS jam purge 72 -> 22")
	q.set("jam_value", 0.12)
	q.call("_side_double_press", 0)
	if float(q.get("jam_value")) > 0.001 or bool(q.get("jam_active")):
		print("FAIL jam not cleared at 0: ", q.get("jam_value"), " active=", q.get("jam_active"))
		ok = false
	else:
		print("PASS jam cleared at 0")
	q.set("jam_active", true)
	q.set("jam_value", 1.0)
	q.call("_update_boss_jam", 0.0)
	if str(q.get("state")) != "done":
		print("FAIL jam 100 did not terminate, state=", q.get("state"))
		ok = false
	else:
		print("PASS jam 100 forced terminate")
	q.queue_free()
	print("RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
