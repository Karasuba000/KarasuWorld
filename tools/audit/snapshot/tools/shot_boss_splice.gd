extends SceneTree

## 拼接自检：把 A 段时长临时缩短（a_len=6s / 白噪 2s），走完 3 轨切换
## 不动磁盘上的谱面，只改内存里的段长，所以能几秒内看到全部切换

var shot := "res://tools/"
var ps: Control

func _init() -> void:
	call_deferred("_run")

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(shot + name)
	print("SHOT ", name)

func _run() -> void:
	var game: Node = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_riyue")
	game.last_play = {"song": song, "diff": "in"}
	ps = load("res://scenes/play.tscn").instantiate()
	root.add_child(ps)
	await process_frame
	await process_frame
	# 缩短 A / 白噪，快速看到切换
	ps.a_len = 6.0
	ps.noise_len = 2.0
	ps.b_start = ps.chart_lead + ps.a_len + ps.noise_len
	print("READY splice=", ps.splice, " b_start=%.2f" % ps.b_start,
		" notes=", ps.notes.size(), " forbidden=", ps.forbidden_total,
		" A=", ps.audio.stream != null, " B=", ps.sp2.stream != null, " noise=", ps.sp_noise.stream != null)
	while ps.state != "playing":
		await process_frame
	print("PLAY now=%.2f phase=%s A=%s" % [ps.now, ps._splice_phase, str(ps.audio.playing)])
	await create_timer(1.2).timeout
	await _shot("shot_splice_a.png")

	# 等 A 段走完（chart_lead + 6s）
	var guard := 0
	while ps._splice_phase == "a" and guard < 400:
		await process_frame
		guard += 1
	print("BRIDGE phase=%s now=%.2f A=%s noise=%s" % [ps._splice_phase, ps.now,
		str(ps.audio.playing), str(ps.sp_noise.playing)])
	await _shot("shot_splice_noise.png")

	guard = 0
	while ps._splice_phase == "noise" and guard < 400:
		await process_frame
		guard += 1
	print("SEG-B phase=%s now=%.2f B=%s noise=%s hp=%.1f" % [ps._splice_phase, ps.now,
		str(ps.sp2.playing), str(ps.sp_noise.playing), ps.hp])
	await create_timer(2.2).timeout
	print("SEG-B now=%.2f B_pos=%.2f hp=%.1f" % [ps.now, ps.sp2.get_playback_position(), ps.hp])
	await _shot("shot_splice_b.png")
	quit()
