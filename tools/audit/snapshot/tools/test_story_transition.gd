extends SceneTree

## 校验场景切换的黑屏转场：全黑时换背景、转场中锁输入、暂停冻结转场。

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ok := true
	var player := StoryPlayer.new()
	player.auto_start = false
	root.add_child(player)
	await process_frame
	player.set_process(false)

	var bg1 := "res://assets/story/scene_office_day.png"
	var bg2 := "res://assets/story/scene_chozuya.png"
	var bg3 := "res://assets/story/scene_corridor_night.png"
	var bg4 := "res://assets/story/scene_courtyard_midnight.png"
	var txt := "文字速度: 0\n跳过间隙: 0.0\n背景: %s\n<甲><><第一句><默认><>\n<背景><%s>\n<地点><手水舍>\n<乙><><第二句><默认><>\n<背景><%s>\n<丙><><第三句><默认><>\n<背景><%s>\n<地点><中庭>\n<丁><><第四句><默认><>\n<结束>" % [bg1, bg2, bg3, bg4]
	var loaded: bool = player.load_text(txt, "mem://transition")
	var start_tex: Texture = player._bg_tex.texture
	player.start()
	# 开场直接落在第一张背景上，不播转场
	ok = ok and loaded and player.state == StoryPlayer.State.WAITING
	ok = ok and start_tex != null and player._bg_tex.texture == start_tex

	# 推进到第一次 <背景> 切换 → 转场状态，锁输入，画面仍为旧背景
	player._process(0.01)
	ok = ok and player.try_advance()
	ok = ok and player.state == StoryPlayer.State.TRANSITION
	ok = ok and player.player_locked() and not player.try_advance()
	ok = ok and player._fade_rect.visible and player._bg_tex.texture == start_tex

	# 淡出到全黑：此时才换背景
	player._process(StoryPlayer.BG_FADE_OUT)
	var mid_tex: Texture = player._bg_tex.texture
	ok = ok and player.state == StoryPlayer.State.TRANSITION
	ok = ok and is_equal_approx(player._fade_rect.color.a, 1.0)
	ok = ok and mid_tex != start_tex
	ok = ok and mid_tex == load(bg2)

	# 转场中暂停：黑场进度冻结
	var stage_before: int = int(player.get("_tr_stage"))
	var t_before: float = float(player.get("_tr_t"))
	player.set_paused(true)
	player._process(5.0)
	ok = ok and player.is_menu_paused()
	ok = ok and int(player.get("_tr_stage")) == stage_before
	ok = ok and is_equal_approx(float(player.get("_tr_t")), t_before)
	player.set_paused(false)

	# 走完黑场停留和淡入，回到下一句
	player._process(StoryPlayer.BG_HOLD_BLACK + StoryPlayer.BG_FADE_IN + 0.01)
	ok = ok and player.state == StoryPlayer.State.WAITING
	ok = ok and not player._fade_rect.visible
	ok = ok and is_equal_approx(player._fade_rect.color.a, 0.0)
	ok = ok and player._bg_tex.texture == load(bg2)
	ok = ok and player._location_label.text.contains("手水舍")

	# 剩下两次场景切换同样经过黑屏转场
	player._process(0.01)
	ok = ok and player.try_advance()
	ok = ok and player.state == StoryPlayer.State.TRANSITION
	player._process(10.0)
	ok = ok and player.state == StoryPlayer.State.WAITING
	ok = ok and player._bg_tex.texture == load(bg3)
	player._process(0.01)
	ok = ok and player.try_advance()
	ok = ok and player.state == StoryPlayer.State.TRANSITION
	player._process(10.0)
	ok = ok and player.state == StoryPlayer.State.WAITING
	ok = ok and player._bg_tex.texture == load(bg4)
	ok = ok and player._location_label.text.contains("中庭")

	print("TRANSITION_TEST=", ok)
	player.queue_free()
	quit(0)