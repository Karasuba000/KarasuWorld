extends SceneTree

## 拼接处淡入淡出检查：把 A/B 段压短，看三条轨的音量是不是平滑过渡

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	song["splice_a"] = 5.0
	song["splice_noise"] = 2.0
	song["duration"] = 12.0
	game.last_play = {"song": song, "diff": "in"}
	var ps: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	for i in 40:
		await process_frame
	print("PHASE start state=", ps.state, " now=%.2f" % ps.now)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 11000:
		await process_frame
		if ps.audio_started:
			print("t=%.2f phase=%s A=%s N=%s B=%s" % [
				ps.now, ps._splice_phase,
				("%.1f" % ps.audio.volume_db) if ps.audio != null else "-",
				("%.1f" % ps.sp_noise.volume_db) if ps.sp_noise != null else "-",
				("%.1f" % ps.sp2.volume_db) if ps.sp2 != null else "-"])
		await create_timer(0.45).timeout
	quit()
