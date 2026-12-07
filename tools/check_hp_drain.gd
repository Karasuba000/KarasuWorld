extends SceneTree

## 冒烟测试：验证每 5 秒的扣血速率确实来自谱面事件，且不会打穿完美局
var ps: Control

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	game.last_play = {"song": song, "diff": "in"}
	ps = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await create_timer(2.8).timeout
	if ps.audio != null:
		ps.audio.stop()
	# 先把漏键/命中/禁键的增减全部清零，只看自然流失
	ps.hp_hit = 0.0
	ps.hp_miss = 0.0
	ps.hp_forb_pass = 0.0
	ps.hp_forb_press = 0.0
	var guard := 0
	while ps.now < 99.0 and guard < 500:
		ps.start_ms -= 500
		await process_frame
		guard += 1
	ps.hp = 60.0
	print("WARP now=%.1f drain=%.3f hp=%.1f events=%d" % [ps.now, ps.hp_drain, ps.hp, ps.hp_events.size()])
	var h0: float = ps.hp
	await create_timer(3.0).timeout
	print("AFTER 3s hp %.1f -> %.1f drop=%.2f" % [h0, ps.hp, h0 - ps.hp])
	quit()
