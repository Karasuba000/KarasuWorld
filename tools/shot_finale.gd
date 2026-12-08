extends SceneTree

## 截取第三章最终曲的封锁、全轨封死与假报错画面。

func _initialize() -> void:
	call_deferred("_run")

func _clear_dialog(p: Control) -> void:
	var ov = p.get("finale_overlay")
	if ov == null:
		return
	var d = ov.get("_dialog")
	if d != null:
		d.queue_free()
		ov.set("_dialog", null)
	var q = ov.get("_dialog_queue")
	if q != null:
		q.clear()

func _run() -> void:
	var game = root.get_node("Game")
	var song: Dictionary = game.load_dir_song("res://songs/_boss_star")
	var old_play: Dictionary = game.last_play
	game.last_play = {"song": song, "diff": "in"}
	var p: Control = load("res://scenes/play.tscn").instantiate()
	root.add_child(p)
	for i in 6:
		await process_frame
	p.set_process(false)
	if p.get("intro_layer") != null:
		p.get("intro_layer").visible = false
	p.set("state", "playing")
	p.set("now", float(p.get("chart_lead")) + float(p.get("finale_start")) + 2.0)
	p.call("_update_boss_gimmicks", 0.5)
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.save_png("res://tools/shot_finale_dk.png")
	print("SHOT_DK ", shot.get_size())

	_clear_dialog(p)
	p.set("now", float(p.get("chart_lead")) + float(p.get("finale_start")) + float(p.get("finale_song_len")) * 0.53)
	p.call("_update_boss_gimmicks", 0.5)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	shot = root.get_texture().get_image()
	shot.save_png("res://tools/shot_finale_seal.png")
	print("SHOT_SEAL ", shot.get_size())

	# 等半程台词自然淡出，再截尾奏开始后的最后一句。
	await create_timer(11.2).timeout
	var ov = p.get("finale_overlay")
	if ov != null:
		# 截图脚本没有真实推进 tween，手动清掉半程面板，保证能截到下一段。
		var old_dialog = ov.get("_dialog")
		if old_dialog != null:
			old_dialog.queue_free()
			ov.set("_dialog", null)
	p.set("now", float(p.get("chart_lead")) + float(p.get("finale_start")) + float(p.get("finale_song_len")) + 1.0)
	p.call("_update_boss_gimmicks", 0.5)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	shot = root.get_texture().get_image()
	shot.save_png("res://tools/shot_finale_end.png")
	print("SHOT_END ", shot.get_size())

	# 假报错现在直接调用系统原生弹窗，不在游戏视口里，无法用 get_texture() 截取。
	print("SKIP_ERROR_NATIVE_DIALOG")

	game.last_play = old_play
	p.queue_free()
	await process_frame
	quit()
